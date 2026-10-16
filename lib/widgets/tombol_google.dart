import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/google_auth_service.dart' show GoogleAuthService;
import '../theme/app_theme.dart';
import '../l10n/localized_text.dart';

// ============================================================
// TOMBOL MASUK DENGAN GOOGLE
// ============================================================
//
// Tombol putih bergaris tipis dengan logo Google, mengikuti gaya
// formulir masuk DisBud. Menangani sendiri status memuat; layar
// pemakai cukup menerima hasilnya:
//   - onBerhasil   : sesi Supabase sudah aktif (lanjutkan navigasi)
//   - onGagal      : pesan error siap tampil (mis. SnackBar)
//   - onDibatalkan : pengguna menutup pemilih akun (opsional)
// Login lewat AuthService.signInWithGoogle: native di Android/iOS,
// redirect OAuth di web (sesi datang setelah kembali ke aplikasi,
// lewat onAuthStateChange, jadi onBerhasil tidak dipanggil di sini).
// ============================================================

class TombolMasukGoogle extends StatefulWidget {
  const TombolMasukGoogle({
    super.key,
    required this.onBerhasil,
    required this.onGagal,
    this.onDibatalkan,
    this.label,
    this.aktif = true,
    this.memuat = false,
  });

  final Future<void> Function() onBerhasil;
  final void Function(String pesan) onGagal;
  final VoidCallback? onDibatalkan;
  final String? label;

  /// false saat proses lain (mis. login email) sedang berjalan.
  final bool aktif;

  /// Tampilkan spinner dari luar: sesi dari browser sudah tiba dan layar
  /// pemakai sedang menentukan rute, jadi tombol tidak tampak diam.
  final bool memuat;

  @override
  State<TombolMasukGoogle> createState() => _TombolMasukGoogleState();
}

class _TombolMasukGoogleState extends State<TombolMasukGoogle> {
  final _authService = AuthService();
  bool _memuat = false;

  @override
  void initState() {
    super.initState();
    // Siapkan Google Sign-In di latar sejak tombol tampil, supaya saat
    // diketuk pemilih akun langsung muncul (spinner lebih singkat).
    GoogleAuthService.siapkan();
  }

  Future<void> _masuk() async {
    if (_memuat) return;
    FocusScope.of(context).unfocus();
    setState(() => _memuat = true);

    try {
      final hasil = await _authService.signInWithGoogle();
      if (!mounted) return;

      switch (hasil) {
        case HasilLoginGoogle.berhasil:
          // Tetap memuat selama navigasi supaya tidak bisa diketuk dua kali.
          await widget.onBerhasil();
        case HasilLoginGoogle.dibatalkan:
          widget.onDibatalkan?.call();
        case HasilLoginGoogle.dialihkanKeBrowser:
          // Web: halaman pindah ke Google; sesi tiba setelah kembali.
          break;
      }
    } on LoginGoogleGagal catch (e) {
      if (mounted) widget.onGagal(e.pesan);
    } catch (e) {
      debugPrint('[GoogleAuth] Error tak terduga: $e');
      if (mounted) {
        widget.onGagal(
          tr(
            'Gagal menghubungkan ke Google. Periksa koneksi internet Anda.',
            'Failed to connect to Google. Check your internet connection.',
          ),
        );
      }
    } finally {
      // Login berhasil dan layar pemakai sudah bernavigasi (rute ini tidak
      // lagi teratas): spinner dibiarkan, supaya tombol tidak dibangun
      // ulang kembali ke label di tengah transisi halaman.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        setState(() => _memuat = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sibuk = _memuat || widget.memuat;
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: widget.aktif && !sibuk ? _masuk : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          disabledBackgroundColor: Colors.white,
          foregroundColor: AppColors.ink,
          side: const BorderSide(color: AppColors.greyLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          // RepaintBoundary: putaran spinner (60 fps) hanya melukis ulang
          // layer kecilnya sendiri, bukan seluruh formulir di belakangnya.
          child: sibuk
              ? const RepaintBoundary(
                  key: ValueKey('memuat'),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.orange,
                    ),
                  ),
                )
              : Row(
                  key: const ValueKey('label'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/google_logo.png',
                      width: 18,
                      height: 18,
                      // Aset 1024 px (persegi): decode seukuran tampilan.
                      cacheWidth: (18 * MediaQuery.devicePixelRatioOf(context))
                          .ceil(),
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.g_mobiledata,
                        size: 24,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        widget.label ??
                            tr(
                              'Lanjutkan dengan Google',
                              'Continue with Google',
                            ),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
