-- ============================================================
-- KOMUNITAS: KELOLA DARI PORTAL ADMIN
-- ============================================================
--
-- Pendukung layar Admin > Kelola Komunitas (CRUD komunitas_pemusik):
--   1. Kolom koordinat lokasi (dipilih lewat peta di form admin).
--   2. Admin Dinas (public.adalah_admin(), migrasi 20261006000100)
--      boleh menambah, mengubah & menghapus komunitas.
--   3. Admin boleh mengunggah/menghapus foto komunitas di bucket
--      galeri_sanggar, folder komunitas/ (bucket yang sama dengan foto
--      sanggar & pemusik).
--
-- Kebijakan bersifat menambah izin (OR dengan kebijakan yang sudah ada),
-- tidak mengurangi akses baca publik. Aman dijalankan berulang.
-- ============================================================

alter table public.komunitas_pemusik
  add column if not exists latitude double precision,
  add column if not exists longitude double precision;

drop policy if exists "Admin mengelola komunitas" on public.komunitas_pemusik;
create policy "Admin mengelola komunitas"
on public.komunitas_pemusik for all to authenticated
using (public.adalah_admin())
with check (public.adalah_admin());

drop policy if exists "Admin mengelola foto komunitas" on storage.objects;
create policy "Admin mengelola foto komunitas"
on storage.objects for all to authenticated
using (
  bucket_id = 'galeri_sanggar'
  and (storage.foldername(name))[1] = 'komunitas'
  and public.adalah_admin()
)
with check (
  bucket_id = 'galeri_sanggar'
  and (storage.foldername(name))[1] = 'komunitas'
  and public.adalah_admin()
);

-- Kolom baru langsung terbaca PostgREST tanpa menunggu cache.
notify pgrst, 'reload schema';
