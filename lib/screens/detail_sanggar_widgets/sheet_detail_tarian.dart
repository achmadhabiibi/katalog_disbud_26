import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../widgets/expandable_read_more_text.dart';
import '../../widgets/gambar_jaringan.dart';
import '../../widgets/harga_teks.dart';
import '../../widgets/in_app_youtube_player.dart';
import '../../widgets/tombol_gradien.dart';
import 'gaya_sanggar.dart';
import 'kartu_etalase.dart';

// ============================================================
// DETAIL ETALASE TARIAN (Bottom Sheet)
// ============================================================

/// Buka lembar detail satu tarian. Tombol "+ Keranjang" & "Beli
/// Langsung" menutup lembar ini dulu sebelum memanggil callback-nya.
///
/// [onTapFoto] menerima context di dalam lembar, supaya aksi dari
/// galeri layar penuh bisa ikut menutup lembar ini.
void bukaSheetDetailTarian(
  BuildContext context, {
  required String nama,
  required String deskripsi,
  required List<String> foto,
  required String youtubeUrl,
  required bool isUnggulan,
  required String namaSanggar,
  required String teksHarga,
  required bool hargaTerjamin,
  required void Function(BuildContext context, int indeks) onTapFoto,
  required VoidCallback onKeranjang,
  required VoidCallback onBeliLangsung,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _SheetDetailTarian(
      nama: nama,
      deskripsi: deskripsi,
      foto: foto,
      youtubeUrl: youtubeUrl,
      isUnggulan: isUnggulan,
      namaSanggar: namaSanggar,
      teksHarga: teksHarga,
      hargaTerjamin: hargaTerjamin,
      onTapFoto: onTapFoto,
      onKeranjang: onKeranjang,
      onBeliLangsung: onBeliLangsung,
    ),
  );
}

class _SheetDetailTarian extends StatefulWidget {
  const _SheetDetailTarian({
    required this.nama,
    required this.deskripsi,
    required this.foto,
    required this.youtubeUrl,
    required this.isUnggulan,
    required this.namaSanggar,
    required this.teksHarga,
    required this.hargaTerjamin,
    required this.onTapFoto,
    required this.onKeranjang,
    required this.onBeliLangsung,
  });

  final String nama;
  final String deskripsi;
  final List<String> foto;
  final String youtubeUrl;
  final bool isUnggulan;
  final String namaSanggar;
  final String teksHarga;

  /// Harga dari paket asli (bukan harga awal bawaan).
  final bool hargaTerjamin;

  final void Function(BuildContext context, int indeks) onTapFoto;
  final VoidCallback onKeranjang;
  final VoidCallback onBeliLangsung;

  @override
  State<_SheetDetailTarian> createState() => _SheetDetailTarianState();
}

class _SheetDetailTarianState extends State<_SheetDetailTarian> {
  // Di-dispose saat lembar benar-benar dilepas dari tree.
  final PageController _pageController = PageController();
  int _indeksFoto = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _tutupLalu(VoidCallback aksi) {
    Navigator.pop(context);
    aksi();
  }

  @override
  Widget build(BuildContext context) {
    final nama = widget.nama;
    final namaSanggar = widget.namaSanggar;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Sheet grabber
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Galeri Foto Tarian Slider
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            height: 220,
                            child: _galeriFoto(),
                          ),
                          if (widget.foto.length > 1)
                            Positioned(
                              bottom: 10,
                              right: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${_indeksFoto + 1}/${widget.foto.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Badges (Nama Sanggar & Tarian Unggulan)
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: PaletSanggar.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            namaSanggar,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: PaletSanggar.primaryDark,
                            ),
                          ),
                        ),
                        if (widget.isUnggulan) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 13,
                                  color: Color(0xFFD97706),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  tr('Tarian Unggulan', 'Featured Dance'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Judul Tarian
                    Text(
                      nama,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: PaletSanggar.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Harga patokan (asli) / teks harga
                    HargaTeks(widget.teksHarga, ukuran: 20),
                    const SizedBox(height: 14),

                    // Deskripsi / Sinopsis Tarian dengan ExpandableReadMoreText
                    Text(
                      tr(
                        'Sinopsis & Deskripsi Tarian',
                        'Dance Synopsis & Description',
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: PaletSanggar.textDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExpandableReadMoreText(
                      text: widget.deskripsi.isNotEmpty
                          ? widget.deskripsi
                          : tr(
                              'Tarian tradisional khas dipersembahkan oleh $namaSanggar dengan koreografi autentik dan busana adat lengkap.',
                              'A signature traditional dance presented by $namaSanggar with authentic choreography and complete traditional costumes.',
                            ),
                      trimLines: 4,
                      linkColor: PaletSanggar.primaryDark,
                      style: const TextStyle(
                        fontSize: 13,
                        color: PaletSanggar.textDark,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Sanggar Info Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: PaletSanggar.border,
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            size: 20,
                            color: PaletSanggar.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr(
                                    'Dikelola langsung oleh $namaSanggar',
                                    'Managed directly by $namaSanggar',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: PaletSanggar.textDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                // Jaminan harga hanya untuk harga paket
                                // asli, bukan harga awal bawaan.
                                Text(
                                  widget.hargaTerjamin
                                      ? tr(
                                          'Harga terkunci & dijamin resmi oleh DisBud Depok',
                                          'Price locked & officially guaranteed by DisBud Depok',
                                        )
                                      : tr(
                                          'Harga perkiraan, dikonfirmasi saat pemesanan',
                                          'Estimated price, confirmed upon booking',
                                        ),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: PaletSanggar.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _tutupLalu(widget.onKeranjang),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: PaletSanggar.primaryDark,
                              side: const BorderSide(
                                color: PaletSanggar.primary,
                                width: 1.2,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              // Setinggi tombol "Beli Langsung".
                              minimumSize: const Size(0, 46),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              tr('+ Keranjang', '+ Cart'),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TombolGradien(
                            onPressed: () => _tutupLalu(widget.onBeliLangsung),
                            height: 46,
                            child: Text(
                              tr('Beli Langsung', 'Buy Now'),
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _galeriFoto() {
    final foto = widget.foto;
    final youtubeUrl = widget.youtubeUrl;

    if (foto.isNotEmpty) {
      return PageView.builder(
        controller: _pageController,
        itemCount: foto.length,
        onPageChanged: (idx) => setState(() => _indeksFoto = idx),
        itemBuilder: (context, idx) {
          // Foto pertama memutar video bila tarian punya tautan.
          final putarVideo = idx == 0 && youtubeUrl.isNotEmpty;
          return GestureDetector(
            onTap: putarVideo
                ? () =>
                      bukaVideoYoutube(context, youtubeUrl, title: widget.nama)
                : () => widget.onTapFoto(context, idx),
            child: Stack(
              fit: StackFit.expand,
              children: [
                GambarJaringan(foto[idx], saatGagal: const KaryaPlaceholder()),
                if (putarVideo) const Center(child: TombolPutarVideo()),
              ],
            ),
          );
        },
      );
    }

    if (youtubeUrl.isNotEmpty) {
      return GestureDetector(
        onTap: () => bukaVideoYoutube(context, youtubeUrl, title: widget.nama),
        child: const Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Color(0xFFF3F4F6)),
            Center(child: TombolPutarVideo()),
          ],
        ),
      );
    }

    return const KaryaPlaceholder();
  }
}
