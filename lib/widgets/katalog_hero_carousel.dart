import 'package:flutter/material.dart';

import 'gambar_jaringan.dart';
import 'take_down.dart';

// ============================================================
// KATALOG HERO CAROUSEL WITH DYNAMIC CATEGORY & CAPTION SYNC
// ============================================================
//
// Digunakan secara seragam di:
//   1. Detail Sanggar (detail_sanggar_screen.dart & sanggar_hero_carousel.dart)
//   2. Detail Pemusik (detail_pemusik_screen.dart)
//   3. Detail Komunitas Musik (detail_pemusik_screen.dart [isKomunitas])
//
// Sinkronisasi 2 arah:
//   - Geser foto: chip kategori aktif dan caption foto di bawah chip
//     otomatis diperbarui; daftar chip otomatis bergulir agar chip
//     aktif selalu tampak di layar.
//   - Ketuk chip: PageView bergeser ke foto pertama kategori tersebut,
//     dan caption langsung diperbarui.
// ============================================================

typedef KoleksiFoto = ({String judul, List<String> urls});

const Color _orangePrimary = Color(0xFFFF7A00); // DisBud Warm Amber
const Color _orangeDark = Color(0xFFE06500);
const Color _bgNeutral = Color(0xFFF9FAFB);
const Color _borderNeutral = Color(0xFFE5E7EB);
const Color _textMuted = Color(0xFF6D7588);
const Color _textCaption = Color(0xFF374151);

class KatalogHeroCarousel extends StatefulWidget {
  const KatalogHeroCarousel({
    super.key,
    required this.koleksi,
    required this.semuaFoto,
    this.captions,
    this.captionBuilder,
    this.isAdmin = false,
    required this.onBukaGaleri,
    this.onTakeDownFoto,
    this.aspectRatio,
    this.fotoProfil = const <String>{},
  });

  /// Daftar koleksi/kategori foto beserta daftar URL masing-masing.
  final List<KoleksiFoto> koleksi;

  /// Semua URL foto dalam urutan tampilan carousel (tanpa duplikat).
  final List<String> semuaFoto;

  /// Peta URL foto ke teks deskripsi/keterangan konteks.
  final Map<String, String>? captions;

  /// Builder alternatif jika URL tidak ada di [captions].
  final String Function(String url, int index, String category)? captionBuilder;

  /// Tampilkan tombol take down foto untuk Admin Pusat.
  final bool isAdmin;

  /// Callback membuka galeri layar penuh (pinch zoom, fullscreen).
  final void Function(List<String> foto, int indeks) onBukaGaleri;

  /// Callback take down foto oleh admin.
  final ValueChanged<String>? onTakeDownFoto;

  /// Rasio aspek carousel (default: 2.2 untuk layar lebar, 1.25 untuk ponsel).
  final double? aspectRatio;

  /// Foto profil tampil utuh di frame hero; foto cover lain tetap mengisi.
  final Set<String> fotoProfil;

  @override
  State<KatalogHeroCarousel> createState() => _KatalogHeroCarouselState();
}

class _KatalogHeroCarouselState extends State<KatalogHeroCarousel> {
  final PageController _pageController = PageController();
  final ScrollController _chipScrollController = ScrollController();
  final ValueNotifier<int> _currentPhotoIndex = ValueNotifier<int>(0);

  int _selectedCategoryIndex = 0;
  bool _isProgrammaticScroll = false;
  final Map<int, GlobalKey> _chipKeys = {};

  @override
  void initState() {
    super.initState();
    _selectedCategoryIndex = _categoryForPhotoIndex(0);
    if (_selectedCategoryIndex < 0) _selectedCategoryIndex = 0;
  }

