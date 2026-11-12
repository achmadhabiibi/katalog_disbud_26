-- ============================================================
-- PESANAN: DUKUNGAN STATUS 'expired' UNTUK AUTO-EXPIRATION
-- ============================================================
--
-- Menambahkan status 'expired' ke constraint pesanan_group_status_check
-- agar lazy auto-expiration dari aplikasi dapat memperbarui status pesanan
-- yang telah melewati batas pembayaran atau batas konfirmasi acara.
--
-- Aman dijalankan berulang (idempotent).
-- ============================================================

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
      'selesai',
      'expired'
    )
  );
