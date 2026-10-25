import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../services/maps_launcher_helper.dart';
import '../../widgets/harga_teks.dart';
import '../../widgets/terjual_teks.dart';
import 'gaya_sanggar.dart';

// ============================================================
// 2. MAIN PRICE & TITLE BLOCK (Tokopedia Style)
// ============================================================

class SanggarHargaJudul extends StatelessWidget {
  const SanggarHargaJudul({
    super.key,
    required this.teksHarga,
    required this.nama,
    required this.tagline,
    required this.alamat,
    required this.grade,
    required this.ratingAverage,
    required this.ratingCount,
    required this.terjual,
    required this.latitude,
    required this.longitude,
  });

  final String teksHarga;
  final String nama;
  final String tagline;
  final String alamat;
  final String? grade;
  final double ratingAverage;
  final int ratingCount;

  /// "Terjual X"; null = belum dimuat.
  final int? terjual;

  final double? latitude;
  final double? longitude;

  static const Widget _titik = Text(
    '•',
    style: TextStyle(color: Color(0xFFD1D5DB)),
  );

  @override
  Widget build(BuildContext context) {
    final grade = this.grade;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Price Highlight (Tokopedia Style Bold Pricing)
          HargaTeks(teksHarga, ukuran: 20),
          const SizedBox(height: 8),

          // Studio Name
          Text(
            nama,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: PaletSanggar.textDark,
              height: 1.3,
            ),
          ),

          // Tagline
          if (tagline.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              tagline,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFFD9530F),
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Rating, Review, Grade & Location Badge Row (Tokopedia Social Proof)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              // Rating
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    color: Color(0xFFFFB800),
                    size: 18,
                  ),
                  const SizedBox(width: 3),
                  if (ratingCount > 0) ...[
                    Text(
                      ratingAverage.toStringAsFixed(1),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: PaletSanggar.textDark,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '($ratingCount ${t(context, 'ulasan', 'reviews')})',
                      style: const TextStyle(
                        fontSize: 12,
                        color: PaletSanggar.textMuted,
                      ),
                    ),
                  ] else
                    Text(
                      t(context, 'Belum ada ulasan', 'No reviews yet'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: PaletSanggar.textMuted,
                      ),
                    ),
                ],
              ),

              // Terjual (seperti Tokopedia: disembunyikan bila belum ada).
              if (terjual case final jumlah? when jumlah > 0) ...[
                _titik,
                TerjualTeks(jumlah),
              ],

              _titik,

              // Tokopedia Official Partner Badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: PaletSanggar.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified,
                      size: 13,
                      color: PaletSanggar.primary,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      tr('Mitra Resmi DisBud', 'Official DisBud Partner'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: PaletSanggar.primary,
                      ),
                    ),
                  ],
                ),
              ),

              if (grade != null && grade.isNotEmpty && grade != '-') ...[
                _titik,
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Grade $grade',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),

          // Location Row (Clickable to Direct Maps)
          InkWell(
            onTap: () => MapsLauncherHelper.openMapByQuery(
              context: context,
              query: alamat,
              label: nama,
              latitude: latitude,
              longitude: longitude,
            ),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: PaletSanggar.primary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      alamat,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: PaletSanggar.textDark,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    tr('Peta', 'Map'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: PaletSanggar.primary,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: PaletSanggar.primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
