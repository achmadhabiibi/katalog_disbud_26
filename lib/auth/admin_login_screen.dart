import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../services/auth_service.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  final authService = AuthService();

  bool loading = false;
  bool obscurePassword = true;

  // Palet Warna Mewah, Natural, & Bersih
  static const Color _bgCanvas = Color(0xFFFAF8F5);
  static const Color _cardBg = Color(0xFFFFFFFF);
  static const Color _textMain = Color(0xFF1E1B18);
  static const Color _textMuted = Color(0xFF6E6862);
  static const Color _accentCognac = Color(0xFFB85D19);
  static const Color _btnDark = Color(0xFF201D1A);
  static const Color _borderHairline = Color(0xFFE8E2D9);

  Future<void> loginAdmin() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      showMessage('Email dan kata sandi wajib diisi');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      loading = true;
    });

    try {
      await authService.login(email: email, password: password);

      // Portal ini untuk admin Dinas dan pengelola sanggar mitra;
      // akun pelanggan biasa ditolak.
      if (await authService.isAdmin()) {
        debugPrint('[PortalPengelola] Admin -> /admin');
        if (!mounted) return;
        Navigator.of(context).pushNamedAndRemoveUntil('/admin', (r) => false);
        return;
      }

      final cek = await authService.cekPengelolaSanggar();

      if (cek.sanggar == null) {
        debugPrint('[PortalPengelola] Ditolak: ${cek.alasan}');
        await authService.logout();
        showMessage(
          kDebugMode
              ? 'Akun ini tidak memiliki akses pengelola. ${cek.alasan}'
              : 'Akun ini tidak memiliki akses pengelola.',
        );
        return;
      }

      debugPrint(
        '[PortalPengelola] Pengelola ${cek.sanggar!['nama_sanggar']} '
        '-> /sanggar',
      );
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil('/sanggar', (r) => false);
    } on AuthException catch (e) {
      debugPrint('[PortalPengelola] AuthException: ${e.message}');
      final pesan = e.message.toLowerCase();
      showMessage(
        pesan.contains('invalid login')
            ? 'Email atau kata sandi tidak sesuai.'
            : pesan.contains('email not confirmed')
            ? 'Email akun belum dikonfirmasi di Supabase.'
            : 'Gagal masuk: ${e.message}',
      );
    } catch (e, st) {
      debugPrint('[PortalPengelola] Error: $e\n$st');
      showMessage('Gagal masuk: ${e.toString()}');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        backgroundColor: const Color(0xFF991B1B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgCanvas,
      appBar: AppBar(
        backgroundColor: _bgCanvas,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded, color: _textMain),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── 1. Header Institusi & Brand ──
                  Center(
                    child: Column(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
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
                          'Portal Pengelola',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: _textMain,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Akses khusus admin Dinas dan pengelola sanggar mitra untuk mengelola katalog, jadwal, dan pesanan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: _textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ── 2. Card Form Login Admin ──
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
                        const Text(
                          'Email Pengelola',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _textMain,
                          ),
                        ),
                        const SizedBox(height: 7),
                        TextField(
                          controller: emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          style: const TextStyle(
                            fontSize: 14,
                            color: _textMain,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: _inputDecoration(hint: 'nama@email.com'),
                        ),

                        const SizedBox(height: 18),

                        const Text(
                          'Kata Sandi',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _textMain,
                          ),
                        ),
                        const SizedBox(height: 7),
                        TextField(
                          controller: passwordController,
                          obscureText: obscurePassword,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => loginAdmin(),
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
                        ),

                        const SizedBox(height: 24),

                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: loading ? null : loginAdmin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _btnDark,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: loading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    'Masuk ke Panel',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  Center(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(foregroundColor: _textMuted),
                      child: const Text(
                        'Kembali ke Halaman Masuk Pengguna',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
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
    );
  }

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
    );
  }
}
