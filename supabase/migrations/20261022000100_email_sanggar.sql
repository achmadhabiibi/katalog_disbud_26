-- ============================================================
-- Email sanggar
-- ============================================================
--
-- Diisi admin / pengelola lewat bagian "Kontak & Media Sosial" di form
-- Tambah & Edit Sanggar, bersama instagram_url, youtube_url,
-- facebook_url, tiktok_url, dan website_url yang sudah ada. Halaman
-- detail sanggar menampilkannya sebagai baris Email (mailto:).
--
-- Kolom baru mengikuti RLS tabel sanggar (tanpa policy baru).
-- Aman dijalankan berulang.
-- ============================================================

alter table public.sanggar add column if not exists email text;
