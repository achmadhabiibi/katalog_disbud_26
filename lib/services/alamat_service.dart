import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/alamat_user.dart';
import '../l10n/localized_text.dart';

// ============================================================
// ALAMAT ACARA PELANGGAN
// ============================================================
//
// CRUD tabel alamat_user. RLS membatasi setiap pengguna ke barisnya
// sendiri; user_id diisi otomatis oleh database (default auth.uid()).
//
// UPDATE/DELETE yang ditolak RLS tidak menghasilkan galat, hanya 0
// baris, jadi setiap perubahan meminta kembali id baris.
//
// [berubah] naik setiap kali alamat disimpan, dihapus, atau alamat
// utama diganti, supaya layar yang memegang data alamat (Checkout,
// Pesan Paket, booking pemusik) langsung menyegarkan diri.
// ============================================================

class AlamatService {
  static SupabaseClient get _db => Supabase.instance.client;
  static const _tabel = 'alamat_user';

  static final berubah = ValueNotifier<int>(0);

  /// Alamat utama di atas, lalu yang terbaru.
  static Future<List<AlamatUser>> muat() async {
    final data = await _db
        .from(_tabel)
        .select()
        .order('is_primary', ascending: false)
        .order('created_at', ascending: false);
    return [for (final row in data) AlamatUser.fromMap(row)];
  }

  /// Alamat utama (is_primary = true) milik pengguna yang login, atau
  /// null bila belum ada / belum login.
  static Future<AlamatUser?> utama() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _db
        .from(_tabel)
        .select()
        .eq('user_id', uid)
        .eq('is_primary', true)
        .maybeSingle();
    return row == null ? null : AlamatUser.fromMap(row);
  }

  /// Seperti [utama], tetapi tidak pernah gagal: tabel yang belum
  /// dimigrasi atau koneksi putus cukup dianggap "belum ada".
  static Future<AlamatUser?> utamaAman() async {
    try {
      return await utama();
    } catch (e) {
      debugPrint('[Alamat] alamat utama tidak dimuat: $e');
      return null;
    }
  }

  /// Simpan baru atau perbarui; mengembalikan baris tersimpan.
  /// Alamat pertama pengguna otomatis menjadi alamat utama.
  static Future<AlamatUser> simpan(AlamatUser alamat) async {
    final id = alamat.id;
    final AlamatUser hasil;
    if (id == null) {
      final belumAda = (await _db.from(_tabel).select('id').limit(1)).isEmpty;
      final row = await _db
          .from(_tabel)
          .insert({...alamat.toMap(), 'is_primary': belumAda})
          .select()
          .single();
      hasil = AlamatUser.fromMap(row);
    } else {
      final baris = await _db
          .from(_tabel)
          .update(alamat.toMap())
          .eq('id', id)
          .select();
      _pastikanBerubah(baris);
      hasil = AlamatUser.fromMap(baris.first);
    }
    berubah.value++;
    return hasil;
  }

  static Future<void> hapus(String id) async {
    _pastikanBerubah(await _db.from(_tabel).delete().eq('id', id).select('id'));
    berubah.value++;
  }

  static Future<void> jadikanUtama(String id) async {
    await _db.rpc('jadikan_alamat_utama', params: {'p_id': id});
    berubah.value++;
  }

  static void _pastikanBerubah(List<dynamic> baris) {
    if (baris.isEmpty) {
      throw StateError(
        tr(
          'Alamat tidak ditemukan atau sudah dihapus.',
          'Address not found or already deleted.',
        ),
      );
    }
  }
}
