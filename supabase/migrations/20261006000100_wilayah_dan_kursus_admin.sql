-- ============================================================
-- Wilayah Jakarta + admin mengelola kursus sanggar
-- ============================================================
--
-- 1. Kolom `wilayah` ('Jakarta Selatan', 'Jakarta Timur', 'Jakarta
--    Pusat', 'Jakarta Barat', 'Jakarta Utara') untuk filter wilayah di
--    katalog sanggar & pemusik. Diisi admin lewat dropdown; baris lama
--    diisi otomatis dari alamat yang sudah menyebut wilayahnya
--    (termasuk penulisan Inggris, mis. "North Jakarta"). Alamat kosong
--    tetap NULL sampai admin memilih wilayahnya.
--
-- 2. Admin Dinas boleh mengelola paket_kursus (dan foto kursus di
--    bucket kursus_images) semua sanggar, tidak hanya pengelola
--    sanggarnya — untuk tombol "Daftar Kursus" di form admin sanggar.
--
-- Aman dijalankan berulang.
-- ============================================================

alter table public.sanggar add column if not exists wilayah text;
alter table public.pemusik add column if not exists wilayah text;
alter table public.komunitas_pemusik add column if not exists wilayah text;

-- Wilayah dari teks alamat; NULL bila tidak menyebut wilayah Jakarta.
create or replace function public.wilayah_dari_alamat(alamat text)
returns text
language sql
immutable
as $$
  select case
    when alamat ~* '(jakarta\s+selatan|south\s+jakarta|jaksel)' then 'Jakarta Selatan'
    when alamat ~* '(jakarta\s+timur|east\s+jakarta|jaktim)' then 'Jakarta Timur'
    when alamat ~* '(jakarta\s+pusat|central\s+jakarta|jakpus)' then 'Jakarta Pusat'
    when alamat ~* '(jakarta\s+barat|west\s+jakarta|jakbar)' then 'Jakarta Barat'
    when alamat ~* '(jakarta\s+utara|north\s+jakarta|jakut)' then 'Jakarta Utara'
    else null
  end
$$;

update public.sanggar
set wilayah = public.wilayah_dari_alamat(
  concat_ws(' ', alamat_sanggar, alamat, alamat_tempat_latihan)
)
where wilayah is null;

update public.pemusik
set wilayah = public.wilayah_dari_alamat(alamat_lengkap)
where wilayah is null;

update public.komunitas_pemusik
set wilayah = public.wilayah_dari_alamat(alamat)
where wilayah is null;

-- ------------------------------------------------------------
-- Admin Dinas: user_roles.role = 'admin' atau email admin utama
-- (pola yang sama dengan migrasi pesanan).
-- ------------------------------------------------------------

create or replace function public.adalah_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
           select 1 from public.user_roles
           where user_id = auth.uid() and role = 'admin'
         )
      or lower(coalesce(auth.jwt() ->> 'email', ''))
         = 'magangdinaskebudayaan@gmail.com'
$$;

drop policy if exists "Admin mengelola kursus" on public.paket_kursus;
create policy "Admin mengelola kursus"
on public.paket_kursus for all to authenticated
using (public.adalah_admin())
with check (public.adalah_admin());

drop policy if exists "Admin mengelola foto kursus" on storage.objects;
create policy "Admin mengelola foto kursus"
on storage.objects for all to authenticated
using (bucket_id = 'kursus_images' and public.adalah_admin())
with check (bucket_id = 'kursus_images' and public.adalah_admin());
