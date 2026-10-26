import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../utils/foto_sanggar.dart';
import '../utils/harga.dart';
import '../utils/localized_data.dart';
import '../utils/lokasi.dart';
import 'gambar_jaringan.dart';
import 'harga_teks.dart';
import 'katalog_card.dart';
import '../l10n/localized_text.dart';

// ============================================================
// SANGGAR CARD
// ============================================================
//
// Grid: kartu katalog gaya Tokopedia (lihat KatalogCard) — dipakai
// juga di Beranda. Daftar: foto kecil di kiri dengan isi yang sama.
// Tinggi kartu grid dihitung lewat [SanggarCard.gridExtent].
// ============================================================

class SanggarCard extends StatelessWidget {
  final Map<String, dynamic> sanggar;
  final VoidCallback? onTap;
  final bool isGrid;
  final double rasioFoto;

  const SanggarCard({
    super.key,
    required this.sanggar,
    this.onTap,
    this.isGrid = true,
    this.rasioFoto = 1,
  });

  /// Tinggi kartu grid untuk lebar [lebar], mengikuti skala teks.
  static double gridExtent(
    BuildContext context,
    double lebar, {
    double rasioFoto = 1,
  }) => KatalogCard.tinggi(context, lebar, rasio: rasioFoto);

  static String _tagline(BuildContext context, Map<String, dynamic> sanggar) {
    return localizedDataValue(
      context,
      sanggar,
      idKeys: const ['tagline'],
      enKeys: const ['tagline_en', 'tagline_english'],
      fallback: '',
      terjemahkanBawaan: true,
    );
  }

  /// Isi kartu dari satu baris sanggar (dipakai juga KartuFeed Beranda).
  static IsiKatalog isi(BuildContext context, Map<String, dynamic> sanggar) {
    final l10n = AppLocalizations.of(context);
    final tagline = _tagline(context, sanggar);
    final grade = sanggar['grade']?.toString() ?? '';
    return IsiKatalog(
      fotoUrl: fotoSanggar(sanggar),
      judul: localizedDataValue(
        context,
        sanggar,
        idKeys: const ['nama_sanggar'],
        enKeys: const [
          'nama_sanggar_en',
          'nama_sanggar_english',
          'nama_sanggar_inggris',
          'english_name',
        ],
        fallback: l10n.translate('defaultStudioName'),
      ),
      deskripsi: tagline.isNotEmpty
          ? tagline
          : tr('Sanggar seni budaya', 'Arts & culture studio'),
      harga: teksHarga(
        min: hargaValid(sanggar['harga_min']),
        max: hargaValid(sanggar['harga_max']),
        label: [sanggar['harga_label']],
      ),
      rating: (sanggar['rating_average'] as num?)?.toDouble() ?? 0,
      jumlahUlasan: (sanggar['rating_count'] as num?)?.toInt() ?? 0,
      lokasi: lokasiSingkat(sanggar['alamat_sanggar'] ?? sanggar['alamat']),
      labelFoto: grade.isEmpty
          ? null
          : '${l10n.translate('gradeLabel')} $grade',
      ikonCadangan: Icons.theater_comedy_rounded,
      idPenyedia: sanggar['id']?.toString(),
      terjual: (sanggar['jumlah_terjual'] as num?)?.toInt(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isi = SanggarCard.isi(context, sanggar);
    if (isGrid) {
      return KatalogCard.dariIsi(isi, rasioFoto: rasioFoto, onTap: onTap);
    }

    final tagline = _tagline(context, sanggar);
    return _SanggarListTile(
      fotoUrl: isi.fotoUrl,
      nama: isi.judul,
      tagline: [tagline, isi.lokasi].where((e) => e.isNotEmpty).join(' · '),
      harga: isi.harga,
      ulasan: BarisUlasanKatalog(
        rating: isi.rating,
        jumlahUlasan: isi.jumlahUlasan,
        idPenyedia: isi.idPenyedia,
        terjual: isi.terjual,
      ),
      onTap: onTap,
    );
  }
}

/// Mode daftar: foto 96 px di kiri, judul/tagline/harga/ulasan di kanan.
///
/// Performa raster: satu klip saja (sudut foto). Kartu tanpa bayangan
/// blur dan tanpa klip antiAlias di seluruh kartu; percikan InkWell
/// dibatasi lewat customBorder (hanya selama diketuk).
class _SanggarListTile extends StatelessWidget {
  static const _bentuk = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
    side: BorderSide(color: AppColors.line),
  );
  static const _ukuranFoto = 96.0;

  const _SanggarListTile({
    required this.fotoUrl,
    required this.nama,
    required this.tagline,
    required this.harga,
    required this.ulasan,
    required this.onTap,
  });

  final String fotoUrl;
  final String nama;
  final String tagline;
  final String harga;

  /// Baris "★ 4.7 | 3 ulasan · 12 terjual", sama dengan kartu grid.
  final Widget ulasan;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final abu = Colors.grey[600];

    return Material(
      color: Colors.white,
      shape: _bentuk,
      child: InkWell(
        onTap: onTap,
        customBorder: _bentuk,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(12)),
                child: SizedBox.square(
                  dimension: _ukuranFoto,
                  child: fotoUrl.isEmpty
                      ? const ColoredBox(color: AppColors.creamDeep)
                      : GambarJaringan(
                          fotoUrl,
                          latar: AppColors.creamDeep,
                          // Ukuran tetap: tanpa LayoutBuilder per baris.
                          lebarTampil: _ukuranFoto,
                          tinggiTampil: _ukuranFoto,
                          rasioDecodeMaks: GambarJaringan.rasioFotoKamera,
                          pudarMasuk: Duration.zero,
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nama,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.ink,
                      ),
                    ),
                    if (tagline.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        tagline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: abu),
                      ),
                    ],
                    const SizedBox(height: 6),
                    HargaTeks(harga, maxLines: 1),
                    const SizedBox(height: 6),
                    ulasan,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
