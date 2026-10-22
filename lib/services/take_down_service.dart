import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';

// ============================================================
// TAKE DOWN KONTEN (ADMIN PUSAT)
// ============================================================
//
// Admin Pusat menurunkan konten unggahan sanggar / pemusik (foto
// galeri, karya) demi keamanan / kepatuhan: baris dihapus (atau kolom
// fotonya dikosongkan) lalu berkas gambarnya dihapus dari Storage.
//
// Izin ditegakkan RLS (adalah_admin()). Perubahan yang ditolak RLS
// tidak melempar galat, hanya mengenai 0 baris, jadi hasilnya dicek:
// 0 baris = ditolak, bukan berhasil diam-diam.
// ============================================================

class TakeDownService {
  TakeDownService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static Exception get _ditolak => Exception(
    tr(
      'Konten tidak dapat dihapus. Pastikan akun ini Admin Pusat.',
      'The content could not be removed. Make sure this is a Central Admin account.',
    ),
  );

  /// Hapus baris [id] dari [tabel].
  static Future<void> hapusBaris(String tabel, Object id) async {
    final rows = await _db.from(tabel).delete().eq('id', id).select('id');
    if (rows.isEmpty) throw _ditolak;
  }

  /// Ubah kolom baris [id] di [tabel] (mis. kosongkan kolom foto).
  static Future<void> ubahBaris(
    String tabel,
    Object id,
    Map<String, dynamic> nilai,
  ) async {
    final rows = await _db.from(tabel).update(nilai).eq('id', id).select('id');
    if (rows.isEmpty) throw _ditolak;
  }

  /// Hapus berkas Storage dari URL publiknya
  /// (`.../storage/v1/object/public/<bucket>/<path>`). URL di luar
  /// Storage dilewati. Gagal hanya dicatat: barisnya sudah terhapus,
  /// jadi konten tidak lagi tampil.
  static Future<void> hapusBerkas(Iterable<String?> urls) async {
    final perBucket = <String, Set<String>>{};
    for (final url in urls) {
      final lokasi = _lokasiBerkas(url);
      if (lokasi == null) continue;
      perBucket.putIfAbsent(lokasi.bucket, () => <String>{}).add(lokasi.path);
    }
    for (final MapEntry(key: bucket, value: paths) in perBucket.entries) {
      try {
        await _db.storage.from(bucket).remove(paths.toList());
      } catch (e) {
        debugPrint('[TakeDown] berkas tidak terhapus ($bucket $paths): $e');
      }
    }
  }

  static ({String bucket, String path})? _lokasiBerkas(String? url) {
    if (url == null) return null;
    const penanda = '/storage/v1/object/public/';
    final i = url.indexOf(penanda);
    if (i < 0) return null;
    final sisa = Uri.decodeComponent(
      url.substring(i + penanda.length).split('?').first,
    );
    final garis = sisa.indexOf('/');
    if (garis <= 0 || garis == sisa.length - 1) return null;
    return (bucket: sisa.substring(0, garis), path: sisa.substring(garis + 1));
  }
}
