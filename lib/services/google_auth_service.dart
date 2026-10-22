import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/localized_text.dart';

// ============================================================
// LOGIN GOOGLE NATIVE (Android & iOS)
// ============================================================
//
// Memakai pemilih akun bawaan perangkat (bottom sheet Credential
// Manager di Android) lalu menukar ID token Google ke sesi Supabase
// lewat signInWithIdToken — tanpa membuka Chrome/WebView. Versi web
// memakai redirect OAuth (AuthService.signInWithGoogle).
//
// Alur:
//   1. bottom sheet akun (attemptLightweightAuthentication)
//   2. bila Android tidak memberi kredensial (mis. masa jeda
//      setelah sheet berkali-kali ditutup), pakai pemilih akun
//      penuh (authenticate)
//   3. idToken (+ accessToken bila tersedia tanpa dialog izin)
//      -> supabase.auth.signInWithIdToken
//
// iOS juga butuh GIDClientID (iOS Client ID) + skema URL kebalikannya
// di Info.plist.
// ============================================================

/// Hasil login Google dari sisi UI.
enum HasilLoginGoogle {
  /// Sesi Supabase sudah aktif.
  berhasil,

  /// Pengguna menutup pemilih akun.
  dibatalkan,

  /// Web: tab pindah ke halaman Google; sesi datang setelah redirect.
  dialihkanKeBrowser,
}

/// Kegagalan login Google dengan pesan yang siap ditampilkan.
class LoginGoogleGagal implements Exception {
  const LoginGoogleGagal(this.pesan);

  final String pesan;

  @override
  String toString() => 'LoginGoogleGagal: $pesan';
}

class GoogleAuthService {
  GoogleAuthService._();

  /// OAuth Client ID bertipe **Web application** dari Google Cloud
  /// (sama dengan Client ID di Supabase > Authentication > Providers >
  /// Google). Bukan Client ID Android.
  static const webClientId =
      '279357965936-tc3b1r2g9fdbnmp1okhrsdp092kcdpgq.apps.googleusercontent.com';

  static const _scopes = ['email', 'profile'];

  // Jaringan lemah: lebih baik pesan galat daripada spinner tanpa akhir.
  static const _batasAccessToken = Duration(seconds: 8);
  static const _batasSesi = Duration(seconds: 25);

  static Future<void>? _inisialisasi;

  static GoogleSignIn get _google => GoogleSignIn.instance;

  static void _log(String pesan) => debugPrint('[GoogleAuth] $pesan');

  /// true bila platform ini mendukung login Google native (mobile).
  static bool get nativeAktif =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// GoogleSignIn.initialize wajib dipanggil tepat sekali. Bila gagal,
  /// cache dikosongkan supaya ketukan berikutnya mencoba lagi.
  static Future<void> _pastikanSiap() {
    return _inisialisasi ??= _google
        .initialize(serverClientId: webClientId)
        .catchError((Object e) {
          _inisialisasi = null;
          throw e;
        });
  }

  /// Panaskan Google Sign-In di latar (dipanggil saat tombol tampil),
  /// supaya ketukan pertama langsung membuka pemilih akun. Semua kerja
  /// berjalan async lewat platform channel; tidak memblok frame UI.
  static void siapkan() {
    if (!nativeAktif) return;
    _pastikanSiap().catchError((Object e) {
      _log('Persiapan Google Sign-In gagal (dicoba lagi saat diketuk): $e');
    });
  }

  // =========================================================
  // MASUK
  // =========================================================

