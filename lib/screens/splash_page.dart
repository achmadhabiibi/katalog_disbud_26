import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';

import '../admin/admin_dashboard_screen.dart';
import '../auth/penjaga_admin.dart';
import '../pengelola/dashboard_pemusik_screen.dart';
import '../pengelola/dashboard_sanggar_screen.dart';
import '../main.dart'; // Untuk MainScreen
import 'home_screen.dart' show precacheAsetBeranda;
import '../l10n/localized_text.dart';

/// ============================================================================
/// SPLASH PAGE — Clean Executive Redesign
/// ============================================================================
/// Centered logo over warm cream background. Clean typography with generous
/// vertical spacing. No decorative lines, diamonds, or zig-zag borders.
///
/// Responsive: constrained to 480px max-width on desktop/tablet, with
/// proportional logo sizing across breakpoints.
///
/// Animation sequence: logo fade+scale → text slide-up → footer + loader.
/// After session check completes, transition with a smooth fade.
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

  static const _logoAset = 'assets/images/logo.png';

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
  late final _skalaLogo = Tween<double>(begin: 0.94, end: 1).animate(_logo);
  late final _teks = _selang(0.35, 0.75);
  late final _bawah = _selang(0.60, 1.0);

  /// Tujuan setelah splash; dihitung sejak initState, bersamaan dengan
  /// animasi, bukan setelah jeda tetap.
  late final Future<Widget> _tujuan;
  bool _dimulai = false;

  @override
  void initState() {
    super.initState();
    _tujuan = _tentukanTujuan();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Butuh MediaQuery (ukuran logo), jadi dimulai di sini, sekali saja.
    if (_dimulai) return;
    _dimulai = true;
    unawaited(_jalankan());
  }

  @override
  void dispose() {
    _intro.dispose();
    _memuat.dispose();
    super.dispose();
  }

  /// Responsive logo height:
  ///   Mobile  → height * 0.18, clamped to 120–140
  ///   Tablet+ → clamped to max 160
  double _tinggiLogo(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isMobile = size.shortestSide < 600;
    if (isMobile) {
      return (size.height * 0.18).clamp(120.0, 140.0);
    }
    return (size.height * 0.18).clamp(120.0, 160.0);
  }

  /// Logo di-decode seukuran tampilan (aset aslinya 981 px).
  ImageProvider _gambarLogo(BuildContext context) {
    final tinggi = _tinggiLogo(context);
    return ResizeImage(
      const AssetImage(_logoAset),
      height: (tinggi * MediaQuery.devicePixelRatioOf(context)).ceil(),
    );
  }

  // ==========================================================================
  // ALUR: logo siap → animasi intro || cek sesi → pindah halaman
  // ==========================================================================

  Future<void> _jalankan() async {
    // Animasi baru dimulai setelah logo ter-decode (maks 400 ms), supaya
    // fade-in logo tidak menampilkan kotak kosong lalu muncul tiba-tiba.
    try {
      await precacheImage(
        _gambarLogo(context),
        context,
      ).timeout(const Duration(milliseconds: 400));
    } catch (_) {
      // Lewat batas: animasi tetap jalan, logo menyusul begitu siap.
    }
    if (!mounted) return;

    final intro = _intro.forward();
    // Selama intro (1,7 detik) gambar frame pertama Beranda di-decode di
    // latar, jadi transisi ke Beranda tidak ikut men-decode gambar.
    final asetBeranda = precacheAsetBeranda(
      context,
    ).timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
    final tujuan = await _tujuan;
    try {
      // Pindah begitu intro selesai DAN tujuan sudah diketahui.
      await intro.orCancel;
    } on TickerCanceled {
      return; // Layar sudah dibuang.
    }
    if (tujuan is MainScreen) await asetBeranda;
    if (!mounted) return;
    _pindahKe(tujuan);
  }

  /// Sesi tersimpan dibaca dari perangkat (sudah dipulihkan oleh
  /// Supabase.initialize). Peran akun dicek ke server dengan batas waktu,
  /// jadi jaringan lemah tidak membuat splash menggantung.
  Future<Widget> _tentukanTujuan() async {
    if (Supabase.instance.client.auth.currentSession == null) {
      // Tamu langsung menjelajah katalog; login diminta saat aksi
      // yang butuh akun (lihat auth/auth_guard.dart).
      return const MainScreen();
    }
    final rute = await _authService.ruteAwalCepat();
    return switch (rute) {
      // Rute bisa berasal dari cadangan tersimpan (server tak terjangkau):
      // peran admin dicek ulang oleh penjaga.
      '/admin' => const PenjagaAdmin(child: AdminDashboardScreen()),
      '/sanggar' => const DashboardSanggarScreen(),
      '/pemusik' => const DashboardPemusikScreen(),
      _ => const MainScreen(),
    };
  }

  void _pindahKe(Widget halaman) {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => halaman,
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              ),
              child: child,
            ),
        transitionDuration: const Duration(milliseconds: 320),
      ),
    );
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    // Ikon status bar gelap di atas latar krem.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFFFBF3EA),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.cream,
        body: DecoratedBox(
          // Cahaya lembut di balik logo, memudar ke krem.
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.15),
              radius: 0.95,
              colors: [Color(0xFFFFEEDC), AppColors.cream, Color(0xFFFBF3EA)],
              stops: [0, 0.55, 1],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    // ── Top spacer ──
                    const Spacer(flex: 3),

                    // ── Logo ──
                    RepaintBoundary(
                      child: FadeTransition(
                        opacity: _logo,
                        child: ScaleTransition(
                          scale: _skalaLogo,
                          child: RepaintBoundary(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                              ),
                              child: SizedBox(
                                height: _tinggiLogo(context),
                                child: Image(
                                  image: _gambarLogo(context),
                                  height: _tinggiLogo(context),
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 32),

                    // ── Title & subtitle ──
                    RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _teks,
                        builder: (_, child) => Transform.translate(
                          offset: Offset(0, 8 * (1 - _teks.value)),
                          child: child,
                        ),
                        child: FadeTransition(
                          opacity: _teks,
                          child: RepaintBoundary(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 40,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    l10n
                                        .translate('appTitle')
                                        .toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 2.5,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 300,
                                    ),
                                    child: Text(
                                      l10n.translate('heroDesc'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.5,
                                        color: Colors.grey.shade700,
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

                    // ── Bottom spacer ──
                    const Spacer(flex: 3),

                    // ── Footer: loader + tagline ──
                    FadeTransition(
                      opacity: _bawah,
                      child: Column(
                        children: [
                          // Minimal loading indicator
                          RepaintBoundary(
                            child: _GarisMemuat(animasi: _memuat),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            tr(
                              'JAKARTA  ·  SENI  ·  BUDAYA',
                              'JAKARTA  ·  ARTS  ·  CULTURE',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 3.0,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indikator memuat: garis rambut dengan kilau yang bergeser.
/// Menggunakan warna netral (bukan orange) agar tetap bersih & elegan.
class _GarisMemuat extends StatelessWidget {
  const _GarisMemuat({required this.animasi});

  final Animation<double> animasi;

  static const _lebar = 48.0;
  static const _kilau = 16.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('Memuat aplikasi', 'Loading app'),
      child: SizedBox(
        width: _lebar,
        height: 2,
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                color: AppColors.greyLight,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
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
                    color: AppColors.muted,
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
