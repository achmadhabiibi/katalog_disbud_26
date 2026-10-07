import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/form_kode_otp.dart';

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
        return 'Lemah';
      case 2:
        return 'Cukup';
      case 3:
        return 'Kuat';
      default:
        return 'Sangat kuat';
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
                const Expanded(
                  child: Text(
                    'Password Diperbarui',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                ),
              ],
            ),
            content: const Text(
              'Password kamu berhasil diperbarui. Silakan login '
              'kembali menggunakan password baru.',
              style: TextStyle(height: 1.5),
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
                child: const Text('Masuk Sekarang'),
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

      _showError(pesanGagalAuth(e, umum: 'Gagal mengubah password.'));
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
                // =================================================
                // ICON BADGE
                // =================================================
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: const Icon(
                    Icons.password_rounded,
                    size: 24,
                    color: orange,
                  ),
                ),

                const SizedBox(height: 22),

                const Text(
                  'Buat Password Baru',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: ink,
                    letterSpacing: -0.4,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'Pastikan password barumu berbeda dari password '
                  'sebelumnya dan tidak dipakai di layanan lain.',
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
                  'Password baru',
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
                        'Minimal 6 karakter',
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
                      return 'Password wajib diisi';
                    }

                    if (value.length < 6) {
                      return 'Minimal 6 karakter';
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
                  'Konfirmasi password',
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
                        'Masukkan kembali password',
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
                      return 'Konfirmasi password wajib diisi';
                    }

                    if (value != passwordController.text) {
                      return 'Password tidak sama';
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
                        'Setelah diperbarui, kamu perlu login ulang. '
                        'Gunakan kombinasi huruf besar, kecil, dan '
                        'angka untuk keamanan lebih baik.',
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
                        : const Text(
                            'Simpan Password Baru',
                            style: TextStyle(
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
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: const Icon(
                  Icons.mark_email_read_outlined,
                  size: 24,
                  color: orange,
                ),
              ),

              const SizedBox(height: 22),

              const Text(
                'Masukkan Kode',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: ink,
                  letterSpacing: -0.4,
                ),
              ),

              const SizedBox(height: 8),

              Text.rich(
                TextSpan(
                  text:
                      'Masukkan ${FormKodeOtp.panjang} digit kode reset '
                      'password yang kami kirim ke ',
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
                labelTombol: 'Lanjutkan',
                onVerifikasi: _verifikasiKode,
                onKirimUlang: () =>
                    _authService.sendPasswordResetEmail(email: email),
                pesanTerkirim: 'Kode baru telah dikirim ke $email.',
              ),

              const SizedBox(height: 22),

              Text(
                'Tidak menerima email? Periksa folder spam atau promosi.',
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
                child: const Text(
                  'Salah email? Ubah alamat email',
                  style: TextStyle(color: orange, fontWeight: FontWeight.w700),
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