  static Future<HasilLoginGoogle> masuk() async {
    // Web tidak sampai ke sini (AuthService.signInWithGoogle memakai
    // OAuth); hanya desktop yang belum didukung.
    if (!nativeAktif) {
      throw LoginGoogleGagal(
        tr(
          'Masuk dengan Google belum didukung di perangkat ini. '
              'Silakan masuk dengan email.',
          'Google sign-in is not supported on this device yet. Please sign in with email.',
        ),
      );
    }

    try {
      await _pastikanSiap();
    } on GoogleSignInException catch (e) {
      _log('initialize gagal: ${e.code} ${e.description}');
      throw LoginGoogleGagal(_pesanUntuk(e.code));
    }

    GoogleSignInAccount? akun;
    try {
      // reportAllExceptions: sheet yang ditutup dilaporkan sebagai
      // `canceled`, bukan null, supaya tidak lanjut ke pemilih penuh.
      akun = await _google.attemptLightweightAuthentication(
        reportAllExceptions: true,
      );
    } on GoogleSignInException catch (e) {
      // Sheet diblokir sementara oleh Android (terlalu sering ditutup):
      // pengguna tidak menutup apa pun kali ini, jadi lanjut ke pemilih
      // penuh yang tidak terkena blokir itu.
      if (!_sheetDiblokirSementara(e)) return _gagalMemilihAkun(e);
      _log('Bottom sheet diblokir sementara: ${e.description}');
    }
    if (akun == null) {
      _log('Bottom sheet tidak tersedia, pakai pemilih akun penuh.');
      try {
        akun = await _google.authenticate(scopeHint: _scopes);
      } on GoogleSignInException catch (e) {
        return _gagalMemilihAkun(e);
      }
    }

    final idToken = akun.authentication.idToken;
    if (idToken == null) {
      _log('idToken kosong untuk ${akun.email} — cek webClientId & SHA-1.');
      throw LoginGoogleGagal(_pesanKonfigurasi);
    }

    // Supabase cukup dengan idToken; accessToken diambil hanya bila
    // bisa tanpa dialog izin tambahan (scope email & profile sudah
    // disetujui saat memilih akun), dengan batas waktu agar tidak
    // menahan login.
    String? accessToken;
    try {
      final izin = await akun.authorizationClient
          .authorizationForScopes(_scopes)
          .timeout(_batasAccessToken);
      accessToken = izin?.accessToken;
    } catch (e) {
      _log('accessToken dilewati: $e');
    }

    try {
      await Supabase.instance.client.auth
          .signInWithIdToken(
            provider: OAuthProvider.google,
            idToken: idToken,
            accessToken: accessToken,
          )
          .timeout(_batasSesi);
    } catch (e) {
      _log('signInWithIdToken gagal: $e');
      _log('aud idToken: ${_klaimToken(idToken, 'aud')} (harus $webClientId)');
      // Jangan biarkan akun Google "menempel" bila sesi Supabase gagal.
      await _keluarDiam();
      throw LoginGoogleGagal(
        // "Unacceptable audience in id_token": webClientId belum terdaftar
        // di Supabase > Authentication > Providers > Google.
        e is AuthException && e.message.toLowerCase().contains('audience')
            ? tr(
                'Token Google ditolak server: Client ID Google di Supabase '
                    'tidak cocok dengan aplikasi.',
                'The server rejected the Google token: the Google Client ID in Supabase does not match the app.',
              )
            : e is AuthException
            ? tr(
                'Akun Google tidak dapat digunakan untuk masuk saat ini. '
                    'Silakan coba lagi atau masuk dengan email.',
                'This Google account cannot be used to sign in right now. Please try again or sign in with email.',
              )
            : tr(
                'Tidak dapat terhubung ke server saat masuk dengan Google. '
                    'Periksa koneksi internet lalu coba lagi.',
                'Could not reach the server while signing in with Google. Check your internet connection and try again.',
              ),
      );
    }

    _log('Berhasil: ${akun.email}');
    return HasilLoginGoogle.berhasil;
  }

  // =========================================================
  // KELUAR
  // =========================================================

  /// Hapus status kredensial Google supaya login berikutnya kembali
  /// menampilkan pemilih akun (bukan otomatis memakai akun terakhir).
  static Future<void> keluar() async {
    if (!nativeAktif) return;
    await _keluarDiam();
  }

