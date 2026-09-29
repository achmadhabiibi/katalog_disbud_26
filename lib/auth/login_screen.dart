import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import 'register_screen.dart';
import 'lupa_password_screen.dart';
import 'admin_login_screen.dart';

// ============================================================
// LUXURY EDITORIAL LOGIN SCREEN
// ============================================================
// Didesain simpel, mewah, elegan, human-crafted, dan mudah
// dimengerti oleh pengguna. Menggunakan logo resmi Google asli.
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

  // Palet Warna Mewah, Tenang, & Human-Crafted
  static const Color _bgCanvas = Color(0xFFFAF8F5);
  static const Color _cardBg = Color(0xFFFFFFFF);
  static const Color _textMain = Color(0xFF1E1B18);
  static const Color _textMuted = Color(0xFF6E6862);
  static const Color _accentCognac = Color(0xFFB85D19);
  static const Color _btnDark = Color(0xFF201D1A);
  static const Color _borderHairline = Color(0xFFE8E2D9);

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
        backgroundColor: const Color(0xFFBE123C),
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
      backgroundColor: _bgCanvas,
      // Mode kembali: bisa ditutup untuk lanjut menjelajah sebagai tamu.
      appBar: widget.kembaliSetelahLogin
          ? AppBar(
              backgroundColor: _bgCanvas,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => _kembali(false),
                  icon: const Icon(Icons.close_rounded, color: _textMain),
                ),
                const SizedBox(width: 4),
              ],
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── 1. Brand Identitas Resmi ──
                    Center(
                      child: Column(
                        children: [
                          Container(
                            width: 76,
                            height: 76,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _borderHairline,
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Image.asset(
                              'assets/images/logo.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.account_balance_rounded,
                                size: 36,
                                color: _btnDark,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'DINAS KEBUDAYAAN DKI JAKARTA',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: _accentCognac,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Katalog Seni & Budaya',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: _textMain,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.alasan ??
                                'Masuk untuk mengakses layanan pemesanan sanggar seni dan karya tari pilihan.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: _textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 28),

                    // ── 2. Card Form ──
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: _cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _borderHairline, width: 1),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Input Email
                          const Text(
                            'Email',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _textMain,
                            ),
                          ),
                          const SizedBox(height: 7),
                          TextFormField(
                            controller: emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            style: const TextStyle(
                              fontSize: 14,
                              color: _textMain,
                              fontWeight: FontWeight.w500,
                            ),
                            decoration: _inputDecoration(
                              hint: 'nama@email.com',
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Silakan isi alamat email Anda';
                              }
                              if (!value.contains('@') ||
                                  !value.contains('.')) {
                                return 'Format email tidak valid';
                              }
                              return null;
                            },
                          ),

                          const SizedBox(height: 18),

                          // Input Password
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Kata Sandi',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _textMain,
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const LupaPasswordScreen(),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(4),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    'Lupa sandi?',
                                    style: TextStyle(
                                      color: _accentCognac,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          TextFormField(
                            controller: passwordController,
                            obscureText: obscurePassword,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => login(),
                            style: const TextStyle(
                              fontSize: 14,
                              color: _textMain,
                              fontWeight: FontWeight.w500,
                            ),
                            decoration:
                                _inputDecoration(
                                  hint: 'Masukkan kata sandi',
                                ).copyWith(
                                  suffixIcon: IconButton(
                                    tooltip: obscurePassword
                                        ? 'Perlihatkan kata sandi'
                                        : 'Sembunyikan kata sandi',
                                    onPressed: () {
                                      setState(() {
                                        obscurePassword = !obscurePassword;
                                      });
                                    },
                                    icon: Icon(
                                      obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      color: const Color(0xFF7A7269),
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

                          const SizedBox(height: 22),

                          // Tombol Masuk Utama
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton(
                              onPressed: isLoading ? null : login,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _btnDark,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: isLoading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text(
                                      'Masuk ke Akun',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                            ),
                          ),

                          const SizedBox(height: 18),

                          // Divider Pemisah
                          Row(
                            children: [
                              const Expanded(
                                child: Divider(
                                  color: _borderHairline,
                                  height: 1,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'atau',
                                  style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const Expanded(
                                child: Divider(
                                  color: _borderHairline,
                                  height: 1,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // Tombol Google SSO Otentik
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: OutlinedButton(
                              onPressed: isGoogleLoading ? null : loginGoogle,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF3C4043),
                                side: const BorderSide(
                                  color: _borderHairline,
                                  width: 1,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: isGoogleLoading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: _textMain,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Image.asset(
                                          'assets/images/google_logo.png',
                                          width: 19,
                                          height: 19,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.g_mobiledata,
                                            size: 24,
                                            color: Color(0xFF4285F4),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        const Text(
                                          'Lanjutkan dengan Google',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF3C4043),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // ── 3. Link Daftar Akun ──
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Belum memiliki akun?',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: _bukaDaftar,
                            borderRadius: BorderRadius.circular(4),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Text(
                                'Daftar sekarang',
                                style: TextStyle(
                                  color: _accentCognac,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── 4. Jelajahi tanpa akun (hanya layar login utama) ──
                    if (!widget.kembaliSetelahLogin)
                      Center(
                        child: TextButton(
                          onPressed: () => Navigator.of(
                            context,
                          ).pushNamedAndRemoveUntil('/home', (r) => false),
                          style: TextButton.styleFrom(
                            foregroundColor: _textMain,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          child: const Text(
                            'Jelajahi tanpa masuk',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),

                    // ── 5. Akses Portal Admin Khusus Staf ──
                    Center(
                      child: TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AdminLoginScreen(),
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: _textMuted,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        child: const Text(
                          'Masuk sebagai Pengelola / Admin',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // DEKORASI INPUT FIELD BERSIH & PRESISI
  // =========================================================

  InputDecoration _inputDecoration({required String hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: Color(0xFFA1978C),
        fontSize: 13,
        fontWeight: FontWeight.w400,
      ),
      filled: true,
      fillColor: const Color(0xFFFCFAF7),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _borderHairline, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _borderHairline, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _btnDark, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.4),
      ),
    );
  }
}
