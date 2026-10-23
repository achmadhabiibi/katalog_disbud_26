import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

// ============================================================
// LEMBAR PUSAT BANTUAN
// ============================================================
//
// Dipakai bersama oleh Profil (ikon headset di AppBar) dan Detail
// Pesanan (Bantuan & Aksi). Kontak admin belum tersimpan di
// aplikasi, jadi isinya sama dengan Pengaturan > Pusat Bantuan.
// ============================================================

/// [aksi] opsional: tombol di bawah pesan, mis. "Lihat Status Pesanan".
Future<void> bukaPusatBantuan(
  BuildContext context, {
  ({IconData icon, String label, VoidCallback onTap})? aksi,
}) {
  const orange = Color(0xFFFF7A00);

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.support_agent, color: orange, size: 26),
                const SizedBox(width: 10),
                Text(
                  tr('Pusat Bantuan', 'Help Center'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              tr(
                'Untuk sementara, hubungi admin melalui kontak layanan yang tersedia di aplikasi.',
                'For now, contact the admin through the service contact available in the app.',
              ),
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade700,
                height: 1.5,
              ),
            ),
            if (aksi != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  aksi.onTap();
                },
                icon: Icon(aksi.icon),
                label: Text(aksi.label),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
