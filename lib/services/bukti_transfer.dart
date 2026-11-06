import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// BUKTI TRANSFER (BUCKET PRIVAT)
// ============================================================
//
// Sejak migrasi 20261007000200 bucket bukti_transfer privat. Kolom
// pesanan_group.bukti_transfer_url dan booking_sanggar.payment_reference
// menyimpan path storage ('<user_id>/...'); saat data dimuat, nilainya
// diganti signed URL berumur pendek agar layar tetap bisa menampilkan
// gambar seperti sebelumnya. Nilai lama berupa URL publik
// (.../object/public/bukti_transfer/<path>) tetap dikenali.
//
// RLS storage: pemilik folder, admin, dan pengelola sanggar pada
// pesanan itu yang bisa membuat signed URL.
// ============================================================

class BuktiTransfer {
  static const bucket = 'bukti_transfer';

  /// Umur signed URL (detik). Data dimuat ulang jauh lebih sering.
  static const umur = 60 * 60;

  static const _penandaPublik = '/object/public/$bucket/';

  static StorageFileApi get _berkas =>
      Supabase.instance.client.storage.from(bucket);

  /// Path storage dari nilai kolom (path baru atau URL publik lama);
  /// null bila kosong atau bukan berkas di bucket ini (mis. nomor
  /// referensi pembayaran biasa).
  static String? path(String? nilai) {
    final v = nilai?.trim() ?? '';
    if (v.isEmpty) return null;
    if (!v.startsWith('http')) return v;
    final i = v.indexOf(_penandaPublik);
    if (i < 0) return null;
    return Uri.decodeComponent(
      v.substring(i + _penandaPublik.length).split('?').first,
    );
  }

  /// Unggah [bytes] (JPEG) ke [path] lalu kembalikan path-nya untuk
  /// disimpan di database.
  static Future<String> unggah(String path, Uint8List bytes) async {
    try {
      debugPrint('[BuktiTransfer] Mengunggah binary ke bucket "$bucket" di path "$path" (${bytes.length} bytes)...');
      await _berkas.uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
      );
      debugPrint('[BuktiTransfer] Berhasil mengunggah ke "$bucket/$path"');
      return path;
    } catch (e, st) {
      debugPrint('[BuktiTransfer] ERROR unggah ke bucket "$bucket" di path "$path": ${e.toString()}');
      debugPrint('[BuktiTransfer] StackTrace: $st');
      rethrow;
    }
  }

  /// Signed URL untuk satu nilai kolom; null bila bukan berkas bukti.
  static Future<String?> url(String? nilai) async {
    final p = path(nilai);
    if (p == null) return null;
    return _berkas.createSignedUrl(p, umur);
  }

  /// Ganti nilai [kolom] di setiap baris dengan signed URL (satu
  /// permintaan untuk semua baris). Bila gagal, nilai asli dibiarkan:
  /// gambar gagal dimuat, tetapi layar tetap tahu bukti sudah ada.
  static Future<void> tandatangani(
    Iterable<Map<String, dynamic>> baris,
    String kolom,
  ) async {
    final target = <Map<String, dynamic>, String>{};
    for (final b in baris) {
      final p = path(b[kolom]?.toString());
      if (p != null) target[b] = p;
    }
    if (target.isEmpty) return;

    try {
      final hasil = await _berkas.createSignedUrlsResult(
        target.values.toSet().toList(),
        umur,
      );
      final urlPer = <String, String>{};
      for (final h in hasil) {
        switch (h) {
          case SignedUrlSuccess(:final path, :final signedUrl):
            urlPer[path] = signedUrl;
          case SignedUrlFailure(:final path, :final error):
            debugPrint('[BuktiTransfer] $path: $error');
        }
      }
      for (final MapEntry(key: b, value: p) in target.entries) {
        final url = urlPer[p];
        if (url != null) b[kolom] = url;
      }
    } catch (e) {
      debugPrint('[BuktiTransfer] Gagal membuat signed URL: $e');
    }
  }
}
