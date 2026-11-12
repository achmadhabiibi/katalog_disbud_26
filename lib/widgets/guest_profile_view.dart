import 'package:flutter/material.dart';

import '../auth/auth_guard.dart';
import '../auth/register_screen.dart';
import '../l10n/localized_text.dart';
import '../screens/daftar_pengelola_screen.dart';

// ============================================================
// TAMPILAN PROFIL TAMU (UNAUTHENTICATED PROFILE VIEW)
// ============================================================
//
// Editorial, clean, balanced layout:
// - Tanpa 3 pastel icon feature boxes atau heavy dark-brown banners.
// - Menggunakan tipografi tajam, hairline 1px (Colors.grey.shade200),
//   whitespace proporsional, dan aksen terakota (#D9531E).
// - Responsif dengan ConstrainedBox(maxWidth: 560) dan padding adaptif.
// ============================================================

class GuestProfileView extends StatelessWidget {
  final VoidCallback? onLogin;
  final VoidCallback? onRegister;
  final VoidCallback? onPartnerRegister;
  final List<Widget>? bottomWidgets;

  const GuestProfileView({
    super.key,
    this.onLogin,
    this.onRegister,
    this.onPartnerRegister,
    this.bottomWidgets,
  });

  static const Color _terracotta = Color(0xFFD9531E);
  static const Color _charcoal = Color(0xFF1B1A17);
  static const Color _cardPartnerBg = Color(0xFFFAF7F2);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = MediaQuery.sizeOf(context).width >= 600;
            final horizontalPadding = isDesktop ? 32.0 : 20.0;

            return ListView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                16,
                horizontalPadding,
                36,
              ),
              children: [
                _buildWelcomeAuthCard(context),
                const SizedBox(height: 16),
                _buildPartnerOnboardingCard(context),
                ...?bottomWidgets,
              ],
            );
          },
        ),
      ),
    );
  }

  /// CARD 1 — EDITORIAL WELCOME & AUTH CARD (Primary Action)
  Widget _buildWelcomeAuthCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200, width: 1),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top micro-label: KATALOG DISBUD · DKI JAKARTA
          Text(
            tr('KATALOG DISBUD · DKI JAKARTA', 'KATALOG DISBUD · DKI JAKARTA'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.4,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),

          // Heading: Masuk ke Akun Anda
          Text(
            tr('Masuk ke Akun Anda', 'Sign in to Your Account'),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: _charcoal,
            ),
          ),
          const SizedBox(height: 8),

          // Subtitle
          Text(
            tr(
              'Kelola pemesanan pertunjukan tari dan musik, pantau status pembayaran, serta simpan riwayat acara Anda.',
              'Manage dance and music performance bookings, track payment status, and save your event history.',
            ),
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 24),

          // Action Buttons:
          // 1. Primary Solid Button (Terracotta #D9531E)
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: onLogin ?? () => bukaLogin(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: _terracotta,
                foregroundColor: Colors.white,
                elevation: 0,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                tr('Masuk', 'Sign In'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. Secondary Outlined Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              onPressed: onRegister ??
                  () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const RegisterScreen(),
                        ),
                      ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: _charcoal,
                side: BorderSide(color: Colors.grey.shade300, width: 1),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                tr('Daftar Akun Baru', 'Create New Account'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _charcoal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// CARD 2 — SUBTLE PARTNER ONBOARDING CARD (Secondary Hierarchy)
  Widget _buildPartnerOnboardingCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _cardPartnerBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200, width: 1),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Micro-label: MITRA & PENGELOLA
          Text(
            tr('MITRA & PENGELOLA', 'PARTNERS & MANAGERS'),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
              color: _terracotta,
            ),
          ),
          const SizedBox(height: 8),

          // Title: Punya Sanggar Tari atau Grup Musik?
          Text(
            tr(
              'Punya Sanggar Tari atau Grup Musik?',
              'Run a Dance Studio or Music Group?',
            ),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _charcoal,
            ),
          ),
          const SizedBox(height: 6),

          // Description
          Text(
            tr(
              'Daftarkan profil sanggar atau pemusik Anda agar tampil di katalog resmi Dinas Kebudayaan dan menerima pesanan langsung.',
              'Register your dance studio or musician profile to appear in the official Department of Culture catalog and receive direct bookings.',
            ),
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 14),

          // Clean Text CTA Row
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: onPartnerRegister ??
                  () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DaftarPengelolaScreen(),
                        ),
                      ),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        tr('Daftar sebagai Pengelola', 'Register as a Manager'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _terracotta,
                        ),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
}
