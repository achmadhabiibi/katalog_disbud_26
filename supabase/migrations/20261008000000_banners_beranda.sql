-- ============================================================
-- BANNER BERANDA
-- ============================================================
--
-- Tabel public.banners sudah dibuat lewat Dashboard; migrasi ini
-- mencatat strukturnya (aman bila sudah ada) dan memasang akses:
--   - semua orang (termasuk tamu) membaca banner yang aktif;
--   - hanya admin yang menambah / mengubah / menghapus.
--
-- action_type menentukan aksi saat banner diketuk (aplikasi):
--   'sanggar_detail' -> target_id = id sanggar (uuid);
--   'external_url'   -> target_id = URL http(s);
--   lainnya / null   -> banner tidak bisa diketuk.
--
-- Aman dijalankan berulang.
-- ============================================================

create table if not exists public.banners (
  id uuid primary key default gen_random_uuid(),
  title text,
  image_url text not null,
  action_type text,
  target_id text,
  display_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index if not exists banners_aktif_urutan_idx
  on public.banners (display_order)
  where is_active;

alter table public.banners enable row level security;

drop policy if exists "Publik membaca banner aktif" on public.banners;
create policy "Publik membaca banner aktif"
on public.banners for select
to anon, authenticated
using (is_active);

drop policy if exists "Admin mengelola banner" on public.banners;
create policy "Admin mengelola banner"
on public.banners for all
to authenticated
using (public.adalah_admin())
with check (public.adalah_admin());

notify pgrst, 'reload schema';
