import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'kilau_memuat.dart';

// ============================================================
// GAMBAR JARINGAN (cache disk + decode seukuran tampilan)
// ============================================================
//
// Pengganti Image.network untuk foto katalog:
//   - disimpan di cache disk (cached_network_image), jadi foto yang
//     sama tidak diunduh ulang saat kembali ke halaman/menggulir;
//   - di-decode seukuran kotak tampilnya (memCacheWidth), bukan
//     resolusi asli kamera. Foto 4000 px di kartu 180 dp cukup
//     di-decode ~1100 px: hemat RAM dan waktu raster per frame.
//
// Lebar decode untuk BoxFit.cover memperhitungkan foto lanskap
// hingga 16:9 (dibatasi tinggi kotak) supaya tetap tajam; hanya
// lebar yang diset sehingga rasio asli foto terjaga.
//
// Selama dimuat tampil KilauMemuat (shimmer) berwarna [latar]; foto
// yang sudah ada di cache memori langsung tampil tanpa kilau.
// ============================================================

class GambarJaringan extends StatelessWidget {
  const GambarJaringan(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.latar = const Color(0xFFF3F4F6),
    this.saatGagal,
    this.skalaDecode = 1,
    this.pudarMasuk = const Duration(milliseconds: 250),
    this.lebarTampil,
    this.tinggiTampil,
    this.rasioDecodeMaks = rasioFotoLebar,
    this.kilau = true,
  });

  /// Rasio terlebar yang dijaga tetap tajam pada BoxFit.cover: foto
  /// lanskap 16:9 di kotak besar (hero, galeri).
  static const rasioFotoLebar = 16 / 9;

  /// Untuk thumbnail kartu/daftar: foto kamera umumnya 4:3, jadi kotak
  /// persegi 170 dp (3x) di-decode ~680 px, bukan ~910 px (16:9) --
  /// ~45% piksel lebih sedikit per foto. Foto 16:9 tetap ~75% tajam,
  /// tidak terlihat pada ukuran kartu.
  static const rasioFotoKamera = 4 / 3;

  final String url;
  final BoxFit fit;

  /// Warna kotak selama foto dimuat (dan saat gagal tanpa [saatGagal]).
  final Color latar;

  /// Tampilan bila foto gagal dimuat.
  final Widget? saatGagal;

  /// > 1 untuk foto yang bisa diperbesar (galeri layar penuh).
  final double skalaDecode;

  final Duration pudarMasuk;

  /// Ukuran tampil (dp) bila sudah diketahui pemanggil. Wajib diisi bila
  /// foto berada di dalam IntrinsicHeight/IntrinsicWidth: tanpa ini
  /// ukuran diukur lewat LayoutBuilder, yang tidak mendukung
  /// pengukuran intrinsik. [tinggiTampil] cukup perkiraan atas.
  final double? lebarTampil;
  final double? tinggiTampil;

  /// Lihat [rasioFotoLebar] / [rasioFotoKamera]. Hanya lebar decode
  /// (memCacheWidth) yang diset: mengisi juga memCacheHeight membuat
  /// ResizeImage memaksa ukuran persis sehingga foto terdistorsi.
  final double rasioDecodeMaks;

  /// Kilau (shimmer) selama foto dimuat. Matikan untuk penampil layar
  /// penuh BoxFit.contain: kotaknya selebar layar, jauh lebih besar
  /// dari foto yang nanti tampil.
  final bool kilau;

  int? _lebarDecode(double? lebar, double? tinggi, double dpr) {
    double? logis;
    if (fit == BoxFit.cover && tinggi != null) {
      logis = math.max(lebar ?? 0, tinggi * rasioDecodeMaks);
    } else {
      logis = lebar;
    }
    if (logis == null || logis <= 0) return null;
    return (logis * dpr * skalaDecode).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final kosong = ColoredBox(color: latar);
    final url = this.url.trim();
    if (url.isEmpty) return saatGagal ?? kosong;

    final dpr = MediaQuery.devicePixelRatioOf(context);

    Widget gambar({double? lebar, double? tinggi, int? lebarDecode}) {
      return CachedNetworkImage(
        imageUrl: url,
        fit: fit,
        width: lebar,
        height: tinggi,
        memCacheWidth: lebarDecode,
        fadeInDuration: pudarMasuk,
        fadeOutDuration: Duration.zero,
        placeholder: (_, _) => kilau ? KilauMemuat(warna: latar) : kosong,
        errorWidget: (_, _, _) => saatGagal ?? kosong,
      );
    }

    // Ukuran dari pemanggil: tanpa LayoutBuilder (aman untuk intrinsik);
    // ukuran tampil mengikuti induk seperti Image.network biasa.
    if (lebarTampil != null) {
      return gambar(lebarDecode: _lebarDecode(lebarTampil, tinggiTampil, dpr));
    }

    return LayoutBuilder(
      builder: (context, c) {
        final lebar = c.hasBoundedWidth ? c.maxWidth : null;
        final tinggi = c.hasBoundedHeight ? c.maxHeight : null;
        return gambar(
          lebar: lebar,
          tinggi: tinggi,
          lebarDecode: _lebarDecode(lebar, tinggi, dpr),
        );
      },
    );
  }
}

