import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/login_screen.dart';
import '../services/auth_service.dart';
import 'location_picker_screen.dart';
import 'profile_menu_screen.dart';

class SettingsScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const SettingsScreen({super.key, this.onLanguageChanged});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _background = Color(0xFFFFFAF4);
  static const _ink = Color(0xFF211A14);
  static const _soft = Color(0xFF8A817A);

  final AuthService _authService = AuthService();

  User? get user => Supabase.instance.client.auth.currentUser;

  String get alamatDefault {
    final lokasi = user?.userMetadata?['lokasi_default'];

    if (lokasi is Map) {
      return (lokasi['alamat'] ?? '').toString().trim();
    }

    return lokasi?.toString().trim() ?? '';
  }

  Future<void> _openEditProfile() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );

    if (result == true && mounted) {
      await Supabase.instance.client.auth.refreshSession();
      setState(() {});
    }
  }

  Future<void> _openAddress() async {
    final lokasi = user?.userMetadata?['lokasi_default'];

    double? latitude;
    double? longitude;
    String? address;

    if (lokasi is Map) {
      address = lokasi['alamat']?.toString();
      latitude = double.tryParse(lokasi['latitude']?.toString() ?? '');
      longitude = double.tryParse(lokasi['longitude']?.toString() ?? '');
    }

    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialAddress: address?.trim().isEmpty == true ? null : address,
          initialLatitude: latitude,
          initialLongitude: longitude,
        ),
      ),
    );

    if (result == null || !mounted) return;

    try {
      final metadata = Map<String, dynamic>.from(
        user?.userMetadata ?? <String, dynamic>{},
      );

      metadata['lokasi_default'] = {
        'alamat': result.address,
        'latitude': result.latitude,
        'longitude': result.longitude,
      };

      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: metadata),
      );

      await Supabase.instance.client.auth.refreshSession();

      if (!mounted) return;

      setState(() {});

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alamat default berhasil disimpan.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan alamat: $e')));
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotifikasiScreen()),
    );
  }

  Future<void> _openLanguage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _LanguageSettingsScreen(
          onLanguageChanged: widget.onLanguageChanged,
        ),
      ),
    );
  }

  void _showSecurityInfo() {
    _showInfo(
      'Keamanan Akun',
      'Keamanan akun menggunakan sistem autentikasi aplikasi. '
          'Jika ada masalah login atau kata sandi, gunakan proses pemulihan akun yang tersedia.',
    );
  }

  void _showPrivacyInfo() {
    _showInfo(
      'Privasi',
      'Data nama, nomor WhatsApp, dan alamat default digunakan '
          'untuk mempermudah proses pemesanan dan booking.',
    );
  }

  void _showAbout() {
    _showInfo(
      'Tentang Aplikasi',
      'Disbud\nAplikasi layanan budaya dan pemesanan paket seni.',
    );
  }

  void _showInfo(String title, String message) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Keluar akun'),
          content: const Text('Yakin ingin keluar dari akun ini?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Keluar'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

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
      ).showSnackBar(SnackBar(content: Text('Gagal keluar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 19,
            color: _ink,
          ),
        ),
        title: const Text(
          'Pengaturan',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          _group([
            _settingTile(
              title: 'Ubah profil',
              subtitle: 'Atur nama dan nomor WhatsApp',
              onTap: _openEditProfile,
            ),
            _settingTile(
              title: 'Daftar alamat',
              subtitle: alamatDefault.isEmpty
                  ? 'Belum ada alamat default'
                  : alamatDefault,
              onTap: _openAddress,
            ),
            _settingTile(
              title: 'Keamanan akun',
              subtitle: 'Informasi keamanan dan autentikasi',
              onTap: _showSecurityInfo,
            ),
            _settingTile(
              title: 'Notifikasi',
              subtitle: 'Atur notifikasi aplikasi',
              onTap: _openNotifications,
            ),
            _settingTile(
              title: 'Privasi',
              subtitle: 'Informasi penggunaan data profil',
              onTap: _showPrivacyInfo,
            ),
          ]),
          const SizedBox(height: 22),
          const _SectionLabel('Pengaturan Aplikasi'),
          const SizedBox(height: 8),
          _group([
            _settingTile(
              title: 'Bahasa',
              subtitle: 'Pilih bahasa aplikasi',
              onTap: _openLanguage,
            ),
            _settingTile(
              title: 'Tentang aplikasi',
              subtitle: 'Informasi aplikasi',
              onTap: _showAbout,
            ),
          ]),
          const SizedBox(height: 22),
          const _SectionLabel('Akun'),
          const SizedBox(height: 8),
          _group([
            _settingTile(
              title: 'Keluar akun',
              subtitle: 'Keluar dari akun kamu',
              titleColor: Colors.red,
              onTap: _logout,
            ),
          ]),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Versi 1.0.0',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(children: children),
    );
  }

  Widget _settingTile({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color titleColor = _ink,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 15, 10, 15),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        color: _soft,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: _SettingsScreenState._ink,
        ),
      ),
    );
  }
}

class _LanguageSettingsScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const _LanguageSettingsScreen({this.onLanguageChanged});

  @override
  State<_LanguageSettingsScreen> createState() =>
      _LanguageSettingsScreenState();
}

class _LanguageSettingsScreenState extends State<_LanguageSettingsScreen> {
  bool saving = false;

  Future<void> _selectLanguage(Locale locale) async {
    if (saving) return;

    setState(() => saving = true);

    try {
      await widget.onLanguageChanged?.call(locale);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            locale.languageCode == 'id'
                ? 'Bahasa Indonesia dipilih.'
                : 'English selected.',
          ),
        ),
      );

      Navigator.pop(context);
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = Localizations.localeOf(context).languageCode;

    return Scaffold(
      backgroundColor: _SettingsScreenState._background,
      appBar: AppBar(
        backgroundColor: _SettingsScreenState._background,
        elevation: 0,
        title: const Text(
          'Bahasa',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _languageTile(
            locale: const Locale('id'),
            title: 'Bahasa Indonesia',
            selected: selected == 'id',
          ),
          _languageTile(
            locale: const Locale('en'),
            title: 'English',
            selected: selected == 'en',
          ),
        ],
      ),
    );
  }

  Widget _languageTile({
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
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}
