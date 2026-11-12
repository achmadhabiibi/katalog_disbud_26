import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../theme/app_theme.dart';
import '../widgets/kartu_pengelolaan.dart';

// ============================================================
// DAFTAR SEBAGAI PENGELOLA (Partner Role Selection)
// ============================================================
//
// Editorial, executive layout:
// - Clean typography with hairline 1px borders and warm terracotta accents.
// - Responsive layout scaling gracefully across mobile, tablet, and desktop.
// - Unified category cards eliminating redundant lower lists.
// - Scannable editorial preparation guide and minimal profile status link.
// ============================================================

class DaftarPengelolaScreen extends StatelessWidget {
  const DaftarPengelolaScreen({super.key});

  static const Color _terracotta = Color(0xFFD9531E);
  static const Color _charcoal = Color(0xFF1B1A17);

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
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: _charcoal,
          ),
        ),
        iconTheme: const IconThemeData(color: _charcoal),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 600;
              final horizontalPadding = isDesktop ? 32.0 : 20.0;

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  16,
                  horizontalPadding,
                  48,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Section
                    Text(
                      tr(
                        'Pilih Kategori Pengelolaan',
                        'Choose a Management Category',
                      ),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: _charcoal,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        'Daftarkan Sanggar Tari atau Pemusik di Katalog Disbud agar profil, karya, dan paket pertunjukan Anda dapat dipesan secara resmi.',
                        'Register a Dance Studio or Musician on Katalog Disbud so your profile, works, and performance packages can be officially booked.',
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.55,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Unified Category Selection Cards
                    if (isDesktop)
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _CategoryCard(
                                categoryNumber: tr('KATEGORI 01', 'CATEGORY 01'),
                                title: tr(
                                  'Pengelola Sanggar Tari',
                                  'Dance Studio Manager',
                                ),
                                description: tr(
                                  'Klaim profil sanggar Anda dari katalog Disbud, atur paket pertunjukan tari, dan kelola jadwal pesanan masuk.',
                                  'Claim your studio profile from the Disbud catalog, set up dance performance packages, and manage incoming order schedules.',
                                ),
                                ctaLabel: tr(
                                  'Lanjut Daftar Sanggar',
                                  'Continue Studio Registration',
                                ),
                                onTap: () => bukaPengelolaanSanggar(context),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: _CategoryCard(
                                categoryNumber: tr('KATEGORI 02', 'CATEGORY 02'),
                                title: tr(
                                  'Pemusik & Komunitas Musik',
                                  'Musicians & Music Communities',
                                ),
                                description: tr(
                                  'Klaim atau daftarkan profil musisi perorangan maupun grup musik untuk tampil di berbagai acara budaya.',
                                  'Claim or register profiles for solo musicians or music groups to perform at various cultural events.',
                                ),
                                ctaLabel: tr(
                                  'Lanjut Daftar Pemusik',
                                  'Continue Musician Registration',
                                ),
                                onTap: () => bukaPengelolaanPemusik(context),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      _CategoryCard(
                        categoryNumber: tr('KATEGORI 01', 'CATEGORY 01'),
                        title: tr(
                          'Pengelola Sanggar Tari',
                          'Dance Studio Manager',
                        ),
                        description: tr(
                          'Klaim profil sanggar Anda dari katalog Disbud, atur paket pertunjukan tari, dan kelola jadwal pesanan masuk.',
                          'Claim your studio profile from the Disbud catalog, set up dance performance packages, and manage incoming order schedules.',
                        ),
                        ctaLabel: tr(
                          'Lanjut Daftar Sanggar',
                          'Continue Studio Registration',
                        ),
                        onTap: () => bukaPengelolaanSanggar(context),
                      ),
                      const SizedBox(height: 16),
                      _CategoryCard(
                        categoryNumber: tr('KATEGORI 02', 'CATEGORY 02'),
                        title: tr(
                          'Pemusik & Komunitas Musik',
                          'Musicians & Music Communities',
                        ),
                        description: tr(
                          'Klaim atau daftarkan profil musisi perorangan maupun grup musik untuk tampil di berbagai acara budaya.',
                          'Claim or register profiles for solo musicians or music groups to perform at various cultural events.',
                        ),
                        ctaLabel: tr(
                          'Lanjut Daftar Pemusik',
                          'Continue Musician Registration',
                        ),
                        onTap: () => bukaPengelolaanPemusik(context),
                      ),
                    ],

                    // Editorial Preparation Section
                    const SizedBox(height: 32),
                    Divider(
                      color: Colors.grey.shade200,
                      height: 1,
                      thickness: 1,
                    ),
                    const SizedBox(height: 28),
                    Text(
                      tr(
                        'Persiapan Sebelum Mendaftar',
                        'Preparation Before Registering',
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _charcoal,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _PreparationRow(
                      number: '01',
                      title: tr(
                        'Dokumen Profil / Portofolio',
                        'Profile / Portfolio Document',
                      ),
                      description: tr(
                        'Siapkan file PDF, JPG, atau PNG (maks. 10 MB) berisi profil sanggar, daftar karya, atau rekam jejak pertunjukan.',
                        'Prepare PDF, JPG, or PNG files (max 10 MB) containing studio profile, portfolio, or performance track records.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    _PreparationRow(
                      number: '02',
                      title: tr(
                        'Data Penanggung Jawab (PIC)',
                        'Person in Charge (PIC) Details',
                      ),
                      description: tr(
                        'Gunakan nama lengkap sesuai KTP serta nomor WhatsApp aktif untuk koordinasi pemesanan.',
                        'Use full legal name according to ID card and active WhatsApp number for booking coordination.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    _PreparationRow(
                      number: '03',
                      title: tr(
                        'Verifikasi Admin Pusat',
                        'Central Admin Verification',
                      ),
                      description: tr(
                        'Pengajuan ditinjau oleh Admin Dinas Kebudayaan maksimal 1×24 jam hari kerja sebelum akses dashboard dibuka.',
                        'Submissions are reviewed by the Department of Culture Admin within 1×24 business hours before dashboard access is granted.',
                      ),
                    ),

                    // Minimal Footer Help Link
                    const SizedBox(height: 36),
                    Center(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            tr(
                              'Sudah pernah mengajukan pendaftaran? ',
                              'Already submitted an application? ',
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: () {
                                if (Navigator.canPop(context)) {
                                  Navigator.pop(context);
                                }
                              },
                              child: Text(
                                tr(
                                  'Cek Status di Profil',
                                  'Check Status in Profile',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _terracotta,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Unified interactive category selection card with subtle hover and terracotta CTA.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.categoryNumber,
    required this.title,
    required this.description,
    required this.ctaLabel,
    required this.onTap,
  });

  final String categoryNumber;
  final String title;
  final String description;
  final String ctaLabel;
  final VoidCallback onTap;

  static const Color _terracotta = Color(0xFFD9531E);
  static const Color _charcoal = Color(0xFF1B1A17);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        hoverColor: _terracotta.withValues(alpha: 0.04),
        splashColor: _terracotta.withValues(alpha: 0.08),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200, width: 1),
          ),
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    categoryNumber,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: Colors.grey.shade500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _charcoal,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ctaLabel,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _terracotta,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.arrow_forward,
                    size: 16,
                    color: _terracotta,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Minimal editorial row with clean numeric indicator for preparation guidance.
class _PreparationRow extends StatelessWidget {
  const _PreparationRow({
    required this.number,
    required this.title,
    required this.description,
  });

  final String number;
  final String title;
  final String description;

  static const Color _charcoal = Color(0xFF1B1A17);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          number,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Colors.grey.shade400,
            letterSpacing: 0.5,
            height: 1.4,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _charcoal,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
