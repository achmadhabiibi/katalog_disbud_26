import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// IKON NAVIGASI
// ============================================================
//
// Ikon navigasi bawah dari gambar garis di assets/icons/ (hitam di
// latar transparan), diwarnai ulang mengikuti tema:
//
//   tidak aktif  abu-abu redup
//   aktif        gradasi emas-jingga + pendar lembut, sedikit membesar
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

  static const _emas = [
    AppColors.yellow,
    AppColors.orange,
    AppColors.orangeDeep,
  ];

  @override
  Widget build(BuildContext context) {
    final sisi = ukuran * jenis.skala;
    // Gambar di-decode seukuran tampilan (bukan 512 px penuh).
    final piksel = (sisi * MediaQuery.devicePixelRatioOf(context)).ceil();

    final gambar = Image.asset(
      jenis.aset,
      width: sisi,
      height: sisi,
      cacheWidth: piksel,
      filterQuality: FilterQuality.medium,
      // Warna diganti ShaderMask; bentuk dari kanal alfa gambar.
      color: Colors.white,
    );

    return SizedBox.square(
      dimension: ukuran * 1.2,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: aktif ? 1 : 0),
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
        child: gambar,
        builder: (context, t, gambar) => Stack(
          alignment: Alignment.center,
          children: [
            // Pendar lembut di belakang ikon aktif.
            if (t > 0)
              Container(
                width: ukuran * 1.2,
                height: ukuran * 1.2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.orange.withValues(alpha: 0.16 * t),
                      AppColors.orange.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            Transform.scale(
              scale: 1 + 0.06 * t,
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (kotak) => LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    for (final c in _emas) Color.lerp(AppColors.muted, c, t)!,
                  ],
                ).createShader(kotak),
                child: gambar,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
