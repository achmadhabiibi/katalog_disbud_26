import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

// ============================================================
// PENJAGA ADMIN
// ============================================================
//
// Dashboard admin bisa terbuka tanpa lewat pengecekan login: rute
// bernama '/admin' (di web cukup mengetik .../#/admin) dan rute
// tersimpan Splash saat jaringan lemah (peran bisa sudah dicabut).
// Peran dicek ulang di sini sebelum dashboard dibangun. Data tetap
// dilindungi RLS (public.adalah_admin()); penjaga ini memastikan UI
// admin tidak tampil untuk akun lain.
// ============================================================

class PenjagaAdmin extends StatefulWidget {
  const PenjagaAdmin({super.key, required this.child});

  final Widget child;

  @override
  State<PenjagaAdmin> createState() => _PenjagaAdminState();
}

class _PenjagaAdminState extends State<PenjagaAdmin> {
  // Gagal dicek (mis. jaringan) = bukan admin; layar tolak punya
  // tombol coba lagi.
  late Future<bool> _cek = AuthService().isAdmin();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _cek,
      builder: (context, hasil) {
        if (hasil.data == true) return widget.child;
        if (hasil.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: AppColors.orangeDeep),
            ),
          );
        }
        return _AksesDitolak(
          onCobaLagi: () => setState(() => _cek = AuthService().isAdmin()),
        );
      },
    );
  }
}

class _AksesDitolak extends StatelessWidget {
  const _AksesDitolak({required this.onCobaLagi});

  final VoidCallback onCobaLagi;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 48,
                  color: Color(0xFF9CA3AF),
                ),
                const SizedBox(height: 14),
                Text(
                  tr('Akses ditolak', 'Access denied'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr(
                    'Halaman ini khusus Admin Dinas. Bila akunmu admin, '
                        'periksa koneksi lalu coba lagi.',
                    'This page is for Dinas admins only. If your account '
                        'is an admin, check your connection and try again.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onCobaLagi,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(tr('Coba lagi', 'Retry')),
                    ),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(
                        context,
                      ).pushNamedAndRemoveUntil('/home', (_) => false),
                      icon: const Icon(Icons.home_outlined, size: 18),
                      label: Text(tr('Ke Beranda', 'Go Home')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
