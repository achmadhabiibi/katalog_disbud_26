import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' show ClientException;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'google_auth_service.dart';
import '../l10n/localized_text.dart';

export 'google_auth_service.dart' show HasilLoginGoogle, LoginGoogleGagal;

// ============================================================
// PESAN GAGAL AUTH (untuk SnackBar)
// ============================================================
//
// Supabase melempar pesan teknis berbahasa Inggris (mis. "ClientException:
// Failed host lookup", "For security purposes, you can only request this
// after 52 seconds"). Layar auth memakai fungsi ini supaya pengguna selalu
// melihat kalimat yang jelas; detail teknis cukup di debugPrint.
// ============================================================

/// Kalimat ramah untuk kegagalan auth [e]; [umum] bila tidak dikenali.
String pesanGagalAuth(Object e, {String? umum}) {
  umum ??= tr(
    'Terjadi kesalahan. Silakan coba beberapa saat lagi.',
    'Something went wrong. Please try again in a moment.',
  );
  if (masalahKoneksi(e)) {
    return tr(
      'Koneksi internet bermasalah. Periksa jaringan Anda, '
          'lalu coba lagi.',
      'Internet connection problem. Check your network, then try again.',
    );
  }
  if (e is! AuthException) return umum;

  final kode = e.code ?? '';
  final pesan = e.message.toLowerCase();

  if (kode == 'invalid_credentials' || pesan.contains('invalid login')) {
    return tr(
      'Email atau kata sandi tidak sesuai.',
      'Incorrect email or password.',
    );
  }
  if (emailBelumDikonfirmasi(e)) {
    return tr(
      'Email belum diverifikasi. Silakan cek kotak masuk email Anda.',
      'Email not verified yet. Please check your email inbox.',
    );
  }
  if (kode.startsWith('over_') ||
      e.statusCode == '429' ||
      pesan.contains('for security purposes')) {
    return tr(
      'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.',
      'Too many attempts. Wait a moment, then try again.',
    );
  }
  if (kode == 'user_already_exists' ||
      kode == 'email_exists' ||
      pesan.contains('already registered')) {
    return tr(
      'Email ini sudah terdaftar. Silakan masuk.',
      'This email is already registered. Please sign in.',
    );
  }
  if (kode == 'weak_password') {
    return tr(
      'Kata sandi terlalu lemah. Gunakan minimal 6 karakter '
          'dengan kombinasi huruf dan angka.',
      'Password is too weak. Use at least 6 characters with a mix of letters and numbers.',
    );
  }
  if (kode == 'same_password') {
    return tr(
      'Kata sandi baru harus berbeda dari kata sandi lama.',
      'The new password must be different from the old password.',
    );
  }
  // Pengguna menolak/membatalkan di halaman izin Google (alur browser).
  if (kode == 'access_denied' || pesan.contains('access_denied')) {
    return tr(
      'Masuk dengan Google dibatalkan.',
      'Google sign-in was cancelled.',
    );
  }
  if (kode == 'otp_expired' || pesan.contains('has expired')) {
    return tr(
      'Tautan sudah kedaluwarsa. Silakan minta tautan baru.',
      'The link has expired. Please request a new link.',
    );
  }
  // Pesan validasi buatan aplikasi sendiri (tanpa status HTTP) sudah ramah.
  if (e.statusCode == null && e.code == null) return e.message;

  return umum;
}

// ============================================================
// VERIFIKASI EMAIL
// ============================================================

/// True bila email [user] sudah diverifikasi (kode OTP / tautan).
/// Akun Google selalu terverifikasi oleh Supabase.
bool emailTerverifikasi(User? user) => user?.emailConfirmedAt != null;

/// True bila hasil daftar [r] belum boleh masuk: tanpa sesi ('Confirm
/// email' aktif) atau emailnya belum diverifikasi.
bool perluVerifikasiEmail(AuthResponse r) =>
    r.session == null || !emailTerverifikasi(r.user);

