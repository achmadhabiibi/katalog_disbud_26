import 'package:flutter/material.dart';

import '../../widgets/katalog_hero_carousel.dart';

export '../../widgets/katalog_hero_carousel.dart' show KoleksiFoto;

// ============================================================
// 1. HERO CAROUSEL (Tokopedia Style with Two-Way Swipe, Chip & Caption Sync)
// ============================================================

/// Carousel foto sanggar edge-to-edge dengan pil "1/N", tombol layar
/// penuh, take down (Admin Pusat), chip kategori foto sinkron, dan
/// bilah deskripsi foto kontekstual.
class SanggarHeroCarousel extends StatelessWidget {
  const SanggarHeroCarousel({
    super.key,
    required this.koleksi,
    required this.semuaFoto,
    this.captions,
    this.captionBuilder,
    required this.isAdmin,
    required this.onBukaGaleri,
    required this.onTakeDownFoto,
    this.aspectRatio,
  });

  final List<KoleksiFoto> koleksi;

  /// Semua foto [koleksi] (tanpa duplikat), urutan halaman carousel.
  final List<String> semuaFoto;

  /// Keterangan kontekstual setiap foto.
  final Map<String, String>? captions;

  /// Builder alternatif untuk keterangan foto dinamis.
  final String Function(String url, int index, String category)? captionBuilder;

  final bool isAdmin;
  final void Function(List<String> foto, int indeks) onBukaGaleri;
  final ValueChanged<String> onTakeDownFoto;
  final double? aspectRatio;

  @override
  Widget build(BuildContext context) {
    return KatalogHeroCarousel(
      koleksi: koleksi,
      semuaFoto: semuaFoto,
      captions: captions,
      captionBuilder: captionBuilder,
      isAdmin: isAdmin,
      onBukaGaleri: onBukaGaleri,
      onTakeDownFoto: onTakeDownFoto,
      aspectRatio: aspectRatio,
    );
  }
}