  @override
  void didUpdateWidget(KatalogHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.semuaFoto.length;
    if (_currentPhotoIndex.value >= count) {
      _currentPhotoIndex.value = count == 0 ? 0 : count - 1;
    }
    final currentCat = _categoryForPhotoIndex(_currentPhotoIndex.value);
    if (currentCat != -1 && currentCat != _selectedCategoryIndex) {
      _selectedCategoryIndex = currentCat;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _chipScrollController.dispose();
    _currentPhotoIndex.dispose();
    super.dispose();
  }

  int _indeksTampil() {
    final i = _currentPhotoIndex.value;
    return i < widget.semuaFoto.length ? i : 0;
  }

  int _categoryForPhotoIndex(int photoIndex) {
    if (photoIndex < 0 || photoIndex >= widget.semuaFoto.length) return -1;
    final currentUrl = widget.semuaFoto[photoIndex];
    for (int i = 0; i < widget.koleksi.length; i++) {
      if (widget.koleksi[i].urls.contains(currentUrl)) {
        return i;
      }
    }
    return -1;
  }

  void _ensureChipVisible(int categoryIndex) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final key = _chipKeys[categoryIndex];
      final ctx = key?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _onPageChanged(int idx) {
    _currentPhotoIndex.value = idx;
    final catIdx = _categoryForPhotoIndex(idx);
    if (!_isProgrammaticScroll) {
      if (catIdx != -1 && catIdx != _selectedCategoryIndex) {
        setState(() {
          _selectedCategoryIndex = catIdx;
        });
        _ensureChipVisible(catIdx);
      }
    } else {
      if (catIdx == _selectedCategoryIndex) {
        _isProgrammaticScroll = false;
      }
    }
  }

  void _onChipTapped(int index) {
    if (index < 0 || index >= widget.koleksi.length) return;
    final col = widget.koleksi[index];
    if (col.urls.isEmpty) return;
    final firstUrl = col.urls.first;
    final targetIdx = widget.semuaFoto.indexOf(firstUrl);
    if (targetIdx == -1) return;

    setState(() {
      _selectedCategoryIndex = index;
    });
    _ensureChipVisible(index);

    if (_pageController.hasClients) {
      if (_currentPhotoIndex.value == targetIdx) return;
      _isProgrammaticScroll = true;
      _pageController
          .animateToPage(
            targetIdx,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeInOutCubic,
          )
          .then((_) {
            _isProgrammaticScroll = false;
          });
    }
  }

  String _captionForIndex(int idx) {
    if (widget.semuaFoto.isEmpty || idx < 0 || idx >= widget.semuaFoto.length) {
      return '';
    }
    final url = widget.semuaFoto[idx];
    final catIdx = _categoryForPhotoIndex(idx);
    final catTitle = (catIdx >= 0 && catIdx < widget.koleksi.length)
        ? widget.koleksi[catIdx].judul
        : '';

    if (widget.captions != null && widget.captions!.containsKey(url)) {
      final cap = widget.captions![url]?.trim();
      if (cap != null && cap.isNotEmpty) return cap;
    }
    if (widget.captionBuilder != null) {
      final cap = widget.captionBuilder!(url, idx, catTitle).trim();
      if (cap.isNotEmpty) return cap;
    }
    return catTitle;
  }

  Widget _buildCaptionRow(int currentIndex) {
    final caption = _captionForIndex(currentIndex);
    if (caption.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: _bgNeutral,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _borderNeutral, width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              color: _orangeDark,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeIn,
              switchOutCurve: Curves.easeOut,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: child,
              ),
              child: Text(
                caption,
                key: ValueKey<String>(caption),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  color: _textCaption,
                  letterSpacing: 0.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips() {
    if (widget.koleksi.length <= 1) return const SizedBox.shrink();

    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SingleChildScrollView(
        controller: _chipScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < widget.koleksi.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _ChipKategori(
                key: _chipKeys.putIfAbsent(i, () => GlobalKey()),
                label:
                    '${widget.koleksi[i].judul} (${widget.koleksi[i].urls.length})',
                terpilih: i == _selectedCategoryIndex,
                onTap: () => _onChipTapped(i),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.semuaFoto;
    final aspectRatio = widget.aspectRatio ??
        (MediaQuery.sizeOf(context).width >= 700 ? 2.2 : 1.25);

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
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            AspectRatio(
              aspectRatio: aspectRatio,
              child: PageView.builder(
                controller: _pageController,
                itemCount: photos.length,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) {
                  final url = photos[index];
                  return GestureDetector(
                    onTap: () => widget.onBukaGaleri(photos, index),
                    child: GambarJaringan(
                      url,
                      fit: widget.fotoProfil.contains(url)
                          ? BoxFit.contain
                          : BoxFit.cover,
                      latar: const Color(0xFFF3EEE9),
                      saatGagal: const LogoCadangan(skala: 0.45, opasitas: 0.6),
                    ),
                  );
                },
              ),
            ),

            // Tokopedia Floating Page Indicator Pill: "1/N"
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
                  valueListenable: _currentPhotoIndex,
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
            if (widget.isAdmin && widget.onTakeDownFoto != null)
              Positioned(
                top: 12,
                left: 14,
                child: ValueListenableBuilder<int>(
                  valueListenable: _currentPhotoIndex,
                  builder: (_, _, _) => TombolTakeDown(
                    onPressed: () =>
                        widget.onTakeDownFoto!(photos[_indeksTampil()]),
                  ),
                ),
              ),
          ],
        ),

        // Collection categories filter chips
        _buildCategoryChips(),

        // Dynamic photo description / caption row
        ValueListenableBuilder<int>(
          valueListenable: _currentPhotoIndex,
          builder: (_, idx, _) => _buildCaptionRow(
            idx < photos.length ? idx : 0,
          ),
        ),
      ],
    );
  }
}

class _ChipKategori extends StatelessWidget {
  const _ChipKategori({
    super.key,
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: terpilih
              ? _orangePrimary.withValues(alpha: 0.12)
              : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: terpilih ? _orangePrimary : Colors.transparent,
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: terpilih ? FontWeight.w700 : FontWeight.w500,
            color: terpilih ? _orangeDark : _textMuted,
          ),
        ),
      ),
    );
  }
}
