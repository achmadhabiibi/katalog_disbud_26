-- ============================================================
-- KEPUTUSAN PESANAN OLEH PENGELOLA PEMUSIK
-- ============================================================
--
-- Pengelola pemusik kini menyetujui / menolak pesanan pemusiknya
-- sendiri dari Dashboard Pemusik > Pesanan & Booking, sama dengan
-- pengelola sanggar (putuskan_pesanan_sanggar, migrasi 20260930000200).
--
--   putuskan_pesanan_pemusik(p_item, p_setuju, p_alasan)
--     Satu transaksi: item dikunci, wewenang diperiksa (pemusik_id
--     milik akun ini), status item 'diterima' / 'ditolak' (alasan di
--     catatan_sanggar, ditampilkan ke pelanggan), lalu status
--     pesanan_group disesuaikan: semua item diputuskan dan ada yang
--     diterima -> 'dibayar'.
--
--   boleh_lihat_bukti: pengelola pemusik ikut boleh membaca bukti
--     transfer pesanan pemusiknya (bucket privat bukti_transfer).
--
-- Prasyarat: 20261023000200 (pesanan_group_pemusik_kelolaan),
-- 20260930000400 (_penjaga_pesanan). Aman dijalankan berulang.
-- ============================================================

create or replace function public.putuskan_pesanan_pemusik(
  p_item uuid,
  p_setuju boolean,
  p_alasan text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item public.pesanan_item;
  v_status_item text;
  v_status_group text;
  v_alasan text := nullif(btrim(coalesce(p_alasan, '')), '');
  v_menunggu integer;
  v_diterima integer;
begin
  select * into v_item
  from public.pesanan_item
  where id = p_item
  for update;

  if not found then
    raise exception 'Pesanan tidak ditemukan.';
  end if;

  if v_item.pemusik_id is null
     or v_item.pemusik_id not in (select public.pemusik_kelolaan()) then
    raise exception 'Pesanan ini bukan milik pemusik yang kamu kelola.';
  end if;

  v_status_item := lower(coalesce(v_item.status::text, ''));
  if v_item.diputuskan_at is not null
     or v_status_item in (
       'diterima', 'dikonfirmasi', 'confirmed',
       'ditolak', 'selesai', 'completed'
     ) then
    raise exception 'Pesanan ini sudah diputuskan.';
  end if;

  if not p_setuju and v_alasan is null then
    raise exception 'Alasan penolakan wajib diisi.';
  end if;

  select lower(coalesce(status::text, '')) into v_status_group
  from public.pesanan_group
  where id = v_item.pesanan_group_id
  for update;

  if v_status_group in ('selesai', 'completed') then
    raise exception 'Pesanan sudah selesai.';
  end if;
  if v_status_group = 'dibatalkan' then
    raise exception 'Pesanan sudah dibatalkan pelanggan.';
  end if;

  -- Wewenang sudah diperiksa di atas: penjaga "perubahan oleh
  -- pelanggan" tidak berlaku untuk keputusan pengelola.
  perform public._penjaga_pesanan(false);

  update public.pesanan_item
  set status = case when p_setuju then 'diterima' else 'ditolak' end,
      catatan_sanggar = v_alasan,
      diputuskan_at = now()
  where id = p_item;

  -- Item lain (mis. sanggar dalam pesanan yang sama) dianggap menunggu
  -- selama belum berstatus keputusan.
  select
    count(*) filter (
      where diputuskan_at is null
        and lower(coalesce(status::text, '')) not in (
          'diterima', 'dikonfirmasi', 'confirmed',
          'ditolak', 'selesai', 'completed'
        )
    ),
    count(*) filter (
      where lower(coalesce(status::text, ''))
        in ('diterima', 'dikonfirmasi', 'confirmed')
    )
  into v_menunggu, v_diterima
  from public.pesanan_item
  where pesanan_group_id = v_item.pesanan_group_id;

  if v_menunggu = 0 and v_diterima > 0
     and v_status_group is distinct from 'dibayar' then
    update public.pesanan_group
    set status = 'dibayar', confirmed_at = now()
    where id = v_item.pesanan_group_id;
  else
    -- Sentuh baris agar riwayat pelanggan menerima pembaruan real-time.
    update public.pesanan_group
    set status = status
    where id = v_item.pesanan_group_id;
  end if;

  perform public._penjaga_pesanan(true);

  return case when p_setuju then 'diterima' else 'ditolak' end;
end;
$$;

revoke all on function public.putuskan_pesanan_pemusik(uuid, boolean, text)
  from public, anon;
grant execute on function public.putuskan_pesanan_pemusik(uuid, boolean, text)
  to authenticated;

-- Bukti transfer: pemilik, admin, pengelola sanggar, dan kini pengelola
-- pemusik pada pesanan itu (<user_id>/<pesanan_group_id>.jpg).
create or replace function public.boleh_lihat_bukti(p_nama text)
returns boolean
language sql
stable
set search_path = public
as $$
  select (storage.foldername(p_nama))[1] = auth.uid()::text
      or public.adalah_admin()
      or split_part(storage.filename(p_nama), '.', 1) in (
           select g::text from public.pesanan_group_kelolaan() as g
           union all
           select g::text from public.pesanan_group_pemusik_kelolaan() as g
         )
$$;

notify pgrst, 'reload schema';
