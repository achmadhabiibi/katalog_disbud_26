-- ============================================================
-- BAYAR DI TEMPAT: KONFIRMASI LUNAS OLEH PENYEDIA
-- ============================================================
--
-- Pesanan tanpa bukti transfer (Bayar di Tempat / tunai / transfer
-- langsung ke penyedia) sebelumnya dianggap lunas begitu disetujui:
-- status group 'dibayar' berarti "disetujui", bukan "uang sudah
-- diterima". Kini pembayarannya dicatat terpisah:
--
--   pesanan_group.lunas_at / lunas_oleh
--     diisi RPC konfirmasi_lunas_pesanan oleh pengelola sanggar /
--     pemusik yang punya item DISETUJUI di pesanan itu (atau Admin
--     Dinas): "Konfirmasi Pembayaran Lunas" di dashboard penyedia.
--
--   selesaikan_pesanan
--     pelanggan baru bisa menyelesaikan pesanan Bayar di Tempat setelah
--     lunas dikonfirmasi (pesanan dengan bukti transfer: lunas sejak
--     buktinya disetujui, tidak berubah). Admin tetap boleh kapan saja.
--
-- Pelanggan tidak bisa mengisi lunas_at sendiri: penjaga
-- jaga_pesanan_group (20261007000200) hanya membebaskan kolom bukti.
--
-- Aman dijalankan berulang.
-- ============================================================

alter table public.pesanan_group
  add column if not exists lunas_at timestamptz,
  add column if not exists lunas_oleh uuid
    references auth.users (id) on delete set null;

-- ------------------------------------------------------------
-- Konfirmasi lunas (penyedia / admin)
-- ------------------------------------------------------------

create or replace function public.konfirmasi_lunas_pesanan(p_group uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_group public.pesanan_group;
  v_status text;
begin
  if auth.uid() is null then
    raise exception 'Harus login.';
  end if;

  select * into v_group
  from public.pesanan_group
  where id = p_group
  for update;

  if not found then
    raise exception 'Pesanan tidak ditemukan.';
  end if;

  -- Penyedia dengan item yang sudah disetujui di pesanan ini.
  if not public.adalah_admin() and not exists (
       select 1 from public.pesanan_item pi
       where pi.pesanan_group_id = p_group
         and (
           pi.sanggar_id in (select public.sanggar_kelolaan())
           or pi.pemusik_id in (select public.pemusik_kelolaan())
         )
         and lower(coalesce(pi.status::text, ''))
           in ('diterima', 'dikonfirmasi', 'confirmed', 'selesai', 'completed')
     ) then
    raise exception 'Pesanan ini belum kamu setujui atau bukan milikmu.';
  end if;

  v_status := lower(coalesce(v_group.status::text, ''));
  if v_status in ('dibatalkan', 'ditolak') then
    raise exception 'Pesanan sudah dibatalkan / ditolak.';
  end if;

  if v_group.lunas_at is not null then
    return 'lunas';
  end if;

  perform public._penjaga_pesanan(false);

  update public.pesanan_group
  set lunas_at = now(),
      lunas_oleh = auth.uid()
  where id = p_group;

  perform public._penjaga_pesanan(true);

  return 'lunas';
end;
$$;

revoke all on function public.konfirmasi_lunas_pesanan(uuid) from public, anon;
grant execute on function public.konfirmasi_lunas_pesanan(uuid) to authenticated;

-- ------------------------------------------------------------
-- Selesaikan pesanan: Bayar di Tempat harus lunas dulu
-- ------------------------------------------------------------

create or replace function public.selesaikan_pesanan(p_group uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.pesanan_group;
  v_status text;
  v_disetujui integer;
  v_mulai_terakhir timestamp;
  -- Admin Dinas (role 'admin' atau email admin utama, sama dengan
  -- AuthService.isAdmin) boleh menutup pesanan kapan saja.
  v_admin boolean := exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'admin'
  ) or lower(coalesce(auth.jwt() ->> 'email', ''))
       = 'magangdinaskebudayaan@gmail.com';
begin
  if v_uid is null then
    raise exception 'Harus login untuk menyelesaikan pesanan.';
  end if;

  select * into v_group
  from public.pesanan_group
  where id = p_group
  for update;

  if not found or (v_group.user_id is distinct from v_uid and not v_admin) then
    raise exception 'Pesanan tidak ditemukan.';
  end if;

  v_status := lower(coalesce(v_group.status::text, ''));
  if v_status in ('selesai', 'completed') then
    return 'selesai';
  end if;

  -- Harus sudah disetujui: status group dibayar, atau ada item yang
  -- disetujui penyedia.
  select count(*) filter (
           where lower(coalesce(status::text, ''))
             in ('diterima', 'dikonfirmasi', 'confirmed')
         )
  into v_disetujui
  from public.pesanan_item
  where pesanan_group_id = p_group;

  if not v_admin and v_status <> 'dibayar' and v_disetujui = 0 then
    raise exception 'Pesanan belum disetujui sanggar.';
  end if;

  -- Bayar di Tempat (tanpa bukti transfer): lunas dikonfirmasi penyedia.
  if not v_admin
     and nullif(btrim(coalesce(v_group.bukti_transfer_url, '')), '') is null
     and v_group.lunas_at is null then
    raise exception 'Pembayaran belum dikonfirmasi lunas oleh penyedia.';
  end if;

  -- Acara terakhir (yang tidak ditolak) harus sudah dimulai.
  select max(
           tanggal_acara::date
           + coalesce(nullif(btrim(waktu_acara::text), ''), '00:00')::time
         )
  into v_mulai_terakhir
  from public.pesanan_item
  where pesanan_group_id = p_group
    and lower(coalesce(status::text, '')) <> 'ditolak';

  if not v_admin
     and v_mulai_terakhir is not null
     and v_mulai_terakhir > (now() at time zone 'Asia/Jakarta') then
    raise exception 'Pesanan bisa diselesaikan setelah acara dimulai.';
  end if;

  -- Syarat penyelesaian sudah diperiksa di atas.
  perform public._penjaga_pesanan(false);

  update public.pesanan_group
  set status = 'selesai', completed_at = now()
  where id = p_group;

  -- Status item hanya pelengkap (aplikasi membaca status pesanan).
  begin
    update public.pesanan_item
    set status = 'selesai'
    where pesanan_group_id = p_group
      and lower(coalesce(status::text, '')) <> 'ditolak';
  exception when check_violation then
    raise warning 'Status pesanan_item tidak diubah: %', sqlerrm;
  end;

  perform public._penjaga_pesanan(true);

  return 'selesai';
end;
$$;

revoke all on function public.selesaikan_pesanan(uuid) from public, anon;
grant execute on function public.selesaikan_pesanan(uuid) to authenticated;

notify pgrst, 'reload schema';
