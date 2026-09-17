import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/login_screen.dart';
import '../services/auth_service.dart';
import '../services/booking_events.dart';
import '../services/supabase_service.dart';
import '../services/favorite_service.dart';
import '../l10n/app_localizations.dart';
import 'profile_menu_screen.dart';
import '../widgets/language_flag.dart';
import 'booking_saya_screen.dart' as booking;
import 'keranjang_screen.dart';
import 'riwayat_pesanan_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const ProfileScreen({super.key, this.onLanguageChanged});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();

  // ============================================================
  // STATISTIK (Orders, Bookings, Favorites)
  // ============================================================

  int jumlahBooking = 0;
  int jumlahOrder = 0;
  int jumlahFavorit = 0;
  bool isLoadingStatistics = true;
  RealtimeChannel? _favoriteChannel;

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
    _favoriteChannel =
        Supabase.instance.client.channel(
            'profile-favorites-${Supabase.instance.client.auth.currentUser?.id}',
          )
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'sanggar_favorit',
            callback: (_) => _loadStatistics(),
          )
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'pemusik_favorit',
            callback: (_) => _loadStatistics(),
          )
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'komunitas_favorit',
            callback: (_) => _loadStatistics(),
          )
          ..subscribe();
  }

  @override
  void dispose() {
    BookingEvents.bookingChanged.removeListener(_loadStatistics);
    if (_favoriteChannel != null) {
      Supabase.instance.client.removeChannel(_favoriteChannel!);
    }
    super.dispose();
  }

  // ============================================================
  // LOAD STATISTICS
  // ============================================================

  Future<void> _loadStatistics() async {
    try {
      final counts = await Future.wait([
        SupabaseService.countBookingUser(),
        SupabaseService.countOrderUser(),
        FavoriteService.countFavorites(),
      ]);

      if (!mounted) return;

      setState(() {
        jumlahBooking = counts[0];
        jumlahOrder = counts[1];
        jumlahFavorit = counts[2];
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
    final currentUser = user;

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
            tooltip: 'Pengaturan',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    onLanguageChanged: widget.onLanguageChanged,
                  ),
                ),
              );

              if (mounted) {
                setState(() {});
              }
            },
            icon: const Icon(Icons.settings_outlined),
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

                  IconButton(
                    onPressed: () async {
                      final updated = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EditProfileScreen(),
                        ),
                      );

                      if (updated == true && mounted) {
                        setState(() {});
                      }
                    },
                    icon: const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.grey,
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
                      value: isLoadingStatistics ? '-' : jumlahOrder.toString(),
                    ),
                  ),

                  Container(height: 45, width: 1, color: Colors.grey.shade200),

                  Expanded(
                    child: _summaryItem(
                      icon: Icons.calendar_month_outlined,
                      title: l10n.translate('bookings'),
                      value: isLoadingStatistics
                          ? '-'
                          : jumlahBooking.toString(),
                    ),
                  ),

                  Container(height: 45, width: 1, color: Colors.grey.shade200),

                  Expanded(
                    child: _summaryItem(
                      icon: Icons.favorite_border_rounded,
                      title: l10n.translate('favorites'),
                      value: isLoadingStatistics
                          ? '-'
                          : jumlahFavorit.toString(),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // =====================================================
            // AKTIVITAS SAYA
            // =====================================================
            _sectionTitle(l10n.translate('myActivity')),

            const SizedBox(height: 10),

            _menuCard(
              icon: Icons.shopping_cart_outlined,

              title: 'Keranjang Saya',

              subtitle: 'Paket tarian yang belum di-checkout',

              onTap: () {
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

              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RiwayatPesananScreen(),
                  ),
                );
              },
            ),

            _menuCard(
              icon: Icons.music_note_rounded,

              title: l10n.translate('favoriteMusicians'),

              subtitle: l10n.translate('favoriteMusiciansSubtitle'),

              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PemusikFavoritScreen(),
                  ),
                );
              },
            ),

            const SizedBox(height: 22),

            // =====================================================
            // PENGATURAN
            // =====================================================
            _sectionTitle(l10n.translate('settings')),

            const SizedBox(height: 10),

            // EDIT PROFILE
            _menuCard(
              icon: Icons.person_outline_rounded,

              title: l10n.translate('editProfile'),

              subtitle: l10n.translate('editProfileSubtitle'),

              onTap: () async {
                final updated = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                );

                if (updated == true && mounted) {
                  setState(() {});
                }
              },
            ),

            // NOTIFIKASI
            _menuCard(
              icon: Icons.notifications_none_rounded,

              title: l10n.translate('notifications'),

              subtitle: l10n.translate('notificationsSubtitle'),

              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NotifikasiScreen()),
                );
              },
            ),

            // BAHASA
            _menuCard(
              icon: Icons.language_outlined,

              title: l10n.translate('language'),

              subtitle: l10n.translate('languageSubtitle'),

              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LanguageScreen(
                      onLanguageChanged: widget.onLanguageChanged,
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 25),

            // =====================================================
            // LOGOUT
            // =====================================================
            if (currentUser != null)
              SizedBox(
                height: 52,

                child: OutlinedButton.icon(
                  onPressed: _logout,

                  icon: const Icon(Icons.logout_rounded, color: Colors.red),

                  label: Text(
                    l10n.translate('logoutAccount'),
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.red.shade200),

                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ),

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
  // AVATAR
  // ============================================================

  Widget _avatar() {
    if (avatarUrl.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          avatarUrl,
          width: 65,
          height: 65,
          fit: BoxFit.cover,

          errorBuilder: (context, error, stackTrace) {
            return _defaultAvatar();
          },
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),

      child: ListTile(
        onTap: onTap,

        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),

        leading: Container(
          width: 43,
          height: 43,

          decoration: BoxDecoration(
            color: orange.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),

          child: Icon(icon, color: orange),
        ),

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

  // ============================================================
  // LOGOUT
  // ============================================================

  Future<void> _logout() async {
    final l10n = AppLocalizations.of(context);

    final confirm = await showDialog<bool>(
      context: context,

      builder: (context) {
        return AlertDialog(
          title: Text(l10n.translate('logoutConfirmTitle')),

          content: Text(l10n.translate('logoutConfirmMessage')),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },

              child: Text(l10n.translate('cancel')),
            ),

            FilledButton(
              onPressed: () {
                Navigator.pop(context, true);
              },

              child: Text(l10n.translate('logout')),
            ),
          ],
        );
      },
    );

    if (confirm != true) {
      return;
    }

    try {
      await _authService.logout();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.translate('logoutFailed'))));
    }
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
        groupValue: selected ? locale.languageCode : null,
        activeColor: const Color(0xFFFF7A00),
        onChanged: saving ? null : (_) => _selectLanguage(locale),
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
