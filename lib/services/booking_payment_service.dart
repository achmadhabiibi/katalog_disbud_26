import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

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
  static const String _bucket = 'bukti_transfer';

  // ------------------------------------------------------------
  // AMBIL DETAIL BOOKING
  // ------------------------------------------------------------

  Future<Map<String, dynamic>> getBookingDetail(dynamic bookingId) async {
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

      return Map<String, dynamic>.from(data);
    } catch (e) {
      // ------------------------------------------------------
      // FALLBACK TANPA JOIN (kalau relasi belum ke-setup)
      // ------------------------------------------------------
      final data = await supabase
          .from(_table)
          .select('*')
          .eq('id', bookingId)
          .single();

      return Map<String, dynamic>.from(data);
    }
  }

  // ------------------------------------------------------------
  // UPLOAD BUKTI TRANSFER
  // ------------------------------------------------------------

  Future<String> uploadBuktiBooking({
    required dynamic bookingId,
    required Uint8List fileBytes,
    required String fileExt,
  }) async {
    final fileName =
        'booking_$bookingId'
        '_${DateTime.now().millisecondsSinceEpoch}.$fileExt';

    // Upload ke Supabase Storage
    await supabase.storage
        .from(_bucket)
        .uploadBinary(
          fileName,
          fileBytes,
          fileOptions: FileOptions(contentType: 'image/$fileExt', upsert: true),
        );

    final publicUrl = supabase.storage.from(_bucket).getPublicUrl(fileName);

    // Update status booking jadi "pending" (menunggu konfirmasi admin)
    await supabase
        .from(_table)
        .update({
          'payment_status': 'pending',
          'payment_reference': publicUrl,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', bookingId);

    return publicUrl;
  }
}

