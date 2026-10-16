import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/home_screen.dart' show precacheAsetBeranda;
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_ui.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/tombol_google.dart';
import 'register_pemusik_screen.dart';
import 'register_screen.dart';
import 'lupa_password_screen.dart';
import 'verify_email_screen.dart';
import 'admin_login_screen.dart';
import '../l10n/localized_text.dart';

// ============================================================
// LAYAR MASUK PENGGUNA
// ============================================================
// Logo ringkas melayang di atas latar krem (tanpa kotak), isian
// langsung di atas latar, dan tombol utama jingga polos.
// Komponen bersama: widgets/auth_ui.dart
// (juga dipakai portal pengelola).
// ============================================================

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.kembaliSetelahLogin = false,
    this.alasan,
    this.mulaiDariDaftar = false,
  });

  /// true saat dibuka dari pastikanLogin(): setelah login berhasil layar
  /// ini ditutup dengan hasil `true` sehingga pengguna kembali ke
  /// halaman sebelumnya dan aksinya (pesan, booking, dll) berlanjut.
  final bool kembaliSetelahLogin;

  /// Penjelasan singkat kenapa login diperlukan (mode kembali).
  final String? alasan;

  /// Langsung buka layar daftar (dipilih dari ajakan masuk).
  final bool mulaiDariDaftar;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService();

  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  final formKey = GlobalKey<FormState>();

  // Status memuat login email: hanya tombol Masuk & tombol Google yang
  // mendengarkan (ValueListenableBuilder), bukan seluruh layar.
  final ValueNotifier<bool> _memuatEmail = ValueNotifier<bool>(false);
  // Tampil/sembunyikan sandi: hanya isian sandi yang mendengarkan.
  final ValueNotifier<bool> _sandiTersembunyi = ValueNotifier<bool>(true);
  // Sesi Google sudah aktif dan rute (admin/pengelola/pelanggan) sedang
  // ditentukan: tombol Google tetap memutar, bukan tampak diam.
  final ValueNotifier<bool> _menavigasi = ValueNotifier<bool>(false);

  // Navigasi setelah login berjalan sekali: event signedIn dan pemanggil
  // langsung (tombol Masuk / Google) menunggu Future yang sama, jadi
  // spinner tombol bertahan sampai navigasi benar-benar terjadi.
  Future<void>? _navigasiSetelahLogin;
  StreamSubscription<AuthState>? _authStateSub;

  // true selama Portal Pengelola (dibuka dari layar ini) masih terbuka:
  // portal menavigasi sendiri setelah login dan menolak akun pelanggan
  // (lalu logout), jadi layar ini tidak boleh ikut bernavigasi.
  bool _portalTerbuka = false;

  @override
  void initState() {
    super.initState();

    // ---------------------------------------------------------
    // DENGARKAN PERUBAHAN SESI (LOGIN & DAFTAR)
    // ---------------------------------------------------------
    _authStateSub = Supabase.instance.client.auth.onAuthStateChange.listen(
      (data) {
        // Sesi untuk email yang belum terverifikasi tidak dianggap masuk:
        // AuthService.register menghapusnya dan membuka layar kode OTP.
        if (data.event == AuthChangeEvent.signedIn &&
            !_portalTerbuka &&
            emailTerverifikasi(data.session?.user)) {
          _lanjutkanSetelahLogin();
        }
      },
      // Kegagalan dari luar pemanggilan langsung, mis. tautan auth yang
      // kembali lewat deep link. Tanpa onError ini menjadi exception tak
      // tertangani dan pengguna tidak diberi tahu.
      onError: (Object e) {
        debugPrint('[Login] onAuthStateChange error: $e');
        if (!mounted || _portalTerbuka) return;
        if (ModalRoute.of(context)?.isCurrent != true) return;
        _showError(pesanGagalAuth(e));
      },
    );

    if (widget.mulaiDariDaftar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _bukaDaftar();
      });
    }
  }

  Future<void> _bukaPortalPengelola() async {
    _portalTerbuka = true;
    try {
      await Navigator.push(
        context,
        ruteRingan((_) => const AdminLoginScreen()),
      );
    } finally {
      _portalTerbuka = false;
    }
  }

  /// Daftar mandiri pengelola pemusik. Seperti portal: layar itu sendiri
  /// yang ke Dashboard Pemusik setelah profil tersimpan, jadi event
  /// signedIn (sesi baru sebelum peran dibuat) tidak boleh membuat layar
  /// ini bernavigasi ke beranda.
  Future<void> _bukaDaftarPemusik() async {
    _portalTerbuka = true;
    try {
      await Navigator.push(
        context,
        ruteRingan((_) => const RegisterPemusikScreen()),
      );
    } finally {
      _portalTerbuka = false;
    }
  }

  void _bukaDaftar() {
    Navigator.push(context, ruteRingan((_) => const RegisterScreen()));
  }

  /// Tutup layar login (dan layar daftar di atasnya, bila ada) lalu
  /// kembali ke halaman asal dengan hasil [berhasil].
  void _kembali(bool berhasil) {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    navigator.popUntil((r) => r == route || r.isFirst);
    if (navigator.canPop()) navigator.pop(berhasil);
  }

  // =========================================================
  // NAVIGASI SETELAH LOGIN BERHASIL
  // =========================================================

  Future<void> _lanjutkanSetelahLogin() {
    if (!mounted) return Future<void>.value();
    return _navigasiSetelahLogin ??= _navigasi();
  }

  Future<void> _navigasi() async {
    // Login email sudah menampilkan spinner di tombol Masuk.
    if (!_memuatEmail.value) _menavigasi.value = true;

    // Selagi peran akun dicek ke server (beberapa query), decode lebih
    // dulu gambar frame pertama Beranda (banner bawaan, logo, ikon
    // kategori) di latar. Navigasi tidak menunggu ini; bila tujuannya
    // Beranda, transisi tidak lagi ikut men-decode gambar.
    if (!widget.kembaliSetelahLogin) unawaited(precacheAsetBeranda(context));

    try {
      final rute = await _authService.ruteAwal();

      if (!mounted) return;

      // Pelanggan yang login di tengah jalan dikembalikan ke halaman
      // asal; admin/pengelola tetap diarahkan ke dashboard-nya.
      if (widget.kembaliSetelahLogin && rute == '/home') {
        debugPrint('[Login] Kembali ke halaman sebelumnya');
        _kembali(true);
        return;
      }

      Navigator.of(context).pushNamedAndRemoveUntil(rute, (route) => false);
    } catch (e, st) {
      debugPrint('[Login] Gagal menentukan rute setelah login: $e\n$st');
      if (!mounted) return;
      if (widget.kembaliSetelahLogin) {
        _kembali(true);
        return;
      }
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
    }
  }

  @override
  void dispose() {
    _authStateSub?.cancel();
    emailController.dispose();
    passwordController.dispose();
    _memuatEmail.dispose();
    _sandiTersembunyi.dispose();
    _menavigasi.dispose();
    super.dispose();
  }

  // =========================================================
  // LOGIN EMAIL & PASSWORD
  // =========================================================

  Future<void> login() async {
    if (!formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    _memuatEmail.value = true;

    try {
      await _authService.login(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      if (!mounted) return;

      await _lanjutkanSetelahLogin();
    } catch (e) {
      debugPrint('[Login] Error saat login: $e');
      if (!mounted) return;
      if (emailBelumDikonfirmasi(e)) {
        await _verifikasiDulu(emailController.text.trim());
        return;
      }
      _showError(
        pesanGagalAuth(
          e,
          umum: tr(
            'Terjadi kesalahan saat login. Silakan coba beberapa saat lagi.',
            'An error occurred while signing in. Please try again in a moment.',
          ),
        ),
      );
    } finally {
      // Sudah bernavigasi (layar ini tidak lagi teratas): spinner
      // dibiarkan, supaya tombol tidak dibangun ulang di tengah transisi.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        _memuatEmail.value = false;
      }
    }
  }

  /// Akun terdaftar tetapi emailnya belum diverifikasi (mis. layar kode
  /// ditutup saat mendaftar): kirim kode baru lalu buka layar
  /// verifikasi, bukan sekadar pesan galat.
  Future<void> _verifikasiDulu(String email) async {
    try {
      await _authService.kirimUlangKodeDaftar(email: email);
    } catch (e) {
      debugPrint('[Login] Kirim ulang kode gagal: $e');
      // Ditolak karena baru saja dikirim: kode itu masih berlaku, layar
      // verifikasi tetap dibuka. Galat lain (mis. jaringan) ditampilkan.
      if (detikTungguKirimUlang(e) == null) {
        if (mounted) _showError(pesanGagalOtp(e));
        return;
      }
    }
    if (!mounted) return;
    // Tidak ditunggu: setelah kode benar, event signedIn membuat layar
    // ini bernavigasi dan ikut menutup layar verifikasi.
    unawaited(
      Navigator.push(
        context,
        ruteRingan((_) => VerifyEmailScreen(email: email)),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.info_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    // Saat keyboard naik, Scaffold hanya me-layout ulang body (LoginScreen
    // tidak di-build ulang). Tiap kelompok di bawah punya RepaintBoundary
    // sendiri sehingga per frame animasi keyboard layer-nya cukup digeser,
    // bukan dilukis ulang (logo, judul, tombol).
    return Scaffold(
      backgroundColor: AppColors.cream,
      extendBodyBehindAppBar: true,
      resizeToAvoidBottomInset: true,
      // Mode kembali: bisa ditutup untuk lanjut menjelajah sebagai tamu.
      appBar: widget.kembaliSetelahLogin
          ? AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  tooltip: tr('Tutup', 'Close'),
                  onPressed: () => _kembali(false),
                  icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                ),
                const SizedBox(width: 4),
              ],
            )
          : null,
      body: DecoratedBox(
        decoration: latarMasuk,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(28, 28, 28, 20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Form(
                        key: formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _lapisan(_buildKepala()),
                            const SizedBox(height: 36),
                            _lapisan(_buildIsian()),
                            const SizedBox(height: 30),
                            _lapisan(_buildTombol()),
                            const SizedBox(height: 28),
                            _lapisan(_buildTautan()),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Satu kelompok tampilan di layer sendiri (RepaintBoundary).
  Widget _lapisan(List<Widget> isi) => RepaintBoundary(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: isi,
    ),
  );

  // ── Kepala: logo ringkas melayang tanpa kotak ──
  List<Widget> _buildKepala() => [
    Center(
      // Aset 981 px: decode seukuran tampilan (104 dp).
      child: Image.asset(
        'assets/images/logo.png',
        width: 104,
        cacheWidth: (104 * MediaQuery.devicePixelRatioOf(context)).ceil(),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox(
          height: 48,
          child: Icon(
            Icons.account_balance_rounded,
            size: 34,
            color: AppColors.orangeDeep,
          ),
        ),
      ),
    ),
    const SizedBox(height: 22),
    Text(
      tr('KATALOG SENI & BUDAYA', 'ARTS & CULTURE CATALOG'),
      textAlign: TextAlign.center,
      style: gayaLabelAtasMasuk,
    ),
    const SizedBox(height: 10),
    Text(
      tr('Selamat Datang', 'Welcome'),
      textAlign: TextAlign.center,
      style: gayaJudulMasuk,
    ),
    const SizedBox(height: 8),
    Text(
      widget.alasan ??
          tr(
            'Masuk untuk memesan pertunjukan sanggar dan karya tari pilihan.',
            'Sign in to book studio performances and featured dance works.',
          ),
      textAlign: TextAlign.center,
      style: gayaKeteranganMasuk,
    ),
  ];

  // ── Formulir: isian langsung di atas latar ──
  // Mengetik tidak memanggil setState: TextFormField mengelola teksnya
  // lewat controller, dan validasi hanya berjalan saat tombol Masuk.
  List<Widget> _buildIsian() => [
    const LabelIsian('Email'),
    TextFormField(
      controller: emailController,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email],
      style: gayaIsian,
      decoration: dekorasiIsian(hint: tr('nama@email.com', 'name@email.com')),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return tr(
            'Silakan isi alamat email Anda',
            'Please enter your email address',
          );
        }
        if (!value.contains('@') || !value.contains('.')) {
          return tr('Format email tidak valid', 'Invalid email format');
        }
        return null;
      },
    ),
    const SizedBox(height: 20),
    LabelIsian(
      tr('Kata Sandi', 'Password'),
      aksi: TautanJingga(
        label: tr('Lupa sandi?', 'Forgot password?'),
        ukuran: 12,
        onTap: () => Navigator.push(
          context,
          ruteRingan((_) => const LupaPasswordScreen()),
        ),
      ),
    ),
    // Tampil/sembunyikan sandi: hanya isian ini yang dibangun ulang.
    ValueListenableBuilder<bool>(
      valueListenable: _sandiTersembunyi,
      builder: (_, tersembunyi, _) => TextFormField(
        controller: passwordController,
        obscureText: tersembunyi,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.password],
        onFieldSubmitted: (_) => login(),
        style: gayaIsian,
        decoration:
            dekorasiIsian(
              hint: tr('Masukkan kata sandi', 'Enter password'),
            ).copyWith(
              suffixIcon: IconButton(
                tooltip: tersembunyi
                    ? tr('Perlihatkan kata sandi', 'Show password')
                    : tr('Sembunyikan kata sandi', 'Hide password'),
                onPressed: () => _sandiTersembunyi.value = !tersembunyi,
                icon: Icon(
                  tersembunyi
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.muted,
                  size: 20,
                ),
              ),
            ),
        validator: (value) {
          if (value == null || value.isEmpty) {
            return tr('Silakan isi kata sandi', 'Please enter your password');
          }
          return null;
        },
      ),
    ),
  ];

  // ── Tombol Masuk & Google (layer sendiri: tombol tidak
  //    dilukis ulang saat isian berubah fokus/teks) ──
  List<Widget> _buildTombol() => [
    ValueListenableBuilder<bool>(
      valueListenable: _memuatEmail,
      builder: (_, memuat, _) => TombolUtamaMasuk(
        label: tr('Masuk ke Akun', 'Sign In'),
        memuat: memuat,
        onTap: login,
      ),
    ),
    const SizedBox(height: 22),
    const Row(
      children: [
        Expanded(child: Divider(color: AppColors.greyLight, height: 1)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'atau',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(child: Divider(color: AppColors.greyLight, height: 1)),
      ],
    ),
    const SizedBox(height: 22),
    // Status memuat Google ada di dalam TombolMasukGoogle sendiri, jadi
    // ketukan Google tidak membangun ulang LoginScreen.
    ListenableBuilder(
      listenable: Listenable.merge([_memuatEmail, _menavigasi]),
      builder: (_, _) => TombolMasukGoogle(
        aktif: !_memuatEmail.value,
        memuat: _menavigasi.value,
        onBerhasil: _lanjutkanSetelahLogin,
        onGagal: _showError,
      ),
    ),
  ];

  // ── Tautan: daftar, jelajah sebagai tamu, portal pengelola ──
  List<Widget> _buildTautan() => [
    // Wrap, bukan Row: dengan ukuran teks besar (aksesibilitas) di layar
    // sempit, tautan turun ke baris berikutnya alih-alih overflow.
    Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          tr('Belum punya akun?', 'Don\'t have an account?'),
          style: const TextStyle(color: AppColors.inkSoft, fontSize: 13.5),
        ),
        const SizedBox(width: 2),
        TautanJingga(
          label: tr('Daftar sekarang', 'Sign up now'),
          ukuran: 13.5,
          onTap: _bukaDaftar,
        ),
      ],
    ),
    if (!widget.kembaliSetelahLogin) ...[
      const SizedBox(height: 14),
      Center(
        child: TextButton(
          onPressed: () => Navigator.of(
            context,
          ).pushNamedAndRemoveUntil('/home', (r) => false),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.ink,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          child: Text(
            tr('Jelajahi tanpa masuk', 'Explore without signing in'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    ],
    const SizedBox(height: 18),
    Center(
      child: TextButton(
        onPressed: _bukaDaftarPemusik,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.orangeDeep,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        child: Text(
          tr(
            'Daftar sebagai Pengelola Pemusik',
            'Register as a Musician Manager',
          ),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
    ),
    Center(
      child: TextButton(
        onPressed: _bukaPortalPengelola,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.muted,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        child: Text(
          tr('Masuk sebagai Pengelola / Admin', 'Sign in as Manager / Admin'),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    ),
  ];
}