  static Future<void> _keluarDiam() async {
    try {
      await _pastikanSiap();
      await _google.signOut();
    } catch (e) {
      _log('signOut Google gagal: $e');
    }
  }

  // =========================================================
  // GALAT PEMILIH AKUN
  // =========================================================

  /// Android (Credential Manager) melaporkan sebagian kegagalan
  /// konfigurasi sebagai GetCredentialCancellationException, yang oleh
  /// plugin dipetakan ke `canceled` — mis. "[16] Account reauth failed"
  /// saat SHA-1 / Client ID tidak cocok, padahal akun sudah dipilih.
  /// Hanya pesan pembatalan sungguhan ("... cancelled by the user") yang
  /// dianggap dibatalkan; selain itu galat konfigurasi.
  static bool _dibatalkanPengguna(GoogleSignInException e) {
    if (e.code != GoogleSignInExceptionCode.canceled) return false;
    final pesan = (e.description ?? '').toLowerCase();
    if (pesan.contains('reauth')) return false;
    return pesan.isEmpty || pesan.contains('cancel');
  }

  /// "[28436] Caller has been temporarily blocked due to too many
  /// canceled sign-in prompts" — masa jeda bottom sheet di Android.
  static bool _sheetDiblokirSementara(GoogleSignInException e) {
    final pesan = (e.description ?? '').toLowerCase();
    return pesan.contains('28436') || pesan.contains('temporarily blocked');
  }

  /// Pengguna menutup pemilih akun -> [HasilLoginGoogle.dibatalkan];
  /// selain itu melempar [LoginGoogleGagal] dengan pesan yang sesuai.
  static HasilLoginGoogle _gagalMemilihAkun(GoogleSignInException e) {
    if (_dibatalkanPengguna(e)) {
      _log('Dibatalkan pengguna: ${e.description}');
      return HasilLoginGoogle.dibatalkan;
    }
    _log('GoogleSignInException code=${e.code} ${e.description}');
    throw LoginGoogleGagal(
      e.code == GoogleSignInExceptionCode.canceled
          ? _pesanKonfigurasi
          : _pesanUntuk(e.code),
    );
  }

  /// Klaim [nama] dari payload JWT [token] (tanpa verifikasi), untuk log
  /// diagnosis: `aud` harus sama dengan [webClientId] dan terdaftar di
  /// Supabase > Authentication > Providers > Google > Client IDs.
  static Object? _klaimToken(String token, String nama) {
    try {
      final payload = token.split('.')[1];
      final isi = utf8.decode(base64Url.decode(base64Url.normalize(payload)));
      return (jsonDecode(isi) as Map<String, dynamic>)[nama];
    } catch (_) {
      return null;
    }
  }

  static String get _pesanKonfigurasi => tr(
    'Gagal mendapatkan token Google. Periksa SHA-1 & Google Service Config.',
    'Failed to get a Google token. Check the SHA-1 & Google Service Config.',
  );

  static String _pesanUntuk(GoogleSignInExceptionCode code) {
    switch (code) {
      case GoogleSignInExceptionCode.clientConfigurationError:
        return _pesanKonfigurasi;
      case GoogleSignInExceptionCode.providerConfigurationError:
        return tr(
          'Login Google belum dapat digunakan di perangkat ini. '
              'Silakan masuk dengan email.',
          'Google sign-in cannot be used on this device yet. Please sign in with email.',
        );
      case GoogleSignInExceptionCode.interrupted:
      case GoogleSignInExceptionCode.uiUnavailable:
        return tr(
          'Proses masuk dengan Google terputus. Silakan coba lagi.',
          'The Google sign-in process was interrupted. Please try again.',
        );
      default:
        return tr(
          'Gagal masuk dengan Google. Periksa koneksi internet Anda '
              'lalu coba lagi.',
          'Google sign-in failed. Check your internet connection and try again.',
        );
    }
  }
}
