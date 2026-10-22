import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_guard.dart';
import '../theme/app_theme.dart';
import '../services/auth_service.dart' show perubahanAkun;
import '../services/booking_events.dart';
import '../services/supabase_service.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localized_text.dart';
import 'profile_menu_screen.dart';
import 'booking_saya_screen.dart' as booking;
import 'keranjang_screen.dart';
import 'riwayat_pesanan_screen.dart';
import 'sanggar_claim_screen.dart';
import 'ulasan_saya_screen.dart';
import '../widgets/language_flag.dart';

class ProfileScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const ProfileScreen({super.key, this.onLanguageChanged});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // ============================================================
  // STATISTIK (Orders & Bookings)
  // ============================================================

  int jumlahBooking = 0;
  int jumlahOrder = 0;
  bool isLoadingStatistics = true;
  StreamSubscription<AuthState>? _authSub;

  User? get user => Supabase.instance.client.auth.currentUser;

  String get userName {
    final metadata = user?.userMetadata;

    if (metadata != null) {
      final nama =
          metadata['nama'] ?? metadata['name'] ?? metadata['full_name'];

      if (nama != null && nama.toString().trim().isNotEmpty) {
        return nama.toString();
      }
    }

    return AppLocalizations.of(context).translate('notLoggedIn');
  }

  String get userEmail {
    return user?.email ?? AppLocalizations.of(context).translate('noEmail');
  }

  String get avatarUrl {
    final metadata = user?.userMetadata;

    return metadata?['avatar_url']?.toString() ??
        metadata?['picture']?.toString() ??
        '';
  }

  @override
  void initState() {
    super.initState();
    _loadStatistics();

    // Auto-refresh jumlah booking kapan pun ada booking baru
    // dibuat dari layar mana pun (mis. jadwal sanggar), tanpa
    // bergantung pada jalur navigasi balik ke Profile.
    BookingEvents.bookingChanged.addListener(_loadStatistics);

    // Tab ini tetap hidup di IndexedStack: perbarui tampilan saat
    // tamu login/daftar dari mana pun, atau saat keluar.
    // Hanya saat akun berganti atau datanya diperbarui; tokenRefreshed
    // (tiap ~1 jam) tidak lagi membangun ulang tab & memuat statistik.
    _authSub = perubahanAkun().listen(
      (_) {
        if (!mounted) return;
        setState(() {});
        _loadStatistics();
      },
      // Galat sesi (mis. refresh token saat offline) cukup dicatat.
      onError: (Object e) => debugPrint('[Profil] auth error: $e'),
    );
  }

  @override
  void dispose() {
    BookingEvents.bookingChanged.removeListener(_loadStatistics);
    _authSub?.cancel();
    super.dispose();
  }

  // ============================================================
  // LOAD STATISTICS
  // ============================================================

  Future<void> _loadStatistics() async {
    if (!sudahLogin) {
      if (mounted) {
        setState(() {
          jumlahBooking = 0;
          jumlahOrder = 0;
          isLoadingStatistics = false;
        });
      }
      return;
    }

    try {
      final counts = await Future.wait([
        SupabaseService.countBookingUser(),
        SupabaseService.countOrderUser(),
      ]);

      if (!mounted) return;

      setState(() {
        jumlahBooking = counts[0];
        jumlahOrder = counts[1];
        isLoadingStatistics = false;
      });
    } catch (e) {
      debugPrint('PROFILE STATISTICS ERROR: $e');

      if (!mounted) return;

      setState(() {
        isLoadingStatistics = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFFFFFAF4);
    const orange = Color(0xFFFF7A00);

    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: background,

      // =========================================================
      // APP BAR
      // =========================================================
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        title: Text(
          l10n.translate('profileTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
        ),
        actions: [
          IconButton(
            tooltip: tr('Pengaturan', 'Settings'),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    onLanguageChanged: widget.onLanguageChanged,
                  ),
                ),
              );
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.settings_outlined, size: 23),
          ),
        ],
      ),

      // =========================================================
      // BODY
      // =========================================================
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadStatistics();
          if (mounted) setState(() {});
        },

        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),

          children: [
            if (!sudahLogin) ...[
              _kartuTamu(),
              const SizedBox(height: 25),
            ] else ...[
              // =====================================================
              // PROFILE HEADER
              // =====================================================
              Container(
                padding: const EdgeInsets.all(18),

                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.grey.shade200),
                ),

                child: Row(
                  children: [
                    _avatar(),

                    const SizedBox(width: 15),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          Text(
                            userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          const SizedBox(height: 5),

                          Text(
                            userEmail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),

                          const SizedBox(height: 10),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),

                            decoration: BoxDecoration(
                              color: orange.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),

                            child: Text(
                              l10n.translate('customer'),
                              style: const TextStyle(
                                color: orange,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // =====================================================
              // RINGKASAN
              // =====================================================
              Container(
                padding: const EdgeInsets.symmetric(vertical: 18),

                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.grey.shade200),
                ),

                child: Row(
                  children: [
                    Expanded(
                      child: _summaryItem(
                        icon: Icons.receipt_long_outlined,
                        title: l10n.translate('orders'),
                        value: isLoadingStatistics
                            ? '-'
                            : jumlahOrder.toString(),
                      ),
                    ),

                    Container(
                      height: 45,
                      width: 1,
                      color: Colors.grey.shade200,
                    ),

                    Expanded(
                      child: _summaryItem(
                        icon: Icons.calendar_month_outlined,
                        title: l10n.translate('bookings'),
                        value: isLoadingStatistics
                            ? '-'
                            : jumlahBooking.toString(),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 25),
            ],

            // =====================================================
            // AKTIVITAS SAYA
            // =====================================================
            _sectionTitle(l10n.translate('myActivity')),

            const SizedBox(height: 10),

            _menuCard(
              icon: Icons.shopping_cart_outlined,

              title: l10n.translate('cartTitle'),

              subtitle: l10n.translate('cartEmptyHint'),

              onTap: () async {
                if (!await pastikanLogin(
                  context,
                  alasan: tr(
                    'Masuk untuk melihat keranjangmu.',
                    'Sign in to see your cart.',
                  ),
                )) {
                  return;
                }
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const KeranjangScreen()),
                );
              },
            ),

            _menuCard(
              icon: Icons.calendar_month_outlined,

              title: l10n.translate('myBookings'),

              subtitle: l10n.translate('myBookingsSubtitle'),

              onTap: () async {
                if (!await pastikanLogin(
                  context,
                  alasan: tr(
                    'Masuk untuk melihat booking kamu.',
                    'Sign in to see your bookings.',
                  ),
                )) {
                  return;
                }
                if (!context.mounted) return;
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const booking.BookingSayaScreen(),
                  ),
                );

                // Refresh jumlah booking setelah kembali dari halaman
                // Booking Saya (mis. setelah membuat booking baru).
                if (mounted) {
                  _loadStatistics();
                }
              },
            ),

            _menuCard(
              icon: Icons.receipt_long_outlined,

              title: l10n.translate('orderHistory'),

              subtitle: l10n.translate('orderHistorySubtitle'),

              onTap: () async {
                if (!await pastikanLogin(
                  context,
                  alasan: tr(
                    'Masuk untuk memantau pesananmu.',
                    'Sign in to track your orders.',
                  ),
                )) {
                  return;
                }
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RiwayatPesananScreen(),
                  ),
                );
              },
            ),

            _menuCard(
              icon: Icons.rate_review_outlined,
              title: t(context, 'Ulasan Saya', 'My Reviews'),
              subtitle: t(
                context,
                'Lihat dan kelola ulasan pertunjukan kamu',
                'View and manage your performance reviews',
              ),
              onTap: () async {
                if (!await pastikanLogin(
                  context,
                  alasan: tr(
                    'Masuk untuk melihat ulasanmu.',
                    'Sign in to see your reviews.',
                  ),
                )) {
                  return;
                }
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const UlasanSayaScreen()),
                );
              },
            ),

            // Pengelola sanggar mengklaim sanggarnya lewat dokumen profil.
            // Hanya untuk tamu: layar klaim sekaligus formulir daftar akun
            // baru (ada tautan "Masuk" di sana). Akun pelanggan yang sudah
            // login tidak melihat menu ini.
            if (!sudahLogin)
              _menuCard(
                icon: Icons.storefront_outlined,
                title: tr('Daftar Akun Sanggar', 'Register Studio Account'),
                subtitle: tr(
                  'Kelola sanggar Anda di Katalog Disbud',
                  'Manage your studio on Katalog Disbud',
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SanggarClaimScreen(),
                    ),
                  );
                },
              ),

            const SizedBox(height: 22),

            // Pengaturan dipusatkan di halaman Settings
            // agar Profile tetap ringkas seperti aplikasi e-commerce.
            const SizedBox(height: 25),

            const SizedBox(height: 20),

            Center(
              child: Text(
                l10n.translate('appTitle'),
                style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // KARTU TAMU
  // ============================================================

  Widget _kartuTamu() {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.greyLight),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A1B1A17),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Selamat datang', 'Welcome'),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.dark,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Masuk untuk memesan pertunjukan, menyimpan keranjang, '
                  'memantau pesanan, dan memberi ulasan.',
              'Sign in to book performances, save your cart, track orders and write reviews.',
            ),
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.grey,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            onPressed: () => bukaLogin(context),
            child: Text(tr('Masuk', 'Sign In')),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => bukaLogin(context, daftar: true),
            child: Text(tr('Daftar Akun Baru', 'Create New Account')),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // AVATAR
  // ============================================================

  Widget _avatar() {
    if (avatarUrl.isNotEmpty) {
      return ClipOval(
        child: SizedBox(
          width: 65,
          height: 65,
          child: GambarJaringan(avatarUrl, saatGagal: _defaultAvatar()),
        ),
      );
    }

    return _defaultAvatar();
  }

  Widget _defaultAvatar() {
    const orange = Color(0xFFFF7A00);

    return Container(
      width: 65,
      height: 65,

      decoration: BoxDecoration(
        color: orange.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),

      child: const Icon(Icons.person_rounded, size: 35, color: orange),
    );
  }

  // ============================================================
  // SUMMARY
  // ============================================================

  Widget _summaryItem({
    required IconData icon,
    required String title,
    required String value,
  }) {
    const orange = Color(0xFFFF7A00);

    return Column(
      children: [
        Icon(icon, color: orange, size: 25),

        const SizedBox(height: 6),

        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),

        const SizedBox(height: 2),

        Text(
          title,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    );
  }

  // ============================================================
  // MENU CARD
  // ============================================================

  Widget _menuCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    const orange = Color(0xFFFF7A00);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),

      child: ListTile(
        onTap: onTap,

        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),

        leading: Icon(icon, color: orange, size: 23),

        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),

        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),

        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey),
      ),
    );
  }
}

