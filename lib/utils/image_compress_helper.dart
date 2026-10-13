import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../l10n/localized_text.dart';

/// Helper untuk kompresi dan resizing gambar sebelum diunggah ke Supabase Storage.
/// Mencegah StorageException 413 (Payload too large).
class ImageCompressHelper {
  /// Kompres bytes gambar:
  /// - Maksimal lebar/tinggi: [maxWidth] (default: 1080 px).
  /// - Kualitas awal: [initialQuality] (default: 80%).
  /// - Memastikan ukuran file di bawah [maxSizeBytes] (default: 1 MB = 1048576 bytes).
  /// - Dijalankan di background isolate (`compute`) agar antarmuka tetap 60 FPS tanpa lag.
  static Future<Uint8List> compressImage(
    Uint8List rawBytes, {
    int maxWidth = 1080,
    int initialQuality = 80,
    int maxSizeBytes = 1024 * 1024, // 1 MB
  }) async {
    if (rawBytes.isEmpty) {
      // Jangan unggah file 0 byte; pemanggil menampilkan pesan ini.
      throw GambarTidakValid(
        tr(
          'File gambar kosong atau tidak terbaca.',
          'The image file is empty or unreadable.',
        ),
      );
    }

    return compute(
      _compressSync,
      _CompressParams(
        bytes: rawBytes,
        maxWidth: maxWidth,
        initialQuality: initialQuality,
        maxSizeBytes: maxSizeBytes,
      ),
    );
  }

  static Uint8List _compressSync(_CompressParams params) {
    final image = img.decodeImage(params.bytes);
    if (image == null) {
      // Bukan gambar yang bisa dibaca: jangan unggah bytes asli (bisa
      // berkas apa saja yang hanya berlabel image/jpeg).
      throw GambarTidakValid(
        tr(
          'Format gambar tidak didukung atau berkas rusak.',
          'Unsupported image format or corrupted file.',
        ),
      );
    }

    // 1. Skala dimensi ke maksimal 1080px dengan menjaga aspect ratio
    img.Image processed = image;
    if (image.width > params.maxWidth || image.height > params.maxWidth) {
      if (image.width >= image.height) {
        processed = img.copyResize(image, width: params.maxWidth);
      } else {
        processed = img.copyResize(image, height: params.maxWidth);
      }
    }

    // 2. Encode ke format JPEG dengan kualitas awal (80%)
    int quality = params.initialQuality;
    Uint8List encoded = Uint8List.fromList(
      img.encodeJpg(processed, quality: quality),
    );

    // 3. Jika masih > 1 MB, turunkan kualitas secara bertahap
    while (encoded.lengthInBytes > params.maxSizeBytes && quality > 25) {
      quality -= 15;
      encoded = Uint8List.fromList(img.encodeJpg(processed, quality: quality));
    }

    // 4. Jika masih > 1 MB, perkecil resolusi lebih lanjut (scale down 75%)
    if (encoded.lengthInBytes > params.maxSizeBytes) {
      final smaller = img.copyResize(
        processed,
        width: (processed.width * 0.75).round(),
      );
      encoded = Uint8List.fromList(img.encodeJpg(smaller, quality: 65));
    }

    return encoded;
  }
}

/// Dilempar bila bytes gambar tidak bisa diproses. [toString] berisi
/// pesan saja agar rapi saat ditampilkan di SnackBar (`'Gagal ...: $e'`).
class GambarTidakValid implements Exception {
  const GambarTidakValid(this.pesan);

  final String pesan;

  @override
  String toString() => pesan;
}

class _CompressParams {
  final Uint8List bytes;
  final int maxWidth;
  final int initialQuality;
  final int maxSizeBytes;

  const _CompressParams({
    required this.bytes,
    required this.maxWidth,
    required this.initialQuality,
    required this.maxSizeBytes,
  });
}
