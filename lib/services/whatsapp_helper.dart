import 'package:url_launcher/url_launcher.dart';

// ============================================================
// WHATSAPP HELPER
// ============================================================
//
// Dipakai untuk menghubungi PIC sanggar (nomor_pic) saat ada
// pesanan paket baru. Tidak ada pengiriman WA otomatis/silent --
// WhatsApp hanya membuka layar chat siap kirim, pelanggan/admin
// yang menekan tombol "Kirim".
// ============================================================

class WhatsAppHelper {
  static String? firstAvailable(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static String? buildLink({required String? nomor, required String pesan}) {
    if (nomor == null || nomor.trim().isEmpty) return null;

    final raw = nomor.trim();
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      final uri = Uri.tryParse(raw);
      if (uri != null &&
          (uri.host == 'wa.me' ||
              uri.host == 'www.wa.me' ||
              uri.host == 'api.whatsapp.com' ||
              uri.host.endsWith('.whatsapp.com'))) {
        final query = Map<String, String>.from(uri.queryParameters)
          ..['text'] = pesan;
        return uri.replace(queryParameters: query).toString();
      }
    }

    var cleaned = raw.replaceAll(RegExp(r'[^0-9]'), '');

    if (cleaned.startsWith('0')) {
      cleaned = '62${cleaned.substring(1)}';
    }

    if (cleaned.isEmpty || cleaned.length < 10) return null;

    return 'https://wa.me/$cleaned?text=${Uri.encodeComponent(pesan)}';
  }

  static Future<bool> open({
    required String? nomor,
    required String pesan,
  }) async {
    final link = buildLink(nomor: nomor, pesan: pesan);

    if (link == null) return false;

    final uri = Uri.tryParse(link);
    if (uri == null) return false;

    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
