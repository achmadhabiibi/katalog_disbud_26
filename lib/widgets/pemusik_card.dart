import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../utils/foto_sanggar.dart';
import '../utils/harga.dart';
import '../utils/localized_data.dart';
import '../utils/lokasi.dart';
import 'katalog_card.dart';
import '../l10n/localized_text.dart';

// ============================================================
// PEMUSIK CARD
// ============================================================
//
// Kartu katalog pemusik gaya Tokopedia (lihat KatalogCard), dipakai di
// Beranda dan katalog pemusik. Tinggi kartu untuk grid:
// [PemusikCard.gridExtent].
// ============================================================

class PemusikCard extends StatelessWidget {
  final Map<String, dynamic> pemusik;
  final VoidCallback? onTap;
  final double rasioFoto;

  const PemusikCard({
    super.key,
    required this.pemusik,
    this.onTap,
    this.rasioFoto = 1,
  });

  static double gridExtent(
    BuildContext context,
    double lebar, {
    double rasioFoto = 1,
  }) => KatalogCard.tinggi(context, lebar, rasio: rasioFoto);

  @override
  Widget build(BuildContext context) {
    return KatalogCard.dariIsi(
      isi(context, pemusik),
      rasioFoto: rasioFoto,
      onTap: onTap,
    );
  }

  /// Isi kartu dari satu baris pemusik (dipakai juga KartuFeed Beranda).
  static IsiKatalog isi(BuildContext context, Map<String, dynamic> pemusik) {
    // Kolom asli di Supabase adalah nama_musisi, bukan nama_pemusik.
    final l10n = AppLocalizations.of(context);
    final nama = localizedDataValue(
      context,
      pemusik,
      idKeys: const ['nama_musisi', 'nama_panggung'],
      enKeys: const ['nama_musisi_en', 'nama_panggung_en', 'english_name'],
      fallback: l10n.translate('defaultMusicianName'),
    );

    // Tidak ada kolom 'tagline': nama panggung, lalu genre pertama.
    final namaPanggung = localizedDataValue(
      context,
      pemusik,
      idKeys: const ['nama_panggung'],
      enKeys: const ['nama_panggung_en'],
      fallback: '',
    ).trim();
    final genre = localizedDataList(
      context,
      pemusik,
      idKeys: const ['genre_musik'],
      enKeys: const ['genre_musik_en'],
    );
    final jenis = pemusik['jenis_pemusik'] == 'komunitas'
        ? l10n.translate('community')
        : l10n.translate('solo');
    final deskripsi = namaPanggung.isNotEmpty && namaPanggung != nama
        ? namaPanggung
        : (genre.isNotEmpty
              ? genre.join(', ')
              : tr('Pemusik $jenis', '$jenis Musician'));

    return IsiKatalog(
      fotoUrl: urlFotoValid(pemusik['foto_profil_url']).isNotEmpty
          ? urlFotoValid(pemusik['foto_profil_url'])
          : urlFotoValid(pemusik['foto_url']),
      judul: nama,
      deskripsi: deskripsi,
      harga: teksHarga(
        min: hargaValid(pemusik['harga_min']),
        max: hargaValid(pemusik['harga_max']),
        label: [pemusik['harga_label']],
      ),
      rating: (pemusik['rating_average'] as num?)?.toDouble() ?? 0,
      jumlahUlasan: (pemusik['rating_count'] as num?)?.toInt() ?? 0,
      lokasi: lokasiSingkat(pemusik['alamat_lengkap']),
      labelFoto: jenis,
      ikonCadangan: Icons.music_note_rounded,
      idPenyedia: pemusik['id']?.toString(),
      terjual: (pemusik['jumlah_terjual'] as num?)?.toInt(),
    );
  }
}
