import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// TAKE DOWN KONTEN: TOMBOL & KONFIRMASI (ADMIN PUSAT)
// ============================================================
// Dipakai DetailSanggarScreen & DetailPemusikScreen; tombol hanya
// ditampilkan untuk Admin Pusat. Penghapusan data: TakeDownService.
// ============================================================

/// Tombol bulat merah bertanda tong sampah di atas foto / kartu konten.
class TombolTakeDown extends StatelessWidget {
  const TombolTakeDown({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tr('Take Down / Hapus Konten', 'Take Down / Remove Content'),
      child: Material(
        color: Colors.red.shade600,
        shape: const CircleBorder(),
        elevation: 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: const Padding(
            padding: EdgeInsets.all(6),
            child: Icon(
              Icons.delete_outline_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ),
    );
  }
}

/// Minta konfirmasi lalu jalankan [hapus], dengan SnackBar hasilnya.
/// true = terhapus, false = gagal, null = dibatalkan.
Future<bool?> jalankanTakeDown(
  BuildContext context,
  Future<void> Function() hapus,
) async {
  final setuju = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.delete_forever_rounded, color: Colors.red),
      title: Text(tr('Take Down Konten', 'Take Down Content')),
      content: Text(
        tr(
          'Apakah Anda yakin ingin menghapus konten ini demi '
              'keamanan/kepatuhan?',
          'Are you sure you want to remove this content for '
              'safety/compliance?',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(tr('Batal', 'Cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(tr('Hapus Konten', 'Remove Content')),
        ),
      ],
    ),
  );
  if (setuju != true || !context.mounted) return null;

  final messenger = ScaffoldMessenger.of(context);
  try {
    await hapus();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr('Konten berhasil diturunkan.', 'Content has been taken down.'),
        ),
      ),
    );
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: Colors.red.shade700,
        content: Text(
          tr(
            'Gagal menghapus konten: ${pesanGalatUmum(e)}',
            'Failed to remove content: ${pesanGalatUmum(e)}',
          ),
        ),
      ),
    );
    return false;
  }
}
