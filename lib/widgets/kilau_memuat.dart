import 'dart:ui' as ui;

import 'package:flutter/material.dart';

// ============================================================
// KILAU MEMUAT (shimmer ringan selama foto dimuat)
// ============================================================
//
// Kotak berwarna [warna] dengan pita terang yang menyapu dari kiri ke
// kanan, pengganti kotak polos/spinner selama foto jaringan dimuat.
// Dibuat ringan untuk HP kelas bawah:
//   - tanpa paket tambahan; satu CustomPaint yang hanya di-repaint
//     (bukan di-rebuild) tiap frame, dibungkus RepaintBoundary supaya
//     kartu, bayangan, dan teks di sekitarnya tidak ikut di-repaint;
//   - fase diambil dari jam bersama, jadi semua kilau di layar
//     bergerak serempak, termasuk yang baru muncul saat menggulir;
//   - berhenti sendiri di rute yang tertutup (TickerMode) dan diam
//     total bila pengguna mematikan animasi di pengaturan aksesibilitas.
//
// Ukuran & hit test sama persis dengan ColoredBox(color: warna), jadi
// aman dipasang di tempat placeholder ColoredBox lama.
// ============================================================

class KilauMemuat extends StatefulWidget {
  const KilauMemuat({
    super.key,
    this.warna = const Color(0xFFF3F4F6),
    this.sorot,
    this.periode = const Duration(milliseconds: 1400),
  });

  /// Warna dasar kotak (sama dengan latar foto).
  final Color warna;

  /// Warna pita terang; default diturunkan dari [warna] lewat
  /// [sorotUntuk].
  final Color? sorot;

  /// Lama satu sapuan pita.
  final Duration periode;

  /// Pita terang yang halus untuk latar [warna]: latar terang/transparan
  /// didekatkan ke putih lebih jauh daripada latar gelap, supaya kilau
  /// di latar hitam (galeri) tidak menyilaukan. Alfa [warna] dijaga.
  static Color sorotUntuk(Color warna) {
    final terang = warna.a < 0.5 || warna.computeLuminance() > 0.5;
    return Color.lerp(
      warna,
      Colors.white.withValues(alpha: warna.a),
      terang ? 0.6 : 0.12,
    )!;
  }

  @override
  State<KilauMemuat> createState() => _KilauMemuatState();
}

class _KilauMemuatState extends State<KilauMemuat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _gerak = AnimationController(
    vsync: this,
    duration: widget.periode,
  );

  bool _diam = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _diam = MediaQuery.disableAnimationsOf(context);
    _aturGerak();
  }

  @override
  void didUpdateWidget(KilauMemuat lama) {
    super.didUpdateWidget(lama);
    if (lama.periode != widget.periode) {
      _gerak
        ..stop()
        ..duration = widget.periode;
      _aturGerak();
    }
  }

  void _aturGerak() {
    if (_diam) {
      _gerak.stop();
      return;
    }
    if (_gerak.isAnimating) return;
    final periode = widget.periode.inMicroseconds;
    _gerak
      ..value = (DateTime.now().microsecondsSinceEpoch % periode) / periode
      ..repeat();
  }

  @override
  void dispose() {
    _gerak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_diam) return ColoredBox(color: widget.warna);
    return ColoredBox(
      color: widget.warna,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _PitaKilau(
            gerak: _gerak,
            warna: widget.warna,
            sorot: widget.sorot ?? KilauMemuat.sorotUntuk(widget.warna),
          ),
        ),
      ),
    );
  }
}

/// Melukis pita gradien [warna] → [sorot] → [warna] selebar kotak, dari
/// luar kiri ke luar kanan sepanjang [gerak] 0..1. Latar dilukis
/// ColoredBox induk, jadi di luar pita tidak ada yang dilukis.
class _PitaKilau extends CustomPainter {
  _PitaKilau({required this.gerak, required this.warna, required this.sorot})
    : super(repaint: gerak);

  final Animation<double> gerak;
  final Color warna;
  final Color sorot;

  final Paint _cat = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final lebarPita = size.width;
    final kiri = -lebarPita + (size.width + lebarPita) * gerak.value;
    _cat.shader = ui.Gradient.linear(
      Offset(kiri, 0),
      Offset(kiri + lebarPita, 0),
      [warna, sorot, warna],
      const [0.0, 0.5, 1.0],
    );
    canvas.drawRect(
      Rect.fromLTWH(
        kiri,
        0,
        lebarPita,
        size.height,
      ).intersect(Offset.zero & size),
      _cat,
    );
  }

  @override
  bool shouldRepaint(_PitaKilau lama) =>
      lama.warna != warna || lama.sorot != sorot || lama.gerak != gerak;

  @override
  bool? hitTest(Offset position) => false;
}
