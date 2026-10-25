import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../widgets/daftar_fasilitas.dart';
import 'gaya_sanggar.dart';

// ============================================================
// 7. FASILITAS & LAYANAN
// ============================================================

class SanggarLayananSection extends StatelessWidget {
  const SanggarLayananSection({super.key, required this.layanan});

  /// Layanan yang sudah dilokalkan; kosong = "belum dicantumkan".
  final List<String> layanan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Layanan & Fasilitas Sanggar', 'Studio Services & Facilities'),
            style: gayaJudulBagian,
          ),
          const SizedBox(height: 10),
          if (layanan.isNotEmpty)
            DaftarFasilitas(
              items: layanan,
              warna: PaletSanggar.primary,
              warnaTeks: PaletSanggar.textDark,
            )
          else
            Text(
              tr('Layanan belum dicantumkan.', 'No services listed yet.'),
              style: const TextStyle(
                fontSize: 12,
                color: PaletSanggar.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}
