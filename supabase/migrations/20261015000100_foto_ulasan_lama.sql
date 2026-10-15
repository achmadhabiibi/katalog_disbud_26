-- ============================================================
-- FOTO ULASAN LAMA DI BUCKET bukti_transfer
-- ============================================================
--
-- Gejala: sebagian foto ulasan di halaman sanggar (mis. Ayodya Pala)
-- tampil rusak. Ulasan lama mengunggah fotonya ke
-- bukti_transfer/<user_id>/review/..., dan sejak migrasi
-- 20261007000200 bucket itu privat, sehingga URL publik yang tersimpan
-- di ulasan_pesanan.media / foto_url / foto_urls kini 400.
-- Ulasan baru sudah memakai bucket publik ulasan-media.
--
-- Aplikasi mengganti URL lama itu dengan signed URL
-- (UlasanPublikService._siapkanMedia). Membuat signed URL butuh izin
-- baca, jadi kebijakan ini membuka HANYA folder review/ milik setiap
-- pengguna untuk semua pengunjung (anon & authenticated) — foto yang
-- memang dimaksudkan tampil publik. Bukti transfer
-- (<user_id>/<pesanan_group_id>.jpg) dan berkas lain tetap privat.
--
-- Catatan: blok pembersih di 20261007000200 menghapus kebijakan
-- bukti_transfer yang tidak dikenalnya; bila migrasi itu dijalankan
-- ulang, jalankan juga migrasi ini sesudahnya.
--
-- Aman dijalankan berulang.
-- ============================================================

drop policy if exists "Semua orang melihat foto ulasan lama" on storage.objects;
create policy "Semua orang melihat foto ulasan lama"
on storage.objects for select to anon, authenticated
using (
  bucket_id = 'bukti_transfer'
  and (storage.foldername(name))[2] = 'review'
);
