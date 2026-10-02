import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'google_auth_service.dart';

export 'google_auth_service.dart' show HasilLoginGoogle, LoginGoogleGagal;

class AuthService {
  final SupabaseClient supabase = Supabase.instance.client;

  // =========================================================
  // ADMIN
  // =========================================================

  static const String adminEmail = 'magangdinaskebudayaan@gmail.com';

  // =========================================================
  // REDIRECT URL
  // =========================================================

  static const String mobileAuthRedirect = 'katalogdisbud://login-callback/';

  static const String mobileResetRedirect = 'katalogdisbud://reset-password/';

  // =========================================================
  // LOGIN EMAIL + PASSWORD
  // =========================================================

  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim();

    if (cleanEmail.isEmpty) {
      throw const AuthException('Email wajib diisi.');
    }

    if (password.isEmpty) {
      throw const AuthException('Password wajib diisi.');
    }

    debugPrint('[Login] signInWithPassword email=$cleanEmail');
    try {
      final response = await supabase.auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );
      debugPrint(
        '[Login] Berhasil: user=${response.user?.id} '
        'session=${response.session != null}',
      );
      return response;
    } on AuthException catch (e) {
      debugPrint(
        '[Login] AuthException status=${e.statusCode} code=${e.code} '
        'message=${e.message}',
      );
      rethrow;
    } catch (e) {
      debugPrint('[Login] Error tak terduga: $e');
      rethrow;
    }
  }

  // =========================================================
  // LOGIN EMAIL OTP (kode 6 digit)
  // =========================================================
  //
  // Email yang belum terdaftar otomatis dibuatkan akun. Template
  // email "Magic Link" dan "Confirm signup" di Supabase harus
  // memuat {{ .Token }} supaya yang terkirim berupa kode.

  Future<void> kirimKodeOtp({required String email}) async {
    final cleanEmail = email.trim().toLowerCase();
    debugPrint('[OTP] signInWithOtp email=$cleanEmail');
    await supabase.auth.signInWithOtp(
      email: cleanEmail,
      shouldCreateUser: true,
      emailRedirectTo: kIsWeb ? null : mobileAuthRedirect,
    );
  }

  Future<AuthResponse> verifikasiKodeOtp({
    required String email,
    required String kode,
  }) async {
    final response = await supabase.auth.verifyOTP(
      email: email.trim().toLowerCase(),
      token: kode.trim(),
      type: OtpType.email,
    );
    debugPrint(
      '[OTP] Terverifikasi: user=${response.user?.id} '
      'session=${response.session != null}',
    );
    return response;
  }

  // =========================================================
  // REGISTER
  // =========================================================

  Future<AuthResponse> register({
    required String email,
    required String password,
    String? nama,
  }) async {
    final cleanEmail = email.trim();
    final cleanNama = nama?.trim() ?? '';

    if (cleanEmail.isEmpty) {
      throw const AuthException('Email wajib diisi.');
    }

    if (password.length < 6) {
      throw const AuthException('Password minimal 6 karakter.');
    }

    return await supabase.auth.signUp(
      email: cleanEmail,
      password: password,
      data: {'nama': cleanNama},
      emailRedirectTo: kIsWeb ? null : mobileAuthRedirect,
    );
  }

  // =========================================================
  // LOGIN GOOGLE
  // =========================================================

  /// Android memakai pemilih akun native (lihat GoogleAuthService);
  /// platform lain, atau bila Web Client ID belum diisi, lewat browser.
  Future<HasilLoginGoogle> loginWithGoogle() async {
    if (GoogleAuthService.nativeAktif) {
      return GoogleAuthService.masuk();
    }

    await _loginGoogleBrowser();
    return HasilLoginGoogle.dialihkanKeBrowser;
  }

  Future<bool> _loginGoogleBrowser() async {
    final redirectUrl = kIsWeb ? null : mobileAuthRedirect;

    return await supabase.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectUrl,
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
    );
  }

  // =========================================================
  // LUPA PASSWORD
  // =========================================================

  Future<void> sendPasswordResetEmail({required String email}) async {
    final cleanEmail = email.trim();

    if (cleanEmail.isEmpty) {
      throw const AuthException('Email wajib diisi.');
    }

    await supabase.auth.resetPasswordForEmail(
      cleanEmail,
      redirectTo: kIsWeb ? null : mobileResetRedirect,
    );
  }

  // =========================================================
  // UPDATE PASSWORD
  // =========================================================

  Future<UserResponse> updatePassword({required String password}) async {
    if (password.length < 6) {
      throw const AuthException('Password minimal 6 karakter.');
    }

    return await supabase.auth.updateUser(UserAttributes(password: password));
  }

  // =========================================================
  // CEK LOGIN
  // =========================================================

  bool get isLoggedIn {
    return supabase.auth.currentSession != null;
  }

  // =========================================================
  // USER SEKARANG
  // =========================================================

  User? get currentUser {
    return supabase.auth.currentUser;
  }

  // =========================================================
  // CEK APAKAH USER ADMIN
  // =========================================================

  Future<bool> isAdmin() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      return false;
    }

    final email = user.email?.trim().toLowerCase();

    // ADMIN UTAMA
    if (email == adminEmail.toLowerCase()) {
      return true;
    }

    // CEK ROLE DATABASE
    try {
      final result = await supabase
          .from('user_roles')
          .select('role')
          .eq('user_id', user.id)
          .eq('role', 'admin')
          .maybeSingle();

      return result != null;
    } catch (_) {
      return false;
    }
  }

  // =========================================================
  // CEK APAKAH USER PENGELOLA SANGGAR
  // =========================================================
  //
  // Akun pengelola = baris user_roles dengan role 'sanggar' dan
  // sanggar_id (lihat migrasi 20260929000000_pengelola_sanggar.sql).
  //
  // Langkah (semuanya dicetak dengan prefix [PengelolaSanggar]):
  //   1. ambil user yang sedang login
  //   2. baca user_roles milik user itu (role, sanggar_id)
  //      -> bila tabel tidak bisa dibaca (RLS), coba RPC
  //         sanggar_kelolaan_saya sebagai cadangan
  //   3. ambil baris sanggar sesuai sanggar_id
  // Bila gagal, `alasan` menjelaskan langkah mana yang gagal.

  static void _log(String pesan) => debugPrint('[PengelolaSanggar] $pesan');

  static String _detailError(Object e) {
    if (e is PostgrestException) {
      return 'PostgrestException code=${e.code} message=${e.message} '
          'details=${e.details} hint=${e.hint}';
    }
    return e.toString();
  }

  Future<CekPengelola> cekPengelolaSanggar() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      _log('1. Tidak ada user yang login.');
      return const CekPengelola.gagal('Belum login.');
    }
    _log('1. User login: id=${user.id} email=${user.email}');

    // ---- 2. user_roles ----
    List<Map<String, dynamic>> roles;
    try {
      final rows = await supabase
          .from('user_roles')
          .select('role, sanggar_id')
          .eq('user_id', user.id);
      roles = List<Map<String, dynamic>>.from(rows);
      _log('2. user_roles untuk user ini: $roles');
    } catch (e) {
      _log('2. Gagal membaca user_roles: ${_detailError(e)}');
      return _cekLewatRpc(
        'Tabel user_roles tidak dapat dibaca (${_detailError(e)}).',
      );
    }

    final peranSanggar = roles
        .where((r) => r['role']?.toString() == 'sanggar')
        .toList();

    if (peranSanggar.isEmpty) {
      if (roles.isEmpty) {
        // Bisa berarti memang tidak punya peran, atau RLS
        // menyembunyikan barisnya. RPC security definer memastikan.
        _log(
          '2. Tidak ada baris user_roles yang terlihat. '
          'Memastikan lewat RPC (bisa jadi terhalang RLS).',
        );
        return _cekLewatRpc(
          'Akun tidak memiliki baris user_roles dengan role "sanggar".',
        );
      }
      _log(
        '2. Akun punya peran ${roles.map((r) => r['role']).toList()}, '
        'bukan "sanggar".',
      );
      return const CekPengelola.gagal(
        'Akun tidak memiliki peran pengelola sanggar.',
      );
    }

    final sanggarId = peranSanggar
        .map((r) => r['sanggar_id']?.toString())
        .firstWhere((id) => id != null && id.isNotEmpty, orElse: () => null);

    if (sanggarId == null) {
      _log(
        '2. Role "sanggar" ada tetapi sanggar_id kosong. Jalankan migrasi '
        '20260929000100_perbaiki_akun_ayodya_pala.sql.',
      );
      return const CekPengelola.gagal(
        'Peran pengelola belum ditautkan ke sanggar (sanggar_id kosong).',
      );
    }

    // ---- 3. sanggar ----
    try {
      final sanggar = await supabase
          .from('sanggar')
          .select('id, nama_sanggar')
          .eq('id', sanggarId)
          .maybeSingle();

      if (sanggar == null) {
        _log('3. Sanggar id=$sanggarId tidak ditemukan / tidak terbaca.');
        return CekPengelola.gagal(
          'Sanggar dengan id $sanggarId tidak ditemukan.',
        );
      }

      _log('3. Sanggar kelolaan: $sanggar');
      return CekPengelola.berhasil(Map<String, dynamic>.from(sanggar));
    } catch (e) {
      _log('3. Gagal membaca sanggar $sanggarId: ${_detailError(e)}');
      return CekPengelola.gagal(
        'Data sanggar tidak dapat dibaca (${_detailError(e)}).',
      );
    }
  }

  Future<CekPengelola> _cekLewatRpc(String alasanAwal) async {
    try {
      final rows = await supabase.rpc('sanggar_kelolaan_saya');
      final list = List<Map<String, dynamic>>.from(rows as List);
      _log('2b. RPC sanggar_kelolaan_saya: $list');
      if (list.isNotEmpty) return CekPengelola.berhasil(list.first);
      return CekPengelola.gagal(alasanAwal);
    } catch (e) {
      _log(
        '2b. RPC sanggar_kelolaan_saya gagal: ${_detailError(e)} '
        '(migrasi pengelola_sanggar sudah dijalankan?)',
      );
      return CekPengelola.gagal(alasanAwal);
    }
  }

  /// {id, nama_sanggar} sanggar yang dikelola, atau null.
  Future<Map<String, dynamic>?> sanggarKelolaan() async =>
      (await cekPengelolaSanggar()).sanggar;

  /// Rute awal sesuai peran akun: '/admin', '/sanggar', atau '/home'.
  Future<String> ruteAwal() async {
    if (await isAdmin()) {
      _log('Rute: /admin');
      return '/admin';
    }
    final cek = await cekPengelolaSanggar();
    final rute = cek.sanggar != null ? '/sanggar' : '/home';
    _log('Rute: $rute${cek.alasan != null ? ' (${cek.alasan})' : ''}');
    return rute;
  }

  // =========================================================
  // LOGOUT
  // =========================================================

  Future<void> logout() async {
    await supabase.auth.signOut();
  }
}

/// Hasil pengecekan akun pengelola sanggar.
class CekPengelola {
  const CekPengelola.berhasil(Map<String, dynamic> this.sanggar)
    : alasan = null;

  const CekPengelola.gagal(String this.alasan) : sanggar = null;

  /// {id, nama_sanggar} bila akun adalah pengelola sanggar.
  final Map<String, dynamic>? sanggar;

  /// Penjelasan kenapa akun tidak dikenali sebagai pengelola.
  final String? alasan;
}
