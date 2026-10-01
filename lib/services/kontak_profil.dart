import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// KONTAK PEMESAN DARI / KE PROFIL
// ============================================================
//
// Nama & nomor WhatsApp pelanggan disimpan di metadata akun
// (auth.users.raw_user_meta_data: 'nama', 'nomor_telepon'), sama
// seperti halaman Ubah Profil.
//
// Formulir pemesanan mengisi otomatis dari sini, tetapi tetap bisa
// diketik langsung. Setelah pesanan masuk keranjang, isian yang
// belum ada di Profil disimpan diam-diam ke Profil, tanpa pernah
// menimpa data Profil yang sudah ada.
// ============================================================

class KontakProfil {
  KontakProfil._();

  static User? get _user => Supabase.instance.client.auth.currentUser;

  static String? _isi(Object? nilai) {
    final teks = nilai?.toString().trim() ?? '';
    return teks.isEmpty ? null : teks;
  }

  /// Nama di Profil (atau dari akun Google), null bila belum ada.
  static String? get nama {
    final meta = _user?.userMetadata;
    return _isi(meta?['nama']) ??
        _isi(meta?['full_name']) ??
        _isi(meta?['name']);
  }

  /// Nomor WhatsApp di Profil, null bila belum ada.
  static String? get nomor {
    final meta = _user?.userMetadata;
    return _isi(meta?['nomor_telepon']) ??
        _isi(meta?['nomor_whatsapp']) ??
        _isi(meta?['phone']) ??
        _isi(_user?.phone);
  }

  /// Nomor WhatsApp Indonesia yang masuk akal: 9-15 digit.
  static bool nomorValid(String nomor) {
    final digit = nomor.replaceAll(RegExp(r'\D'), '');
    return digit.length >= 9 && digit.length <= 15;
  }

  /// Simpan nama/nomor ke Profil HANYA bila Profil belum punya.
  /// Tidak pernah gagal: galat cukup dicatat, pemesanan tetap jalan.
  static Future<void> lengkapiBilaKosong({
    required String nama,
    required String nomor,
  }) async {
    if (_user == null) return;
    final meta = _user?.userMetadata;

    final data = <String, dynamic>{
      if (_isi(meta?['nama']) == null && _isi(nama) != null)
        'nama': nama.trim(),
      if (_isi(meta?['nomor_telepon']) == null && nomorValid(nomor))
        'nomor_telepon': nomor.trim(),
    };
    if (data.isEmpty) return;

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: data),
      );
      debugPrint('[KontakProfil] Profil dilengkapi: ${data.keys.join(', ')}');
    } catch (e) {
      debugPrint('[KontakProfil] Profil tidak diperbarui: $e');
    }
  }
}
