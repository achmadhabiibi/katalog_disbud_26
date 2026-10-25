import 'package:flutter/material.dart';

import '../../widgets/gambar_jaringan.dart';
import '../../widgets/take_down.dart';
import 'gaya_sanggar.dart';

// ============================================================
// 1. HERO CAROUSEL (Tokopedia Style with Swipe & 1/N Counter)
// ============================================================

/// Satu kategori foto di bawah carousel ("Utama", "Grup Tari", ...).
typedef KoleksiFoto = ({String judul, List<String> urls});

/// Carousel foto sanggar edge-to-edge dengan pil "1/N", tombol layar
/// penuh, take down (Admin Pusat), dan chip kategori foto.
///
/// Posisi halaman, indeks pil & chip terpilih disimpan di sini, jadi
/// geser foto / pilih chip tidak membangun ulang seluruh halaman.
class SanggarHeroCarousel extends StatefulWidget {
  const SanggarHeroCarousel({
    super.key,
    required this.koleksi,
    required this.semuaFoto,
    required this.isAdmin,
    required this.onBukaGaleri,
    required this.onTakeDownFoto,
  });

  final List<KoleksiFoto> koleksi;

  /// Semua foto [koleksi] (tanpa duplikat), urutan halaman carousel.
  final List<String> semuaFoto;

  final bool isAdmin;
  final void Function(List<String> foto, int indeks) onBukaGaleri;
  final ValueChanged<String> onTakeDownFoto;

  @override
  State<SanggarHeroCarousel> createState() => _SanggarHeroCarouselState();
}

class _SanggarHeroCarouselState extends State<SanggarHeroCarousel> {
  final PageController _controller = PageController();
  // Hanya pil "1/N" yang mendengarkan indeks ini.
  final ValueNotifier<int> _indeks = ValueNotifier<int>(0);
  int _indeksKategori = 0;

  @override
  void didUpdateWidget(SanggarHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Galeri menyusut (take down): pil "1/N" tidak boleh menunjuk foto
    // yang sudah tidak ada (PageView sendiri menjepit posisinya ke
    // halaman terakhir).
    final jumlah = widget.semuaFoto.length;
    if (_indeks.value >= jumlah) {
      _indeks.value = jumlah == 0 ? 0 : jumlah - 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _indeks.dispose();
    super.dispose();
  }

  int _indeksTampil() {
    final i = _indeks.value;
    return i < widget.semuaFoto.length ? i : 0;
  }

  void _pilihKategori(int index, List<String> urls) {
    setState(() => _indeksKategori = index);
    // Find first photo index in photos list
    if (urls.isNotEmpty) {
      final targetIdx = widget.semuaFoto.indexOf(urls.first);
      if (targetIdx != -1) {
        _controller.animateToPage(
          targetIdx,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.semuaFoto;
    final collections = widget.koleksi;
    final aspectRatio = MediaQuery.sizeOf(context).width >= 700 ? 2.2 : 1.25;

    if (photos.isEmpty) {
      return AspectRatio(
        aspectRatio: aspectRatio,
        child: const LogoCadangan(
          latar: Color(0xFFF9FAFB),
          skala: 0.45,
          opasitas: 0.6,
        ),
      );
    }

    return Column(
      children: [
        Stack(
          children: [
            AspectRatio(
              aspectRatio: aspectRatio,
              child: PageView.builder(
                controller: _controller,
                itemCount: photos.length,
                onPageChanged: (idx) => _indeks.value = idx,
                itemBuilder: (context, index) {
                  final url = photos[index];
                  return GestureDetector(
                    onTap: () => widget.onBukaGaleri(photos, index),
                    child: GambarJaringan(
                      url,
                      saatGagal: const LogoCadangan(skala: 0.45, opasitas: 0.6),
                    ),
                  );
                },
              ),
            ),

            // Tokopedia Floating Page Indicator Pill: "1/6"
            Positioned(
              bottom: 12,
              right: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ValueListenableBuilder<int>(
                  valueListenable: _indeks,
                  builder: (_, _, _) => Text(
                    '${_indeksTampil() + 1}/${photos.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ),

            // Fullscreen expand button
            Positioned(
              top: 12,
              right: 14,
              child: InkWell(
                onTap: () => widget.onBukaGaleri(photos, _indeksTampil()),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.fullscreen_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),

            // Admin Pusat: take down foto yang sedang tampil
            if (widget.isAdmin)
              Positioned(
                top: 12,
                left: 14,
                child: TombolTakeDown(
                  onPressed: () =>
                      widget.onTakeDownFoto(photos[_indeksTampil()]),
                ),
              ),
          ],
        ),

        // Collection categories chips (Tokopedia Media Filter)
        if (collections.length > 1) ...[
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: collections.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final col = collections[index];
                return _ChipKategori(
                  label: '${col.judul} (${col.urls.length})',
                  terpilih: index == _indeksKategori,
                  onTap: () => _pilihKategori(index, col.urls),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _ChipKategori extends StatelessWidget {
  const _ChipKategori({
    required this.label,
    required this.terpilih,
    required this.onTap,
  });

  final String label;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: terpilih
              ? PaletSanggar.primary.withValues(alpha: 0.12)
              : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: terpilih ? PaletSanggar.primary : Colors.transparent,
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: terpilih ? FontWeight.w700 : FontWeight.w500,
            color: terpilih ? PaletSanggar.primaryDark : PaletSanggar.textMuted,
          ),
        ),
      ),
    );
  }
}
