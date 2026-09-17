import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/app_localizations.dart';
import '../services/favorite_service.dart';
import '../widgets/pemusik_card.dart';
import '../widgets/komunitas_card.dart';
import 'detail_pemusik_screen.dart';
import 'location_picker_screen.dart';

const kBackground = Color(0xFFFFFAF4);

const kOrange = Color(0xFFFF7A00);

// ============================================================
// EMPTY CARD
// ============================================================

Widget _emptyTransaction({
  required IconData icon,
  required String title,
  required String subtitle,
}) {
  return Container(
    padding: const EdgeInsets.all(28),

    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.grey.shade200),
    ),

    child: Column(
      children: [
        Container(
          width: 70,
          height: 70,

          decoration: BoxDecoration(
            color: kOrange.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),

          child: Icon(icon, color: kOrange, size: 32),
        ),

        const SizedBox(height: 16),

        Text(
          title,
          textAlign: TextAlign.center,

          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),

        const SizedBox(height: 7),

        Text(
          subtitle,
          textAlign: TextAlign.center,

          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    ),
  );
}

// ============================================================
// RIWAYAT PESANAN
// ============================================================
//
// Layar riwayat pesanan paket tarian sekarang ada di file
// terpisah: riwayat_pesanan_screen.dart (menampilkan data asli
// dari pesanan_group, bukan placeholder kosong lagi).
// ============================================================

// ============================================================
// FAVORIT
// ============================================================

// ============================================================
// PEMUSIK FAVORIT (SOLO & KOMUNITAS)
// ============================================================

class PemusikFavoritScreen extends StatefulWidget {
  const PemusikFavoritScreen({super.key});

  @override
  State<PemusikFavoritScreen> createState() => _PemusikFavoritScreenState();
}

class _PemusikFavoritScreenState extends State<PemusikFavoritScreen> {
  int selectedTab = 0;
  late Future<List<Map<String, dynamic>>> pemusikFavorites;
  late Future<List<Map<String, dynamic>>> komunitasFavorites;

  @override
  void initState() {
    super.initState();
    pemusikFavorites = FavoriteService.getPemusikFavorites();
    komunitasFavorites = FavoriteService.getKomunitasFavorites();
  }

  void _openDetail(Map<String, dynamic> data) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DetailPemusikScreen(data: data)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: kBackground,

      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,

        title: Text(
          l10n.translate('favoriteMusiciansTitle'),

          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: Row(
              children: [
                Expanded(
                  child: _favTab(title: l10n.translate('tabSolo'), value: 0),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _favTab(
                    title: l10n.translate('tabCommunity'),
                    value: 1,
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: selectedTab == 0 ? pemusikFavorites : komunitasFavorites,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: kOrange),
                  );
                }

                final items = snapshot.data ?? [];

                if (items.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      _emptyTransaction(
                        icon: Icons.favorite_border_rounded,
                        title: l10n.translate('favoriteEmpty'),
                        subtitle: l10n.translate('favoriteEmptySubtitle'),
                      ),
                    ],
                  );
                }

                return GridView.builder(
                  padding: const EdgeInsets.all(18),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 14,
                    childAspectRatio: 0.66,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return selectedTab == 0
                        ? PemusikCard(
                            pemusik: item,
                            onTap: () => _openDetail(item),
                          )
                        : KomunitasCard(
                            komunitas: item,
                            onTap: () => _openDetail(item),
                          );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _favTab({required String title, required int value}) {
    final selected = selectedTab == value;

    return GestureDetector(
      onTap: () => setState(() => selectedTab = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? kOrange : const Color(0xFFF2E8DA),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// EDIT PROFILE
// ============================================================

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final namaController = TextEditingController();
  final nomorController = TextEditingController();
  final lokasiController = TextEditingController();

  bool isLoading = false;
  double? latitude;
  double? longitude;

  @override
  void initState() {
    super.initState();

    final user = Supabase.instance.client.auth.currentUser;
    final metadata = user?.userMetadata;

    namaController.text =
        metadata?['nama']?.toString() ??
        metadata?['full_name']?.toString() ??
        metadata?['name']?.toString() ??
        '';

    nomorController.text =
        metadata?['nomor_telepon']?.toString() ??
        metadata?['phone']?.toString() ??
        user?.phone ??
        '';

    final lokasi = metadata?['lokasi_default'];
    if (lokasi is Map) {
      lokasiController.text = lokasi['alamat']?.toString() ?? '';
      latitude = double.tryParse(lokasi['latitude']?.toString() ?? '');
      longitude = double.tryParse(lokasi['longitude']?.toString() ?? '');
    } else {
      lokasiController.text =
          metadata?['alamat']?.toString() ??
          metadata?['alamat_lengkap']?.toString() ??
          '';
    }
  }

  @override
  void dispose() {
    namaController.dispose();
    nomorController.dispose();
    lokasiController.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialAddress: lokasiController.text.trim().isEmpty
              ? null
              : lokasiController.text.trim(),
          initialLatitude: latitude,
          initialLongitude: longitude,
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      lokasiController.text = result.address;
      latitude = result.latitude;
      longitude = result.longitude;
    });
  }

  Future<void> saveProfile() async {
    final l10n = AppLocalizations.of(context);

    if (namaController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.translate('nameRequired'))));
      return;
    }