// ============================================================
// LOGO CADANGAN (foto kosong / gagal dimuat)
// ============================================================
//
// Logo Dinas Kebudayaan di tengah kotak, pengganti foto/logo yang
// URL-nya kosong atau gagal dimuat, supaya tidak tampil kotak kosong
// atau ikon gambar rusak. Di-decode seukuran tampilnya.
// ============================================================

class LogoCadangan extends StatelessWidget {
  const LogoCadangan({
    super.key,
    this.latar = const Color(0xFFF3F4F6),
    this.skala = 0.7,
    this.opasitas = 1,
  });

  static const aset = 'assets/images/logo.png';

  final Color latar;

  /// Porsi lebar & tinggi kotak yang boleh diisi logo.
  final double skala;

  /// < 1 untuk latar besar (hero) supaya logo tidak terlalu mencolok.
  final double opasitas;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: latar,
      child: LayoutBuilder(
        builder: (context, c) {
          final lebar = c.hasBoundedWidth ? c.maxWidth * skala : 96.0;
          final tinggi = c.hasBoundedHeight ? c.maxHeight * skala : lebar;
          return Center(
            child: SizedBox(
              width: lebar,
              height: tinggi,
              child: Opacity(
                opacity: opasitas,
                child: Image.asset(
                  aset,
                  fit: BoxFit.contain,
                  cacheWidth: (lebar * dpr).ceil(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// GAMBAR MEMORI (foto pilihan pengguna, belum diunggah)
// ============================================================
//
// Pengganti Image.memory untuk pratinjau foto dari galeri/kamera, yang
// bisa beresolusi kamera penuh (4000 px = ~48 MB RGBA). Di-decode
// seukuran kotak tampilnya dengan aturan yang sama seperti
// GambarJaringan, jadi tetap tajam pada BoxFit.cover.
// ============================================================

class GambarMemori extends StatelessWidget {
  const GambarMemori(
    this.bytes, {
    super.key,
    this.fit = BoxFit.cover,
    this.lebarTampil,
    this.tinggiTampil,
  });

  final Uint8List bytes;
  final BoxFit fit;

  /// Ukuran tampil (dp) bila sudah diketahui; tanpa ini diukur lewat
  /// LayoutBuilder.
  final double? lebarTampil;
  final double? tinggiTampil;

  int? _lebarDecode(double? lebar, double? tinggi, double dpr) {
    final logis = fit == BoxFit.cover && tinggi != null
        ? math.max(lebar ?? 0, tinggi * GambarJaringan.rasioFotoLebar)
        : lebar;
    if (logis == null || logis <= 0) return null;
    return (logis * dpr).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);

    if (lebarTampil != null) {
      return Image.memory(
        bytes,
        fit: fit,
        gaplessPlayback: true,
        cacheWidth: _lebarDecode(lebarTampil, tinggiTampil, dpr),
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        final lebar = c.hasBoundedWidth ? c.maxWidth : null;
        final tinggi = c.hasBoundedHeight ? c.maxHeight : null;
        return Image.memory(
          bytes,
          fit: fit,
          width: lebar,
          height: tinggi,
          gaplessPlayback: true,
          cacheWidth: _lebarDecode(lebar, tinggi, dpr),
        );
      },
    );
  }
}
