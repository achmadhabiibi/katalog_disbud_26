import 'package:flutter/material.dart';
import '../services/maps_launcher_helper.dart';
import '../l10n/localized_text.dart';

// ============================================================
// LUXURY LOCATION CARD WIDGET
// ============================================================
// Didesain elegan, berkelas (luxury gold accent), namun sangat
// ringan tanpa webview/SDK peta. Menampilkan informasi alamat resmi
// dan tombol direct ke Google Maps.
// ============================================================

class LuxuryLocationCard extends StatelessWidget {
  final String title;
  final String address;
  final String? subtitle;
  final double? latitude;
  final double? longitude;
  final Color primaryColor;
  final bool isSanggar;

  const LuxuryLocationCard({
    super.key,
    required this.title,
    required this.address,
    this.subtitle,
    this.latitude,
    this.longitude,
    this.primaryColor = const Color(0xFFFF7A00),
    this.isSanggar = true,
  });

  @override
  Widget build(BuildContext context) {
    final cleanAddress = address.trim().isEmpty
        ? 'Kota Depok, Jawa Barat'
        : address.trim();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFFFCFDFE)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Background Luxury Map Vector Art (Lightweight Canvas Painter)
            Positioned.fill(
              child: CustomPaint(
                painter: _LuxuryMapBackgroundPainter(
                  accentColor: primaryColor.withValues(alpha: 0.05),
                ),
              ),
            ),

            // Top Gold Accent Bar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 3.5,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFFD97706),
                      Color(0xFFF59E0B),
                      Color(0xFFFFB800),
                      Color(0xFFF59E0B),
                      Color(0xFFD97706),
                    ],
                  ),
                ),
              ),
            ),

            // Main Content
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row: Verified Badge & Copy Button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              primaryColor.withValues(alpha: 0.12),
                              const Color(0xFFF59E0B).withValues(alpha: 0.18),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(
                              0xFFD97706,
                            ).withValues(alpha: 0.3),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.location_on,
                              size: 13,
                              color: primaryColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              t(
                                context,
                                'LOKASI RESMI TERVERIFIKASI',
                                'OFFICIAL VERIFIED LOCATION',
                              ),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: Color(0xFF9A3412),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Quick Copy Address Action
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => MapsLauncherHelper.copyAddress(
                            context: context,
                            address: cleanAddress,
                            title: title,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.copy_rounded,
                                  size: 13,
                                  color: Color(0xFF64748B),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  t(context, 'Salin', 'Copy'),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Location Title & Address Details
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Luxury Map Pin Icon Container
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2A231C), Color(0xFF181512)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFFD97706,
                              ).withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                          border: Border.all(
                            color: const Color(
                              0xFFF59E0B,
                            ).withValues(alpha: 0.4),
                            width: 1,
                          ),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.explore_rounded,
                            color: Color(0xFFFFB800),
                            size: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Texts
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF1E293B),
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              cleanAddress,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                color: Color(0xFF475569),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Action Button (Buka di Google Maps)
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF7A00), Color(0xFFEA580C)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFFFF7A00,
                            ).withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ElevatedButton.icon(
                        onPressed: () => MapsLauncherHelper.openMapByQuery(
                          context: context,
                          query: cleanAddress,
                          label: title,
                          latitude: latitude,
                          longitude: longitude,
                        ),
                        icon: const Icon(
                          Icons.navigation_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                        label: Text(
                          t(
                            context,
                            'Buka Petunjuk Arah di Google Maps',
                            'Get Directions on Google Maps',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// LIGHTWEIGHT LUXURY MAP VECTOR BACKGROUND
// ============================================================
class _LuxuryMapBackgroundPainter extends CustomPainter {
  final Color accentColor;

  _LuxuryMapBackgroundPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0xFF0F172A).withValues(alpha: 0.025)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final roadPaint = Paint()
      ..color = const Color(0xFFD97706).withValues(alpha: 0.035)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    // Grid lines (urban map motif)
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    // Curved decorative road paths
    final path1 = Path();
    path1.moveTo(0, size.height * 0.7);
    path1.cubicTo(
      size.width * 0.35,
      size.height * 0.85,
      size.width * 0.65,
      size.height * 0.35,
      size.width,
      size.height * 0.45,
    );
    canvas.drawPath(path1, roadPaint);

    final path2 = Path();
    path2.moveTo(size.width * 0.2, 0);
    path2.quadraticBezierTo(
      size.width * 0.5,
      size.height * 0.5,
      size.width * 0.85,
      size.height,
    );
    canvas.drawPath(path2, roadPaint);

    // Subtle decorative radar circles at bottom right
    final circlePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final center = Offset(size.width * 0.9, size.height * 0.85);
    for (int i = 1; i <= 3; i++) {
      canvas.drawCircle(center, i * 18.0, circlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LuxuryMapBackgroundPainter oldDelegate) =>
      false;
}
