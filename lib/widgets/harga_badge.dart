import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// HARGA BADGE
// ============================================================
//
// Chip harga "Mulai dari Rp ..." berwarna aksen utama, pengganti
// teks samar seperti "Sesuai Paket" pada kartu & halaman detail.
// [besar] untuk judul harga di halaman detail; [satuan] mis. "/ acara".
// ============================================================

class HargaBadge extends StatelessWidget {
  const HargaBadge(this.label, {super.key, this.satuan, this.besar = false});

  final String label;
  final String? satuan;
  final bool besar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: besar
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.orangeTint,
        borderRadius: BorderRadius.circular(besar ? 12 : 8),
        border: Border.all(color: AppColors.orangeSoft),
      ),
      child: Text.rich(
        TextSpan(
          text: label,
          children: [
            if (satuan != null)
              TextSpan(
                text: ' $satuan',
                style: TextStyle(
                  fontSize: besar ? 12 : 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: besar ? 15 : 11,
          fontWeight: FontWeight.w800,
          color: AppColors.orangeDeep,
          letterSpacing: -0.1,
        ),
      ),
    );
  }
}
