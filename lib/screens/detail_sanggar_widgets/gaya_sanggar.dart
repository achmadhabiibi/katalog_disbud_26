import 'package:flutter/material.dart';

// ============================================================
// GAYA BERSAMA HALAMAN DETAIL SANGGAR
// ============================================================
//
// Palet (Tokopedia Luxury Edition) & konstanta tata letak yang dipakai
// semua bagian di folder ini, supaya warna tidak menyimpang antarbagian.
// ============================================================

abstract final class PaletSanggar {
  static const Color primary = Color(0xFFFF7A00); // Toko / DisBud Warm Amber
  static const Color primaryDark = Color(0xFFE06500);
  static const Color bgGrey = Color(0xFFF3F4F6); // Tokopedia Section Spacer
  static const Color textDark = Color(0xFF212121);
  static const Color textMuted = Color(0xFF6D7588);
  static const Color border = Color(0xFFE5E7EB);
}

/// Judul setiap bagian halaman ("Tentang Sanggar", "Lokasi Sanggar", ...).
const TextStyle gayaJudulBagian = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: PaletSanggar.textDark,
);

/// Jumlah item yang tampil sebelum "Lihat Semua" (karya & prestasi).
const int jumlahPratinjauDaftar = 4;

/// Spacer abu-abu setinggi 8 px di antara bagian halaman.
class PembatasBagian extends StatelessWidget {
  const PembatasBagian({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: double.infinity,
      height: 8,
      child: ColoredBox(color: PaletSanggar.bgGrey),
    );
  }
}
