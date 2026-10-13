import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/localized_text.dart';

// ============================================================
// MAPS LAUNCHER HELPER (LIGHTWEIGHT & RESILIENT)
// ============================================================
// Helper tanpa dependensi SDK peta berat. Menggunakan url_launcher
// untuk mengarahkan pengguna langsung ke aplikasi Google Maps /
// Apple Maps atau browser bawaan perangkat.
// ============================================================

class MapsLauncherHelper {
  /// Membuka peta berdasarkan alamat atau nama tempat.
  static Future<bool> openMapByQuery({
    required BuildContext context,
    required String query,
    String? label,
    double? latitude,
    double? longitude,
  }) async {
    final cleanedQuery = query.trim();
    if (cleanedQuery.isEmpty && (latitude == null || longitude == null)) {
      _showSnackBar(
        context,
        tr(
          'Alamat atau koordinat lokasi belum tersedia.',
          'Address or location coordinates are not available yet.',
        ),
      );
      return false;
    }

    String url;
    if (latitude != null &&
        longitude != null &&
        latitude != 0 &&
        longitude != 0) {
      final locLabel = label != null && label.trim().isNotEmpty
          ? Uri.encodeComponent(label.trim())
          : '';
      url = locLabel.isNotEmpty
          ? 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude($locLabel)'
          : 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
    } else {
      final fullQuery =
          label != null &&
              label.trim().isNotEmpty &&
              !cleanedQuery.toLowerCase().contains(label.toLowerCase())
          ? '${label.trim()}, $cleanedQuery'
          : cleanedQuery;
      url =
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(fullQuery)}';
    }

    final uri = Uri.tryParse(url);
    if (uri == null) {
      _showSnackBar(
        context,
        tr('Format link lokasi tidak valid.', 'Invalid location link format.'),
      );
      return false;
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        // Fallback ke browser standar
        return await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      return launched;
    } catch (e) {
      debugPrint('Gagal membuka peta: $e');
      if (context.mounted) {
        _showSnackBar(
          context,
          tr(
            'Tidak dapat membuka aplikasi peta.',
            'Could not open the maps app.',
          ),
        );
      }
      return false;
    }
  }

  /// Salin alamat ke clipboard dan tampilkan snackbar konfirmasi
  static Future<void> copyAddress({
    required BuildContext context,
    required String address,
    String? title,
  }) async {
    final text = address.trim();
    if (text.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: text));

    if (context.mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          backgroundColor: const Color(0xFF1E293B),
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF10B981),
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title != null && title.isNotEmpty
                      ? tr(
                          'Alamat "$title" berhasil disalin ke clipboard.',
                          'Address "$title" copied to clipboard.',
                        )
                      : tr(
                          'Alamat berhasil disalin ke clipboard.',
                          'Address copied to clipboard.',
                        ),
                  style: const TextStyle(fontSize: 12.5, color: Colors.white),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  static void _showSnackBar(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: Text(message),
      ),
    );
  }
}
