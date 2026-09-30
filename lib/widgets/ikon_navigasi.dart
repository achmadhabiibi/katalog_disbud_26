import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// IKON NAVIGASI
// ============================================================
//
// Ikon garis yang digambar tangan untuk navigasi bawah, masing-
// masing dengan sentuhan Betawi yang halus:
//
//   beranda  atap rumah Betawi dengan gigi balang di lisplang
//   sanggar  topeng dengan mata almond & belah ketupat di dahi
//   pemusik  tehyan (rebab dua dawai Betawi) dan penggeseknya
//   chat     gelembung percakapan dengan belah ketupat
//   profil   siluet kepala & bahu
//
// Saat aktif, garis emas-jingga "tergambar" sepanjang jalurnya di
// atas pendar lembut, lalu bentuknya terisi rona hangat tipis.
// Digambar pada kisi 24x24 lalu diskalakan.
// ============================================================

enum JenisIkon { beranda, sanggar, pemusik, chat, profil }

class IkonNavigasi extends StatelessWidget {
  const IkonNavigasi(
    this.jenis, {
    super.key,
    required this.aktif,
    this.ukuran = 26,
  });

  final JenisIkon jenis;
  final bool aktif;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: aktif ? 1 : 0),
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => Transform.scale(
        scale: 1 + 0.05 * t,
        child: SizedBox.square(
          dimension: ukuran,
          child: CustomPaint(painter: _IkonPainter(jenis, t)),
        ),
      ),
    );
  }
}

/// Garis ikon, dan bentuk tertutup yang diberi rona saat aktif.
typedef _Bentuk = ({Path garis, Path? isi});

class _IkonPainter extends CustomPainter {
  const _IkonPainter(this.jenis, this.t);

  final JenisIkon jenis;

  /// 0 = tidak aktif, 1 = aktif penuh.
  final double t;

  static const _emas = [
    AppColors.yellow,
    AppColors.orange,
    AppColors.orangeDeep,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.save();
    canvas.scale(s);

    final bentuk = switch (jenis) {
      JenisIkon.beranda => _beranda(),
      JenisIkon.sanggar => _sanggar(),
      JenisIkon.pemusik => _pemusik(),
      JenisIkon.chat => _chat(),
      JenisIkon.profil => _profil(),
    };

    Paint garis(double tebal) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Rona isi hangat.
    if (bentuk.isi != null && t > 0) {
      canvas.drawPath(
        bentuk.isi!,
        Paint()..color = AppColors.orange.withValues(alpha: 0.12 * t),
      );
    }

    // Pendar di balik garis emas.
    if (t > 0) {
      canvas.drawPath(
        bentuk.garis,
        garis(3.2)
          ..color = AppColors.orange.withValues(alpha: 0.32 * t)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
      );
    }

    // Garis diam, memudar saat garis emas mengambil alih.
    if (t < 1) {
      canvas.drawPath(
        bentuk.garis,
        garis(1.5)..color = AppColors.muted.withValues(alpha: 1 - t),
      );
    }

    // Garis emas-jingga yang tergambar sepanjang jalurnya.
    if (t > 0) {
      final emas = garis(1.7)
        ..shader = ui.Gradient.linear(
          const Offset(3, 2),
          const Offset(21, 22),
          _emas,
          const [0, 0.5, 1],
        );
      canvas.drawPath(_potong(bentuk.garis, t), emas);
    }

    canvas.restore();
  }

  /// Bagian awal tiap kontur sepanjang [t] (0..1) dari panjangnya.
  static Path _potong(Path path, double t) {
    if (t >= 1) return path;
    final hasil = Path();
    for (final m in path.computeMetrics()) {
      hasil.addPath(m.extractPath(0, m.length * t), Offset.zero);
    }
    return hasil;
  }

  // ------------------------------------------------------------
  // Gambar (kisi 24x24)
  // ------------------------------------------------------------

  static _Bentuk _beranda() {
    final atap = Path()
      ..moveTo(2.8, 11)
      ..lineTo(12, 3.8)
      ..lineTo(21.2, 11);
    final badan = Path()
      ..moveTo(5.8, 11)
      ..lineTo(5.8, 20)
      ..lineTo(18.2, 20)
      ..lineTo(18.2, 11);
    // Lisplang + gigi balang.
    final lisplang = Path()
      ..moveTo(4.6, 11)
      ..lineTo(19.4, 11);
    for (var i = 0; i < 5; i++) {
      final x = 6 + i * 2.4;
      lisplang
        ..moveTo(x, 11)
        ..lineTo(x + 1.2, 12.4)
        ..lineTo(x + 2.4, 11);
    }
    final pintu = Path()
      ..moveTo(10.4, 20)
      ..lineTo(10.4, 16.2)
      ..arcToPoint(const Offset(13.6, 16.2), radius: const Radius.circular(1.6))
      ..lineTo(13.6, 20);

    final isi = Path()
      ..moveTo(12, 3.8)
      ..lineTo(19.4, 11)
      ..lineTo(18.2, 11)
      ..lineTo(18.2, 20)
      ..lineTo(5.8, 20)
      ..lineTo(5.8, 11)
      ..lineTo(4.6, 11)
      ..close();

    return (
      garis: Path()
        ..addPath(atap, Offset.zero)
        ..addPath(badan, Offset.zero)
        ..addPath(lisplang, Offset.zero)
        ..addPath(pintu, Offset.zero),
      isi: isi,
    );
  }

