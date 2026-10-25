import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../widgets/ornamen_budaya.dart';

import '../admin/admin_dashboard_screen.dart';
import '../auth/penjaga_admin.dart';
import '../pengelola/dashboard_pemusik_screen.dart';
import '../pengelola/dashboard_sanggar_screen.dart';
import '../main.dart'; // Untuk MainScreen
import 'home_screen.dart' show precacheAsetBeranda;
import '../l10n/localized_text.dart';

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
  late final _ornamen = _selang(0.30, 0.70);
  late final _teks = _selang(0.45, 0.85);
  late final _bawah = _selang(0.65, 1.0);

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

  double _lebarLogo(BuildContext context) =>
      (MediaQuery.sizeOf(context).width * 0.52).clamp(160.0, 240.0);

  /// Logo di-decode seukuran tampilan (aset aslinya 981 px).
  ImageProvider _gambarLogo(BuildContext context) {
    return ResizeImage(
      const AssetImage(_logoAset),
      width: (_lebarLogo(context) * MediaQuery.devicePixelRatioOf(context))
          .ceil(),
    );
  }

  // ==========================================================================
  // ALUR: logo siap -> animasi intro || cek sesi -> pindah halaman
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
    // Fade singkat saja. Sebelumnya fade + scale 650 ms: layer opacity
    // seluas layar yang juga di-skala, digambar ulang tiap frame tepat
    // saat Beranda membangun frame pertamanya.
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
  //
  // Dibangun sekali; animasi memakai FadeTransition/ScaleTransition yang
  // hanya mengubah layer, bukan membangun ulang seluruh pohon tiap frame.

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
          // Cahaya jingga sangat lembut di balik logo, memudar ke krem.
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.1),
              radius: 0.95,
              colors: [Color(0xFFFFEEDC), AppColors.cream, Color(0xFFFBF3EA)],
              stops: [0, 0.55, 1],
            ),
          ),
          child: Column(
            children: [
              // Dua Expanded sama besar: logo selalu tepat di tengah.
              const Expanded(child: SizedBox.shrink()),
              // Layer luar: animasi skala hanya melukis ulang layer ini,
              // bukan gradien seluas layar. Layer dalam: gambar logo
              // direkam sekali, lalu cukup dikomposit ulang tiap frame.
              RepaintBoundary(
                child: FadeTransition(
                  opacity: _logo,
                  child: ScaleTransition(
                    scale: _skalaLogo,
                    child: RepaintBoundary(
                      child: Image(
                        image: _gambarLogo(context),
                        width: _lebarLogo(context),
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      const SizedBox(height: 30),
                      RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _ornamen,
                          builder: (_, _) =>
                              GarisOrnamen(lebar: 132, progres: _ornamen.value),
                        ),
                      ),
                      const SizedBox(height: 20),
                      RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _teks,
                          builder: (_, child) => Transform.translate(
                            offset: Offset(0, 8 * (1 - _teks.value)),
                            child: child,
                          ),
                          child: FadeTransition(
                            opacity: _teks,
                            // Teks direkam sekali; animasi hanya menggeser
                            // dan memudarkan layer-nya.
                            child: RepaintBoundary(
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
                        ),
                      ),
                      const Spacer(),
                      FadeTransition(
                        opacity: _bawah,
                        child: Column(
                          children: [
                            // Layer sendiri: kilau 60 fps tidak melukis
                            // ulang gradien & logo di belakangnya.
                            RepaintBoundary(
                              child: _GarisMemuat(animasi: _memuat),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              tr(
                                'JAKARTA  ·  SENI  ·  BUDAYA',
                                'JAKARTA  ·  ARTS  ·  CULTURE',
                              ),
                              style: const TextStyle(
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
          ),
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
      label: tr('Memuat aplikasi', 'Loading app'),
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
