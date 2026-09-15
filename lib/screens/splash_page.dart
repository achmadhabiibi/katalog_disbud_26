import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';

import '../auth/login_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import '../main.dart'; // Untuk MainScreen

/// ============================================================================
/// SPLASH PAGE / SPLASH SCREEN PREMIUM
/// ============================================================================
/// Fitur Utama:
/// 1. Multi-stop Luxury Gradient (Orange -> OrangeDeep -> Magenta -> Blue).
/// 2. Ambient Aurora Glow & Background Jakarta Cultural Motif (Batik/Pucuk Rebung).
/// 3. Glassmorphism Emblem Card dengan Custom Cultural Icon & Golden Border Glow.
/// 4. Staggered Animations (Logo -> Judul -> Subjudul -> Loading Dots).
/// 5. Bouncing Dots Loading Indicator halus (tanpa dependency eksternal).
/// 6. Smooth PageRouteBuilder Transition (Fade + Subtle Scale) saat pindah screen.
/// 7. Fully Responsive dengan SafeArea dan Layout adaptif.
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

  // Controller untuk animasi masuk bertahap (Staggered Intro)
  late AnimationController _introController;

  // Controller untuk animasi loading dots yang berulang (Looping Pulse)
  late AnimationController _loadingController;

  // Animasi Staggered
  late Animation<double> _logoScale;
  late Animation<double> _logoOpacity;
  late Animation<Offset> _titleSlide;
  late Animation<double> _titleOpacity;
  late Animation<Offset> _subtitleSlide;
  late Animation<double> _subtitleOpacity;
  late Animation<double> _bottomOpacity;

  @override
  void initState() {
    super.initState();

    // 1. Inisialisasi Intro Controller (Durasi 1600ms untuk gerakan masuk yang anggun)
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );

    // 2. Inisialisasi Loading Controller (Durasi 1200ms looping naik-turun halus)
    _loadingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    // 3. Konfigurasi Timeline Animasi Staggered:
    // [0.0 - 0.50] : Logo Scale (dengan efek elastic bounce halus easeOutBack) + Fade
    _logoScale = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.50, curve: Curves.easeOutBack),
      ),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
      ),
    );

    // [0.30 - 0.70] : Judul Slide Up + Fade
    _titleSlide =
        Tween<Offset>(begin: const Offset(0.0, 0.35), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _introController,
            curve: const Interval(0.30, 0.70, curve: Curves.easeOutCubic),
          ),
        );
    _titleOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.30, 0.65, curve: Curves.easeOut),
      ),
    );

    // [0.50 - 0.85] : Subjudul Slide Up + Fade
    _subtitleSlide =
        Tween<Offset>(begin: const Offset(0.0, 0.30), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _introController,
            curve: const Interval(0.50, 0.85, curve: Curves.easeOutCubic),
          ),
        );
    _subtitleOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.50, 0.80, curve: Curves.easeOut),
      ),
    );

    // [0.70 - 1.00] : Footer Badge & Loading Indicator Fade In
    _bottomOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.70, 1.00, curve: Curves.easeOut),
      ),
    );

    // Jalankan animasi intro
    _introController.forward();

    // Jalankan pengecekan sesi & autentikasi
    _checkSession();
  }

  @override
  void dispose() {
    _introController.dispose();
    _loadingController.dispose();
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
      targetScreen = const LoginScreen();
    } else {
      try {
        final isAdmin = await _authService.isAdmin();
        if (!mounted) return;
        targetScreen = isAdmin
            ? const AdminDashboardScreen()
            : const MainScreen();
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
  // BUILD METHOD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = MediaQuery.sizeOf(context);
    final appTitle = l10n.translate('appTitle');
    final heroDesc = l10n.translate('heroDesc');

    return Scaffold(
      body: AnimatedBuilder(
        animation: _introController,
        builder: (context, child) {
          return Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFF7ED),
                  Color(0xFFFFF1E5),
                  Color(0xFFFFF5F0),
                ],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: size.width > 600 ? 64 : 28,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 24),
                    Opacity(
                      opacity: _logoOpacity.value,
                      child: Transform.scale(
                        scale: _logoScale.value,
                        child: Container(
                          width: 118,
                          height: 118,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(34),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFFFB923C,
                                ).withValues(alpha: 0.18),
                                blurRadius: 24,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(18),
                          child: Image.asset(
                            'assets/images/logo.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Opacity(
                      opacity: _titleOpacity.value,
                      child: Transform.translate(
                        offset: Offset(0, _titleSlide.value.dy * 18),
                        child: Text(
                          appTitle.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF1F2937),
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.6,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Opacity(
                      opacity: _subtitleOpacity.value,
                      child: Transform.translate(
                        offset: Offset(0, _subtitleSlide.value.dy * 18),
                        child: Text(
                          heroDesc,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    Opacity(
                      opacity: _bottomOpacity.value,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.orange.shade100),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Color(0xFFF59E0B),
                                ),
                              ),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Memuat aplikasi...',
                              style: TextStyle(
                                color: Color(0xFF374151),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Text(
                        'Jakarta • Budaya • Seni',
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 11,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ==========================================================================
  // WIDGET HELPER: GLOW ORB (AURORA EFFECT)
  // ==========================================================================

  Widget _buildGlowOrb({required double diameter, required Color color}) {
    return IgnorePointer(
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0.0)],
            stops: const [0.0, 0.75],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // WIDGET HELPER: TOP GOVERNMENT/OFFICIAL BADGE
  // ==========================================================================

  Widget _buildTopGovernmentBadge() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.yellow,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'DINAS KEBUDAYAAN DKI JAKARTA',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // WIDGET HELPER: GLASSMORPHIC LOGO EMBLEM
  // ==========================================================================

  Widget _buildGlassmorphicLogo(Size screenSize) {
    final double cardSize = screenSize.width < 360 ? 110.0 : 124.0;

    return Stack(
      alignment: Alignment.center,
      children: [
        // 1. Ambient Glow di belakang kartu (memberi efek melayang)
        Container(
          width: cardSize + 24,
          height: cardSize + 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.yellow.withValues(alpha: 0.40),
                blurRadius: 40,
                spreadRadius: 4,
              ),
              BoxShadow(
                color: AppColors.orangeDeep.withValues(alpha: 0.35),
                blurRadius: 60,
                spreadRadius: 8,
              ),
            ],
          ),
        ),

        // 2. Glassmorphism Card Container
        ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              width: cardSize,
              height: cardSize,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                // Gradient semi transparan khas glassmorphism
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.28),
                    Colors.white.withValues(alpha: 0.08),
                  ],
                ),
                // Border halus putih berkilau
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.4),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              // 3. Custom Cultural Art Icon (Kombinasi Topeng Seni & Mahkota Motif)
              child: Center(
                child: CustomPaint(
                  size: Size(cardSize * 0.62, cardSize * 0.62),
                  painter: _CulturalEmblemPainter(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================================================
  // WIDGET HELPER: BOUNCING DOTS LOADING INDICATOR (CUSTOM & RINGAN)
  // ==========================================================================

  Widget _buildBouncingDotsIndicator() {
    return AnimatedBuilder(
      animation: _loadingController,
      builder: (context, _) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (index) {
            // Memberikan staggered phase shift (selisih waktu antar dot)
            final double phase = (index * 0.22);
            final double progress = (_loadingController.value - phase) % 1.0;

            // Hitung kurva sinusoidal untuk lompatan halus
            final double bounce = math.sin(progress * math.pi);
            final double clampedBounce = bounce > 0 ? bounce : 0.0;

            // Dot naik turun setinggi 8px & membesar sedikit
            final double translateY = -clampedBounce * 8.0;
            final double scale = 1.0 + (clampedBounce * 0.25);
            final double opacity = 0.45 + (clampedBounce * 0.55);

            // Warna bervariasi dari putih ke emas
            final Color dotColor = index == 0 || index == 3
                ? Colors.white
                : AppColors.yellow;

            return Transform.translate(
              offset: Offset(0, translateY),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4.5),
                  width: 7.5,
                  height: 7.5,
                  decoration: BoxDecoration(
                    color: dotColor.withValues(alpha: opacity),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: dotColor.withValues(alpha: clampedBounce * 0.5),
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

// ============================================================================
// CUSTOM PAINTER 1: BACKGROUND CULTURAL MOTIF (WATERMARK PATTERN)
// ============================================================================
/// Menggambar pola geometris khas seni Betawi / Pucuk Rebung & gelombang melodi
/// dengan opasitas sangat rendah (0.04 - 0.07) agar terlihat mewah dan bertekstur.

class _CulturalPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // 1. Motif Lingkaran Konsentris Budaya di pojok kanan atas
    final centerTopRight = Offset(size.width * 0.88, size.height * 0.14);
    for (int r = 40; r <= 200; r += 32) {
      canvas.drawCircle(centerTopRight, r.toDouble(), paint);
    }

    // 2. Motif Gelombang Melodi / Kain Selendang Tari di tengah
    final wavePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final path1 = Path();
    path1.moveTo(-20, size.height * 0.42);
    path1.cubicTo(
      size.width * 0.3,
      size.height * 0.35,
      size.width * 0.7,
      size.height * 0.50,
      size.width + 20,
      size.height * 0.40,
    );
    canvas.drawPath(path1, wavePaint);

    final path2 = Path();
    path2.moveTo(-20, size.height * 0.46);
    path2.cubicTo(
      size.width * 0.35,
      size.height * 0.39,
      size.width * 0.65,
      size.height * 0.54,
      size.width + 20,
      size.height * 0.44,
    );
    canvas.drawPath(path2, wavePaint);

    // 3. Motif Pucuk Rebung / Geometris Budaya di pojok kiri bawah
    final centerBottomLeft = Offset(size.width * 0.1, size.height * 0.86);
    for (int r = 30; r <= 160; r += 26) {
      canvas.drawCircle(centerBottomLeft, r.toDouble(), paint);
    }

    // 4. Aksen Bintang Budaya 4 Penjuru (Delicate Sparkles)
    _drawSparkle(
      canvas,
      Offset(size.width * 0.18, size.height * 0.25),
      8,
      paint,
    );
    _drawSparkle(
      canvas,
      Offset(size.width * 0.82, size.height * 0.72),
      10,
      paint,
    );
    _drawSparkle(
      canvas,
      Offset(size.width * 0.85, size.height * 0.32),
      6,
      paint,
    );
  }

  void _drawSparkle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint basePaint,
  ) {
    final sparklePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      sparklePaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      sparklePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================================
// CUSTOM PAINTER 2: EMBLEM SENI & BUDAYA JAKARTA (CUSTOM ICON)
// ============================================================================
/// Menggambar ikon seni yang anggun: siluet topeng teatrikal ekspresif dipadukan
/// dengan aksen mahkota seni dan kilau emas budaya.

class _CulturalEmblemPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Shading & Gradient untuk Topeng
    final goldGradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white,
        AppColors.yellow,
        AppColors.orangeSoft,
        Colors.white,
      ],
    ).createShader(Rect.fromLTWH(0, 0, w, h));

    final mainPaint = Paint()
      ..shader = goldGradient
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    // -------------------------------------------------------------------------
    // TOPENG UTAMA (SMILE / COMEDY - KIRI)
    // -------------------------------------------------------------------------
    final leftMask = Path();
    leftMask.moveTo(w * 0.18, h * 0.32);
    leftMask.cubicTo(
      w * 0.18,
      h * 0.20,
      w * 0.52,
      h * 0.20,
      w * 0.52,
      h * 0.32,
    );
    leftMask.cubicTo(
      w * 0.52,
      h * 0.58,
      w * 0.44,
      h * 0.74,
      w * 0.35,
      h * 0.78,
    );
    leftMask.cubicTo(
      w * 0.26,
      h * 0.74,
      w * 0.18,
      h * 0.58,
      w * 0.18,
      h * 0.32,
    );
    leftMask.close();

    canvas.drawPath(leftMask, fillPaint);
    canvas.drawPath(leftMask, mainPaint);

    // Mata Kiri (Lengkung Bahagia)
    final leftEye = Path();
    leftEye.moveTo(w * 0.26, h * 0.40);
    leftEye.quadraticBezierTo(w * 0.30, h * 0.36, w * 0.34, h * 0.40);
    canvas.drawPath(leftEye, mainPaint);

    final rightEyeLeftMask = Path();
    rightEyeLeftMask.moveTo(w * 0.38, h * 0.40);
    rightEyeLeftMask.quadraticBezierTo(w * 0.42, h * 0.36, w * 0.46, h * 0.40);
    canvas.drawPath(rightEyeLeftMask, mainPaint);

    // Senyuman Topeng Kiri
    final leftSmile = Path();
    leftSmile.moveTo(w * 0.27, h * 0.54);
    leftSmile.quadraticBezierTo(w * 0.35, h * 0.65, w * 0.43, h * 0.54);
    canvas.drawPath(leftSmile, mainPaint);

    // -------------------------------------------------------------------------
    // TOPENG KEDUA (DRAMA / HARMONY - KANAN, SEDIKIT DI BELAKANG)
    // -------------------------------------------------------------------------
    final rightMask = Path();
    rightMask.moveTo(w * 0.52, h * 0.38);
    rightMask.cubicTo(
      w * 0.52,
      h * 0.26,
      w * 0.82,
      h * 0.26,
      w * 0.82,
      h * 0.38,
    );
    rightMask.cubicTo(
      w * 0.82,
      h * 0.62,
      w * 0.74,
      h * 0.76,
      w * 0.67,
      h * 0.80,
    );
    rightMask.cubicTo(
      w * 0.60,
      h * 0.76,
      w * 0.54,
      h * 0.64,
      w * 0.52,
      h * 0.50,
    );

    canvas.drawPath(rightMask, mainPaint);

    // Mata Topeng Kanan
    final rightEye1 = Path();
    rightEye1.moveTo(w * 0.60, h * 0.44);
    rightEye1.quadraticBezierTo(w * 0.63, h * 0.41, w * 0.66, h * 0.44);
    canvas.drawPath(rightEye1, mainPaint);

    final rightEye2 = Path();
    rightEye2.moveTo(w * 0.70, h * 0.44);
    rightEye2.quadraticBezierTo(w * 0.73, h * 0.41, w * 0.76, h * 0.44);
    canvas.drawPath(rightEye2, mainPaint);

    // Senyum Halus Topeng Kanan
    final rightSmile = Path();
    rightSmile.moveTo(w * 0.62, h * 0.58);
    rightSmile.quadraticBezierTo(w * 0.68, h * 0.66, w * 0.74, h * 0.58);
    canvas.drawPath(rightSmile, mainPaint);

    // -------------------------------------------------------------------------
    // MAHKOTA SENI BUDAYA (CROWN OF ARTS DI ATAS TOPENG)
    // -------------------------------------------------------------------------
    final crownPath = Path();
    crownPath.moveTo(w * 0.26, h * 0.20);
    crownPath.lineTo(w * 0.35, h * 0.10);
    crownPath.lineTo(w * 0.50, h * 0.18);
    crownPath.lineTo(w * 0.65, h * 0.10);
    crownPath.lineTo(w * 0.74, h * 0.20);

    final crownPaint = Paint()
      ..shader = goldGradient
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(crownPath, crownPaint);

    // Aksen Permata Mahkota
    final jewelPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w * 0.35, h * 0.10), 2.2, jewelPaint);
    canvas.drawCircle(Offset(w * 0.50, h * 0.18), 2.5, jewelPaint);
    canvas.drawCircle(Offset(w * 0.65, h * 0.10), 2.2, jewelPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
