import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import 'register_screen.dart';
import 'lupa_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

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

  // Dipakai supaya navigasi setelah login Google (via redirect
  // browser) tidak dobel dijalankan.
  bool _sudahNavigasiDariAuthState = false;
  StreamSubscription<AuthState>? _authStateSub;

  @override
  void initState() {
    super.initState();

    // ---------------------------------------------------------
    // DENGARKAN PERUBAHAN SESI (KHUSUS UNTUK LOGIN GOOGLE)
    // ---------------------------------------------------------
    //
    // loginWithGoogle() cuma MEMBUKA browser lalu langsung
    // selesai -- proses login sebenarnya baru rampung saat
    // browser redirect balik ke app lewat deep link
    // (katalogdisbud://login-callback). Supabase akan otomatis
    // menangkap redirect itu dan memunculkan event "signedIn" di
    // sini. Tanpa listener ini, sesi sudah berhasil dibuat tapi
    // pengguna tetap "terjebak" di layar login karena tidak ada
    // yang mengarahkannya ke halaman berikutnya.
    // ---------------------------------------------------------
    _authStateSub = Supabase.instance.client.auth.onAuthStateChange.listen((
      data,
    ) {
      if (data.event == AuthChangeEvent.signedIn) {
        _lanjutkanSetelahLogin();
      }
    });
  }

  // =========================================================
  // NAVIGASI SETELAH LOGIN BERHASIL (DIPAKAI BERSAMA)
  // =========================================================

  Future<void> _lanjutkanSetelahLogin() async {
    if (_sudahNavigasiDariAuthState || !mounted) return;

    _sudahNavigasiDariAuthState = true;

    try {
      final isAdmin = await _authService.isAdmin();

      if (!mounted) return;

      if (isAdmin) {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil('/admin', (route) => false);
      } else {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil('/home', (route) => false);
      }
    } catch (_) {
      // Kalau gagal cek role, tetap arahkan ke halaman utama
      // supaya pengguna tidak terjebak di layar login.
      if (!mounted) return;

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
  // LOGIN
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
      // -------------------------------------------------------
      // LOGIN KE SUPABASE
      // -------------------------------------------------------
      //
      // Admin maupun user biasa tetap login menggunakan
      // Supabase.
      //
      await _authService.login(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      if (!mounted) return;

      // -------------------------------------------------------
      // NAVIGASI
      // -------------------------------------------------------
      //
      // Dipakai bersama dengan listener onAuthStateChange supaya
      // tidak ada 2 kode berbeda yang sama-sama mencoba
      // menavigasi (yang bisa menyebabkan halaman terbuka dobel).
      // -------------------------------------------------------

      await _lanjutkanSetelahLogin();
    } on AuthException catch (e) {
      if (!mounted) return;

      String message = e.message;

      final lowerMessage = message.toLowerCase();

      if (lowerMessage.contains('email not confirmed')) {
        message =
            'Email belum diverifikasi. Silakan cek email terlebih dahulu.';
      } else if (lowerMessage.contains('invalid login credentials')) {
        message = 'Email atau password salah.';
      } else if (lowerMessage.contains('invalid login')) {
        message = 'Email atau password salah.';
      }

      _showError(message);
    } catch (e) {
      if (!mounted) return;

      _showError('Terjadi kesalahan saat login. Silakan coba lagi.');
    } finally {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });
    }
  }

  // =========================================================
  // LOGIN GOOGLE
  // =========================================================

  Future<void> loginGoogle() async {
    if (isGoogleLoading) {
      return;
    }

    setState(() {
      isGoogleLoading = true;
    });

    try {
      await _authService.loginWithGoogle();

      // OAuth akan membuka browser eksternal. Setelah pengguna
      // berhasil login di Google dan browser redirect balik ke
      // app, listener onAuthStateChange di initState() yang akan
      // mengambil alih navigasi (lihat _lanjutkanSetelahLogin()).
    } on AuthException catch (e) {
      if (!mounted) return;

      _showError(e.message);
    } catch (e) {
      if (!mounted) return;

      _showError('Login Google gagal. Periksa koneksi dan konfigurasi Google.');
    } finally {
      if (!mounted) return;

      setState(() {
        isGoogleLoading = false;
      });
    }
  }

  // =========================================================
  // ERROR
  // =========================================================

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    const orange = Color(0xFFFF7A00);
    const background = Color(0xFFFFFAF4);

    return Scaffold(
      backgroundColor: background,

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),

          child: Form(
            key: formKey,

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                // =====================================================
                // HEADER
                // =====================================================
                Center(
                  child: Container(
                    width: 82,
                    height: 82,

                    decoration: BoxDecoration(
                      color: orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(24),
                    ),

                    child: const Icon(
                      Icons.palette_rounded,
                      size: 44,
                      color: orange,
                    ),
                  ),
                ),

                const SizedBox(height: 25),

                const Center(
                  child: Text(
                    'Selamat Datang',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                  ),
                ),

                const SizedBox(height: 8),

                Center(
                  child: Text(
                    'Masuk untuk menjelajahi katalog budaya',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                  ),
                ),

                const SizedBox(height: 28),

                // =====================================================
                // EMAIL
                // =====================================================
                const Text(
                  'Email',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),

                const SizedBox(height: 8),

                TextFormField(
                  controller: emailController,

                  keyboardType: TextInputType.emailAddress,

                  textInputAction: TextInputAction.next,

                  decoration: _inputDecoration(
                    hint: 'Masukkan email',
                    icon: Icons.email_outlined,
                  ),

                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Email wajib diisi';
                    }

                    if (!value.contains('@')) {
                      return 'Format email tidak valid';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 18),

                // =====================================================
                // PASSWORD
                // =====================================================
                const Text(
                  'Password',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),

                const SizedBox(height: 8),

                TextFormField(
                  controller: passwordController,

                  obscureText: obscurePassword,

                  textInputAction: TextInputAction.done,

                  onFieldSubmitted: (_) => login(),

                  decoration:
                      _inputDecoration(
                        hint: 'Masukkan password',
                        icon: Icons.lock_outline,
                      ).copyWith(
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              obscurePassword = !obscurePassword;
                            });
                          },

                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),

                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Password wajib diisi';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 8),

                // =====================================================
                // LUPA PASSWORD
                // =====================================================
                Align(
                  alignment: Alignment.centerRight,

                  child: TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LupaPasswordScreen(),
                        ),
                      );
                    },

                    child: const Text(
                      'Lupa password?',
                      style: TextStyle(
                        color: orange,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // =====================================================
                // LOGIN BUTTON
                // =====================================================
                SizedBox(
                  width: double.infinity,
                  height: 54,

                  child: ElevatedButton(
                    onPressed: isLoading ? null : login,

                    style: ElevatedButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: Colors.white,
                      elevation: 0,

                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),

                    child: isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,

                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Text(
                            'Masuk',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 22),

                // =====================================================
                // ATAU
                // =====================================================
                Row(
                  children: [
                    Expanded(child: Divider(color: Colors.grey.shade300)),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 15),

                      child: Text(
                        'atau',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ),

                    Expanded(child: Divider(color: Colors.grey.shade300)),
                  ],
                ),

                const SizedBox(height: 22),

                // =====================================================
                // GOOGLE
                // =====================================================
                SizedBox(
                  width: double.infinity,
                  height: 54,

                  child: OutlinedButton(
                    onPressed: isGoogleLoading ? null : loginGoogle,

                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black87,
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),

                    child: isGoogleLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,

                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,

                            children: [
                              Container(
                                width: 24,
                                height: 24,

                                alignment: Alignment.center,

                                child: const Text(
                                  'G',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),

                              const SizedBox(width: 10),

                              const Text(
                                'Masuk dengan Google',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                  ),
                ),

                const SizedBox(height: 30),

                // =====================================================
                // REGISTER
                // =====================================================
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,

                  children: [
                    Text(
                      'Belum punya akun?',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),

                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const RegisterScreen(),
                          ),
                        );
                      },

                      child: const Text(
                        'Daftar',
                        style: TextStyle(
                          color: orange,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // INPUT DECORATION
  // =========================================================

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,

      prefixIcon: Icon(icon),

      filled: true,
      fillColor: Colors.white,

      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFFF7A00), width: 2),
      ),
    );
  }
}
