import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/alamat_user.dart';

// ============================================================
// ALAMAT ACARA PELANGGAN
// ============================================================
//
// CRUD tabel alamat_user. RLS membatasi setiap pengguna ke barisnya
// sendiri; user_id diisi otomatis oleh database (default auth.uid()).
//
// UPDATE/DELETE yang ditolak RLS tidak menghasilkan galat, hanya 0
// baris, jadi setiap perubahan meminta kembali id baris.
// ============================================================

class AlamatService {
  static SupabaseClient get _db => Supabase.instance.client;
  static const _tabel = 'alamat_user';

  /// Alamat utama di atas, lalu yang terbaru.
  static Future<List<AlamatUser>> muat() async {
    final data = await _db
        .from(_tabel)
        .select()
        .order('is_primary', ascending: false)
        .order('created_at', ascending: false);
    return [for (final row in data) AlamatUser.fromMap(row)];
  }

  /// Alamat utama, atau null bila belum ada / belum login.
  static Future<AlamatUser?> utama() async {
    if (_db.auth.currentUser == null) return null;
    final row = await _db
        .from(_tabel)
        .select()
        .eq('is_primary', true)
        .maybeSingle();
    return row == null ? null : AlamatUser.fromMap(row);
  }

  /// Simpan baru atau perbarui; mengembalikan baris tersimpan.
  /// Alamat pertama pengguna otomatis menjadi alamat utama.
  static Future<AlamatUser> simpan(AlamatUser alamat) async {
    final id = alamat.id;
    if (id == null) {
      final belumAda = (await _db.from(_tabel).select('id').limit(1)).isEmpty;
      final row = await _db
          .from(_tabel)
          .insert({...alamat.toMap(), 'is_primary': belumAda})
          .select()
          .single();
      return AlamatUser.fromMap(row);
    }

    final baris = await _db
        .from(_tabel)
        .update(alamat.toMap())
        .eq('id', id)
        .select();
    _pastikanBerubah(baris);
    return AlamatUser.fromMap(baris.first);
  }

  static Future<void> hapus(String id) async {
    _pastikanBerubah(await _db.from(_tabel).delete().eq('id', id).select('id'));
  }

  static Future<void> jadikanUtama(String id) async {
    await _db.rpc('jadikan_alamat_utama', params: {'p_id': id});
  }

  static void _pastikanBerubah(List<dynamic> baris) {
    if (baris.isEmpty) {
      throw StateError('Alamat tidak ditemukan atau sudah dihapus.');
    }
  }
}
