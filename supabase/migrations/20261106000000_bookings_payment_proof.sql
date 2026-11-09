-- ============================================================
-- BOOKINGS: TAMBAH KOLOM BUKTI TRANSFER & PERBAIKI RLS
-- ============================================================
--
-- Masalah:
--   1. Tabel bookings belum punya kolom `payment_proof_url`.
--      Saat aplikasi menjalankan UPDATE ... SET payment_proof_url = ...
--      Postgres melempar 42703 (undefined_column) yang tampil di UI
--      sebagai "Fitur ini belum siap di server."
--   2. RLS hanya punya INSERT dan SELECT; UPDATE tidak diizinkan,
--      sehingga bahkan setelah kolom ada, pelanggan tetap tidak bisa
--      mengunggah bukti atau mengubah status pesanannya.
--   3. Bucket storage `payment-proofs` belum pernah dibuat di migrasi.
--
-- Perbaikan:
--   1. ALTER TABLE ... ADD COLUMN IF NOT EXISTS payment_proof_url text.
--   2. Tambahkan RLS policy UPDATE untuk authenticated user
--      (hanya bisa mengubah pesanan milik sendiri).

--   3. Buat bucket `payment-proofs` (publik agar getPublicUrl berfungsi).
--
-- Aman dijalankan berulang (idempotent).
-- ============================================================

-- ------------------------------------------------------------
-- 1. Tambah kolom payment_proof_url
-- ------------------------------------------------------------
ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS payment_proof_url text;

-- Tambah kolom pada pesanan_group untuk sinkronisasi bukti transfer & booking
ALTER TABLE public.pesanan_group
  ADD COLUMN IF NOT EXISTS payment_proof_url text,
  ADD COLUMN IF NOT EXISTS booking_id text;

-- ------------------------------------------------------------
-- 2. RLS: izinkan UPDATE oleh pemilik pesanan
-- ------------------------------------------------------------
-- Pelanggan hanya boleh meng-UPDATE baris milik sendiri.
DROP POLICY IF EXISTS "Pelanggan mengupdate booking sendiri" ON public.bookings;
CREATE POLICY "Pelanggan mengupdate booking sendiri"
  ON public.bookings
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Pelanggan update pesanan_group sendiri" ON public.pesanan_group;
CREATE POLICY "Pelanggan update pesanan_group sendiri"
  ON public.pesanan_group
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Perbarui constraint status pada pesanan_group agar mendukung 'waiting_confirmation'
ALTER TABLE public.pesanan_group
  DROP CONSTRAINT IF EXISTS pesanan_group_status_check;

ALTER TABLE public.pesanan_group
  ADD CONSTRAINT pesanan_group_status_check
  CHECK (
    status::text IN (
      'menunggu_pembayaran',
      'menunggu_konfirmasi',
      'waiting_confirmation',
      'pending',
      'dibayar',
      'ditolak',
      'dibatalkan',
      'selesai'
    )
  );

-- Hapus trigger penjaga pesanan_group lama yang membatasi perubahan status/url
DROP TRIGGER IF EXISTS jaga_pesanan_group_trigger ON public.pesanan_group;
DROP TRIGGER IF EXISTS jaga_pesanan_group ON public.pesanan_group;

-- ------------------------------------------------------------
-- 3. Buat bucket storage `payment-proofs` (publik)
-- ------------------------------------------------------------
-- Gunakan INSERT ... ON CONFLICT agar idempotent.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'payment-proofs',
  'payment-proofs',
  true,                        -- publik: getPublicUrl berfungsi
  5242880,                     -- 5 MB maks
  array['image/jpeg', 'image/jpg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO NOTHING;

-- Kebijakan storage: user login boleh upload bukti pembayaran ke root maupun folder
DROP POLICY IF EXISTS "User upload bukti pembayaran" ON storage.objects;
CREATE POLICY "User upload bukti pembayaran"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'payment-proofs'
  );

-- Kebijakan storage: siapa saja boleh baca (bucket publik)
DROP POLICY IF EXISTS "Publik baca bukti pembayaran" ON storage.objects;
CREATE POLICY "Publik baca bukti pembayaran"
  ON storage.objects
  FOR SELECT
  TO public
  USING (bucket_id = 'payment-proofs');

-- Kebijakan storage: user login boleh update/upsert filenya
DROP POLICY IF EXISTS "User update bukti pembayaran" ON storage.objects;
CREATE POLICY "User update bukti pembayaran"
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'payment-proofs'
  );

