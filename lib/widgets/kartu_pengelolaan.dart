import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/register_pemusik_screen.dart';
import '../l10n/localized_text.dart';
import '../screens/sanggar_claim_screen.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import 'rute_ringan.dart';

// ============================================================
// PILIH KATEGORI PENGELOLAAN (SANGGAR TARI / PEMUSIK)
// ============================================================
//
// Pendaftaran hanya satu pintu ("Daftar Akun" di LoginScreen). Setelah
// masuk, akun yang belum punya peran pengelola melihat kartu panduan
// di Beranda untuk melengkapi pendaftaran pengelola:
//   Sanggar Tari -> SanggarClaimScreen (Dokumen Profil, diverifikasi
//                   Admin Pusat)
//   Pemusik      -> RegisterPemusikScreen (profil pemusik langsung
//                   dibuat, lalu Dashboard Pemusik)
// Kedua layar mendukung akun yang sudah masuk maupun tamu. Kartu bisa
// ditutup ("Nanti saja"); pilihan yang sama tetap ada di Profil.
// ============================================================

void bukaPengelolaanSanggar(BuildContext context) =>
    Navigator.push(context, ruteRingan((_) => const SanggarClaimScreen()));

void bukaPengelolaanPemusik(BuildContext context) =>
    Navigator.push(context, ruteRingan((_) => const RegisterPemusikScreen()));

/// Lembar pilihan kategori pengelolaan (dipakai menu Profil).
Future<void> pilihKategoriPengelolaan(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _JudulPengelolaan(),
            const SizedBox(height: 16),
            _PilihanKategori(
              onPilih: (bukaLayar) {
                Navigator.pop(sheetContext);
                bukaLayar(context);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Kartu panduan di Beranda: hanya untuk akun yang sudah masuk, belum
/// punya peran (admin / sanggar / pemusik), dan belum menutup kartu.
class KartuPilihPengelolaan extends StatefulWidget {
  const KartuPilihPengelolaan({super.key});

  @override
  State<KartuPilihPengelolaan> createState() => _KartuPilihPengelolaanState();
}

class _KartuPilihPengelolaanState extends State<KartuPilihPengelolaan> {
  static String _kunciDitutup(String uid) => 'kartu_pengelolaan_ditutup_$uid';

  bool _tampil = false;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _periksa();
    // Masuk / keluar saat Beranda tetap terbuka (mis. login di tengah
    // pemesanan) memperbarui kartu tanpa membangun ulang Beranda.
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn ||
          data.event == AuthChangeEvent.signedOut) {
        _periksa();
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _periksa() async {
    final user = Supabase.instance.client.auth.currentUser;
    var tampil = false;
    if (user != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool(_kunciDitutup(user.id)) != true) {
          tampil = !await _punyaPeran(user);
        }
      } catch (e) {
        // Gagal dicek: kartu tidak ditampilkan (bukan mengganggu).
        debugPrint('[KartuPengelolaan] tidak dicek: $e');
      }
    }
    if (mounted && tampil != _tampil) setState(() => _tampil = tampil);
  }

  static Future<bool> _punyaPeran(User user) async {
    final email = user.email?.trim().toLowerCase();
    if (email == AuthService.adminEmail.toLowerCase()) return true;
    final rows = await Supabase.instance.client
        .from('user_roles')
        .select('role')
        .eq('user_id', user.id)
        .limit(1);
    return rows.isNotEmpty;
  }

  Future<void> _tutup() async {
    setState(() => _tampil = false);
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kunciDitutup(uid), true);
    } catch (e) {
      debugPrint('[KartuPengelolaan] status tutup tidak tersimpan: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_tampil) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.orangeSoft),
          boxShadow: AppShadow.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(child: _JudulPengelolaan()),
                IconButton(
                  tooltip: tr('Nanti saja', 'Maybe later'),
                  onPressed: _tutup,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _PilihanKategori(
                onPilih: (bukaLayar) => bukaLayar(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JudulPengelolaan extends StatelessWidget {
  const _JudulPengelolaan();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Pilih Kategori Pengelolaan', 'Choose a Management Category'),
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          tr(
            'Mengelola sanggar tari atau berprofesi sebagai pemusik? '
                'Lengkapi pendaftaran pengelola agar profil Anda tampil di katalog.',
            'Run a dance studio or work as a musician? Complete the manager '
                'registration so your profile appears in the catalog.',
          ),
          style: const TextStyle(
            fontSize: 12.5,
            height: 1.45,
            color: AppColors.inkSoft,
          ),
        ),
      ],
    );
  }
}

class _PilihanKategori extends StatelessWidget {
  const _PilihanKategori({required this.onPilih});

  final void Function(void Function(BuildContext) bukaLayar) onPilih;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _TombolKategori(
            ikon: Icons.theater_comedy_outlined,
            judul: tr('Sanggar Tari', 'Dance Studio'),
            keterangan: tr('Daftar Akun Sanggar', 'Register Studio Account'),
            onTap: () => onPilih(bukaPengelolaanSanggar),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _TombolKategori(
            ikon: Icons.music_note_outlined,
            judul: tr('Pemusik', 'Musician'),
            keterangan: tr('Buat profil pemusik', 'Create musician profile'),
            onTap: () => onPilih(bukaPengelolaanPemusik),
          ),
        ),
      ],
    );
  }
}

class _TombolKategori extends StatelessWidget {
  const _TombolKategori({
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.onTap,
  });

  final IconData ikon;
  final String judul;
  final String keterangan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.orangeTint,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(ikon, color: AppColors.orangeDeep, size: 24),
              const SizedBox(height: 8),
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
                keterangan,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
