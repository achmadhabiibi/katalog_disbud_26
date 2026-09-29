-- ============================================================
-- KEPUTUSAN PESANAN OLEH PENGELOLA SANGGAR
-- ============================================================
--
-- Pengelola sanggar kini bisa menyetujui / menolak pesanan untuk
-- sanggarnya dari dashboard. Satu checkout bisa berisi beberapa
-- sanggar, jadi keputusan dicatat per pesanan_item:
--
--   pesanan_item.status        'diterima' | 'ditolak'
--   pesanan_item.catatan_sanggar  alasan penolakan
--   pesanan_item.diputuskan_at    waktu keputusan
--
-- Saat tidak ada lagi item yang menunggu dan minimal satu disetujui,
-- pesanan_group menjadi 'dibayar' (status yang sama dengan konfirmasi
-- admin), sehingga pelanggan melihat "Disetujui Sanggar" dan
-- penyelesaian otomatis berjalan seperti biasa.
--
-- Ditambah: pesanan_group.bukti_diunggah_at diisi otomatis saat
-- pelanggan mengunggah bukti transfer.
--
-- Bergantung pada public.sanggar_kelolaan() (20260929000000).
-- Aman dijalankan berulang.
-- ============================================================

alter table public.pesanan_item
  add column if not exists catatan_sanggar text,
  add column if not exists diputuskan_at timestamptz;

alter table public.pesanan_group
  add column if not exists bukti_diunggah_at timestamptz;

-- ------------------------------------------------------------
-- Waktu unggah bukti transfer
-- ------------------------------------------------------------

create or replace function public.catat_waktu_bukti()
returns trigger
language plpgsql
as $$
begin
  if new.bukti_transfer_url is not null and (
       new.bukti_transfer_url is distinct from old.bukti_transfer_url
       or (
         new.status::text = 'menunggu_konfirmasi'
         and old.status::text in ('menunggu_pembayaran', 'ditolak')
       )
     ) then
    new.bukti_diunggah_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists catat_waktu_bukti on public.pesanan_group;
create trigger catat_waktu_bukti
before update on public.pesanan_group
for each row execute function public.catat_waktu_bukti();

-- ------------------------------------------------------------
-- RPC: setujui / tolak
-- ------------------------------------------------------------

create or replace function public.putuskan_pesanan_sanggar(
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

  if v_item.sanggar_id is null
     or not exists (
       select 1 from public.sanggar_kelolaan() s(id)
       where s.id = v_item.sanggar_id
     ) then
    raise exception 'Pesanan ini bukan milik sanggar yang kamu kelola.';
  end if;

  if coalesce(v_item.status::text, 'pending') not in ('pending', 'menunggu') then
    raise exception 'Pesanan ini sudah diputuskan.';
  end if;

  if not p_setuju and v_alasan is null then
    raise exception 'Alasan penolakan wajib diisi.';
  end if;

  select status::text into v_status_group
  from public.pesanan_group
  where id = v_item.pesanan_group_id
  for update;

  if v_status_group in ('selesai', 'completed') then
    raise exception 'Pesanan sudah selesai.';
  end if;

  if p_setuju then
    update public.pesanan_item
    set status = 'diterima', catatan_sanggar = v_alasan, diputuskan_at = now()
    where id = p_item;
  else
    update public.pesanan_item
    set status = 'ditolak', catatan_sanggar = v_alasan, diputuskan_at = now()
    where id = p_item;
  end if;

  select
    count(*) filter (
      where coalesce(status::text, 'pending') in ('pending', 'menunggu')
    ),
    count(*) filter (where status::text = 'diterima')
  into v_menunggu, v_diterima
  from public.pesanan_item
  where pesanan_group_id = v_item.pesanan_group_id;

  if v_menunggu = 0 and v_diterima > 0 and v_status_group <> 'dibayar' then
    update public.pesanan_group
    set status = 'dibayar', confirmed_at = now()
    where id = v_item.pesanan_group_id;
  else
    -- Sentuh baris agar riwayat pelanggan menerima pembaruan real-time.
    update public.pesanan_group
    set status = status
    where id = v_item.pesanan_group_id;
  end if;

  return case when p_setuju then 'diterima' else 'ditolak' end;
end;
$$;

revoke all on function public.putuskan_pesanan_sanggar(uuid, boolean, text)
  from public, anon;
grant execute on function public.putuskan_pesanan_sanggar(uuid, boolean, text)
  to authenticated;
