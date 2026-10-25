import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../widgets/tombol_gradien.dart';
import 'gaya_sanggar.dart';

// ============================================================
// ETALASE KARTU (dipakai Karya Tarian & Kursus)
// ============================================================

/// Gaya deskripsi di kartu etalase (tarian & kursus).
const TextStyle gayaDeskripsiKartu = TextStyle(
  fontSize: 11,
  color: PaletSanggar.textMuted,
  height: 1.2,
);

/// Etalase paket tarian & kursus: grid yang tidak menggulir sendiri
/// (ikut menggulir bersama halaman).
///   - ponsel (< 600 px): 2 kolom, childAspectRatio 0,72;
///   - tablet (600-1023 px): 3 kolom, web (>= 1024 px): 4 kolom,
///     childAspectRatio 0,85.
/// Rasio dilonggarkan bila ukuran huruf perangkat diperbesar, supaya
/// teks tidak terpotong.
///
/// Tinggi foto dihitung dari ukuran sel: sisa setelah judul, harga &
/// tombol (maks rasio 1,4), sama untuk semua kartu dalam grid. Ruang
/// yang tersisa diisi deskripsi ([TeksPengisi]), jadi tidak ada celah
/// kosong dan harga & tombol selalu di dasar kartu.
class DaftarKartuResponsif extends StatelessWidget {
  const DaftarKartuResponsif({
    super.key,
    required this.jumlah,
    required this.kartu,
    this.barisTambahan = 0,
  });

  final int jumlah;
  final Widget Function(int index, double lebar, double tinggiGambar) kartu;

  /// Baris teks tetap di luar judul (mis. jadwal kursus).
  final int barisTambahan;

  @override
  Widget build(BuildContext context) {
    const jarak = 10.0;
    final layar = MediaQuery.sizeOf(context).width;
    final ponsel = layar < 600;
    final kolom = ponsel ? 2 : (layar >= 1024 ? 4 : 3);
    final skala = MediaQuery.textScalerOf(context).scale(12.5) / 12.5;
    final rasio = (ponsel ? 0.72 : 0.85) / (1 + (skala - 1).clamp(0, 2) * 0.6);

    // Tinggi minimum bagian teks: padding & jarak + tombol (tetap) +
    // judul 2 baris, harga, dan baris tambahan (ikut skala huruf).
    final tinggiTeks =
        8 + 8 + 3 + 6 + 30 + 4 + (31.25 + 17 + barisTambahan * 16.2) * skala;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: jumlah,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: kolom,
        crossAxisSpacing: jarak,
        mainAxisSpacing: jarak,
        childAspectRatio: rasio,
      ),
      itemBuilder: (context, index) => LayoutBuilder(
        builder: (context, sel) {
          final lebar = sel.maxWidth;
          final tinggiGambar = (sel.maxHeight - tinggiTeks)
              .clamp(0.0, lebar / 1.4)
              .toDouble();
          return kartu(index, lebar, tinggiGambar);
        },
      ),
    );
  }
}

/// Bingkai kartu etalase: putih, sudut 10, garis tipis & bayangan halus.
class BingkaiKartuEtalase extends StatelessWidget {
  const BingkaiKartuEtalase({
    super.key,
    required this.onTap,
    required this.child,
  });

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: PaletSanggar.border, width: 0.8),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// Dua tombol di dasar kartu etalase: "Detail" (garis) & aksi utama
/// (gradien), mis. "Pesan" atau "Daftar".
class BarisTombolKartu extends StatelessWidget {
  const BarisTombolKartu({
    super.key,
    required this.onDetail,
    required this.labelAksi,
    required this.onAksi,
  });

  final VoidCallback onDetail;
  final String labelAksi;
  final VoidCallback onAksi;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 30,
            child: OutlinedButton(
              onPressed: onDetail,
              style: OutlinedButton.styleFrom(
                foregroundColor: PaletSanggar.primary,
                side: const BorderSide(color: PaletSanggar.primary),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tr('Detail', 'Details'),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: TombolGradien(
            onPressed: onAksi,
            height: 30,
            radius: 6,
            ringkas: true,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(labelAksi, style: const TextStyle(fontSize: 10)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Teks yang mengisi sisa tinggi kartu: sebanyak baris yang muat (maks
/// [maks]), sisanya "…". Tanpa ini kartu ber-childAspectRatio tetap
/// menyisakan celah kosong (deskripsi pendek) atau overflow (panjang).
class TeksPengisi extends StatelessWidget {
  const TeksPengisi(this.teks, {super.key, required this.gaya});

  final String teks;
  final TextStyle gaya;

  static const maks = 3;

  @override
  Widget build(BuildContext context) {
    if (teks.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, c) {
        final tinggiBaris =
            MediaQuery.textScalerOf(context).scale(gaya.fontSize ?? 14) *
            (gaya.height ?? 1.2);
        final baris = (c.maxHeight / tinggiBaris).floor().clamp(0, maks);
        if (baris == 0) return const SizedBox.shrink();
        return Text(
          teks,
          maxLines: baris,
          overflow: TextOverflow.ellipsis,
          style: gaya,
        );
      },
    );
  }
}

/// Pengganti foto karya tari yang kosong / gagal dimuat.
class KaryaPlaceholder extends StatelessWidget {
  const KaryaPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(Icons.theater_comedy, color: Color(0xFFD1D5DB), size: 36),
    );
  }
}

/// Tombol putar bundar di atas foto tarian yang punya video YouTube.
class TombolPutarVideo extends StatelessWidget {
  const TombolPutarVideo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black54,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.play_arrow_rounded,
        color: Colors.white,
        size: 36,
      ),
    );
  }
}