// ============================================================
// LANGUAGE SCREEN
// ============================================================

class LanguageScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const LanguageScreen({super.key, this.onLanguageChanged});

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  bool saving = false;

  Future<void> _selectLanguage(Locale locale) async {
    if (saving) return;

    setState(() => saving = true);

    try {
      await widget.onLanguageChanged?.call(locale);

      if (!mounted) return;

      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('languageChanged'))),
      );

      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selected = Localizations.localeOf(context).languageCode;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        title: Text(
          l10n.translate('languageTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            l10n.translate('languageTitle'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          RadioGroup<String>(
            groupValue: selected,
            onChanged: saving
                ? (_) {}
                : (val) {
                    if (val != null) {
                      _selectLanguage(Locale(val));
                    }
                  },
            child: Column(
              children: [
                _languageTile(
                  context,
                  locale: const Locale('id'),
                  title: l10n.translate('languageIndonesian'),
                  selected: selected == 'id',
                ),
                _languageTile(
                  context,
                  locale: const Locale('en'),
                  title: l10n.translate('languageEnglish'),
                  selected: selected == 'en',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _languageTile(
    BuildContext context, {
    required Locale locale,
    required String title,
    required bool selected,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? const Color(0xFFFF7A00) : Colors.grey.shade200,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: RadioListTile<String>(
        value: locale.languageCode,
        activeColor: const Color(0xFFFF7A00),
        title: Row(
          children: [
            LanguageFlag(languageCode: locale.languageCode),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
