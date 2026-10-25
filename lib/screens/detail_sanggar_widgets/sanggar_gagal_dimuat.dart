import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import 'gaya_sanggar.dart';

/// Isi halaman saat data sanggar gagal dimuat (sering karena koneksi
/// lemah): beri jalan coba lagi, bukan layar buntu.
class SanggarGagalDimuat extends StatelessWidget {
  const SanggarGagalDimuat({super.key, required this.onCobaLagi});

  final VoidCallback onCobaLagi;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              size: 48,
              color: Color(0xFFD1D5DB),
            ),
            const SizedBox(height: 14),
            Text(
              t(
                context,
                'Data sanggar belum bisa dimuat',
                'Studio details could not be loaded',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: PaletSanggar.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              t(
                context,
                'Periksa koneksi internet, lalu coba lagi.',
                'Check your internet connection, then try again.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: PaletSanggar.textMuted,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onCobaLagi,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(t(context, 'Coba Lagi', 'Try Again')),
              style: OutlinedButton.styleFrom(
                foregroundColor: PaletSanggar.primary,
                side: const BorderSide(color: PaletSanggar.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
