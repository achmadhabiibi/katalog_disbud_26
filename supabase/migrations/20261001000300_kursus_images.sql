-- ============================================================
-- FOTO SAMPUL KURSUS & LATIHAN: BUCKET kursus_images
-- ============================================================
--
-- Foto sampul kelas (paket_kursus.foto_url, dikelola di
-- lib/pengelola/kelola_kursus_screen.dart) sebelumnya diunggah ke
-- bucket galeri_sanggar, yang kebijakannya mengizinkan SEMUA akun
-- login mengunggah dan menghapus berkas apa pun di bucket itu.
--
-- Bucket khusus ini:
--   * publik untuk dibaca (foto tampil di halaman sanggar);
--   * berkas disimpan di folder <sanggar_id>/...;
--   * hanya pengelola sanggar tersebut (public.sanggar_kelolaan(),
--     migrasi 20260929000000) yang boleh mengunggah, mengganti, dan
--     menghapus berkas di foldernya;
--   * hanya gambar, maksimal 5 MB.
--
-- Foto lama di galeri_sanggar tetap tampil (URL-nya tidak berubah);
-- foto baru masuk ke kursus_images.
--
-- Aman dijalankan berulang.
-- ============================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'kursus_images',
  'kursus_images',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Publik melihat foto kursus" on storage.objects;
create policy "Publik melihat foto kursus"
on storage.objects for select
using (bucket_id = 'kursus_images');

-- Folder pertama path = id sanggar; dibandingkan sebagai teks supaya
-- nama folder yang bukan uuid tidak memicu galat cast.
drop policy if exists "Pengelola mengunggah foto kursus" on storage.objects;
create policy "Pengelola mengunggah foto kursus"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'kursus_images'
  and (storage.foldername(name))[1] in (
    select s::text from public.sanggar_kelolaan() as s
  )
);

drop policy if exists "Pengelola mengganti foto kursus" on storage.objects;
create policy "Pengelola mengganti foto kursus"
on storage.objects for update to authenticated
using (
  bucket_id = 'kursus_images'
  and (storage.foldername(name))[1] in (
    select s::text from public.sanggar_kelolaan() as s
  )
)
with check (
  bucket_id = 'kursus_images'
  and (storage.foldername(name))[1] in (
    select s::text from public.sanggar_kelolaan() as s
  )
);

drop policy if exists "Pengelola menghapus foto kursus" on storage.objects;
create policy "Pengelola menghapus foto kursus"
on storage.objects for delete to authenticated
using (
  bucket_id = 'kursus_images'
  and (storage.foldername(name))[1] in (
    select s::text from public.sanggar_kelolaan() as s
  )
);
