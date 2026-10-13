import 'package:flutter/material.dart';
import '../l10n/localized_text.dart';

// ============================================================
// DAFTAR FASILITAS / LAYANAN
// ============================================================
//
// Chip layanan & fasilitas di halaman detail sanggar dan pemusik:
//   - Wrap, jadi chip turun ke baris berikutnya di layar sempit;
//   - teks chip Flexible + ellipsis (maks. 2 baris): nama yang sangat
//     panjang tidak melewati tepi layar;
//   - lebih dari [batas] item: hanya [batas] pertama yang tampil, sisanya
//     dibuka lewat "Lihat Selengkapnya (+X fasilitas lainnya)".
// ============================================================

class DaftarFasilitas extends StatefulWidget {
  const DaftarFasilitas({
    super.key,
    required this.items,
    required this.warna,
    this.warnaTeks = const Color(0xFF1F2937),
    this.batas = 4,
    this.satuan = 'fasilitas',
  });

  final List<String> items;

  /// Warna aksen (ikon, garis chip, tombol).
  final Color warna;
  final Color warnaTeks;
  final int batas;

  /// Kata benda di tombol: "+3 fasilitas lainnya".
  final String satuan;

  @override
  State<DaftarFasilitas> createState() => _DaftarFasilitasState();
}

class _DaftarFasilitasState extends State<DaftarFasilitas> {
  bool _terbuka = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final sisa = items.length - widget.batas;
    final tampil = _terbuka || sisa <= 0
        ? items
        : items.take(widget.batas).toList();

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final item in tampil) _chip(item)],
          ),
          if (sisa > 0) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => setState(() => _terbuka = !_terbuka),
              icon: Icon(
                _terbuka
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 20,
              ),
              iconAlignment: IconAlignment.end,
              label: Text(
                _terbuka
                    ? tr('Sembunyikan', 'Hide')
                    : tr(
                        'Lihat Selengkapnya (+$sisa ${widget.satuan} lainnya)',
                        'See More (+$sisa more ${widget.satuan})',
                      ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: widget.warna,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: widget.warna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: widget.warna.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      // Wrap memberi lebar maks. = lebar layar; Flexible membuat teks
      // panjang terpotong rapi di dalam batas itu, bukan overflow.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check, size: 14, color: widget.warna),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              item,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: widget.warnaTeks,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
