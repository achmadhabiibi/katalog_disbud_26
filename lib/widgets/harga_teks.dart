import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// HARGA TEKS
// ============================================================
//
// Harga tanpa kotak/chip, tebal berwarna aksen (gaya kartu Tokopedia):
// "Rp 1.000.000 - Rp 20.000.000 / paket". Satuan di belakang " / "
// tampil lebih kecil dan lebih tipis supaya angkanya yang menonjol.
// ============================================================

class HargaTeks extends StatelessWidget {
  const HargaTeks(
    this.teks, {
    super.key,
    this.ukuran = 14,
    this.maxLines = 2,
    this.warna = AppColors.orangeDeep,
  });

  final String teks;
  final double ukuran;
  final int maxLines;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    final pisah = teks.lastIndexOf(' / ');
    final angka = pisah < 0 ? teks : teks.substring(0, pisah);
    final satuan = pisah < 0 ? '' : teks.substring(pisah);

    return Text.rich(
      TextSpan(
        text: angka,
        children: [
          if (satuan.isNotEmpty)
            TextSpan(
              text: satuan,
              style: TextStyle(
                fontSize: ukuran * 0.78,
                fontWeight: FontWeight.w600,
                color: AppColors.inkSoft,
              ),
            ),
        ],
      ),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: ukuran,
        fontWeight: FontWeight.w800,
        color: warna,
        height: 1.3,
        letterSpacing: -0.2,
      ),
    );
  }
}
