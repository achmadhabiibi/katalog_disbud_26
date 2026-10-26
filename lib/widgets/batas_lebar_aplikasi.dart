import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// BATAS LEBAR APLIKASI (kolom tengah di layar lebar)
// ============================================================
//
// Dipasang di MaterialApp.builder: seluruh aplikasi -- termasuk
// dialog, bottom sheet, dan snackbar di overlay navigator --
// dipusatkan dalam kolom maks. [lebarMaks] dp di layar lebar (web
// desktop); sisa kiri-kanan diisi [latar].
//
// MediaQuery.size ikut dipersempit ke lebar kolom, supaya kode yang
// membaca lebar layar (rasio hero, lebar decode foto layar penuh)
// memakai lebar kolom, bukan lebar jendela.
//
// Di layar <= [lebarMaks] (semua HP & tablet potret) tidak ada yang
// berubah. Struktur pohon sama di kedua kondisi, jadi mengubah ukuran
// jendela melewati batas tidak me-reset navigator & state halaman.
// ============================================================

class BatasLebarAplikasi extends StatelessWidget {
  const BatasLebarAplikasi({
    super.key,
    required this.child,
    this.lebarMaks = 1200,
    this.latar = AppColors.canvas,
  });

  final Widget child;
  final double lebarMaks;

  /// Warna area di luar kolom (hanya terlihat di layar > [lebarMaks]).
  final Color latar;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final lebar = math.min(mq.size.width, lebarMaks);
    return ColoredBox(
      color: latar,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: lebarMaks),
          child: MediaQuery(
            data: mq.copyWith(size: Size(lebar, mq.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}