/// True bila [e] adalah penolakan login karena email belum diverifikasi.
bool emailBelumDikonfirmasi(Object e) =>
    e is AuthException &&
    (e.code == 'email_not_confirmed' ||
        e.message.toLowerCase().contains('email not confirmed'));

/// Kalimat ramah untuk kegagalan verifikasi / kirim ulang kode OTP.
///
/// Supabase menjawab kode yang salah maupun yang kedaluwarsa dengan
/// `otp_expired` ("Token has expired or is invalid"), jadi keduanya
/// mendapat pesan yang sama.
String pesanGagalOtp(Object e) {
  if (e is AuthException && !masalahKoneksi(e)) {
    final pesan = e.message.toLowerCase();
    if (e.code == 'otp_expired' ||
        (pesan.contains('token') &&
            (pesan.contains('expired') || pesan.contains('invalid')))) {
      return tr(
        'Kode salah atau sudah kedaluwarsa. Periksa kembali kode '
            'di email Anda, atau kirim ulang kode.',
        'The code is wrong or has expired. Check the code in your email again, or resend the code.',
      );
    }
  }
  return pesanGagalAuth(
    e,
    umum: tr(
      'Verifikasi gagal. Silakan coba beberapa saat lagi.',
      'Verification failed. Please try again in a moment.',
    ),
  );
}

/// Detik tunggu dari pesan batas kirim Supabase ("For security purposes,
/// you can only request this after 52 seconds"); null bila tidak ada.
int? detikTungguKirimUlang(Object e) {
  if (e is! AuthException) return null;
  final cocok = RegExp(r'after (\d+) seconds?').firstMatch(e.message);
  return cocok == null ? null : int.tryParse(cocok.group(1)!);
}

/// True bila [e] berasal dari jaringan (putus, timeout), bukan dari server.
bool masalahKoneksi(Object e) =>
    e is AuthRetryableFetchException ||
    e is ClientException ||
    e is TimeoutException ||
    e.toString().contains('SocketException');

