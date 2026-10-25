import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/kursus_sanggar.dart';
import '../l10n/localized_text.dart';
import '../utils/image_compress_helper.dart';

// ============================================================
// KURSUS & LATIHAN UNTUK PENGELOLA SANGGAR
// ============================================================
//
// CRUD tabel paket_kursus + foto sampul di bucket kursus_images
// (migrasi 20261001000300). RLS (migrasi 20260930000000) membatasi
// pengelola ke sanggar miliknya dan menyembunyikan kelas nonaktif
// dari publik.
//
// UPDATE/DELETE yang ditolak RLS tidak menghasilkan galat di
// PostgREST, hanya 0 baris. Karena itu setiap perubahan meminta
// kembali id baris dan gagal bila tidak ada baris yang berubah.
// ============================================================

class KursusSanggarService {
  static SupabaseClient get _db => Supabase.instance.client;
  static const _tabel = 'paket_kursus';
  static const _bucket = 'kursus_images';

  // Foto sampul sebelum migrasi 20261001000300 masih di sini.
  static const _bucketLama = 'galeri_sanggar';

  /// Semua kelas sanggar, termasuk yang disembunyikan.
  static Future<List<KursusSanggar>> muat(String sanggarId) async {
    final data = await _db
        .from(_tabel)
        .select()
        .eq('sanggar_id', sanggarId)
        .order('created_at');
    return [for (final row in data) KursusSanggar.fromMap(row)];
  }

  static Future<void> simpan(KursusSanggar kursus) async {
    final id = kursus.id;
    if (id == null) {
      await _db.from(_tabel).insert(kursus.toMap());
      return;
    }
    _pastikanBerubah(
      await _db.from(_tabel).update(kursus.toMap()).eq('id', id).select('id'),
    );
  }

  /// Simpan beberapa kelas baru sekaligus (satu insert: semua atau
  /// tidak sama sekali).
  static Future<void> tambahBanyak(List<KursusSanggar> daftar) async {
    if (daftar.isEmpty) return;
    await _db.from(_tabel).insert([for (final k in daftar) k.toMap()]);
  }

  static Future<void> ubahAktif(String id, bool aktif) async {
    _pastikanBerubah(
      await _db
          .from(_tabel)
          .update({'is_aktif': aktif})
          .eq('id', id)
          .select('id'),
    );
  }

  /// Hapus kelas, lalu foto sampulnya (bila tersimpan di bucket
  /// kursus). Foto yang gagal dihapus tidak menggagalkan penghapusan.
  static Future<void> hapus(KursusSanggar kursus) async {
    final id = kursus.id;
    if (id == null) return;
    _pastikanBerubah(await _db.from(_tabel).delete().eq('id', id).select('id'));
    await hapusFoto(kursus.fotoUrl);
  }

  /// Unggah foto sampul kelas ke `kursus_images/<sanggarId>/...`;
  /// mengembalikan URL publiknya.
  static Future<String> unggahFoto(String sanggarId, Uint8List bytes) async {
    // Didecode & di-encode ulang ke JPEG <= 1 MB: berkas bukan gambar
    // ditolak (GambarTidakValid), bukan diunggah berlabel image/jpeg.
    final jpeg = await ImageCompressHelper.compressImage(bytes);
    final path = '$sanggarId/${DateTime.now().microsecondsSinceEpoch}.jpg';
    await _db.storage
        .from(_bucket)
        .uploadBinary(
          path,
          jpeg,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
    return _db.storage.from(_bucket).getPublicUrl(path);
  }

  /// Hapus foto sampul dari Storage berdasarkan URL publiknya. Hanya
  /// foto kursus: berkas di kursus_images, atau foto lama di
  /// `galeri_sanggar/sanggar/<id>/kursus/`. Galat hanya dicatat.
  static Future<void> hapusFoto(String? url) async {
    final lokasi = _lokasiBerkas(url);
    if (lokasi == null) return;
    try {
      await _db.storage.from(lokasi.bucket).remove([lokasi.path]);
    } catch (e) {
      debugPrint('[Kursus] foto lama tidak terhapus ($url): $e');
    }
  }

  static ({String bucket, String path})? _lokasiBerkas(String? url) {
    if (url == null) return null;
    const penanda = '/storage/v1/object/public/';
    final i = url.indexOf(penanda);
    if (i < 0) return null;

    final sisa = Uri.decodeComponent(url.substring(i + penanda.length));
    final garis = sisa.indexOf('/');
    if (garis < 0) return null;
    final bucket = sisa.substring(0, garis);
    final path = sisa.substring(garis + 1).split('?').first;

    if (bucket == _bucket) return (bucket: bucket, path: path);
    if (bucket == _bucketLama &&
        RegExp(r'^sanggar/[^/]+/kursus/').hasMatch(path)) {
      return (bucket: bucket, path: path);
    }
    return null;
  }

  static void _pastikanBerubah(List<dynamic> baris) {
    if (baris.isEmpty) {
      throw StateError(
        tr(
          'Kelas tidak ditemukan atau akun ini tidak berhak mengubahnya.',
          'Class not found or this account is not allowed to change it.',
        ),
      );
    }
  }
}
