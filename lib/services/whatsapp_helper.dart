import 'package:url_launcher/url_launcher.dart';

// ============================================================
// WHATSAPP HELPER
// ============================================================
//
// Dipakai untuk menghubungi PIC sanggar/komunitas/pemusik.
// Tidak ada pengiriman WA otomatis/silent -- WhatsApp hanya membuka
// layar chat siap kirim, pelanggan/admin yang menekan tombol "Kirim".
// ============================================================

class WhatsAppHelper {
  /// Membersihkan input nomor telepon WhatsApp:
  /// - Menghapus semua karakter non-digit.
  /// - Mengubah awalan '0' menjadi kode negara '62'.
  /// - Jika berawalan '8', menambahkan prefiks '62'.
  static String sanitize(String raw) {
    var cleaned = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.startsWith('0')) {
      cleaned = '62${cleaned.substring(1)}';
    } else if (cleaned.startsWith('8') &&
        cleaned.length >= 9 &&
        cleaned.length <= 13) {
      cleaned = '62$cleaned';
    }
    return cleaned;
  }

  /// Mengekstrak dan membersihkan nomor WhatsApp primer & sekunder.
  /// Jika teks mengandung garis miring ('/'), akan dipecah menjadi
  /// nomor primer (sebelum '/') dan sekunder (setelah '/').
  /// [rawSecondary] opsional bila nomor kedua disimpan di kolom terpisah (misal `no_wa_2`).
  static ({String? primary, String? secondary}) parseNumbers(
    dynamic rawInput, [
    dynamic rawSecondary,
  ]) {
    String? primaryRaw;
    String? secondaryRaw;

    final inputStr = rawInput?.toString().trim();
    if (inputStr != null && inputStr.isNotEmpty) {
      if (inputStr.contains('/')) {
        final parts = inputStr.split('/');
        primaryRaw = parts[0].trim();
        if (parts.length > 1) {
          secondaryRaw = parts.sublist(1).join('/').trim();
        }
      } else {
        primaryRaw = inputStr;
      }
    }

    if ((secondaryRaw == null || secondaryRaw.isEmpty) && rawSecondary != null) {
      final secStr = rawSecondary.toString().trim();
      if (secStr.isNotEmpty) {
        secondaryRaw = secStr;
      }
    }

    final primarySanitized = primaryRaw != null && primaryRaw.isNotEmpty
        ? sanitize(primaryRaw)
        : null;
    final secondarySanitized =
        secondaryRaw != null && secondaryRaw.isNotEmpty
            ? sanitize(secondaryRaw)
            : null;

    return (
      primary: (primarySanitized != null && primarySanitized.length >= 8)
          ? primarySanitized
          : null,
      secondary: (secondarySanitized != null && secondarySanitized.length >= 8)
          ? secondarySanitized
          : null,
    );
  }

  /// Memisahkan string mentah untuk controller form input/edit.
  /// Membagi karakter slash ('/') tanpa mengubah format agar nyaman diedit.
  static ({String primary, String secondary}) parseRawNumbers(
    dynamic rawInput, [
    dynamic rawSecondary,
  ]) {
    String primaryRaw = '';
    String secondaryRaw = '';

    final inputStr = rawInput?.toString().trim() ?? '';
    if (inputStr.isNotEmpty) {
      if (inputStr.contains('/')) {
        final parts = inputStr.split('/');
        primaryRaw = parts[0].trim();
        if (parts.length > 1) {
          secondaryRaw = parts.sublist(1).join('/').trim();
        }
      } else {
        primaryRaw = inputStr;
      }
    }

    if (secondaryRaw.isEmpty && rawSecondary != null) {
      secondaryRaw = rawSecondary.toString().trim();
    }

    return (
      primary: primaryRaw,
      secondary: secondaryRaw,
    );
  }

  /// Membuka aplikasi WhatsApp ke nomor [phoneNumber] dengan [message] opsional.
  static Future<bool> launchWhatsApp(
    String phoneNumber, {
    String? message,
  }) async {
    final target = phoneNumber.contains('/')
        ? phoneNumber.split('/')[0].trim()
        : phoneNumber;
    final cleaned = sanitize(target);

    if (cleaned.isEmpty || cleaned.length < 8) return false;

    final link = (message != null && message.trim().isNotEmpty)
        ? 'https://wa.me/$cleaned?text=${Uri.encodeComponent(message.trim())}'
        : 'https://wa.me/$cleaned';

    final uri = Uri.tryParse(link);
    if (uri == null) return false;

    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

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

    final target = raw.contains('/') ? raw.split('/')[0].trim() : raw;
    final cleaned = sanitize(target);

    if (cleaned.isEmpty || cleaned.length < 8) return null;

    return 'https://wa.me/$cleaned?text=${Uri.encodeComponent(pesan)}';
  }

  static Future<bool> open({
    required String? nomor,
    required String pesan,
  }) async {
    if (nomor == null) return false;
    return launchWhatsApp(nomor, message: pesan);
  }
}

/// Fungsi pembantu top-level untuk memanggil WhatsApp:
/// `launchWhatsApp(phoneNumber, message: '...')`
Future<bool> launchWhatsApp(String phoneNumber, {String? message}) =>
    WhatsAppHelper.launchWhatsApp(phoneNumber, message: message);
