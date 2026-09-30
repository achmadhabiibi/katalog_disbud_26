import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../widgets/ornamen_budaya.dart';

import '../admin/admin_dashboard_screen.dart';
import '../pengelola/dashboard_sanggar_screen.dart';
import '../main.dart'; // Untuk MainScreen

/// ============================================================================
/// SPLASH PAGE
/// ============================================================================
/// Logo melayang tepat di tengah layar di atas latar krem hangat, tanpa
/// kartu. Di bawahnya: garis ornamen belah ketupat, nama aplikasi
/// bertipografi renggang, dan pita gigi balang (lisplang rumah Betawi)
/// di tepi bawah sebagai satu-satunya aksen budaya.
///
/// Urutan animasi: logo muncul -> garis ornamen terbentang -> teks ->
/// indikator memuat. Setelah sesi diperiksa, pindah dengan fade halus.
/// ============================================================================

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

/// Alias agar kompatibel baik dipanggil sebagai SplashPage maupun SplashScreen
typedef SplashScreen = SplashPage;

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  final AuthService _authService = AuthService();

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  /// Kilau indikator memuat (bolak-balik).
  late final AnimationController _memuat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat(reverse: true);

  Animation<double> _selang(double mulai, double akhir) => CurvedAnimation(
    parent: _intro,
    curve: Interval(mulai, akhir, curve: Curves.easeOutCubic),
  );

  late final _logo = _selang(0.0, 0.45);
  late final _ornamen = _selang(0.30, 0.70);
  late final _teks = _selang(0.45, 0.85);
  late final _bawah = _selang(0.65, 1.0);

  @override
  void initState() {
    super.initState();
    _intro.forward();
    _checkSession();
  }

  @override
  void dispose() {
    _intro.dispose();
    _memuat.dispose();
    super.dispose();
  }

  // ==========================================================================
  // LOGIKA AUTENTIKASI & TRANSISI HALUS (PAGE ROUTE BUILDER)
  // ==========================================================================

  Future<void> _checkSession() async {
    // Beri jeda 2.5 detik agar animasi mewah splash dinikmati pengguna
    await Future.delayed(const Duration(milliseconds: 2500));

    if (!mounted) return;

    final session = Supabase.instance.client.auth.currentSession;

    Widget targetScreen;

    if (session == null) {
      // Tamu langsung menjelajah katalog; login diminta saat aksi
      // yang butuh akun (lihat auth/auth_guard.dart).
      targetScreen = const MainScreen();
    } else {
      try {
        final rute = await _authService.ruteAwal();
        if (!mounted) return;
        targetScreen = switch (rute) {
          '/admin' => const AdminDashboardScreen(),
          '/sanggar' => const DashboardSanggarScreen(),
          _ => const MainScreen(),
        };
      } catch (_) {
        if (!mounted) return;
        targetScreen = const MainScreen();
      }
    }

    if (!mounted) return;

    // Transisi keluar yang halus: Fade + Subtle Scale (bukan cut instan)
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curveAnimation = CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOutCubic,
          );

          return FadeTransition(
            opacity: curveAnimation,
            child: ScaleTransition(
              scale: Tween<double>(
                begin: 0.96,
                end: 1.0,
              ).animate(curveAnimation),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 650),
      ),
    );
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lebarLayar = MediaQuery.sizeOf(context).width;
    final lebarLogo = (lebarLayar * 0.52).clamp(160.0, 240.0);

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: DecoratedBox(
        // Cahaya jingga sangat lembut di balik logo, memudar ke krem.
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.1),
            radius: 0.95,
            colors: [Color(0xFFFFEEDC), AppColors.cream, Color(0xFFFBF3EA)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: AnimatedBuilder(
          animation: _intro,
          builder: (context, _) {
            return Column(
              children: [
                // Dua Expanded sama besar: logo selalu tepat di tengah.
                const Expanded(child: SizedBox.shrink()),
                Opacity(
                  opacity: _logo.value,
                  child: Transform.scale(
                    scale: 0.94 + 0.06 * _logo.value,
                    child: Image.asset(
                      'assets/images/logo.png',
                      width: lebarLogo,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Expanded(
                  child: SafeArea(
                    top: false,
                    child: Column(
                      children: [
                        const SizedBox(height: 30),
                        GarisOrnamen(lebar: 132, progres: _ornamen.value),
                        const SizedBox(height: 20),
                        Opacity(
                          opacity: _teks.value,
                          child: Transform.translate(
                            offset: Offset(0, 8 * (1 - _teks.value)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 40,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    l10n.translate('appTitle').toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 4,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 280,
                                    ),
                                    child: Text(
                                      l10n.translate('heroDesc'),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.55,
                                        color: AppColors.inkSoft,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Opacity(
                          opacity: _bawah.value,
                          child: Column(
                            children: [
                              _GarisMemuat(animasi: _memuat),
                              const SizedBox(height: 22),
                              const Text(
                                'JAKARTA  ·  SENI  ·  BUDAYA',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 2.6,
                                  color: AppColors.muted,
                                ),
                              ),
                              const SizedBox(height: 18),
                              const PitaGigiBalang(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Indikator memuat: garis rambut dengan kilau jingga yang bergeser.
class _GarisMemuat extends StatelessWidget {
  const _GarisMemuat({required this.animasi});

  final Animation<double> animasi;

  static const _lebar = 56.0;
  static const _kilau = 18.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Memuat aplikasi',
      child: SizedBox(
        width: _lebar,
        height: 2,
        child: Stack(
          children: [
            Container(color: AppColors.greyLight),
            AnimatedBuilder(
              animation: animasi,
              builder: (_, _) => Positioned(
                left:
                    (_lebar - _kilau) *
                    Curves.easeInOut.transform(animasi.value),
                child: Container(
                  width: _kilau,
                  height: 2,
                  decoration: BoxDecoration(
                    color: AppColors.orange,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
