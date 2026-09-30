-- ============================================================
-- ULASAN PESANAN: HINGGA 3 FOTO PENAMPILAN
-- ============================================================
--
-- ulasan_pesanan.foto_url (satu foto) tetap diisi foto pertama supaya
-- halaman publik sanggar yang sudah membacanya tidak berubah.
-- foto_urls menampung semua foto (maksimal 3, dibatasi aplikasi).
--
-- Aman dijalankan berulang.
-- ============================================================

alter table public.ulasan_pesanan
  add column if not exists foto_urls text[] not null default '{}';

-- Ulasan lama: salin foto tunggalnya ke daftar.
update public.ulasan_pesanan
set foto_urls = array[foto_url]
where foto_url is not null
  and btrim(foto_url) <> ''
  and foto_urls = '{}';
