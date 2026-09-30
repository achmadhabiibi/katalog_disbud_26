-- ============================================================
-- pesanan_group: IZINKAN STATUS 'selesai' + CATAT completed_at
-- ============================================================
--
-- Gejala: menekan "Selesai" menghasilkan
--   new row for relation "pesanan_group" violates check constraint
--   "pesanan_group_status_check"
-- Constraint itu (dibuat manual di Dashboard) belum memuat 'selesai'.
--
-- Migrasi ini:
--   1. mengganti constraint dengan daftar status lengkap;
--   2. menambah kolom completed_at;
--   3. memperbarui RPC selesaikan_pesanan: status 'selesai' dan
--      completed_at = now().
--
-- Bergantung pada public._penjaga_pesanan (migrasi 20260930000400).
-- Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Constraint status
-- ------------------------------------------------------------

alter table public.pesanan_group
  drop constraint if exists pesanan_group_status_check;

-- NOT VALID: baris lama tidak diperiksa saat constraint dipasang, jadi
-- migrasi tidak gagal bila ada baris berstatus di luar daftar. Setiap
-- INSERT / UPDATE baru tetap diperiksa.
alter table public.pesanan_group
  add constraint pesanan_group_status_check
  check (
    status::text in (
      'menunggu_pembayaran',
      'menunggu_konfirmasi',
      'dibayar',
      'ditolak',
      'dibatalkan',
      'selesai'
    )
  ) not valid;

-- Sahkan untuk baris lama bila semuanya sudah sesuai.
do $$
declare
  r record;
begin
  alter table public.pesanan_group
    validate constraint pesanan_group_status_check;
  raise notice 'OK: semua baris pesanan_group sesuai constraint status.';
exception when check_violation then
  for r in
    select status::text as status, count(*) as jumlah
    from public.pesanan_group
    where status::text not in (
      'menunggu_pembayaran', 'menunggu_konfirmasi', 'dibayar',
      'ditolak', 'dibatalkan', 'selesai'
    ) or status is null
    group by 1
  loop
    raise warning 'Baris lama berstatus "%" (% baris) di luar daftar; '
      'constraint tetap aktif untuk perubahan baru.', r.status, r.jumlah;
  end loop;
end
$$;

-- ------------------------------------------------------------
-- 2. Waktu selesai
-- ------------------------------------------------------------

alter table public.pesanan_group
  add column if not exists completed_at timestamptz;

-- ------------------------------------------------------------
-- 3. RPC: pelanggan / admin menyelesaikan pesanan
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
  -- disetujui sanggar.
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
  -- Bila pesanan_item punya constraint status sendiri yang belum
  -- memuat 'selesai', penyelesaian pesanan tidak ikut dibatalkan.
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

-- ------------------------------------------------------------
-- DIAGNOSA: constraint CHECK di tabel pesanan
-- ------------------------------------------------------------

do $$
declare
  r record;
begin
  for r in
    select c.conrelid::regclass as tabel, c.conname,
           pg_get_constraintdef(c.oid) as isi
    from pg_constraint c
    where c.contype = 'c'
      and c.conrelid in (
        'public.pesanan_group'::regclass, 'public.pesanan_item'::regclass
      )
    order by 1, 2
  loop
    raise notice '% . % : %', r.tabel, r.conname, r.isi;
  end loop;
end
$$;
