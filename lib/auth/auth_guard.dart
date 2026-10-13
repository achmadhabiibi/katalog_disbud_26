import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../widgets/rute_ringan.dart';
import 'login_screen.dart';
import '../l10n/localized_text.dart';

// ============================================================
// AUTH GUARD (JELAJAH SEBAGAI TAMU)
// ============================================================
//
// Tamu boleh menjelajahi seluruh katalog tanpa login. Aksi yang
// butuh akun (pesan paket, booking, keranjang, chat, riwayat)
// memanggil `pastikanLogin` lebih dulu:
//
//   if (!await pastikanLogin(context, alasan: '...')) return;
//   // lanjutkan aksi
//
// Tamu melihat ajakan masuk; setelah login/daftar berhasil layar
// login menutup diri dan fungsi ini mengembalikan true, sehingga
// aksi berlanjut tepat dari halaman tempat pengguna berhenti.
// ============================================================

bool get sudahLogin => Supabase.instance.client.auth.currentSession != null;

Future<bool> pastikanLogin(BuildContext context, {String? alasan}) async {
  if (sudahLogin) return true;
  final teks = alasan ?? tr('Masuk untuk melanjutkan.', 'Sign in to continue.');

  final pilihan = await showModalBottomSheet<_Pilihan>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _AjakanMasukSheet(alasan: teks),
  );
  if (pilihan == null || !context.mounted) return false;

  return bukaLogin(context, alasan: teks, daftar: pilihan == _Pilihan.daftar);
}

/// Buka layar login/daftar langsung (tanpa ajakan) dan kembali ke
/// halaman ini setelahnya. Mengembalikan true bila kini sudah login.
Future<bool> bukaLogin(
  BuildContext context, {
  String? alasan,
  bool daftar = false,
}) async {
  // Rute ringan (geser dari bawah, tanpa fade halaman penuh).
  final rute = ruteRingan<bool>(
    fullscreenDialog: true,
    (_) => LoginScreen(
      kembaliSetelahLogin: true,
      alasan: alasan,
      mulaiDariDaftar: daftar,
    ),
  );
  final berhasil = await Navigator.of(context).push<bool>(rute);

  debugPrint('[AuthGuard] Kembali dari login: berhasil=$berhasil');
  final masuk = berhasil == true && sudahLogin;
  // Aksi pemanggil (mis. buka halaman pesan) baru berjalan setelah layar
  // login selesai bergeser keluar, bukan bersamaan dengannya.
  if (masuk) await tungguRuteTertutup(rute);
  return masuk;
}

enum _Pilihan { masuk, daftar }

class _AjakanMasukSheet extends StatelessWidget {
  const _AjakanMasukSheet({required this.alasan});

  final String alasan;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.greyLight,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                tr('Masuk untuk melanjutkan', 'Sign in to continue'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.dark,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                alasan,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.grey,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr(
                  'Setelah masuk, kamu akan kembali ke halaman ini.',
                  'After signing in, you will return to this page.',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.grey,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 26),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, _Pilihan.masuk),
                child: Text(tr('Masuk', 'Sign In')),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, _Pilihan.daftar),
                child: Text(tr('Daftar Akun Baru', 'Create New Account')),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(tr('Nanti saja', 'Not now')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
