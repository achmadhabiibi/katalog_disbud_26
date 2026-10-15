import 'package:flutter/material.dart';
import '../widgets/rute_ringan.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';

import '../auth/auth_guard.dart';
import '../services/auth_service.dart';
import 'location_picker_screen.dart';
import 'profile_menu_screen.dart';
import '../utils/pesan_galat.dart';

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
      if (mounted) setState(() {});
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
      ruteRingan(
        (_) => LocationPickerScreen(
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
        SnackBar(
          content: Text(
            t(
              context,
              'Alamat default berhasil disimpan.',
              'Default address saved successfully.',
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal menyimpan alamat:', 'Failed to save address:')} ${pesanGalatUmum(e)}',
          ),
        ),
      );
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
      t(context, 'Keamanan Akun', 'Account Security'),
      '${t(context, 'Keamanan akun menggunakan sistem autentikasi aplikasi. ', 'Your account is protected by the app authentication system. ')}${t(context, 'Jika ada masalah login atau kata sandi, gunakan proses pemulihan akun yang tersedia.', 'If you have login or password issues, use the available account recovery process.')}',
    );
  }

  void _showPrivacyInfo() {
    _showInfo(
      t(context, 'Privasi', 'Privacy'),
      '${t(context, 'Data nama, nomor WhatsApp, dan alamat default digunakan ', 'Your name, WhatsApp number, and default address are used ')}${t(context, 'untuk mempermudah proses pemesanan dan booking.', 'to make ordering and booking easier.')}',
    );
  }

  void _showAbout() {
    _showInfo(
      t(context, 'Tentang Aplikasi', 'About the App'),
      t(
        context,
        'Disbud\nAplikasi layanan budaya dan pemesanan paket seni.',
        'Disbud\nAn app for cultural services and art package bookings.',
      ),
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
              child: Text(t(context, 'Tutup', 'Close')),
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
          title: Text(t(context, 'Keluar akun', 'Log out')),
          content: Text(
            t(
              context,
              'Yakin ingin keluar dari akun ini?',
              'Are you sure you want to log out of this account?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(t(context, 'Batal', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(t(context, 'Keluar', 'Log out')),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      await _authService.logout();

      if (!mounted) return;

      // Setelah keluar, pengguna tetap bisa menjelajah sebagai tamu.
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal keluar:', 'Failed to log out:')} ${pesanGalatUmum(e)}',
          ),
        ),
      );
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
        title: Text(
          t(context, 'Pengaturan', 'Settings'),
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          if (sudahLogin) ...[
            _group([
              _settingTile(
                title: t(context, 'Ubah profil', 'Edit profile'),
                subtitle: t(
                  context,
                  'Atur nama dan nomor WhatsApp',
                  'Manage your name and WhatsApp number',
                ),
                onTap: _openEditProfile,
              ),
              _settingTile(
                title: t(context, 'Daftar alamat', 'Saved addresses'),
                subtitle: alamatDefault.isEmpty
                    ? t(
                        context,
                        'Belum ada alamat default',
                        'No default address yet',
                      )
                    : alamatDefault,
                onTap: _openAddress,
              ),
              _settingTile(
                title: t(context, 'Keamanan akun', 'Account security'),
                subtitle: t(
                  context,
                  'Informasi keamanan dan autentikasi',
                  'Security and authentication information',
                ),
                onTap: _showSecurityInfo,
              ),
              _settingTile(
                title: t(context, 'Notifikasi', 'Notifications'),
                subtitle: t(
                  context,
                  'Atur notifikasi aplikasi',
                  'Manage app notifications',
                ),
                onTap: _openNotifications,
              ),
              _settingTile(
                title: t(context, 'Privasi', 'Privacy'),
                subtitle: t(
                  context,
                  'Informasi penggunaan data profil',
                  'Information about profile data usage',
                ),
                onTap: _showPrivacyInfo,
              ),
            ]),
            const SizedBox(height: 22),
          ],
          _SectionLabel(t(context, 'Pengaturan Aplikasi', 'App Settings')),
          const SizedBox(height: 8),
          _group([
            _settingTile(
              title: t(context, 'Bahasa', 'Language'),
              subtitle: t(
                context,
                'Pilih bahasa aplikasi',
                'Choose the app language',
              ),
              onTap: _openLanguage,
            ),
            _settingTile(
              title: t(context, 'Tentang aplikasi', 'About the app'),
              subtitle: t(context, 'Informasi aplikasi', 'App information'),
              onTap: _showAbout,
            ),
          ]),
          const SizedBox(height: 22),
          if (sudahLogin) ...[
            _SectionLabel(t(context, 'Akun', 'Account')),
            const SizedBox(height: 8),
            _group([
              _settingTile(
                title: t(context, 'Keluar akun', 'Log out'),
                subtitle: t(
                  context,
                  'Keluar dari akun kamu',
                  'Log out of your account',
                ),
                titleColor: Colors.red,
                onTap: _logout,
              ),
            ]),
          ],
          const SizedBox(height: 24),
          Center(
            child: Text(
              t(context, 'Versi 1.0.0', 'Version 1.0.0'),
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
                ? t(
                    context,
                    'Bahasa Indonesia dipilih.',
                    'Indonesian selected.',
                  )
                : t(context, 'English selected.', 'English selected.'),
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
        title: Text(
          t(context, 'Bahasa', 'Language'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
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
                  locale: const Locale('id'),
                  title: t(context, 'Bahasa Indonesia', 'Indonesian'),
                  selected: selected == 'id',
                ),
                _languageTile(
                  locale: const Locale('en'),
                  title: t(context, 'English', 'English'),
                  selected: selected == 'en',
                ),
              ],
            ),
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
        activeColor: const Color(0xFFFF7A00),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}
