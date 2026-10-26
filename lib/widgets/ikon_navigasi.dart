import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// IKON NAVIGASI
// ============================================================
//
// Ikon garis navigasi bawah dari assets/icons/ (hitam di latar
// transparan), diwarnai polos mengikuti tema:
//
//   tidak aktif  abu redup (AppColors.textMuted)
//   aktif        jingga tua (AppColors.orangeDeep), di atas pil
//                indikator NavigationBar (orangeTint, dari tema)
//
// Warna polos lewat Image.color (tanpa ShaderMask / pendar): satu
// lukisan gambar per ikon, transisi warna singkat.
//
// Isi tiap gambar memenuhi kotaknya dengan proporsi berbeda (profil
// berupa lingkaran penuh, beranda melebar), jadi tiap ikon punya
// skala optis sendiri agar kelimanya tampak sama besar.
// ============================================================

enum JenisIkon {
  beranda('assets/icons/home.png', 1.0),
  sanggar('assets/icons/sanggar.png', 1.18),
  pemusik('assets/icons/pemusik.png', 1.12),
  chat('assets/icons/chat.png', 0.9),
  profil('assets/icons/profil.png', 0.88);

  const JenisIkon(this.aset, this.skala);

  final String aset;

  /// Pengali ukuran agar bobot visual kelima ikon seimbang.
  final double skala;
}

class IkonNavigasi extends StatelessWidget {
  const IkonNavigasi(
    this.jenis, {
    super.key,
    required this.aktif,
    this.ukuran = 26,
  });

  final JenisIkon jenis;
  final bool aktif;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final sisi = ukuran * jenis.skala;
    // Gambar di-decode seukuran tampilan (bukan 512 px penuh).
    final piksel = (sisi * MediaQuery.devicePixelRatioOf(context)).ceil();

    return SizedBox.square(
      dimension: ukuran * 1.2,
      child: Center(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(
            end: aktif ? AppColors.orangeDeep : AppColors.textMuted,
          ),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          builder: (context, warna, _) => Image.asset(
            jenis.aset,
            width: sisi,
            height: sisi,
            cacheWidth: piksel,
            filterQuality: FilterQuality.medium,
            // Bentuk dari kanal alfa gambar, warna dari tema.
            color: warna,
            colorBlendMode: BlendMode.srcIn,
          ),
        ),
      ),
    );
  }
}
