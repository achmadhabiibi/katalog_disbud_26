import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/rute_ringan.dart';
import 'verify_email_screen.dart';
import '../l10n/localized_text.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.onDaftarPemusik});

  /// Dari LoginScreen: buka pendaftaran pengelola pemusik (LoginScreen
  /// yang mengatur navigasinya). null = pilihan itu tidak ditampilkan.
  final VoidCallback? onDaftarPemusik;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final AuthService _authService = AuthService();

  final formKey = GlobalKey<FormState>();

  final namaController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();

  // Status kecil yang berubah saat dipakai (memuat, tampil/sembunyikan
  // sandi) memakai ValueNotifier, sama seperti layar login: hanya tombol
  // atau isian yang bersangkutan yang dibangun ulang, bukan seluruh form.
  final _memuat = ValueNotifier<bool>(false);
  final _sandiTersembunyi = ValueNotifier<bool>(true);
  final _konfirmasiTersembunyi = ValueNotifier<bool>(true);

  /// Berhasil dengan sesi: tombol tetap memutar sampai LoginScreen
  /// menavigasi (lihat register()).
  bool _tungguNavigasi = false;
  Timer? _cadanganNavigasi;

  @override
  void dispose() {
    _cadanganNavigasi?.cancel();
    namaController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmController.dispose();
    _memuat.dispose();
    _sandiTersembunyi.dispose();
    _konfirmasiTersembunyi.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------
  // Validasi (dijalankan Form saat "Daftar" ditekan, bukan per ketikan)
  // ---------------------------------------------------------

  static String? _validasiNama(String? value) {
    if (value == null || value.trim().isEmpty) {
      return tr('Nama wajib diisi', 'Name is required');
    }
    return null;
  }

  static String? _validasiEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return tr('Email wajib diisi', 'Email is required');
    }
    if (!value.contains('@')) {
      return tr('Format email tidak valid', 'Invalid email format');
    }
    return null;
  }

  static String? _validasiSandi(String? value) {
    if (value == null || value.isEmpty) {
      return tr('Password wajib diisi', 'Password is required');
    }
    if (value.length < 6) {
      return tr('Minimal 6 karakter', 'At least 6 characters');
    }
    return null;
  }

  String? _validasiKonfirmasi(String? value) {
    if (value == null || value.isEmpty) {
      return tr(
        'Konfirmasi password wajib diisi',
        'Password confirmation is required',
      );
    }
    if (value != passwordController.text) {
      return tr('Password tidak sama', 'Passwords do not match');
    }
    return null;
  }

  Future<void> register() async {
    if (_memuat.value || !formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    _memuat.value = true;

    try {
      final response = await _authService.register(
        email: emailController.text,
        password: passwordController.text,
        nama: namaController.text,
      );

      if (!mounted) return;

      // =========================================================
      // SESI ADA & EMAIL TERVERIFIKASI ('Confirm email' nonaktif)
      // =========================================================

      if (!perluVerifikasiEmail(response)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Pendaftaran berhasil. Selamat datang!',
                'Registration successful. Welcome!',
              ),
            ),
            backgroundColor: Colors.green,
          ),
        );

        // Sesi baru memicu signedIn; LoginScreen di bawah layar ini yang
        // bernavigasi (sekali, ke beranda/dashboard atau kembali ke
        // halaman asal) dan ikut menutup layar ini. Bila layar ini juga
        // pop sendiri, terjadi dua transisi beruntun dengan beranda
        // dibangun ulang di tengahnya — sumber jank setelah mendaftar.
        // Tombol tetap memutar sampai navigasi itu terjadi.
        _tungguNavigasi = true;
        _cadanganNavigasi = Timer(const Duration(seconds: 8), () {
          // Cadangan bila tidak ada yang bernavigasi (mis. jaringan
          // putus saat menentukan rute): jangan biarkan layar menggantung.
          if (mounted) Navigator.pop(context);
        });
        return;
      }

      // =========================================================
      // BELUM TERVERIFIKASI: 'Confirm email' aktif
      //
      // Belum ada sesi (AuthService.register menghapus sesi untuk email
      // yang belum terverifikasi), jadi pengguna belum masuk. Email
      // berisi kode 6 digit. Layar verifikasi dibuka di atas layar ini
      // (tombol kembali = ubah email); setelah kode benar, LoginScreen
      // di bawah yang bernavigasi dan menutup keduanya.
      // =========================================================

      await Navigator.push(
        context,
        ruteRingan(
          (_) => VerifyEmailScreen(email: emailController.text.trim()),
        ),
      );
    } catch (e) {
      debugPrint('[Daftar] Gagal: $e');
      if (!mounted) return;

      _showError(
        pesanGagalAuth(
          e,
          umum: tr(
            'Pendaftaran gagal. Silakan coba lagi.',
            'Registration failed. Please try again.',
          ),
        ),
      );
    } finally {
      if (mounted && !_tungguNavigasi) _memuat.value = false;
    }
  }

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

  @override
  Widget build(BuildContext context) {
    const orange = Color(0xFFFF7A00);
    const background = Color(0xFFFFFAF4);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        title: Text(
          tr('Buat Akun', 'Create Account'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Daftar akun baru', 'Create a new account'),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  tr(
                    'Buat akun untuk melakukan pemesanan '
                        'dan menikmati fitur katalog budaya.',
                    'Create an account to make bookings and enjoy the culture catalog features.',
                  ),
                  style: TextStyle(color: Colors.grey.shade600, height: 1.5),
                ),

                const SizedBox(height: 30),

                _Label(tr('Nama', 'Name')),

                TextFormField(
                  controller: namaController,
                  textInputAction: TextInputAction.next,
                  decoration: _decoration(
                    tr('Masukkan nama lengkap', 'Enter full name'),
                    Icons.person_outline,
                  ),
                  validator: _validasiNama,
                ),

                const SizedBox(height: 16),

                const _Label('Email'),

                TextFormField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: _decoration(
                    tr('Masukkan email', 'Enter email'),
                    Icons.email_outlined,
                  ),
                  validator: _validasiEmail,
                ),

                const SizedBox(height: 16),

                const _Label('Password'),

                _IsianSandi(
                  controller: passwordController,
                  tersembunyi: _sandiTersembunyi,
                  decoration: _decoration(
                    tr('Minimal 6 karakter', 'At least 6 characters'),
                    Icons.lock_outline,
                  ),
                  validator: _validasiSandi,
                ),

                const SizedBox(height: 16),

                _Label(tr('Konfirmasi Password', 'Confirm Password')),

                _IsianSandi(
                  controller: confirmController,
                  tersembunyi: _konfirmasiTersembunyi,
                  decoration: _decoration(
                    tr('Masukkan kembali password', 'Re-enter password'),
                    Icons.lock_reset_outlined,
                  ),
                  validator: _validasiKonfirmasi,
                ),

                const SizedBox(height: 30),

                // Hanya tombol ini yang dibangun ulang saat mulai/selesai
                // memuat; RepaintBoundary memisahkan lapisan spinner yang
                // beranimasi dari form di sekitarnya.
                RepaintBoundary(
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _memuat,
                      builder: (context, memuat, _) => ElevatedButton(
                        onPressed: memuat ? null : register,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: orange,
                          foregroundColor: Colors.white,
                          // Saat memuat tetap oranye (bukan abu-abu nonaktif).
                          disabledBackgroundColor: orange,
                          disabledForegroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: memuat
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Text(
                                tr('Daftar', 'Sign Up'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    child: Text(
                      tr(
                        'Sudah punya akun? Masuk',
                        'Already have an account? Sign in',
                      ),
                      style: const TextStyle(
                        color: orange,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),

                if (widget.onDaftarPemusik case final daftarPemusik?)
                  Center(
                    child: TextButton(
                      onPressed: daftarPemusik,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.grey.shade700,
                      ),
                      child: Text(
                        tr(
                          'Pengelola pemusik? Daftarkan profil pemusik',
                          'Musician manager? Register a musician profile',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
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
    );
  }

  InputDecoration _decoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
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

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

/// Isian sandi dengan tombol tampil/sembunyikan. Hanya isian ini yang
/// dibangun ulang saat tombol mata ditekan.
class _IsianSandi extends StatelessWidget {
  const _IsianSandi({
    required this.controller,
    required this.tersembunyi,
    required this.decoration,
    required this.validator,
  });

  final TextEditingController controller;
  final ValueNotifier<bool> tersembunyi;
  final InputDecoration decoration;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: tersembunyi,
      builder: (context, sembunyi, _) => TextFormField(
        controller: controller,
        obscureText: sembunyi,
        decoration: decoration.copyWith(
          suffixIcon: IconButton(
            tooltip: sembunyi
                ? tr('Tampilkan password', 'Show password')
                : tr('Sembunyikan password', 'Hide password'),
            onPressed: () => tersembunyi.value = !sembunyi,
            icon: Icon(
              sembunyi
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
        validator: validator,
      ),
    );
  }
}
