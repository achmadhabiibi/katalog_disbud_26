import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// ORNAMEN BUDAYA
// ============================================================
//
// Aksen tipis untuk layar pembuka dan portal pengelola, dipakai
// secukupnya:
//
//   GarisOrnamen    dua garis rambut mengapit belah ketupat kecil
//   PitaGigiBalang  deret segitiga "gigi balang", lisplang khas
//                   rumah Betawi
// ============================================================

/// Pemisah: garis rambut memudar - belah ketupat - garis rambut.
/// [progres] 0..1 menggambar garis dari tengah ke luar.
class GarisOrnamen extends StatelessWidget {
  const GarisOrnamen({
    super.key,
    this.lebar = 120,
    this.progres = 1,
    this.warna = AppColors.orange,
  });

  final double lebar;
  final double progres;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    final sisi = (lebar - 22) / 2 * progres.clamp(0, 1);

    Widget garis(bool kiri) => Container(
      width: sisi,
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: kiri ? Alignment.centerLeft : Alignment.centerRight,
          end: kiri ? Alignment.centerRight : Alignment.centerLeft,
          colors: [warna.withValues(alpha: 0), warna.withValues(alpha: 0.55)],
        ),
      ),
    );

    return SizedBox(
      width: lebar,
      height: 10,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          garis(true),
          const SizedBox(width: 6),
          Opacity(
            opacity: progres.clamp(0, 1),
            child: Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  border: Border.all(color: warna, width: 1),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          garis(false),
        ],
      ),
    );
  }
}

/// Pita gigi balang selebar layar, digambar sebagai garis rambut.
class PitaGigiBalang extends StatelessWidget {
  const PitaGigiBalang({
    super.key,
    this.tinggi = 10,
    this.warna = AppColors.orange,
    this.opasitas = 0.28,
  });

  final double tinggi;
  final Color warna;
  final double opasitas;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: tinggi,
      width: double.infinity,
      child: CustomPaint(
        painter: _GigiBalangPainter(warna.withValues(alpha: opasitas)),
      ),
    );
  }
}

class _GigiBalangPainter extends CustomPainter {
  const _GigiBalangPainter(this.warna);

  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final cat = Paint()
      ..color = warna
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeJoin = StrokeJoin.round;

    // Garis lisplang di atas, lalu deret segitiga menggantung.
    canvas.drawLine(Offset.zero, Offset(size.width, 0), cat);

    const lebarGigi = 14.0;
    final jumlah = (size.width / lebarGigi).ceil();
    final geser = (size.width - jumlah * lebarGigi) / 2;
    final gigi = Path();
    for (var i = 0; i < jumlah; i++) {
      final x = geser + i * lebarGigi;
      gigi
        ..moveTo(x, 0)
        ..lineTo(x + lebarGigi / 2, size.height)
        ..lineTo(x + lebarGigi, 0);
    }
    canvas.drawPath(gigi, cat);
  }

  @override
  bool shouldRepaint(_GigiBalangPainter old) => old.warna != warna;
}
