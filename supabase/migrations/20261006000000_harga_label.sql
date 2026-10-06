-- ============================================================
-- Teks harga tampilan (harga_label)
-- ============================================================
--
-- Teks harga bebas yang diisi admin, mis.
-- "Rp 1.000.000 - Rp 20.000.000 / paket", untuk kartu & halaman detail
-- sanggar, tarian (sanggar_karya), dan pemusik.
--
-- Hanya untuk TAMPILAN. Harga pemesanan tetap angka di
-- paket_sanggar.harga / pemusik_karya.harga; bila sanggar/pemusik
-- punya harga paket asli, aplikasi menampilkan harga asli itu dan
-- harga_label hanya dipakai saat belum ada harga paket.
--
-- Kolom baru mengikuti RLS tabelnya masing-masing (tanpa policy baru).
-- Aman dijalankan berulang.
-- ============================================================

alter table public.sanggar add column if not exists harga_label text;
alter table public.sanggar_karya add column if not exists harga_label text;
alter table public.pemusik add column if not exists harga_label text;
