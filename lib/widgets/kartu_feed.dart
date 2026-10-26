import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../theme/app_theme.dart';
import '../utils/foto_sanggar.dart';
import '../utils/harga.dart';
import '../utils/localized_data.dart';
import '../utils/lokasi.dart';
import 'gambar_jaringan.dart';
import 'harga_teks.dart';
import 'katalog_card.dart';
import 'kilau_memuat.dart';

// ============================================================
// KARTU FEED (grid masonry Beranda)
// ============================================================
//
// Kartu katalog untuk feed masonry Beranda: foto memenuhi lebar kartu
// dengan rasio per kartu (tinggi berbeda-beda), tag kategori di pojok
// foto, lalu judul tebal -> deskripsi -> lokasi -> harga -> ulasan.
//
// Isi kartu sama dengan KatalogCard (IsiKatalog dari SanggarCard.isi /
// PemusikCard.isi / [isiKomunitas]); bedanya tinggi bebas (tidak ada
// grid ber-mainAxisExtent tetap) dan bayangan lembut AppShadow.card.
// Bayangan rounded-rect satu lapis: Impeller melukisnya analitik (tanpa
// render blur), dan setiap kartu punya RepaintBoundary dari SliverList.
// ============================================================

class KartuFeed extends StatelessWidget {
  const KartuFeed({
    super.key,
    required this.isi,
    required this.labelJenis,
    this.rasioFoto = 1,
    this.onTap,
  });

  final IsiKatalog isi;

  /// Tag di pojok foto bila [IsiKatalog.labelFoto] kosong, mis. "Sanggar".
  final String labelJenis;
  final double rasioFoto;
  final VoidCallback? onTap;

  static const double radius = 16;
  static const _sudut = BorderRadius.all(Radius.circular(radius));

  /// Perkiraan tinggi bagian teks (judul 2 baris, harga 1,5 baris), hanya
  /// untuk membagi kartu ke kolom masonry; tinggi asli diukur saat layout.
  static double perkiraanTinggiInfo(BuildContext context) {
    final skala = MediaQuery.textScalerOf(context).scale(1);
    const tetap = 10 + 12 + 3 + 4 + 8 + 6; // padding + jarak
    const teks = 14.5 * 1.3 * 2 + 12 * 1.35 + 11.5 * 1.35 + 14 * 1.3 * 1.5;
    return tetap + (teks + 11.5 * 1.3) * skala;
  }

  /// Isi kartu dari satu baris komunitas_pemusik.
  static IsiKatalog isiKomunitas(
    BuildContext context,
    Map<String, dynamic> komunitas,
  ) {
    final jenisMusik = localizedDataList(
      context,
      komunitas,
      idKeys: const ['jenis_musik'],
      enKeys: const ['jenis_musik_en'],
    );
    return IsiKatalog(
      fotoUrl: urlFotoValid(komunitas['foto_url']),
      judul: localizedDataValue(
        context,
        komunitas,
        idKeys: const ['nama_komunitas', 'nama_community'],
        enKeys: const [
          'nama_komunitas_en',
          'nama_community_en',
          'english_name',
        ],
        fallback: tr('Komunitas Musik', 'Music Community'),
      ),
      deskripsi: jenisMusik.isNotEmpty
          ? jenisMusik.take(2).join(', ')
          : tr('Komunitas musik', 'Music community'),
      harga: teksHarga(
        min: hargaValid(komunitas['harga_min']),
        max: hargaValid(komunitas['harga_max']),
        label: [komunitas['harga_label']],
      ),
      rating: (komunitas['rating_average'] as num?)?.toDouble() ?? 0,
      jumlahUlasan: (komunitas['rating_count'] as num?)?.toInt() ?? 0,
      lokasi: lokasiSingkat(komunitas['alamat']),
      ikonCadangan: Icons.groups_rounded,
      idPenyedia: komunitas['id']?.toString(),
      terjual: (komunitas['jumlah_terjual'] as num?)?.toInt(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: _sudut,
        boxShadow: AppShadow.card,
      ),
      child: ClipRRect(
        borderRadius: _sudut,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(aspectRatio: rasioFoto, child: _foto()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: _info(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _foto() {
    final cadangan = ColoredBox(
      color: AppColors.creamDeep,
      child: Center(
        child: Icon(isi.ikonCadangan, color: AppColors.orange, size: 36),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        isi.fotoUrl.isEmpty
            ? cadangan
            : GambarJaringan(
                isi.fotoUrl,
                latar: AppColors.creamDeep,
                saatGagal: cadangan,
                rasioDecodeMaks: GambarJaringan.rasioFotoKamera,
                // Tanpa pudar (lihat KatalogCard): tanpa saveLayer per foto
                // saat banyak kartu muncul bersamaan.
                pudarMasuk: Duration.zero,
              ),
        Positioned(
          top: 8,
          left: 8,
          child: _TagFoto(isi.labelFoto ?? labelJenis),
        ),
        const Positioned(
          top: 8,
          right: 8,
          child: IkonFavoritKatalog(),
        ),
      ],
    );
  }

  Widget _info() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          isi.judul,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
            height: 1.3,
            letterSpacing: -0.2,
          ),
        ),
        if (isi.deskripsi.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            isi.deskripsi,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.inkSoft,
              height: 1.35,
            ),
          ),
        ],
        if (isi.lokasi.isNotEmpty) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 13,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  isi.lokasi,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        HargaTeks(isi.harga),
        const SizedBox(height: 6),
        BarisUlasanKatalog(
          rating: isi.rating,
          jumlahUlasan: isi.jumlahUlasan,
          idPenyedia: isi.idPenyedia,
          terjual: isi.terjual,
        ),
      ],
    );
  }
}

/// Tag kategori di pojok foto: pil putih nyaris pekat (tanpa blur
/// latar) dengan garis tepi tipis, supaya tetap terlihat di atas foto
/// berlatar putih sekalipun (sama dengan label foto KatalogCard).
class _TagFoto extends StatelessWidget {
  const _TagFoto(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xEBFFFFFF),
        borderRadius: BorderRadius.all(Radius.circular(999)),
        border: Border.fromBorderSide(
          BorderSide(color: Color(0x1F16130F), width: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          teks,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

/// Kerangka kartu selama data feed pertama dimuat: foto berkilau
/// (KilauMemuat), garis teks statis, jadi hanya satu animasi per kartu.
class KartuFeedKerangka extends StatelessWidget {
  const KartuFeedKerangka({super.key, this.rasioFoto = 1});

  final double rasioFoto;

  @override
  Widget build(BuildContext context) {
    Widget garis(double lebar) => FractionallySizedBox(
      widthFactor: lebar,
      child: const SizedBox(
        height: 11,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.creamDeep,
            borderRadius: BorderRadius.all(Radius.circular(6)),
          ),
        ),
      ),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: KartuFeed._sudut,
        boxShadow: AppShadow.card,
      ),
      child: ClipRRect(
        borderRadius: KartuFeed._sudut,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: rasioFoto,
              child: const KilauMemuat(warna: AppColors.creamDeep),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  garis(0.85),
                  const SizedBox(height: 8),
                  garis(0.55),
                  const SizedBox(height: 12),
                  garis(0.7),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
