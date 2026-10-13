import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/form_kode_otp.dart';
import '../l10n/localized_text.dart';

// ============================================================
// RESET PASSWORD (KODE OTP DI APLIKASI)
// ============================================================
//
// Dibuka LupaPasswordScreen dengan [ResetPasswordScreen.email]:
//   1. kode 6 digit dari email -> verifyOTP(type: recovery), yang
//      membuat sesi pemulihan (event passwordRecovery, bukan signedIn,
//      jadi LoginScreen tidak bernavigasi);
//   2. password baru -> updateUser, lalu keluar dan kembali ke login.
// Keluar dari layar sebelum password tersimpan juga mengakhiri sesi
// pemulihan, jadi pengguna tidak tertinggal setengah masuk.
//
// Tanpa email (tautan reset lama / template masih berisi tautan):
// main.dart membuka layar ini langsung di langkah 2.
// ============================================================

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.email, this.authService});

  /// Diisi: mulai dari kode OTP. null: sesi pemulihan sudah ada.
  final String? email;

  /// Untuk pengujian; bawaannya [AuthService].
  final AuthService? authService;

  static int _terbuka = 0;

  /// True selama layar ini terbuka. main.dart memakainya agar event
  /// passwordRecovery dari verifikasi kode tidak membuka layar kedua.
  static bool get sedangTerbuka => _terbuka > 0;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  late final AuthService _authService = widget.authService ?? AuthService();

  final formKey = GlobalKey<FormState>();

  final passwordController = TextEditingController();
  final confirmController = TextEditingController();

  bool isLoading = false;
  bool obscurePassword = true;
  bool obscureConfirm = true;

  bool get _lewatKode => widget.email != null;

  /// Langkah 2 (password baru) aktif.
  late bool _kodeTerverifikasi = !_lewatKode;

  bool _tersimpan = false;

  @override
  void initState() {
    super.initState();
    ResetPasswordScreen._terbuka++;
  }

  @override
  void dispose() {
    ResetPasswordScreen._terbuka--;
    // Sesi pemulihan dari kode, tetapi password baru tidak disimpan.
    if (_lewatKode && _kodeTerverifikasi && !_tersimpan) {
      unawaited(_keluar());
    }
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  Future<void> _keluar() async {
    try {
      await _authService.logout();
    } catch (e) {
      debugPrint('[ResetSandi] Gagal keluar: $e');
    }
  }

  // =========================================================
  // LANGKAH 1: KODE OTP
  // =========================================================

  Future<void> _verifikasiKode(String kode) async {
    await _authService.verifikasiPemulihan(email: widget.email!, kode: kode);
    if (mounted) setState(() => _kodeTerverifikasi = true);
  }

  // =========================================================
  // KEKUATAN PASSWORD (indikator sederhana, tanpa dependency)
  // =========================================================

  int get _passwordScore {
    final value = passwordController.text;

    if (value.isEmpty) return 0;

    var score = 0;

    if (value.length >= 6) score++;
    if (value.length >= 10) score++;
    if (RegExp(r'[0-9]').hasMatch(value)) score++;
    if (RegExp(r'[A-Z]').hasMatch(value) && RegExp(r'[a-z]').hasMatch(value)) {
      score++;
    }

    return score.clamp(0, 4);
  }

  String get _passwordLabel {
    switch (_passwordScore) {
      case 0:
      case 1:
        return tr('Lemah', 'Weak');
      case 2:
        return tr('Cukup', 'Fair');
      case 3:
        return tr('Kuat', 'Strong');
      default:
        return tr('Sangat kuat', 'Very strong');
    }
  }

  Color get _passwordColor {
    switch (_passwordScore) {
      case 0:
      case 1:
        return const Color(0xFFE04B4B);
      case 2:
        return const Color(0xFFE0A030);
      case 3:
        return const Color(0xFF3FA34D);
      default:
        return const Color(0xFF2E7D32);
    }
  }

  // =========================================================
  // UPDATE PASSWORD
  // =========================================================

  Future<void> updatePassword() async {
    if (!formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      isLoading = true;
    });

    try {
      await _authService.updatePassword(password: passwordController.text);
      _tersimpan = true;

      // Sesi pemulihan diakhiri: masuk lagi dengan password baru, sesuai
      // pesan di dialog.
      await _keluar();

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E7D32).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Color(0xFF2E7D32),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('Password Diperbarui', 'Password Updated'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              tr(
                'Password kamu berhasil diperbarui. Silakan login '
                    'kembali menggunakan password baru.',
                'Your password has been updated. Please sign in again with your new password.',
              ),
              style: const TextStyle(height: 1.5),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF7A00),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: Text(tr('Masuk Sekarang', 'Sign In Now')),
              ),
            ],
          );
        },
      );

      if (!mounted) return;

      if (_lewatKode) {
        // Kembali ke LupaPasswordScreen, yang ikut menutup diri ke login.
        Navigator.pop(context, true);
      } else {
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } catch (e) {
      debugPrint('[ResetSandi] Gagal: $e');
      if (!mounted) return;

      _showError(
        pesanGagalAuth(
          e,
          umum: tr('Gagal mengubah password.', 'Failed to change password.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  void _showError(String message) {
    if (!mounted) return;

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
    const ink = Color(0xFF1C1C1C);

    if (!_kodeTerverifikasi) return _langkahKode();

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(backgroundColor: background, elevation: 0),
      body: SafeArea(
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Buat Password Baru', 'Create New Password'),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: ink,
                    letterSpacing: -0.4,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  tr(
                    'Pastikan password barumu berbeda dari password '
                        'sebelumnya dan tidak dipakai di layanan lain.',
                    'Make sure your new password is different from your previous one and not used on other services.',
                  ),
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 32),

                // =================================================
                // PASSWORD BARU
                // =================================================
                Text(
                  tr('Password baru', 'New password'),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.grey.shade800,
                  ),
                ),

                const SizedBox(height: 8),

                TextFormField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  decoration:
                      _decoration(
                        tr('Minimal 6 karakter', 'At least 6 characters'),
                        Icons.lock_outline_rounded,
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
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return tr('Password wajib diisi', 'Password is required');
                    }

                    if (value.length < 6) {
                      return tr('Minimal 6 karakter', 'At least 6 characters');
                    }

                    return null;
                  },
                ),

                // =================================================
                // INDIKATOR KEKUATAN
                // =================================================
                // Hanya indikator ini yang dibangun ulang tiap ketikan,
                // bukan seluruh layar.
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: passwordController,
                  builder: (context, nilai, _) {
                    if (nilai.text.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: _passwordScore / 4,
                                minHeight: 5,
                                backgroundColor: Colors.grey.shade200,
                                valueColor: AlwaysStoppedAnimation(
                                  _passwordColor,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _passwordLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _passwordColor,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 18),

                // =================================================
                // KONFIRMASI PASSWORD
                // =================================================
                Text(
                  tr('Konfirmasi password', 'Confirm password'),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.grey.shade800,
                  ),
                ),

                const SizedBox(height: 8),

                TextFormField(
                  controller: confirmController,
                  obscureText: obscureConfirm,
                  decoration:
                      _decoration(
                        tr('Masukkan kembali password', 'Re-enter password'),
                        Icons.lock_reset_rounded,
                      ).copyWith(
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              obscureConfirm = !obscureConfirm;
                            });
                          },
                          icon: Icon(
                            obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return tr(
                        'Konfirmasi password wajib diisi',
                        'Password confirmation is required',
                      );
                    }

                    if (value != passwordController.text) {
                      return tr(
                        'Password tidak sama',
                        'Passwords do not match',
                      );
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 12),

                // =================================================
                // MICROCOPY KEAMANAN
                // =================================================
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 15,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tr(
                          'Setelah diperbarui, kamu perlu login ulang. '
                              'Gunakan kombinasi huruf besar, kecil, dan '
                              'angka untuk keamanan lebih baik.',
                          'After updating, you will need to sign in again. Use a mix of uppercase, lowercase and numbers for better security.',
                        ),
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 11.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 26),

                // =================================================
                // BUTTON
                // =================================================
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : updatePassword,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: orange.withValues(alpha: 0.45),
                      disabledForegroundColor: Colors.white,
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
                        : Text(
                            tr('Simpan Password Baru', 'Save New Password'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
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

  Widget _langkahKode() {
    const orange = Color(0xFFFF7A00);
    const background = Color(0xFFFFFAF4);
    const ink = Color(0xFF1C1C1C);
    final email = widget.email!;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(backgroundColor: background, elevation: 0),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Masukkan Kode', 'Enter Code'),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: ink,
                  letterSpacing: -0.4,
                ),
              ),

              const SizedBox(height: 8),

              Text.rich(
                TextSpan(
                  text: tr(
                    'Masukkan ${FormKodeOtp.panjang} digit kode reset '
                        'password yang kami kirim ke ',
                    'Enter the ${FormKodeOtp.panjang}-digit password reset code we sent to ',
                  ),
                  children: [
                    TextSpan(
                      text: email,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ],
                ),
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 30),

              FormKodeOtp(
                labelTombol: tr('Lanjutkan', 'Continue'),
                onVerifikasi: _verifikasiKode,
                onKirimUlang: () =>
                    _authService.sendPasswordResetEmail(email: email),
                pesanTerkirim: tr(
                  'Kode baru telah dikirim ke $email.',
                  'A new code has been sent to $email.',
                ),
              ),

              const SizedBox(height: 22),

              Text(
                tr(
                  'Tidak menerima email? Periksa folder spam atau promosi.',
                  'Didn\'t receive the email? Check your spam or promotions folder.',
                ),
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 4),

              TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(
                  tr(
                    'Salah email? Ubah alamat email',
                    'Wrong email? Change email address',
                  ),
                  style: const TextStyle(
                    color: orange,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String hint, IconData icon) {
    const orange = Color(0xFFFF7A00);

    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey.shade400),
      prefixIcon: Icon(icon, size: 20, color: Colors.grey.shade500),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: orange, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red, width: 1.6),
      ),
    );
  }
}