/// Event auth yang benar-benar mengubah akun yang tampil: masuk, keluar,
/// ganti akun, atau data akun diperbarui (userUpdated).
///
/// onAuthStateChange juga mengirim initialSession dan tokenRefreshed
/// (kira-kira tiap jam) untuk pengguna yang SAMA. Tab yang tetap hidup di
/// IndexedStack (profil, chat) dulu membangun ulang & memuat ulang data
/// pada setiap event itu; aliran ini menyaringnya. Setiap pemanggilan
/// punya pembanding sendiri, dimulai dari pengguna saat ini.
Stream<AuthState> perubahanAkun() {
  String? terakhir = Supabase.instance.client.auth.currentUser?.id;
  return Supabase.instance.client.auth.onAuthStateChange.where((data) {
    final id = data.session?.user.id;
    final berganti = id != terakhir;
    terakhir = id;
    return berganti || data.event == AuthChangeEvent.userUpdated;
  });
}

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

  /// Web: kembali ke alamat aplikasi yang sedang dibuka (localhost saat
  /// pengembangan, domain produksi saat rilis), bukan selalu ke Site URL
  /// Supabase. Alamat ini harus ada di Authentication > URL Configuration
  /// > Redirect URLs; bila tidak, Supabase memakai Site URL seperti dulu.
  static String get _webRedirect => '${Uri.base.origin}${Uri.base.path}';

  static String get _authRedirect => kIsWeb ? _webRedirect : mobileAuthRedirect;

  // =========================================================
  // LOGIN EMAIL + PASSWORD
  // =========================================================

  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim();

    if (cleanEmail.isEmpty) {
      throw AuthException(tr('Email wajib diisi.', 'Email is required.'));
    }

    if (password.isEmpty) {
      throw AuthException(tr('Password wajib diisi.', 'Password is required.'));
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
  // REGISTER
  // =========================================================

  /// Daftar akun baru.
  ///
  /// Bila 'Confirm email' aktif di Supabase, hasilnya tanpa sesi dan
  /// email berisi kode 6 digit: pemanggil memeriksa
  /// [perluVerifikasiEmail], membuka VerifyEmailScreen, lalu memanggil
  /// [verifikasiEmail]. Pengguna tidak pernah masuk sebelum kodenya
  /// benar: sesi untuk email yang belum terverifikasi langsung dihapus.
  /// Bila 'Confirm email' nonaktif, Supabase memverifikasi otomatis dan
  /// pengguna langsung masuk.
  ///
  /// [dataTambahan] ikut disimpan di metadata akun, mis.
  /// `{'klaim_sanggar': 'pending'}` dari SanggarClaimScreen (informasi
  /// saja; hak akses tetap dari user_roles).
  Future<AuthResponse> register({
    required String email,
    required String password,
    String? nama,
    Map<String, dynamic>? dataTambahan,
  }) async {
    final cleanEmail = email.trim();
    final cleanNama = nama?.trim() ?? '';

    if (cleanEmail.isEmpty) {
      throw AuthException(tr('Email wajib diisi.', 'Email is required.'));
    }

    if (password.length < 6) {
      throw AuthException(
        tr(
          'Password minimal 6 karakter.',
          'Password must be at least 6 characters.',
        ),
      );
    }

    final response = await supabase.auth.signUp(
      email: cleanEmail,
      password: password,
      data: {...?dataTambahan, 'nama': cleanNama},
      emailRedirectTo: _authRedirect,
    );

    // Dengan 'Confirm email' aktif, Supabase tidak melempar galat untuk
    // email yang sudah terdaftar & terverifikasi: ia membalas user palsu
    // tanpa identitas dan tidak mengirim email. Tanpa pengecekan ini
    // pengguna menunggu kode yang tidak pernah datang.
    if (response.session == null &&
        (response.user?.identities?.isEmpty ?? false)) {
      throw AuthException(
        tr(
          'Email ini sudah terdaftar. Silakan masuk.',
          'This email is already registered. Please sign in.',
        ),
        code: 'user_already_exists',
      );
    }

    // Sesi untuk email yang belum terverifikasi: jangan masuk dulu.
    // Hasilnya dikembalikan tanpa sesi agar pemanggil membuka layar
    // verifikasi kode.
    if (response.session != null && !emailTerverifikasi(response.user)) {
      debugPrint('[Daftar] Sesi untuk email belum terverifikasi, dihapus.');
      await supabase.auth.signOut(scope: SignOutScope.local);
      return AuthResponse(user: response.user);
    }

    return response;
  }

  /// Verifikasi kode OTP pendaftaran. Berhasil = sesi baru (event
  /// signedIn), jadi pengguna langsung masuk.
  Future<AuthResponse> verifikasiEmail({
    required String email,
    required String kode,
  }) {
    return supabase.auth.verifyOTP(
      type: OtpType.signup,
      token: kode.trim(),
      email: email.trim(),
    );
  }

  /// Kirim ulang email berisi kode pendaftaran. Supabase membatasi
  /// satu permintaan per ±60 detik (lihat [detikTungguKirimUlang]).
  Future<void> kirimUlangKodeDaftar({required String email}) async {
    await supabase.auth.resend(
      type: OtpType.signup,
      email: email.trim(),
      emailRedirectTo: _authRedirect,
    );
  }

  // =========================================================
  // LOGIN GOOGLE
  // =========================================================

  /// Web: redirect OAuth di tab ini. Android/iOS: HANYA ID token native
  /// (signInWithIdToken) — signInWithOAuth tidak pernah dipanggil di
  /// mobile, jadi tidak ada browser yang terbuka.
  Future<HasilLoginGoogle> signInWithGoogle() async {
    if (kIsWeb) {
      await _signInWithGoogleWeb();
      return HasilLoginGoogle.dialihkanKeBrowser;
    }
    return signInWithGoogleNative();
  }

  /// Pemilih akun native + signInWithIdToken (lihat GoogleAuthService).
  /// Tidak pernah membuka browser.
  Future<HasilLoginGoogle> signInWithGoogleNative() =>
      GoogleAuthService.masuk();

  /// Khusus web. Tab ini pindah ke Google lalu kembali ke origin
  /// aplikasi (Uri.base.origin = window.location.origin);
  /// Supabase.initialize menukar kode di URL menjadi sesi. Alamat ini
  /// harus terdaftar di Supabase > Authentication > URL Configuration >
  /// Redirect URLs.
  Future<void> _signInWithGoogleWeb() async {
    final currentOrigin = Uri.base.origin;
    final dibuka = await supabase.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: '$currentOrigin/',
    );
    if (!dibuka) {
      throw LoginGoogleGagal(
        tr(
          'Halaman masuk Google tidak dapat dibuka. Silakan coba lagi.',
          'The Google sign-in page could not be opened. Please try again.',
        ),
      );
    }
  }

  // =========================================================
  // LUPA PASSWORD
  // =========================================================

  /// Kirim email reset password berisi kode 6 digit, diverifikasi di
  /// aplikasi lewat [verifikasiPemulihan]. Dipanggil ulang untuk "Kirim
  /// ulang kode": `auth.resend` tidak mendukung jenis recovery.
  ///
  /// Tanpa redirectTo: alurnya hanya kode OTP. Isi email (kode dan/atau
  /// tautan) ditentukan template 'Reset Password' di Supabase, yang harus
  /// memuat {{ .Token }}; bila template masih berisi tautan, tautan itu
  /// mengarah ke Site URL.
  Future<void> sendPasswordResetEmail({required String email}) async {
    final cleanEmail = email.trim();

    if (cleanEmail.isEmpty) {
      throw AuthException(tr('Email wajib diisi.', 'Email is required.'));
    }

    await supabase.auth.resetPasswordForEmail(cleanEmail);
  }

  /// Verifikasi kode reset password. Berhasil = sesi pemulihan (event
  /// passwordRecovery, bukan signedIn) untuk [updatePassword].
  Future<AuthResponse> verifikasiPemulihan({
    required String email,
    required String kode,
  }) {
    return supabase.auth.verifyOTP(
      type: OtpType.recovery,
      token: kode.trim(),
      email: email.trim(),
    );
  }

  // =========================================================
  // UPDATE PASSWORD
  // =========================================================

  Future<UserResponse> updatePassword({required String password}) async {
    if (password.length < 6) {
      throw AuthException(
        tr(
          'Password minimal 6 karakter.',
          'Password must be at least 6 characters.',
        ),
      );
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
      return CekPengelola.gagal(tr('Belum login.', 'Not signed in.'));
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
        tr(
          'Tabel user_roles tidak dapat dibaca (${_detailError(e)}).',
          'The user_roles table could not be read (${_detailError(e)}).',
        ),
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
          tr(
            'Akun tidak memiliki baris user_roles dengan role "sanggar".',
            'The account has no user_roles row with the "sanggar" role.',
          ),
        );
      }
      _log(
        '2. Akun punya peran ${roles.map((r) => r['role']).toList()}, '
        'bukan "sanggar".',
      );
      return CekPengelola.gagal(
        tr(
          'Akun tidak memiliki peran pengelola sanggar.',
          'The account does not have the studio manager role.',
        ),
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
      return CekPengelola.gagal(
        tr(
          'Peran pengelola belum ditautkan ke sanggar (sanggar_id kosong).',
          'The manager role is not linked to a studio yet (empty sanggar_id).',
        ),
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
          tr(
            'Sanggar dengan id $sanggarId tidak ditemukan.',
            'Studio with id $sanggarId not found.',
          ),
        );
      }

      _log('3. Sanggar kelolaan: $sanggar');
      return CekPengelola.berhasil(Map<String, dynamic>.from(sanggar));
    } catch (e) {
      _log('3. Gagal membaca sanggar $sanggarId: ${_detailError(e)}');
      return CekPengelola.gagal(
        tr(
          'Data sanggar tidak dapat dibaca (${_detailError(e)}).',
          'Studio data could not be read (${_detailError(e)}).',
        ),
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

  // =========================================================
  // CEK APAKAH USER PENGELOLA PEMUSIK
  // =========================================================
  //
  // Akun pengelola pemusik = baris user_roles dengan role 'pemusik' dan
  // pemusik_id (migrasi 20261016000500_pengelola_pemusik.sql). Bila
  // user_roles tidak terbaca (RLS / kolom belum ada), coba RPC
  // pemusik_kelolaan_saya. Tidak pernah melempar.

  /// {id, nama_musisi} pemusik yang dikelola akun ini, atau null.
  Future<Map<String, dynamic>?> pemusikKelolaan() async {
    final user = supabase.auth.currentUser;
    if (user == null) return null;

    String? pemusikId;
    try {
      final rows = await supabase
          .from('user_roles')
          .select('pemusik_id')
          .eq('user_id', user.id)
          .eq('role', 'pemusik');
      pemusikId = List<Map<String, dynamic>>.from(rows)
          .map((r) => r['pemusik_id']?.toString())
          .firstWhere((id) => id != null && id.isNotEmpty, orElse: () => null);
    } catch (e) {
      debugPrint('[PengelolaPemusik] user_roles: ${_detailError(e)}');
    }

    try {
      if (pemusikId != null) {
        final row = await supabase
            .from('pemusik')
            .select('id, nama_musisi')
            .eq('id', pemusikId)
            .maybeSingle();
        if (row != null) return Map<String, dynamic>.from(row);
      }
      final rows = await supabase.rpc('pemusik_kelolaan_saya');
      final list = List<Map<String, dynamic>>.from(rows as List);
      return list.isEmpty ? null : list.first;
    } catch (e) {
      debugPrint('[PengelolaPemusik] pemusik: ${_detailError(e)}');
      return null;
    }
  }

  // =========================================================
  // DAFTAR MANDIRI PENGELOLA PEMUSIK
  // =========================================================
  //
  // Langkah A (signUp) memakai [register]. Langkah B (baris pemusik
  // baru) dan C (user_roles role 'pemusik' + pemusik_id) dijalankan RPC
  // daftar_pengelola_pemusik dalam satu transaksi (migrasi
  // 20261016000600): klien tidak diberi izin insert langsung ke
  // user_roles. Butuh sesi login; memanggil ulang aman (mengembalikan
  // pemusik yang sudah tertaut).

  /// Buat profil pemusik untuk akun yang sedang login dan tautkan akun
  /// sebagai pengelolanya. Mengembalikan pemusik_id. Galat dari server
  /// dilempar sebagai [AuthException] berpesan ramah.
  Future<String> daftarPengelolaPemusik({
    required String namaMusisi,
    String? namaPanggung,
    String? kontakWa,
    String? wilayah,
    List<String> genreMusik = const [],
    List<String> alatMusik = const [],
  }) async {
    try {
      final id = await supabase.rpc(
        'daftar_pengelola_pemusik',
        params: {
          'p_nama_musisi': namaMusisi.trim(),
          'p_nama_panggung': namaPanggung?.trim(),
          'p_kontak_wa': kontakWa?.trim(),
          'p_wilayah': wilayah,
          'p_genre_musik': genreMusik,
          'p_alat_musik': alatMusik,
        },
      );
      debugPrint('[DaftarPemusik] pemusik_id=$id');
      // Splash berikutnya langsung ke Dashboard Pemusik.
      unawaited(_ingatRute('/pemusik'));
      return id.toString();
    } on PostgrestException catch (e) {
      debugPrint('[DaftarPemusik] ${_detailError(e)}');
      final pesan = _pesanDaftarPemusik(e.message);
      if (pesan == null) rethrow;
      // code = kode dari server (mis. 'akun_sanggar'); tanpa statusCode
      // karena pesannya sudah untuk pengguna.
      throw AuthException(pesan, code: e.message);
    }
  }

  /// Kode galat [daftarPengelolaPemusik] untuk akun yang tidak boleh
  /// menjadi pengelola pemusik (admin / pengelola sanggar).
  static const kodeDaftarPemusikDitolak = {'akun_admin', 'akun_sanggar'};

  static String? _pesanDaftarPemusik(String kode) => switch (kode) {
    'akun_admin' => tr(
      'Akun admin tidak dapat didaftarkan sebagai pengelola pemusik.',
      'An admin account cannot be registered as a musician manager.',
    ),
    'akun_sanggar' => tr(
      'Akun ini sudah mengelola sanggar. Gunakan email lain untuk '
          'mendaftarkan pemusik.',
      'This account already manages a studio. Use another email to '
          'register a musician.',
    ),
    'belum_login' => tr(
      'Sesi login berakhir. Silakan masuk lalu coba lagi.',
      'Your session has ended. Please sign in and try again.',
    ),
    'nama_tidak_valid' => tr(
      'Nama musisi wajib diisi (maks. 120 karakter).',
      'Musician name is required (max. 120 characters).',
    ),
    'nama_panggung_tidak_valid' => tr(
      'Nama panggung maks. 120 karakter.',
      'Stage name must be at most 120 characters.',
    ),
    'kontak_wa_tidak_valid' => tr(
      'Nomor WhatsApp tidak valid (8-15 digit).',
      'Invalid WhatsApp number (8-15 digits).',
    ),
    'wilayah_tidak_valid' => tr('Wilayah tidak valid.', 'Invalid area.'),
    'daftar_terlalu_panjang' => tr(
      'Daftar genre / alat musik terlalu panjang.',
      'The genre / instrument list is too long.',
    ),
    _ => null,
  };

  /// Rute awal sesuai peran akun: '/admin', '/sanggar', '/pemusik', atau
  /// '/home'. Hasilnya diingat per akun untuk [ruteAwalCepat].
  ///
  /// Jalur cepat: SATU query user_roles milik akun (beberapa baris kecil)
  /// sebelum navigasi; data sanggar / pemusik kelolaan dimuat dashboard
  /// setelah transisi. Pengecekan lengkap (beberapa query + RPC) hanya
  /// bila query itu gagal, mis. kolom pemusik_id belum dimigrasi.
  Future<String> ruteAwal() async {
    final rute = await _ruteDariPeran() ?? await _ruteLengkap();
    unawaited(_ingatRute(rute));
    return rute;
  }

  /// Rute dari satu query user_roles; null bila query gagal.
  Future<String?> _ruteDariPeran() async {
    final user = supabase.auth.currentUser;
    if (user == null) return '/home';
    if (user.email?.trim().toLowerCase() == adminEmail.toLowerCase()) {
      _log('Rute: /admin (admin utama)');
      return '/admin';
    }

    try {
      final rows = List<Map<String, dynamic>>.from(
        await supabase
            .from('user_roles')
            .select('role, sanggar_id, pemusik_id')
            .eq('user_id', user.id),
      );
      // Kebijakan "User membaca perannya sendiri" (migrasi
      // 20260929000100): tanpa baris = memang pelanggan biasa.
      bool punya(String role, String? kolomId) => rows.any(
        (r) =>
            r['role']?.toString() == role &&
            (kolomId == null || r[kolomId] != null),
      );
      final rute = punya('admin', null)
          ? '/admin'
          : punya('sanggar', 'sanggar_id')
          ? '/sanggar'
          : punya('pemusik', 'pemusik_id')
          ? '/pemusik'
          : '/home';
      _log('Rute: $rute (user_roles: ${rows.map((r) => r['role']).toList()})');
      return rute;
    } catch (e) {
      _log('Jalur cepat rute gagal (${_detailError(e)}); cek lengkap.');
      return null;
    }
  }

  /// Pengecekan lengkap (cadangan): semua cek berjalan bersamaan.
  Future<String> _ruteLengkap() async {
    final (admin, cek, pemusik) = await (
      isAdmin(),
      cekPengelolaSanggar(),
      pemusikKelolaan(),
    ).wait;
    final String rute;
    if (admin) {
      rute = '/admin';
      _log('Rute: /admin');
    } else if (cek.sanggar != null) {
      rute = '/sanggar';
      _log('Rute: /sanggar');
    } else {
      rute = pemusik != null ? '/pemusik' : '/home';
      _log('Rute: $rute${cek.alasan != null ? ' (${cek.alasan})' : ''}');
    }
    return rute;
  }

  static const _kunciRute = 'rute_awal_terakhir';

  Future<void> _ingatRute(String rute) async {
    final uid = currentUser?.id;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunciRute, '$uid|$rute');
    } catch (e) {
      _log('Gagal mengingat rute: $e');
    }
  }

  Future<String?> _ruteTersimpan() async {
    final uid = currentUser?.id;
    if (uid == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final nilai = prefs.getString(_kunciRute);
      if (nilai == null || !nilai.startsWith('$uid|')) return null;
      return nilai.substring(uid.length + 1);
    } catch (_) {
      return null;
    }
  }

  /// [ruteAwal] dengan batas waktu, untuk Splash: pengecekan peran butuh
  /// 2-3 query, dan di jaringan lemah request bisa menggantung lama.
  /// Lewat batas (atau galat), pakai rute terakhir akun ini yang
  /// tersimpan di perangkat, atau '/home'. Tidak pernah melempar.
  ///
  /// Sudah ada rute tersimpan: batasnya [batasTersimpan] (kira-kira
  /// selama animasi splash), jadi akun yang kembali tidak menunggu
  /// jaringan lemah setelah animasi selesai. Pengecekan server tetap
  /// berjalan dan memperbarui rute tersimpan untuk pembukaan berikutnya.
  /// Tanpa rute tersimpan (login pertama di perangkat) tunggu s.d. [batas].
  Future<String> ruteAwalCepat({
    Duration batas = const Duration(seconds: 6),
    Duration batasTersimpan = const Duration(seconds: 2),
  }) async {
    final tersimpan = await _ruteTersimpan();
    try {
      return await ruteAwal().timeout(
        tersimpan == null ? batas : batasTersimpan,
      );
    } catch (e) {
      final cadangan = tersimpan ?? '/home';
      _log('Rute awal tidak terjangkau ($e); pakai cadangan: $cadangan');
      return cadangan;
    }
  }

  // =========================================================
  // PROFIL PUBLIK (public.profiles)
  // =========================================================

  /// Salin nama & foto akun (mis. dari Google: full_name / name,
  /// avatar_url / picture) ke public.profiles, yang di-join publik untuk
  /// nama & avatar di ulasan. Urutan sumber sama dengan trigger
  /// handle_profile_user_sync (migrasi 20261002000000): trigger itu
  /// sudah menyinkronkan di server, ini cadangan bila trigger belum
  /// terpasang.
  ///
  /// Email sengaja tidak disalin: profiles dapat dibaca siapa pun
  /// (anon), jadi email tetap hanya di auth.users. Tidak pernah melempar.
  Future<void> sinkronkanProfilPublik() async {
    final user = currentUser;
    if (user == null) return;

    final meta = user.userMetadata ?? const <String, dynamic>{};
    String? isian(String kunci) {
      final nilai = meta[kunci]?.toString().trim() ?? '';
      return nilai.isEmpty ? null : nilai;
    }

    try {
      await supabase.from('profiles').upsert({
        'id': user.id,
        'user_name':
            isian('nama') ??
            isian('name') ??
            isian('full_name') ??
            user.email?.split('@').first ??
            'Pengguna',
        'avatar_url': isian('avatar_url') ?? isian('picture') ?? '',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('[Profil] Sinkron profil publik gagal: $e');
    }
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
