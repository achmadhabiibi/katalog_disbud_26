import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_ui.dart';
import '../widgets/ornamen_budaya.dart';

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
        backgroundColor: AppColors.danger,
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
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: AppColors.ink,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      extendBodyBehindAppBar: true,
      body: DecoratedBox(
        decoration: latarMasuk,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // ── Kepala: logo melayang tanpa kotak ──
                          Center(
                            child: Image.asset(
                              'assets/images/logo.png',
                              width: 150,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const SizedBox(
                                height: 60,
                                child: Icon(
                                  Icons.account_balance_rounded,
                                  size: 40,
                                  color: AppColors.orangeDeep,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 26),
                          const Center(child: GarisOrnamen(lebar: 112)),
                          const SizedBox(height: 22),
                          const Text(
                            'PORTAL PENGELOLA',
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
                            'Masuk ke Panel',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Khusus admin Dinas dan pengelola sanggar mitra '
                            'untuk mengelola katalog, jadwal, dan pesanan.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.55,
                              color: AppColors.inkSoft,
                            ),
                          ),

                          const SizedBox(height: 40),

                          // ── Formulir: langsung di atas latar ──
                          const LabelIsian('Email'),
                          TextField(
                            controller: emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.email],
                            style: gayaIsian,
                            decoration: dekorasiIsian(hint: 'nama@email.com'),
                          ),
                          const SizedBox(height: 20),
                          const LabelIsian('Kata Sandi'),
                          TextField(
                            controller: passwordController,
                            obscureText: obscurePassword,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            onSubmitted: (_) => loginAdmin(),
                            style: gayaIsian,
                            decoration:
                                dekorasiIsian(
                                  hint: 'Masukkan kata sandi',
                                ).copyWith(
                                  suffixIcon: IconButton(
                                    tooltip: obscurePassword
                                        ? 'Perlihatkan kata sandi'
                                        : 'Sembunyikan kata sandi',
                                    onPressed: () => setState(
                                      () => obscurePassword = !obscurePassword,
                                    ),
                                    icon: Icon(
                                      obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      color: AppColors.muted,
                                      size: 20,
                                    ),
                                  ),
                                ),
                          ),

                          const SizedBox(height: 32),
                          TombolGradasi(
                            label: 'Masuk',
                            memuat: loading,
                            onTap: loginAdmin,
                          ),
                          const SizedBox(height: 18),
                          Center(
                            child: TextButton(
                              onPressed: () => Navigator.pop(context),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.orangeDeep,
                              ),
                              child: const Text(
                                'Kembali ke halaman masuk pengguna',
                                style: TextStyle(
                                  fontSize: 13,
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
              const PitaGigiBalang(opasitas: 0.22),
            ],
          ),
        ),
      ),
    );
  }
}
