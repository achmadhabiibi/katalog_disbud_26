import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

// ============================================================
// RUTE RINGAN (transisi murah untuk halaman detail berat)
// ============================================================
//
// Transisi bawaan Android di tema (FadeForwardsPageTransitionsBuilder)
// memudarkan DAN menggeser halaman lama sekaligus halaman baru. Fade
// pada halaman penuh = dua layer opacity seluas layar yang dirender
// ke tekstur terpisah setiap frame, jadi mahal untuk halaman detail
// yang penuh foto.
//
// ruteRingan: halaman baru hanya digeser masuk dari kanan (translasi
// murni, tanpa opacity) di atas halaman lama yang diam. iOS/macOS
// tetap memakai MaterialPageRoute (transisi Cupertino sudah berupa
// translasi + gestur usap-kembali).
// ============================================================

/// [fullscreenDialog]: halaman bergaya dialog (mis. login) masuk dari
/// bawah, bukan dari kanan.
Route<T> ruteRingan<T>(
  WidgetBuilder builder, {
  RouteSettings? settings,
  bool fullscreenDialog = false,
}) {
  final apple =
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
  if (apple) {
    return MaterialPageRoute<T>(
      builder: builder,
      settings: settings,
      fullscreenDialog: fullscreenDialog,
    );
  }

  return PageRouteBuilder<T>(
    settings: settings,
    fullscreenDialog: fullscreenDialog,
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (_, animation, _, child) => SlideTransition(
      position:
          Tween<Offset>(
            begin: fullscreenDialog ? const Offset(0, 1) : const Offset(1, 0),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            ),
          ),
      child: child,
    ),
  );
}

/// Selesai ketika animasi KELUAR [rute] tuntas (rute sudah tidak
/// terlihat). Future dari Navigator.push sudah selesai saat pop
/// DIMULAI; pakai ini sebelum navigasi lanjutan supaya dua transisi
/// tidak berjalan bersamaan.
Future<void> tungguRuteTertutup(Route<dynamic> rute) {
  final animasi = rute is ModalRoute ? rute.animation : null;
  if (animasi == null || animasi.status == AnimationStatus.dismissed) {
    return Future<void>.value();
  }
  final selesai = Completer<void>();
  void dengar(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) {
      animasi.removeStatusListener(dengar);
      if (!selesai.isCompleted) selesai.complete();
    }
  }

  animasi.addStatusListener(dengar);
  // Jaga-jaga: rute dibuang tanpa animasi (mis. removeRoute).
  return selesai.future.timeout(
    const Duration(seconds: 1),
    onTimeout: () => animasi.removeStatusListener(dengar),
  );
}

/// Selesai ketika animasi masuk rute [context] tuntas (atau langsung
/// bila tidak ada animasi). Dipakai untuk menunda setState hasil
/// Supabase supaya tidak membangun ulang halaman di tengah transisi.
/// Boleh dipanggil dari didChangeDependencies atau kapan saja sesudahnya.
Future<void> tungguTransisiMasuk(BuildContext context) {
  final rute = ModalRoute.of(context);
  final animasi = rute?.animation;
  if (rute == null || animasi == null) return Future<void>.value();

  final selesai = Completer<void>();
  void tuntas() {
    if (!selesai.isCompleted) selesai.complete();
  }

  void periksa() {
    if (animasi.status == AnimationStatus.completed) return tuntas();

    // dismissed hanya berarti "rute ditutup sebelum tuntas" bila
    // animasi sudah sempat berjalan maju.
    var sudahMaju = animasi.status == AnimationStatus.forward;
    void dengar(AnimationStatus status) {
      if (status == AnimationStatus.forward) sudahMaju = true;
      if (status == AnimationStatus.completed ||
          (status == AnimationStatus.dismissed && sudahMaju)) {
        animasi.removeStatusListener(dengar);
        tuntas();
      }
    }

    animasi.addStatusListener(dengar);
  }

  // Frame pertama rute baru dibangun offstage (untuk Hero) dengan
  // animasi yang sementara melapor "completed"; status sebenarnya baru
  // terbaca sesudah frame itu. Di luar itu status bisa langsung dibaca
  // (mis. dipanggil sesudah await jaringan, saat app sedang diam).
  if (rute.offstage) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => periksa())
      ..ensureVisualUpdate();
  } else {
    periksa();
  }
  return selesai.future;
}
