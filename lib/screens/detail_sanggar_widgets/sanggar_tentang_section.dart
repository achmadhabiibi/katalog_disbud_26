import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../widgets/expandable_read_more_text.dart';
import 'gaya_sanggar.dart';

// ============================================================
// 9. TENTANG SANGGAR
// ============================================================

class SanggarTentangSection extends StatelessWidget {
  const SanggarTentangSection({super.key, required this.deskripsi});

  /// Deskripsi yang sudah dilokalkan; kosong = deskripsi bawaan.
  final String deskripsi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Tentang Sanggar', 'About the Studio'),
            style: gayaJudulBagian,
          ),
          const SizedBox(height: 8),
          ExpandableReadMoreText(
            text: deskripsi.isEmpty
                ? tr(
                    'Sanggar seni dan tari tradisional terverifikasi resmi oleh Dinas Kebudayaan Kota Depok.',
                    'An arts and traditional dance studio officially verified by the Depok City Culture Office.',
                  )
                : deskripsi,
            trimLines: 4,
            linkColor: PaletSanggar.primaryDark,
          ),
        ],
      ),
    );
  }
}
