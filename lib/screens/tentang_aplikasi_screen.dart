import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../theme/app_theme.dart';

// ============================================================
// TENTANG APLIKASI
// ============================================================
//
// Pengganti showAboutDialog di Pengaturan: logo, kenalan singkat
// dengan Katalog Disbud, tiga keunggulan, versi, dan lisensi pustaka
// (showLicensePage, sama seperti dialog bawaan sebelumnya).
// ============================================================

class TentangAplikasiScreen extends StatelessWidget {
  const TentangAplikasiScreen({super.key});

  /// Sama dengan versi yang ditampilkan dialog Tentang sebelumnya.
  static const versi = '1.0.0';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          tr('Tentang Aplikasi', 'About the App'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.line),
              boxShadow: AppShadow.card,
            ),
            child: Column(
              children: [
                Image.asset(
                  'assets/images/logo.png',
                  height: 72,
                  cacheHeight: (72 * MediaQuery.devicePixelRatioOf(context))
                      .ceil(),
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.theater_comedy_rounded,
                    size: 64,
                    color: AppColors.orange,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Katalog Disbud',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'Seniman tradisional pilihan, sekali ketuk',
                    'Hand-picked traditional artists, one tap away',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.orangeDeep,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr(
                    'Katalog Disbud hadir biar kamu gak perlu bingung lagi '
                        'nyari seniman tradisional buat bikin acaramu makin '
                        'meriah! Dari pertunjukan pernikahan sampai event '
                        'kantor, semua sanggar dan pemusik pilihan ada di sini.',
                    'Katalog Disbud is here so you never have to struggle to '
                        'find traditional artists to make your event more '
                        'festive! From wedding performances to office events, '
                        'all the best dance studios and musicians are right '
                        'here.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: [
                _Keunggulan(
                  icon: Icons.theater_comedy_outlined,
                  judul: tr(
                    'Sanggar & pemusik terkurasi',
                    'Curated studios & musicians',
                  ),
                  isi: tr(
                    'Grade A buat panggung besar, Grade B buat acara hangat '
                        'dengan bajet fleksibel.',
                    'Grade A for big stages, Grade B for warm events on a '
                        'flexible budget.',
                  ),
                ),
                const Divider(height: 1, color: AppColors.line),
                _Keunggulan(
                  icon: Icons.chat_bubble_outline_rounded,
                  judul: tr('Pesan & ngobrol langsung', 'Book & chat directly'),
                  isi: tr(
                    'Pilih paket, checkout, dan diskusikan konsep acara '
                        'langsung dengan pengelolanya.',
                    'Pick a package, check out, and discuss your event '
                        'concept directly with the manager.',
                  ),
                ),
                const Divider(height: 1, color: AppColors.line),
                _Keunggulan(
                  icon: Icons.rate_review_outlined,
                  judul: tr(
                    'Ulasan dari pemesan asli',
                    'Real customer reviews',
                  ),
                  isi: tr(
                    'Lihat foto & cerita dari acara sebelumnya sebelum '
                        'memutuskan.',
                    'See photos & stories from past events before you decide.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Center(
            child: Text(
              '${tr('Versi', 'Version')} $versi',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              tr(
                'Aplikasi layanan budaya dan kesenian.',
                'An app for cultural and arts services.',
              ),
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'Katalog Disbud',
                applicationVersion: versi,
              ),
              style: TextButton.styleFrom(foregroundColor: AppColors.orange),
              child: Text(tr('Lisensi Open Source', 'Open Source Licenses')),
            ),
          ),
        ],
      ),
    );
  }
}

class _Keunggulan extends StatelessWidget {
  const _Keunggulan({
    required this.icon,
    required this.judul,
    required this.isi,
  });

  final IconData icon;
  final String judul;
  final String isi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.orangeTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: AppColors.orangeDeep),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isi,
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
