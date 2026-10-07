import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/image_compress_helper.dart';
import 'bukti_transfer.dart';

// ============================================================
// BOOKING PAYMENT SERVICE
// ============================================================
//
// Dipakai oleh UploadBuktiBookingScreen untuk:
// 1. Mengambil detail booking (termasuk data sanggar) berdasarkan
//    bookingId.
// 2. Mengunggah bukti transfer ke Supabase Storage lalu
//    memperbarui status pembayaran booking menjadi "pending"
//    (menunggu konfirmasi admin).
// ============================================================

class BookingPaymentService {
  final SupabaseClient supabase = Supabase.instance.client;

  static const String _table = 'booking_sanggar';

  // ------------------------------------------------------------
  // AMBIL DETAIL BOOKING
  // ------------------------------------------------------------

  Future<Map<String, dynamic>> getBookingDetail(dynamic bookingId) async {
    Map<String, dynamic> booking;
    try {
      final data = await supabase
          .from(_table)
          .select('''
            *,
            sanggar:sanggar_id (*),
            jadwal:jadwal_id (*)
          ''')
          .eq('id', bookingId)
          .single();

      booking = Map<String, dynamic>.from(data);
    } catch (e) {
      // ------------------------------------------------------
      // FALLBACK TANPA JOIN (kalau relasi belum ke-setup)
      // ------------------------------------------------------
      final data = await supabase
          .from(_table)
          .select('*')
          .eq('id', bookingId)
          .single();

      booking = Map<String, dynamic>.from(data);
    }

    // payment_reference berisi path bukti di bucket privat.
    await BuktiTransfer.tandatangani([booking], 'payment_reference');
    return booking;
  }

  // ------------------------------------------------------------
  // UPLOAD BUKTI TRANSFER
  // ------------------------------------------------------------

  /// Mengembalikan signed URL bukti yang baru diunggah.
  Future<String> uploadBuktiBooking({
    required dynamic bookingId,
    required Uint8List fileBytes,
  }) async {
    // Hanya gambar yang terbaca, dikodekan ulang jadi JPEG (EXIF/GPS
    // ikut terbuang). Resolusi lebih longgar dari foto katalog agar teks
    // bukti transfer tetap terbaca.
    final bytes = await ImageCompressHelper.compressImage(
      fileBytes,
      maxWidth: 2048,
      maxSizeBytes: 2 * 1024 * 1024,
    );

    // Folder akun sendiri: syarat RLS bucket privat bukti_transfer.
    final uid = supabase.auth.currentUser!.id;
    final path = await BuktiTransfer.unggah(
      '$uid/booking_${bookingId}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      bytes,
    );

    // Update status booking jadi "pending" (menunggu konfirmasi admin)
    await supabase
        .from(_table)
        .update({
          'payment_status': 'pending',
          'payment_reference': path,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', bookingId);

    return (await BuktiTransfer.url(path))!;
  }
}

