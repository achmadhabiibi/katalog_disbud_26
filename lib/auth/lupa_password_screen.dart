import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/rute_ringan.dart';
import 'reset_password_screen.dart';
import '../l10n/localized_text.dart';

// ============================================================
// LUPA PASSWORD
// ============================================================
//
// Minta kode 6 digit ke email, lalu ResetPasswordScreen (kode ->
// password baru) dibuka di aplikasi, tanpa tautan web. Kirim ulang kode
// ada di layar kode; kembali ke sini untuk mengganti email.
// ============================================================

class LupaPasswordScreen extends StatefulWidget {
  const LupaPasswordScreen({super.key, this.authService});

  /// Untuk pengujian; bawaannya [AuthService].
  final AuthService? authService;

  @override
  State<LupaPasswordScreen> createState() => _LupaPasswordScreenState();
}

class _LupaPasswordScreenState extends State<LupaPasswordScreen> {
  late final AuthService _authService = widget.authService ?? AuthService();

  final emailController = TextEditingController();

  final formKey = GlobalKey<FormState>();

  bool isLoading = false;

  @override
  void dispose() {
    emailController.dispose();
    super.dispose();
  }

  // =========================================================
  // KIRIM KODE RESET PASSWORD
  // =========================================================

  Future<void> sendResetEmail() async {
    if (isLoading || !formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      isLoading = true;
    });

    final email = emailController.text.trim();

    try {
      await _authService.sendPasswordResetEmail(email: email);
    } catch (e) {
      debugPrint('[LupaSandi] Gagal: $e');
      if (!mounted) return;
      setState(() => isLoading = false);
      _showError(
        pesanGagalAuth(
          e,
          umum: tr(
            'Gagal mengirim kode reset password.',
            'Failed to send the password reset code.',
          ),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => isLoading = false);

    final berhasil = await Navigator.push<bool>(
      context,
      ruteRingan(
        (_) => ResetPasswordScreen(email: email, authService: _authService),
      ),
    );

    // Password baru tersimpan: kembali ke layar login.
    if (berhasil == true && mounted) Navigator.pop(context);
  }

  // =========================================================
  // ERROR
  // =========================================================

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

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
      ),

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 30),
          child: Form(
            key: formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Reset Password',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: ink,
                    letterSpacing: -0.4,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  tr(
                    'Masukkan email akun kamu. Kami akan mengirimkan '
                        'kode 6 digit untuk membuat password baru.',
                    'Enter your account email. We will send a 6-digit code to create a new password.',
                  ),
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 32),

                // =====================================================
                // EMAIL
                // =====================================================
                Text(
                  'Email',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.grey.shade800,
                  ),
                ),

                const SizedBox(height: 8),

                TextFormField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => sendResetEmail(),
                  decoration: _inputDecoration(
                    hint: tr('nama@email.com', 'name@email.com'),
                    icon: Icons.mail_outline_rounded,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return tr('Email wajib diisi', 'Email is required');
                    }

                    if (!value.contains('@')) {
                      return tr(
                        'Format email tidak valid',
                        'Invalid email format',
                      );
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 12),

                // =====================================================
                // MICROCOPY KEAMANAN
                // =====================================================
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
                          'Kode hanya bisa dipakai sekali dan berlaku '
                              'terbatas. Jangan berikan kode ini kepada siapa '
                              'pun; kami tidak pernah memintanya.',
                          'The code can only be used once and is valid for a limited time. Do not share this code with anyone; we will never ask for it.',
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

                const SizedBox(height: 24),

                // =====================================================
                // BUTTON
                // =====================================================
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : sendResetEmail,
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
                            tr('Kirim Kode', 'Send Code'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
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
                      tr('Kembali ke Login', 'Back to Sign In'),
                      style: const TextStyle(
                        color: orange,
                        fontWeight: FontWeight.w700,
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

  // =========================================================
  // INPUT DECORATION
  // =========================================================

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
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

      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade200),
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
