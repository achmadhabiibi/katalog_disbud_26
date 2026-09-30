import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/kursus_sanggar.dart';

// ============================================================
// KURSUS & LATIHAN UNTUK PENGELOLA SANGGAR
// ============================================================
//
// CRUD tabel paket_kursus. RLS (migrasi 20260930000000) membatasi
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
  static const _bucket = 'galeri_sanggar';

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

  static Future<void> ubahAktif(String id, bool aktif) async {
    _pastikanBerubah(
      await _db
          .from(_tabel)
          .update({'is_aktif': aktif})
          .eq('id', id)
          .select('id'),
    );
  }

  static Future<void> hapus(String id) async {
    _pastikanBerubah(await _db.from(_tabel).delete().eq('id', id).select('id'));
  }

  /// Unggah foto sampul kelas; mengembalikan URL publiknya.
  static Future<String> unggahFoto(String sanggarId, Uint8List bytes) async {
    final path =
        'sanggar/$sanggarId/kursus/${DateTime.now().microsecondsSinceEpoch}.jpg';
    await _db.storage
        .from(_bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
    return _db.storage.from(_bucket).getPublicUrl(path);
  }

  static void _pastikanBerubah(List<dynamic> baris) {
    if (baris.isEmpty) {
      throw StateError(
        'Kelas tidak ditemukan atau akun ini tidak berhak mengubahnya.',
      );
    }
  }
}
