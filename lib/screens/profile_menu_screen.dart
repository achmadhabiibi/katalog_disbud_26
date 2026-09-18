import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/login_screen.dart';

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
// SETTINGS UTAMA
// ============================================================

class SettingsScreen extends StatelessWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const SettingsScreen({super.key, this.onLanguageChanged});

  Future<void> _logout(BuildContext context) async {
    final l10n = AppLocalizations.of(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l10n.translate('logoutConfirmTitle')),
        content: Text(l10n.translate('logoutConfirmMessage')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.translate('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.translate('logout')),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client.auth.signOut();
      if (!context.mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.translate('logoutFailed')} $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,
        title: const Text(
          'Pengaturan',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
        children: [
          const Text(
            'Akun',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _settingsCard(
            children: [
              _settingTile(
                context,
                icon: Icons.person_outline_rounded,
                title: 'Ubah Profil',
                subtitle: 'Nama, WhatsApp, dan lokasi default',
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const EditProfileScreen(),
                    ),
                  );
                },
              ),
              _divider(),
              _settingTile(
                context,
                icon: Icons.lock_outline_rounded,
                title: 'Keamanan Akun',
                subtitle: 'Kata sandi dan keamanan akun',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const KeamananAkunScreen(),
                    ),
                  );
                },
              ),
              _divider(),
              _settingTile(
                context,
                icon: Icons.location_on_outlined,
                title: 'Alamat & Lokasi',
                subtitle: 'Kelola lokasi yang tersimpan',
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const EditProfileScreen(),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 20),
          const Text(
            'Preferensi',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _settingsCard(
            children: [
              _settingTile(
                context,
                icon: Icons.notifications_none_rounded,
                title: 'Notifikasi',
                subtitle: 'Push, email, SMS, pesanan, dan promo',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const NotifikasiScreen()),
                  );
                },
              ),
              _divider(),
              _settingTile(
                context,
                icon: Icons.language_outlined,
                title: 'Bahasa',
                subtitle: 'Pilih bahasa aplikasi',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          BahasaScreen(onLanguageChanged: onLanguageChanged),
                    ),
                  );
                },
              ),
              _divider(),
              _settingTile(
                context,
                icon: Icons.tune_rounded,
                title: 'Pengaturan Aplikasi',
                subtitle: 'Tampilan, cache, dan pengaturan lainnya',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PengaturanAplikasiScreen(),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 20),
          const Text(
            'Bantuan & Informasi',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _settingsCard(
            children: [
              _settingTile(
                context,
                icon: Icons.help_outline_rounded,
                title: 'Pusat Bantuan',
                subtitle: 'Pertanyaan dan bantuan penggunaan aplikasi',
                onTap: () => _showInfo(
                  context,
                  'Pusat Bantuan',
                  'Untuk sementara, hubungi admin melalui kontak layanan yang tersedia di aplikasi.',
                ),
              ),
              _divider(),
              _settingTile(
                context,
                icon: Icons.info_outline_rounded,
                title: 'Tentang Aplikasi',
                subtitle: 'Informasi versi dan aplikasi',
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'Disbud',
                  applicationVersion: '1.0.0',
                  applicationLegalese: 'Aplikasi layanan budaya dan kesenian.',
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          SizedBox(
            height: 50,
            child: OutlinedButton(
              onPressed: () => _logout(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: BorderSide(color: Colors.red.shade200),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Keluar Akun',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              'Pengaturan akun & aplikasi',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingsCard({required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }

  Widget _settingTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
      leading: Icon(icon, color: kOrange, size: 23),
      title: Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: Colors.grey,
        size: 21,
      ),
    );
  }

  Widget _divider() => Divider(height: 1, color: Colors.grey.shade200);

  void _showInfo(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// KEAMANAN AKUN
// ============================================================

class KeamananAkunScreen extends StatelessWidget {
  const KeamananAkunScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,
        title: const Text(
          'Keamanan Akun',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_user_outlined, color: kOrange, size: 26),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Jaga keamanan akun dengan kata sandi yang kuat dan jangan bagikan kode verifikasi kepada orang lain.',
                    style: TextStyle(fontSize: 12, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Keamanan',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline, color: kOrange),
                  title: const Text(
                    'Ubah Kata Sandi',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Perbarui kata sandi akun secara berkala',
                    style: TextStyle(fontSize: 11),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const UbahKataSandiScreen(),
                      ),
                    );
                  },
                ),
                Divider(height: 1, color: Colors.grey.shade200),
                ListTile(
                  leading: const Icon(Icons.email_outlined, color: kOrange),
                  title: const Text(
                    'Email Akun',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    Supabase.instance.client.auth.currentUser?.email ?? '-',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                Divider(height: 1, color: Colors.grey.shade200),
                const ListTile(
                  leading: Icon(Icons.phonelink_lock_outlined, color: kOrange),
                  title: Text(
                    'Verifikasi Akun',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'Gunakan email dan nomor yang aktif untuk pemulihan akun',
                    style: TextStyle(fontSize: 11),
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

// ============================================================
// UBAH KATA SANDI
// ============================================================

class UbahKataSandiScreen extends StatefulWidget {
  const UbahKataSandiScreen({super.key});

  @override
  State<UbahKataSandiScreen> createState() => _UbahKataSandiScreenState();
}

class _UbahKataSandiScreenState extends State<UbahKataSandiScreen> {
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();
  bool saving = false;
  bool obscurePassword = true;
  bool obscureConfirm = true;

  @override
  void dispose() {
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final password = passwordController.text.trim();
    final confirm = confirmController.text.trim();

    if (password.length < 6) {
      _message('Kata sandi minimal 6 karakter.');
      return;
    }

    if (password != confirm) {
      _message('Konfirmasi kata sandi tidak sama.');
      return;
    }

    setState(() => saving = true);

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kata sandi berhasil diubah.'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      _message('Gagal mengubah kata sandi: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,
        title: const Text(
          'Ubah Kata Sandi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Buat kata sandi baru',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'Gunakan kombinasi karakter yang mudah kamu ingat tetapi sulit ditebak.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          const SizedBox(height: 22),
          _passwordField(
            controller: passwordController,
            label: 'Kata sandi baru',
            obscure: obscurePassword,
            onToggle: () => setState(() => obscurePassword = !obscurePassword),
          ),
          const SizedBox(height: 14),
          _passwordField(
            controller: confirmController,
            label: 'Konfirmasi kata sandi',
            obscure: obscureConfirm,
            onToggle: () => setState(() => obscureConfirm = !obscureConfirm),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: kOrange,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Simpan Kata Sandi',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        suffixIcon: IconButton(
          onPressed: onToggle,
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

// ============================================================
// PENGATURAN APLIKASI
// ============================================================

class PengaturanAplikasiScreen extends StatefulWidget {
  const PengaturanAplikasiScreen({super.key});

  @override
  State<PengaturanAplikasiScreen> createState() =>
      _PengaturanAplikasiScreenState();
}

class _PengaturanAplikasiScreenState extends State<PengaturanAplikasiScreen> {
  String modeTampilan = 'Terang';
  bool animasi = true;

  void _clearCache() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Cache gambar aplikasi berhasil dibersihkan.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kBackground,
        elevation: 0,
        title: const Text(
          'Pengaturan Aplikasi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          const Text(
            'Tampilan',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.brightness_6_outlined,
                    color: kOrange,
                  ),
                  title: const Text(
                    'Mode Tampilan',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    modeTampilan,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _showThemePicker,
                ),
                Divider(height: 1, color: Colors.grey.shade200),
                SwitchListTile(
                  secondary: const Icon(
                    Icons.animation_outlined,
                    color: kOrange,
                  ),
                  title: const Text(
                    'Animasi',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Gunakan animasi saat berpindah halaman',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: animasi,
                  activeThumbColor: kOrange,
                  onChanged: (v) => setState(() => animasi = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Penyimpanan',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.cleaning_services_outlined,
                color: kOrange,
              ),
              title: const Text(
                'Bersihkan Cache',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Hapus cache gambar yang tersimpan di memori aplikasi',
                style: TextStyle(fontSize: 11),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _clearCache,
            ),
          ),
        ],
      ),
    );
  }

  void _showThemePicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Mode Tampilan',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 8),
              _themeOption('Terang', Icons.light_mode_outlined),
              _themeOption('Gelap', Icons.dark_mode_outlined),
              _themeOption('Ikuti Sistem', Icons.brightness_auto_outlined),
            ],
          ),
        ),
      ),
    );
  }

  Widget _themeOption(String title, IconData icon) {
    final selected = modeTampilan == title;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: kOrange),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: selected
          ? const Icon(Icons.check_rounded, color: kOrange)
          : null,
      onTap: () {
        setState(() => modeTampilan = title);
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Mode tampilan: $title')));
      },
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
  bool pushNotification = true;
  bool emailNotification = true;
  bool smsNotification = false;
  bool transaksiNotification = true;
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
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          _settingsGroup(
            title: 'Saluran Notifikasi',
            children: [
              _switchTile(
                icon: Icons.notifications_none_rounded,
                title: 'Push Notifikasi',
                subtitle: 'Pesan dan pembaruan langsung di aplikasi',
                value: pushNotification,
                onChanged: (v) => setState(() => pushNotification = v),
              ),
              _divider(),
              _switchTile(
                icon: Icons.email_outlined,
                title: 'Email',
                subtitle: 'Kirim informasi penting ke email',
                value: emailNotification,
                onChanged: (v) => setState(() => emailNotification = v),
              ),
              _divider(),
              _switchTile(
                icon: Icons.sms_outlined,
                title: 'SMS',
                subtitle: 'Terima informasi penting melalui SMS',
                value: smsNotification,
                onChanged: (v) => setState(() => smsNotification = v),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _settingsGroup(
            title: 'Jenis Notifikasi',
            children: [
              _switchTile(
                icon: Icons.receipt_long_outlined,
                title: 'Pesanan & Booking',
                subtitle: 'Status pesanan, pembayaran, dan booking',
                value: transaksiNotification,
                onChanged: (v) => setState(() => transaksiNotification = v),
              ),
              _divider(),
              _switchTile(
                icon: Icons.local_offer_outlined,
                title: 'Promo & Penawaran',
                subtitle: 'Info promo dan penawaran terbaru',
                value: promoNotification,
                onChanged: (v) => setState(() => promoNotification = v),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingsGroup({
    required String title,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
      secondary: Icon(icon, color: kOrange, size: 22),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
      ),
      value: value,
      activeThumbColor: kOrange,
      onChanged: onChanged,
    );
  }

  Widget _divider() => Divider(height: 1, color: Colors.grey.shade200);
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
                  leading: const Icon(Icons.translate_rounded, color: kOrange),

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
                  leading: const Icon(Icons.translate_rounded, color: kOrange),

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
