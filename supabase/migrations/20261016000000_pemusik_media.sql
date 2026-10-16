-- ============================================================
-- PEMUSIK-MEDIA: FOTO SAMPUL KARYA & JASA MUSIK
-- ============================================================
--
-- Pendukung layar Admin > Pemusik > Karya & Jasa (CRUD pemusik_karya,
-- kelola_produk_pemusik_screen.dart):
--   1. Bucket publik pemusik-media untuk foto sampul karya/jasa,
--      path <pemusik_id>/karya/<waktu>.jpg (gambar dikompres aplikasi).
--   2. Hanya admin Dinas (public.adalah_admin()) yang boleh mengunggah,
--      mengganti & menghapus. Baca publik lewat URL bucket publik.
--   3. Admin boleh menambah, mengubah & menghapus baris pemusik_karya.
--
-- Kebijakan bersifat menambah izin (OR dengan kebijakan yang sudah ada),
-- tidak mengurangi akses baca publik. Aman dijalankan berulang.
-- ============================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'pemusik-media',
  'pemusik-media',
  true,
  5 * 1024 * 1024,
  array['image/jpeg', 'image/png']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Admin mengelola pemusik-media" on storage.objects;
create policy "Admin mengelola pemusik-media"
on storage.objects for all to authenticated
using (bucket_id = 'pemusik-media' and public.adalah_admin())
with check (bucket_id = 'pemusik-media' and public.adalah_admin());

drop policy if exists "Admin mengelola karya pemusik" on public.pemusik_karya;
create policy "Admin mengelola karya pemusik"
on public.pemusik_karya for all to authenticated
using (public.adalah_admin())
with check (public.adalah_admin());
