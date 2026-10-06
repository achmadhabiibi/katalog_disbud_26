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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final nama = localizedDataValue(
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
    );
    final tagline = localizedDataValue(
      context,
      sanggar,
      idKeys: const ['tagline'],
      enKeys: const ['tagline_en', 'tagline_english'],
      fallback: '',
    );
    final grade = sanggar['grade']?.toString() ?? '';
    final harga = teksHarga(
      min: hargaValid(sanggar['harga_min']),
      max: hargaValid(sanggar['harga_max']),
      label: [sanggar['harga_label']],
    );
    final lokasi = lokasiSingkat(
      sanggar['alamat_sanggar'] ?? sanggar['alamat'],
    );

    final kartu = KatalogCard(
      fotoUrl: fotoSanggar(sanggar),
      judul: nama,
      deskripsi: tagline.isNotEmpty ? tagline : 'Sanggar seni budaya',
      harga: harga,
      rating: (sanggar['rating_average'] as num?)?.toDouble() ?? 0,
      jumlahUlasan: (sanggar['rating_count'] as num?)?.toInt() ?? 0,
      lokasi: lokasi,
      labelFoto: grade.isEmpty
          ? null
          : '${l10n.translate('gradeLabel')} $grade',
      rasioFoto: rasioFoto,
      ikonCadangan: Icons.theater_comedy_rounded,
      onTap: onTap,
    );
    if (isGrid) return kartu;

    return _SanggarListTile(
      fotoUrl: fotoSanggar(sanggar),
      nama: nama,
      tagline: tagline,
      harga: harga,
      rating: kartu.rating,
      jumlahUlasan: kartu.jumlahUlasan,
      lokasi: lokasi,
      onTap: onTap,
    );
  }
}

/// Mode daftar: foto 96 px di kiri, judul/tagline/harga/ulasan di kanan.
class _SanggarListTile extends StatelessWidget {
  const _SanggarListTile({
    required this.fotoUrl,
    required this.nama,
    required this.tagline,
    required this.harga,
    required this.rating,
    required this.jumlahUlasan,
    required this.lokasi,
    required this.onTap,
  });

  final String fotoUrl;
  final String nama;
  final String tagline;
  final String harga;

  final double rating;
  final int jumlahUlasan;
  final String lokasi;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final abu = Colors.grey[600];

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.line),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 96,
                    child: fotoUrl.isEmpty
                        ? const ColoredBox(color: AppColors.creamDeep)
                        : GambarJaringan(fotoUrl, latar: AppColors.creamDeep),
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
                      _barisUlasan(abu),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _barisUlasan(Color? abu) {
    final adaUlasan = jumlahUlasan > 0 && rating >= 1;
    return Text(
      [
        adaUlasan
            ? '★ ${rating.toStringAsFixed(1)} | '
                  '$jumlahUlasan ulasan'
            : 'Belum ada ulasan',
        if (lokasi.isNotEmpty) lokasi,
      ].join(' • '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11.5, color: abu),
    );
  }
}
