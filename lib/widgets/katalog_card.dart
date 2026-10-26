import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/terjual_service.dart';
import '../theme/app_theme.dart';
import 'gambar_jaringan.dart';
import 'harga_teks.dart';
import 'terjual_teks.dart';

// ============================================================
// KATALOG CARD (gaya kartu produk Tokopedia)
// ============================================================
//
// Satu kartu untuk sanggar & pemusik di Beranda dan katalog:
//   foto sampul (sudut atas 12, gradasi halus) ->
//   judul tebal -> "deskripsi · lokasi" 1 baris -> harga tebal tanpa
//   kotak -> "★ 4.8 | 3 ulasan · 12 terjual" (lihat BarisUlasanKatalog).
//
// Tinggi bagian teks tetap (harga selalu dapat 2 baris) supaya kartu
// dalam grid/baris sejajar; pakai [KatalogCard.tinggi] untuk ukuran
// grid (mainAxisExtent) atau tinggi daftar horizontal.
// ============================================================

/// Isi kartu katalog yang sudah dipetakan dari baris Supabase (nama
/// sesuai bahasa, harga terformat, lokasi singkat). Satu sumber untuk
/// KatalogCard (grid katalog) dan KartuFeed (Beranda); lihat
/// SanggarCard.isi / PemusikCard.isi / KartuFeed.isiKomunitas.
class IsiKatalog {
  const IsiKatalog({
    required this.fotoUrl,
    required this.judul,
    required this.harga,
    this.deskripsi = '',
    this.rating = 0,
    this.jumlahUlasan = 0,
    this.lokasi = '',
    this.labelFoto,
    this.ikonCadangan = Icons.image_outlined,
    this.idPenyedia,
    this.terjual,
  });

  final String fotoUrl;
  final String judul;
  final String harga;
  final String deskripsi;
  final double rating;
  final int jumlahUlasan;
  final String lokasi;
  final String? labelFoto;
  final IconData ikonCadangan;
  final String? idPenyedia;
  final int? terjual;
}

class IndikatorJelajahKatalog extends StatelessWidget {
  const IndikatorJelajahKatalog({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.85),
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(
        Icons.arrow_forward_rounded,
        size: 18,
        color: AppColors.ink,
      ),
    );
  }
}

class KatalogCard extends StatelessWidget {
  KatalogCard.dariIsi(
    IsiKatalog isi, {
    Key? key,
    double rasioFoto = 1,
    VoidCallback? onTap,
  }) : this(
         key: key,
         fotoUrl: isi.fotoUrl,
         judul: isi.judul,
         harga: isi.harga,
         deskripsi: isi.deskripsi,
         rating: isi.rating,
         jumlahUlasan: isi.jumlahUlasan,
         lokasi: isi.lokasi,
         labelFoto: isi.labelFoto,
         rasioFoto: rasioFoto,
         ikonCadangan: isi.ikonCadangan,
         onTap: onTap,
         idPenyedia: isi.idPenyedia,
         terjual: isi.terjual,
       );

  const KatalogCard({
    super.key,
    required this.fotoUrl,
    required this.judul,
    required this.harga,
    this.deskripsi = '',
    this.rating = 0,
    this.jumlahUlasan = 0,
    this.lokasi = '',
    this.labelFoto,
    this.rasioFoto = 1,
    this.ikonCadangan = Icons.image_outlined,
    this.onTap,
    this.idPenyedia,
    this.terjual,
  });

  final String fotoUrl;
  final String judul;
  final String deskripsi;

  /// Teks harga, mis. "Rp 1.000.000 - Rp 20.000.000 / paket".
  final String harga;
  final double rating;
  final int jumlahUlasan;
  final String lokasi;

  /// Label kecil di pojok foto (mis. "Grade A"); null = tanpa label.
  final String? labelFoto;
  final double rasioFoto;
  final IconData ikonCadangan;
  final VoidCallback? onTap;

  /// Id sanggar / pemusik: angka "terjual" mengikuti [TerjualKatalog]
  /// secara real-time. [terjual] = angka dari daftar katalog.
  final String? idPenyedia;
  final int? terjual;

  static const double _radius = 12;
  static const double _ukuranHarga = 14;

  // Tinggi baris teks (fontSize x height) sebelum skala teks.
  static const double _tinggiJudul = 15 * 1.3;
  static const double _tinggiDeskripsi = 12.5 * 1.3;
  static const double _tinggiHarga = _ukuranHarga * 1.3 * 2;
  static const double _tinggiUlasan = 11.5 * 1.3;

  /// Tinggi bagian teks di bawah foto, mengikuti skala teks perangkat.
  static double tinggiInfo(BuildContext context) {
    final skala = MediaQuery.textScalerOf(context).scale(1);
    const tetap = 10 + 12 + 3 + 6 + 6 + 2; // padding + jarak + border
    return tetap +
        (_tinggiJudul + _tinggiDeskripsi + _tinggiHarga + _tinggiUlasan) *
            skala +
        4; // cadangan pembulatan
  }

  /// Tinggi kartu utuh untuk lebar [lebar].
  static double tinggi(
    BuildContext context,
    double lebar, {
    double rasio = 1,
  }) => lebar / rasio + tinggiInfo(context);