    if (nomorController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor WhatsApp wajib diisi.')),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(
          data: {
            'nama': namaController.text.trim(),
            'nomor_telepon': nomorController.text.trim(),
            'lokasi_default': {
              'alamat': lokasiController.text.trim(),
              'latitude': latitude,
              'longitude': longitude,
            },
          },
        ),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.translate('profileUpdated')),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${l10n.translate('profileUpdateFailed')} $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final email = Supabase.instance.client.auth.currentUser?.email ?? '-';

    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,
        title: Text(
          l10n.translate('editProfileTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            l10n.translate('name'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: namaController,
            decoration: InputDecoration(
              hintText: l10n.translate('nameHint'),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Nomor WhatsApp',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: nomorController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: 'Masukkan nomor WhatsApp',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text('Email', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Text(email),
          ),
          const SizedBox(height: 18),
          const Text(
            'Lokasi Default',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Alamat ini disimpan sebagai alamat default di Profile. '
            'Lokasi acara dipilih nanti saat checkout dan bisa berbeda.',
            style: TextStyle(fontSize: 12, height: 1.45, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: _pickLocation,
            child: Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      lokasiController.text.trim().isEmpty
                          ? 'Pilih lokasi di peta'
                          : lokasiController.text.trim(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: lokasiController.text.trim().isEmpty
                            ? Colors.grey.shade600
                            : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 30),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: isLoading ? null : saveProfile,
              style: FilledButton.styleFrom(
                backgroundColor: kOrange,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l10n.translate('save')),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// NOTIFIKASI
// ============================================================

class NotifikasiScreen extends StatefulWidget {
  const NotifikasiScreen({super.key});

  @override
  State<NotifikasiScreen> createState() => _NotifikasiScreenState();
}

class _NotifikasiScreenState extends State<NotifikasiScreen> {
  bool bookingNotification = true;
  bool promoNotification = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: kBackground,

      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,

        title: Text(
          l10n.translate('notificationTitle'),

          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.all(18),

        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
            ),

            child: Column(
              children: [
                SwitchListTile(
                  value: bookingNotification,

                  onChanged: (value) {
                    setState(() {
                      bookingNotification = value;
                    });
                  },

                  activeThumbColor: kOrange,

                  title: Text(l10n.translate('notificationBooking')),

                  subtitle: Text(l10n.translate('notificationBookingSubtitle')),
                ),

                Divider(height: 1, color: Colors.grey.shade200),

                SwitchListTile(
                  value: promoNotification,

                  onChanged: (value) {
                    setState(() {
                      promoNotification = value;
                    });
                  },

                  activeThumbColor: kOrange,

                  title: Text(l10n.translate('notificationPromo')),

                  subtitle: Text(l10n.translate('notificationPromoSubtitle')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// BAHASA
// ============================================================

class BahasaScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const BahasaScreen({super.key, this.onLanguageChanged});

  @override
  State<BahasaScreen> createState() => _BahasaScreenState();
}

class _BahasaScreenState extends State<BahasaScreen> {
  bool isChanging = false;

  Future<void> _changeLanguage(Locale locale) async {
    if (isChanging) return;

    setState(() {
      isChanging = true;
    });

    try {
      if (widget.onLanguageChanged != null) {
        await widget.onLanguageChanged!(locale);
      }

      if (!mounted) return;

      // Tutup halaman Bahasa.
      Navigator.pop(context);

      // Tidak perlu membuat halaman baru.
      // MaterialApp akan rebuild otomatis
      // setelah locale berubah.
    } finally {
      if (mounted) {
        setState(() {
          isChanging = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final currentLanguage = Localizations.localeOf(context).languageCode;

    return Scaffold(
      backgroundColor: kBackground,

      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,

        title: Text(
          l10n.translate('languageTitle'),

          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.all(18),

        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
            ),

            child: Column(
              children: [
                ListTile(
                  leading: Container(
                    width: 44,
                    height: 44,

                    decoration: BoxDecoration(
                      color: kOrange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),

                    child: const Icon(Icons.translate_rounded, color: kOrange),
                  ),

                  title: Text(
                    l10n.translate('languageIndonesian'),

                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),

                  trailing: currentLanguage == 'id'
                      ? const Icon(Icons.check_circle, color: kOrange)
                      : null,

                  onTap: isChanging
                      ? null
                      : () => _changeLanguage(const Locale('id')),
                ),

                Divider(height: 1, color: Colors.grey.shade200),

                ListTile(
                  leading: Container(
                    width: 44,
                    height: 44,

                    decoration: BoxDecoration(
                      color: kOrange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),

                    child: const Icon(Icons.translate_rounded, color: kOrange),
                  ),

                  title: Text(
                    l10n.translate('languageEnglish'),

                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),

                  trailing: currentLanguage == 'en'
                      ? const Icon(Icons.check_circle, color: kOrange)
                      : null,

                  onTap: isChanging
                      ? null
                      : () => _changeLanguage(const Locale('en')),
                ),
              ],
            ),
          ),

          if (isChanging) ...[
            const SizedBox(height: 20),

            const Center(child: CircularProgressIndicator(color: kOrange)),
          ],
        ],
      ),
    );
  }
}
