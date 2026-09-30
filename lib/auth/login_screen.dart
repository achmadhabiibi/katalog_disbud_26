import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_ui.dart';
import '../widgets/ornamen_budaya.dart';
import 'register_screen.dart';
import 'lupa_password_screen.dart';
import 'admin_login_screen.dart';

// ============================================================
// LAYAR MASUK PENGGUNA
// ============================================================
// Logo ringkas melayang di atas latar krem (tanpa kotak), isian
// langsung di atas latar, dan tombol utama bergradasi jingga.
// Komponen bersama: widgets/auth_ui.dart & widgets/ornamen_budaya.dart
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

  bool isLoading = false;
  bool isGoogleLoading = false;
  bool obscurePassword = true;

  // Dipakai supaya navigasi setelah login Google tidak dobel dijalankan
  bool _sudahNavigasiDariAuthState = false;
  StreamSubscription<AuthState>? _authStateSub;

  @override
  void initState() {
    super.initState();

    // ---------------------------------------------------------
    // DENGARKAN PERUBAHAN SESI (KHUSUS UNTUK LOGIN GOOGLE)
    // ---------------------------------------------------------
    _authStateSub = Supabase.instance.client.auth.onAuthStateChange.listen((
      data,
    ) {
      if (data.event == AuthChangeEvent.signedIn) {
        _lanjutkanSetelahLogin();
      }
    });

    if (widget.mulaiDariDaftar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _bukaDaftar();
      });
    }
  }

  void _bukaDaftar() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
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

  Future<void> _lanjutkanSetelahLogin() async {
    if (_sudahNavigasiDariAuthState || !mounted) return;

    _sudahNavigasiDariAuthState = true;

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

    setState(() {
      isLoading = true;
    });

    try {
      await _authService.login(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      if (!mounted) return;

      await _lanjutkanSetelahLogin();
    } on AuthException catch (e) {
      if (!mounted) return;

      String message = e.message;
      final lowerMessage = message.toLowerCase();

      if (lowerMessage.contains('email not confirmed')) {
        message =
            'Email belum diverifikasi. Silakan cek kotak masuk email Anda.';
      } else if (lowerMessage.contains('invalid login credentials') ||
          lowerMessage.contains('invalid login')) {
        message = 'Email atau password yang Anda masukkan tidak sesuai.';
      }

      _showError(message);
    } catch (e) {
      debugPrint('[Login] Error saat login: $e');
      if (!mounted) return;
      _showError(
        'Terjadi kesalahan saat login. Silakan coba beberapa saat lagi.',
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // =========================================================
  // LOGIN GOOGLE
  // =========================================================

  Future<void> loginGoogle() async {
    if (isGoogleLoading) return;

    setState(() {
      isGoogleLoading = true;
    });

    try {
      await _authService.loginWithGoogle();
    } on AuthException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } catch (e) {
      if (!mounted) return;
      _showError(
        'Gagal menghubungkan ke Google. Periksa koneksi internet Anda.',
      );
    } finally {
      if (mounted) {
        setState(() {
          isGoogleLoading = false;
        });
      }
    }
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
    return Scaffold(
      backgroundColor: AppColors.cream,
      extendBodyBehindAppBar: true,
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
                  tooltip: 'Tutup',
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
                            ..._buildKepala(),
                            const SizedBox(height: 36),
                            ..._buildFormulir(),
                            const SizedBox(height: 28),
                            ..._buildTautan(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const PitaGigiBalang(opasitas: 0.22),
            ],
          ),
        ),
      ),
    );
  }

  // ── Kepala: logo ringkas melayang tanpa kotak ──
  List<Widget> _buildKepala() => [
    Center(
      child: Image.asset(
        'assets/images/logo.png',
        width: 104,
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
    const Center(child: GarisOrnamen(lebar: 104)),
    const SizedBox(height: 20),
    const Text(
      'KATALOG SENI & BUDAYA',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 3,
        color: AppColors.orangeDeep,
      ),
    ),
    const SizedBox(height: 10),
    const Text(
      'Selamat Datang',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: AppColors.ink,
        letterSpacing: -0.5,
      ),
    ),
    const SizedBox(height: 8),
    Text(
      widget.alasan ??
          'Masuk untuk memesan pertunjukan sanggar dan karya tari pilihan.',
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 13.5,
        height: 1.55,
        color: AppColors.inkSoft,
      ),
    ),
  ];

  // ── Formulir: isian langsung di atas latar ──
  List<Widget> _buildFormulir() => [
    const LabelIsian('Email'),
    TextFormField(
      controller: emailController,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email],
      style: gayaIsian,
      decoration: dekorasiIsian(hint: 'nama@email.com'),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Silakan isi alamat email Anda';
        }
        if (!value.contains('@') || !value.contains('.')) {
          return 'Format email tidak valid';
        }
        return null;
      },
    ),
    const SizedBox(height: 20),
    LabelIsian(
      'Kata Sandi',
      aksi: TautanJingga(
        label: 'Lupa sandi?',
        ukuran: 12,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LupaPasswordScreen()),
        ),
      ),
    ),
    TextFormField(
      controller: passwordController,
      obscureText: obscurePassword,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.password],
      onFieldSubmitted: (_) => login(),
      style: gayaIsian,
      decoration: dekorasiIsian(hint: 'Masukkan kata sandi').copyWith(
        suffixIcon: IconButton(
          tooltip: obscurePassword
              ? 'Perlihatkan kata sandi'
              : 'Sembunyikan kata sandi',
          onPressed: () => setState(() => obscurePassword = !obscurePassword),
          icon: Icon(
            obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            color: AppColors.muted,
            size: 20,
          ),
        ),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Silakan isi kata sandi';
        }
        return null;
      },
    ),
    const SizedBox(height: 30),
    TombolGradasi(label: 'Masuk ke Akun', memuat: isLoading, onTap: login),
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
    SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: isGoogleLoading ? null : loginGoogle,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.ink,
          side: const BorderSide(color: AppColors.greyLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
        child: isGoogleLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.orange,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/images/google_logo.png',
                    width: 18,
                    height: 18,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.g_mobiledata,
                      size: 24,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Lanjutkan dengan Google',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
      ),
    ),
  ];

  // ── Tautan: daftar, jelajah sebagai tamu, portal pengelola ──
  List<Widget> _buildTautan() => [
    Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Belum punya akun?',
          style: TextStyle(color: AppColors.inkSoft, fontSize: 13.5),
        ),
        const SizedBox(width: 2),
        TautanJingga(
          label: 'Daftar sekarang',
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
          child: const Text(
            'Jelajahi tanpa masuk',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    ],
    const SizedBox(height: 18),
    Center(
      child: TextButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.muted,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        child: const Text(
          'Masuk sebagai Pengelola / Admin',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    ),
  ];
}