  static _Bentuk _sanggar() {
    final wajah = Path()
      ..moveTo(12, 3.4)
      ..cubicTo(17.6, 3.4, 20.2, 7, 19.6, 11.6)
      ..cubicTo(19.1, 16.6, 15.6, 20.6, 12, 20.6)
      ..cubicTo(8.4, 20.6, 4.9, 16.6, 4.4, 11.6)
      ..cubicTo(3.8, 7, 6.4, 3.4, 12, 3.4)
      ..close();

    Path mata(double x0, double x1) => Path()
      ..moveTo(x0, 10.8)
      ..quadraticBezierTo((x0 + x1) / 2, 9, x1, 10.8)
      ..quadraticBezierTo((x0 + x1) / 2, 11.9, x0, 10.8)
      ..close();

    final alis = Path()
      ..moveTo(7.2, 8.4)
      ..quadraticBezierTo(9.1, 7, 10.9, 8)
      ..moveTo(16.8, 8.4)
      ..quadraticBezierTo(14.9, 7, 13.1, 8);
    final mulut = Path()
      ..moveTo(9.6, 15.6)
      ..quadraticBezierTo(12, 17.3, 14.4, 15.6);
    final ketupat = Path()
      ..moveTo(12, 4.9)
      ..lineTo(12.9, 5.8)
      ..lineTo(12, 6.7)
      ..lineTo(11.1, 5.8)
      ..close();

    return (
      garis: Path()
        ..addPath(wajah, Offset.zero)
        ..addPath(mata(7.6, 10.9), Offset.zero)
        ..addPath(mata(13.1, 16.4), Offset.zero)
        ..addPath(alis, Offset.zero)
        ..addPath(mulut, Offset.zero)
        ..addPath(ketupat, Offset.zero),
      isi: wajah,
    );
  }

  static _Bentuk _pemusik() {
    final badan = Path()
      ..addOval(Rect.fromCircle(center: const Offset(12, 17.2), radius: 3.9));
    final leher = Path()
      ..moveTo(12, 2.6)
      ..lineTo(12, 13.3);
    final pasak = Path()
      ..moveTo(10.2, 4.4)
      ..lineTo(13.8, 4.4)
      ..moveTo(10.5, 6.6)
      ..lineTo(13.5, 6.6);
    // Lubang suara kecil di tempurung.
    final kulit = Path()
      ..addOval(Rect.fromCircle(center: const Offset(12, 17.2), radius: 1.2));
    // Penggesek melintang di leher, di atas tempurung (bukan menembus
    // badan, supaya tidak terbaca seperti tanda larangan).
    final penggesek = Path()
      ..moveTo(4.4, 9.6)
      ..quadraticBezierTo(12, 10.6, 19.6, 12.8);

    return (
      garis: Path()
        ..addPath(leher, Offset.zero)
        ..addPath(pasak, Offset.zero)
        ..addPath(badan, Offset.zero)
        ..addPath(kulit, Offset.zero)
        ..addPath(penggesek, Offset.zero),
      isi: badan,
    );
  }

  static _Bentuk _chat() {
    const r = Radius.circular(4.4);
    final gelembung = Path()
      ..moveTo(8, 4.4)
      ..lineTo(16, 4.4)
      ..arcToPoint(const Offset(20.4, 8.8), radius: r)
      ..lineTo(20.4, 12.2)
      ..arcToPoint(const Offset(16, 16.6), radius: r)
      ..lineTo(11.4, 16.6)
      ..lineTo(7, 20.2)
      ..lineTo(7.6, 16.5)
      ..arcToPoint(const Offset(3.6, 12.2), radius: r)
      ..lineTo(3.6, 8.8)
      ..arcToPoint(const Offset(8, 4.4), radius: r)
      ..close();
    final ketupat = Path()
      ..moveTo(12, 8.4)
      ..lineTo(14.1, 10.5)
      ..lineTo(12, 12.6)
      ..lineTo(9.9, 10.5)
      ..close();

    return (
      garis: Path()
        ..addPath(gelembung, Offset.zero)
        ..addPath(ketupat, Offset.zero),
      isi: gelembung,
    );
  }

  static _Bentuk _profil() {
    final kepala = Path()
      ..addOval(Rect.fromCircle(center: const Offset(12, 8.3), radius: 3.7));
    final bahu = Path()
      ..moveTo(4.6, 20.2)
      ..cubicTo(5.6, 15.7, 8.6, 13.9, 12, 13.9)
      ..cubicTo(15.4, 13.9, 18.4, 15.7, 19.4, 20.2);

    return (
      garis: Path()
        ..addPath(kepala, Offset.zero)
        ..addPath(bahu, Offset.zero),
      isi: kepala,
    );
  }

  @override
  bool shouldRepaint(_IkonPainter old) => old.t != t || old.jenis != jenis;
}
