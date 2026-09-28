-- Tambah kolom nama_alat_musik ke tabel pemusik_foto jika belum ada
ALTER TABLE pemusik_foto
  ADD COLUMN IF NOT EXISTS nama_alat_musik text;