  @override
  Widget build(BuildContext context) {
    final skala = MediaQuery.textScalerOf(context).scale(1);

    // Performa raster (kartu ini berjajar di grid Sanggar / Pemusik dan
    // daftar horizontal Beranda):
    //   - klip sudut lewat ClipRRect (rounded-rect, cepat di GPU), bukan
    //     Material(shape:) yang mengklip dengan path;
    //   - garis tepi digambar di depan isi (foregroundDecoration) jadi
    //     foto tidak perlu klip kedua;
    //   - tanpa bayangan blur: blur per kartu mahal saat menggulir /
    //     transisi halaman, garis tepi sudah memisahkan kartu dari latar.
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: _sudut,
      ),
      foregroundDecoration: const BoxDecoration(
        borderRadius: _sudut,
        border: Border.fromBorderSide(BorderSide(color: AppColors.line)),
      ),
      child: ClipRRect(
        borderRadius: _sudut,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(aspectRatio: rasioFoto, child: _sampul()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        judul,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.ink,
                          height: 1.3,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          deskripsi,
                          lokasi,
                        ].where((e) => e.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey[600],
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Ruang harga tetap 2 baris: rentang panjang tidak
                      // menggeser baris ulasan antar-kartu.
                      SizedBox(
                        height: _tinggiHarga * skala,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: HargaTeks(harga, ukuran: _ukuranHarga),
                        ),
                      ),
                      const SizedBox(height: 6),
                      BarisUlasanKatalog(
                        rating: rating,
                        jumlahUlasan: jumlahUlasan,
                        idPenyedia: idPenyedia,
                        terjual: terjual,
                      ),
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

  static const _sudut = BorderRadius.all(Radius.circular(_radius));

  Widget _sampul() {
    final cadangan = ColoredBox(
      color: AppColors.creamDeep,
      child: Center(
        child: Icon(ikonCadangan, color: AppColors.orange, size: 36),
      ),
    );

    // Sudut atas foto sudah terpotong oleh ClipRRect kartu.
    return Stack(
      fit: StackFit.expand,
      children: [
        fotoUrl.isEmpty
            ? cadangan
            : GambarJaringan(
                fotoUrl,
                latar: AppColors.creamDeep,
                saatGagal: cadangan,
                rasioDecodeMaks: GambarJaringan.rasioFotoKamera,
                // Tanpa pudar: selama pudar, setiap foto dilukis lewat
                // lapisan opasitas (saveLayer) -- belasan sekaligus saat
                // grid pertama tampil bersamaan dengan transisi halaman.
                pudarMasuk: Duration.zero,
              ),
        // Gradasi halus di bawah foto: kesan dalam, tanpa menutupi foto.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.55, 1],
              colors: [Color(0x00000000), Color(0x2E000000)],
            ),
          ),
        ),
        if (labelFoto != null)
          Positioned(
            top: 8,
            left: 8,
            // Label tanpa bayangan blur: garis tepi tipis yang lebih
            // pekat cukup memisahkannya dari foto.
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xE6FFFFFF),
                borderRadius: BorderRadius.all(Radius.circular(8)),
                border: Border.fromBorderSide(
                  BorderSide(color: Color(0x1F16130F), width: 0.6),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  labelFoto!,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.orangeDeep,
                  ),
                ),
              ),
            ),
          ),
        const Positioned(
          top: 8,
          right: 8,
          child: IndikatorJelajahKatalog(),
        ),
      ],
    );
  }
}

/// Baris info kartu katalog (gaya Tokopedia / Lazada); lokasi ada di
/// baris subjudul kartu:
///
///   ★ 5.0 | 1 ulasan · 12 terjual
///   Belum ada ulasan · 0 terjual
///
/// Angka terjual dari [TerjualKatalog] (real-time) untuk [idPenyedia];
/// [terjual] (dari daftar katalog) dipakai selama peta itu belum dimuat.
/// Bagian "terjual" hanya disembunyikan bila angkanya belum / gagal
/// dimuat (mis. migrasi 20261010000000_jumlah_terjual belum dijalankan),
/// supaya tidak tampil 0 yang keliru.
class BarisUlasanKatalog extends StatelessWidget {
  const BarisUlasanKatalog({
    super.key,
    required this.rating,
    required this.jumlahUlasan,
    this.idPenyedia,
    this.terjual,
  });

  final double rating;
  final int jumlahUlasan;
  final String? idPenyedia;
  final int? terjual;

  @override
  Widget build(BuildContext context) {
    if (idPenyedia == null) return _teks(context, terjual);
    // Hanya baris ini yang dibangun ulang saat angka terjual berubah.
    return ListenableBuilder(
      listenable: TerjualKatalog.instance,
      builder: (context, _) =>
          _teks(context, TerjualKatalog.instance.jumlah(idPenyedia) ?? terjual),
    );
  }

  Widget _teks(BuildContext context, int? terjual) {
    final l10n =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('id'));
    String isi(String kunci, String n) => l10n.translate(kunci, args: {'n': n});

    final adaUlasan = jumlahUlasan > 0 && rating >= 1;
    final teksTerjual = terjual != null
        ? isi(
            'cardSold',
            TerjualTeks.ringkas(
              terjual,
              inggris: l10n.locale.languageCode == 'en',
            ),
          )
        : null;

    return Text.rich(
      TextSpan(
        children: [
          if (adaUlasan) ...[
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.only(right: 2),
                child: Icon(
                  Icons.star_rounded,
                  size: 14,
                  color: Color(0xFFF5A524),
                ),
              ),
            ),
            TextSpan(
              text: rating.toStringAsFixed(1),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            TextSpan(text: ' | ${isi('cardReviews', '$jumlahUlasan')}'),
          ] else
            TextSpan(text: l10n.translate('cardNoReviews')),
          if (teksTerjual != null) TextSpan(text: ' · $teksTerjual'),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11.5, color: Colors.grey[600], height: 1.3),
    );
  }
}
