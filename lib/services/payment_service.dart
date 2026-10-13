import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/localized_text.dart';

class PaymentService {
  final SupabaseClient supabase = Supabase.instance.client;

  Future<String> createPayment({
    required String sanggarId,
    required String jadwalId,
    required int totalHarga,
    required String namaPemesan,
    required String nomorTelepon,
  }) async {
    final response = await supabase.functions.invoke(
      'create-midtrans-payment',
      body: {
        'sanggar_id': sanggarId,
        'jadwal_id': jadwalId,
        'total_harga': totalHarga,
        'nama_pemesan': namaPemesan,
        'nomor_telepon': nomorTelepon,
      },
    );

    if (response.data == null) {
      throw Exception(
        tr('Gagal membuat pembayaran', 'Failed to create payment'),
      );
    }

    final data = Map<String, dynamic>.from(response.data);

    final snapToken = data['snap_token']?.toString();

    if (snapToken == null || snapToken.isEmpty) {
      throw Exception(
        tr('Snap token tidak tersedia', 'Snap token not available'),
      );
    }

    return snapToken;
  }
}
