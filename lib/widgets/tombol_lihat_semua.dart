import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

// ============================================================
// LIHAT SEMUA / SEMBUNYIKAN (daftar pilihan paket)
// ============================================================
//
// Dipakai daftar pilihan paket di Pesan Pemusik
// (booking_pemusik_screen.dart) dan Pesan Paket sanggar
// (pilih_paket_screen.dart): saat tertutup hanya [batasDaftarRingkas]
// kartu pertama yang tampil.
// ============================================================

/// Jumlah kartu yang tampil sebelum "Lihat Semua Layanan" ditekan.
const batasDaftarRingkas = 3;

/// [daftar] dipotong ke [batasDaftarRingkas] item bila belum [terbuka].
List<T> daftarRingkas<T>(List<T> daftar, {required bool terbuka}) =>
    terbuka || daftar.length <= batasDaftarRingkas
    ? daftar
    : daftar.sublist(0, batasDaftarRingkas);

/// Tampil hanya bila [jumlah] melebihi [batasDaftarRingkas].
class TombolLihatSemua extends StatelessWidget {
  const TombolLihatSemua({
    super.key,
    required this.terbuka,
    required this.jumlah,
    required this.onTap,
    this.warna = const Color(0xFFE87519),
  });

  final bool terbuka;
  final int jumlah;
  final VoidCallback onTap;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    if (jumlah <= batasDaftarRingkas) return const SizedBox.shrink();

    return Center(
      child: TextButton.icon(
        onPressed: onTap,
        // Ikon di kanan teks.
        iconAlignment: IconAlignment.end,
        icon: Icon(
          terbuka ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
          size: 20,
        ),
        label: Text(
          terbuka
              ? tr('Sembunyikan', 'Hide')
              : tr(
                  'Lihat Semua Layanan ($jumlah)',
                  'See All Services ($jumlah)',
                ),
        ),
        style: TextButton.styleFrom(
          foregroundColor: warna,
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
