import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../theme/app_theme.dart';
import '../widgets/kartu_pengelolaan.dart';

// ============================================================
// DAFTAR SEBAGAI PENGELOLA (Profil > Menu Lainnya > Daftar Pengelola)
// ============================================================
//
// Satu pintu pendaftaran pengelola: pilih Sanggar Tari (Daftar Akun
// Sanggar) atau Pemusik (Daftar Akun Pemusik); keduanya diverifikasi
// Admin Pusat. Pilihan yang sama dengan kartu panduan di Beranda
// (widgets/kartu_pengelolaan.dart); kedua layar tujuan melayani akun
// yang sudah masuk maupun tamu.
// ============================================================

class DaftarPengelolaScreen extends StatelessWidget {
  const DaftarPengelolaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          tr('Daftar sebagai Pengelola', 'Register as a Manager'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
        children: [
          Text(
            tr('Pilih Kategori Pengelolaan', 'Choose a Management Category'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Daftarkan Sanggar Tari atau Pemusik di Katalog Disbud agar '
                  'profil, karya, dan paket Anda tampil dan bisa dipesan.',
              'Register a Dance Studio or Musician on Katalog Disbud so your '
                  'profile, works and packages appear and can be booked.',
            ),
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 18),
          PilihanKategoriPengelolaan(
            onPilih: (bukaLayar) => bukaLayar(context),
          ),
          const SizedBox(height: 22),
          const _Langkah(
            nomor: '1',
            judulId: 'Sanggar Tari',
            judulEn: 'Dance Studio',
            isiId:
                'Pilih sanggar Anda dari katalog, isi data PIC, lalu unggah '
                'Dokumen Profil Sanggar. Admin Pusat memverifikasi sebelum '
                'Dashboard Sanggar dibuka.',
            isiEn:
                'Choose your studio from the catalog, fill in the PIC details '
                'and upload the Studio Profile Document. The Central Admin '
                'verifies it before the Studio Dashboard opens.',
          ),
          const SizedBox(height: 12),
          const _Langkah(
            nomor: '2',
            judulId: 'Pemusik',
            judulEn: 'Musician',
            isiId:
                'Isi profil pemusik dan data PIC, lalu unggah Dokumen Profil / '
                'Portofolio. Admin Pusat memverifikasi sebelum Dashboard '
                'Pemusik dibuka.',
            isiEn:
                'Fill in the musician profile and PIC details, then upload '
                'the Profile / Portfolio Document. The Central Admin verifies '
                'it before the Musician Dashboard opens.',
          ),
        ],
      ),
    );
  }
}

/// Penjelasan singkat alur tiap kategori.
class _Langkah extends StatelessWidget {
  const _Langkah({
    required this.nomor,
    required this.judulId,
    required this.judulEn,
    required this.isiId,
    required this.isiEn,
  });

  final String nomor;
  final String judulId, judulEn, isiId, isiEn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.orangeTint,
              shape: BoxShape.circle,
            ),
            child: Text(
              nomor,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.orangeDeep,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(judulId, judulEn),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  tr(isiId, isiEn),
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
