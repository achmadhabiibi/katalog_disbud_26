import 'package:flutter/material.dart';

import 'gambar_jaringan.dart';
import 'take_down.dart';

// ============================================================
// KATALOG HERO CAROUSEL WITH DYNAMIC CATEGORY SYNC
// ============================================================
//
// Digunakan secara seragam di:
//   1. Detail Sanggar (detail_sanggar_screen.dart & sanggar_hero_carousel.dart)
//   2. Detail Pemusik (detail_pemusik_screen.dart)
//   3. Detail Komunitas Musik (detail_pemusik_screen.dart [isKomunitas])
//
// Sinkronisasi 2 arah:
//   - Geser foto: chip kategori aktif otomatis diperbarui; daftar chip
//     otomatis bergulir agar chip aktif selalu tampak di layar.
//   - Ketuk chip: PageView bergeser ke foto pertama kategori tersebut.
// ============================================================

typedef KoleksiFoto = ({String judul, List<String> urls});

const Color _orangePrimary = Color(0xFFFF7A00); // DisBud Warm Amber
const Color _orangeDark = Color(0xFFE06500);
const Color _textMuted = Color(0xFF6D7588);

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
  final ValueNotifier<int> _selectedCategoryIndex = ValueNotifier<int>(0);

  bool _isProgrammaticScroll = false;
  final Map<int, GlobalKey> _chipKeys = {};

  @override
  void initState() {
    super.initState();
    final initialCat = _categoryForPhotoIndex(0);
    _selectedCategoryIndex.value = initialCat < 0 ? 0 : initialCat;
  }

  @override
  void didUpdateWidget(KatalogHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.semuaFoto.length;
    if (_currentPhotoIndex.value >= count) {
      _currentPhotoIndex.value = count == 0 ? 0 : count - 1;
    }
    final currentCat = _categoryForPhotoIndex(_currentPhotoIndex.value);
    if (currentCat != -1 && currentCat != _selectedCategoryIndex.value) {
      _selectedCategoryIndex.value = currentCat;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _chipScrollController.dispose();
    _currentPhotoIndex.dispose();
    _selectedCategoryIndex.dispose();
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
      if (!mounted || !_chipScrollController.hasClients) return;
      final ctx = _chipKeys[categoryIndex]?.currentContext;
      if (ctx == null) return;
      final chipBox = ctx.findRenderObject() as RenderBox?;
      final scrollBox = _chipScrollController.position.context.storageContext
          .findRenderObject() as RenderBox?;
      if (chipBox == null ||
          scrollBox == null ||
          !chipBox.attached ||
          !scrollBox.attached) {
        return;
      }
      final chipOffsetInViewport =
          chipBox.localToGlobal(Offset.zero, ancestor: scrollBox).dx;
      final targetOffset = (_chipScrollController.offset +
              chipOffsetInViewport -
              (scrollBox.size.width - chipBox.size.width) / 2)
          .clamp(
            _chipScrollController.position.minScrollExtent,
            _chipScrollController.position.maxScrollExtent,
          );
      _chipScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _onPageChanged(int idx) {
    _currentPhotoIndex.value = idx;
    final catIdx = _categoryForPhotoIndex(idx);
    if (!_isProgrammaticScroll) {
      if (catIdx != -1 && catIdx != _selectedCategoryIndex.value) {
        _selectedCategoryIndex.value = catIdx;
        _ensureChipVisible(catIdx);
      }
    } else {
      if (catIdx == _selectedCategoryIndex.value) {
        _isProgrammaticScroll = false;
      }
    }
  }

  void _goToRelativePage(int delta) {
    if (!_pageController.hasClients || widget.semuaFoto.length <= 1) return;
    final current = _pageController.page?.round() ?? _indeksTampil();
    final target = (current + delta).clamp(0, widget.semuaFoto.length - 1);
    if (target == current) return;

    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  void _onChipTapped(int index) {
    if (index < 0 || index >= widget.koleksi.length) return;
    final col = widget.koleksi[index];
    if (col.urls.isEmpty) return;
    final firstUrl = col.urls.first;
    final targetIdx = widget.semuaFoto.indexOf(firstUrl);
    if (targetIdx == -1) return;

    _selectedCategoryIndex.value = index;
    _ensureChipVisible(index);

    if (_pageController.hasClients) {
      if (_currentPhotoIndex.value == targetIdx) return;
      _isProgrammaticScroll = true;
      _pageController
          .animateToPage(
            targetIdx,
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
          )
          .then((_) {
            _isProgrammaticScroll = false;
          });
    }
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
        child: ValueListenableBuilder<int>(
          valueListenable: _selectedCategoryIndex,
          builder: (_, selectedIndex, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < widget.koleksi.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _ChipKategori(
                  key: _chipKeys.putIfAbsent(i, () => GlobalKey()),
                  label:
                      '${widget.koleksi[i].judul} (${widget.koleksi[i].urls.length})',
                  terpilih: i == selectedIndex,
                  onTap: () => _onChipTapped(i),
                ),
              ],
            ],
          ),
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

            // Left/Right edge slide chevrons (transparent, soft edge fade)
            if (photos.length > 1) ...[
              ValueListenableBuilder<int>(
                valueListenable: _currentPhotoIndex,
                builder: (_, _, _) => _NavArrowEdge(
                  isLeft: true,
                  visible: _indeksTampil() > 0,
                  semanticLabel: 'Foto sebelumnya',
                  onTap: () => _goToRelativePage(-1),
                ),
              ),
              ValueListenableBuilder<int>(
                valueListenable: _currentPhotoIndex,
                builder: (_, _, _) => _NavArrowEdge(
                  isLeft: false,
                  visible: _indeksTampil() < photos.length - 1,
                  semanticLabel: 'Foto berikutnya',
                  onTap: () => _goToRelativePage(1),
                ),
              ),
            ],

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
      ],
    );
  }
}

class _NavArrowEdge extends StatelessWidget {
  const _NavArrowEdge({
    required this.isLeft,
    required this.visible,
    required this.semanticLabel,
    required this.onTap,
  });

  final bool isLeft;
  final bool visible;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      bottom: 0,
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      width: 44,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: isLeft ? Alignment.centerLeft : Alignment.centerRight,
                end: isLeft ? Alignment.centerRight : Alignment.centerLeft,
                colors: [
                  Colors.black.withValues(alpha: 0.20),
                  Colors.transparent,
                ],
              ),
            ),
            child: Align(
              alignment: isLeft ? Alignment.centerLeft : Alignment.centerRight,
              child: Semantics(
                button: true,
                enabled: visible,
                label: semanticLabel,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: SizedBox(
                    width: 44,
                    height: 76,
                    child: Align(
                      alignment: isLeft
                          ? const Alignment(-0.35, 0)
                          : const Alignment(0.35, 0),
                      child: Icon(
                        isLeft ? Icons.chevron_left : Icons.chevron_right,
                        color: Colors.white.withValues(alpha: 0.72),
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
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
