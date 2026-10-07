import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// PENYIMPANAN SESI AMAN
// ============================================================
//
// Bawaan supabase_flutter menyimpan sesi (access & refresh token) di
// SharedPreferences: berkas XML/plist polos yang terbaca di perangkat
// root/jailbreak dan ikut cadangan perangkat. Di Android & iOS sesi
// disimpan lewat flutter_secure_storage (Keystore / Keychain).
//
// Platform lain tetap memakai bawaan: di web flutter_secure_storage
// tetap bergantung pada localStorage, Credential Manager Windows
// membatasi ukuran data (sesi Supabase bisa melebihinya), dan macOS /
// Linux butuh entitlement Keychain / libsecret tambahan.
//
// Sesi lama di SharedPreferences dipindahkan sekali saat initialize(),
// jadi pengguna yang sudah login tidak perlu login ulang.
// ============================================================

/// Penyimpanan sesi untuk [Supabase.initialize]; null = bawaan.
LocalStorage? penyimpananSesi(String supabaseUrl) {
  if (kIsWeb) return null;
  if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS) {
    return null;
  }
  // Kunci sama dengan bawaan supabase_flutter agar sesi lama ditemukan.
  final ref = Uri.parse(supabaseUrl).host.split('.').first;
  return PenyimpananSesiAman(kunci: 'sb-$ref-auth-token');
}

class PenyimpananSesiAman extends LocalStorage {
  PenyimpananSesiAman({required this.kunci});

  final String kunci;

  // first_unlock_this_device: token tetap bisa diperbarui di latar
  // belakang setelah perangkat dibuka sekali, dan tidak ikut dipulihkan
  // ke perangkat lain lewat cadangan iCloud.
  static const _aman = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Salinan di memori: dibaca sekali saat initialize, lalu
  /// hasAccessToken/accessToken tidak menyentuh Keystore lagi.
  String? _sesi;

  static void _log(String pesan) => debugPrint('[SesiAman] $pesan');

  @override
  Future<void> initialize() async {
    try {
      _sesi = await _aman.read(key: kunci);
    } catch (e) {
      _log('Gagal membaca sesi: $e');
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final lama = prefs.getString(kunci);
      if (lama == null) return;
      if (_sesi == null) {
        await _aman.write(key: kunci, value: lama);
        _sesi = lama;
      }
      await prefs.remove(kunci);
      _log('Sesi lama dipindahkan dari SharedPreferences.');
    } catch (e) {
      // Sesi lama tetap di SharedPreferences dan dicoba lagi saat
      // aplikasi dibuka berikutnya.
      _log('Gagal memindahkan sesi lama: $e');
    }
  }

  @override
  Future<bool> hasAccessToken() async => _sesi != null;

  @override
  Future<String?> accessToken() async => _sesi;

  @override
  Future<void> removePersistedSession() async {
    _sesi = null;
    try {
      await _aman.delete(key: kunci);
    } catch (e) {
      _log('Gagal menghapus sesi: $e');
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    _sesi = persistSessionString;
    try {
      await _aman.write(key: kunci, value: persistSessionString);
    } catch (e) {
      // Sesi tetap berlaku sampai aplikasi ditutup; pengguna diminta
      // login lagi saat dibuka berikutnya.
      _log('Gagal menyimpan sesi: $e');
    }
  }
}
