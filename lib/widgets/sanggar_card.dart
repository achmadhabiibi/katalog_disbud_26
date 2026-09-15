import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../utils/localized_data.dart';

class SanggarCard extends StatelessWidget {
  final Map<String, dynamic> sanggar;
  final VoidCallback? onTap;
  final bool isGrid;

  const SanggarCard({
    super.key,
    required this.sanggar,
    this.onTap,
    this.isGrid = true,
  });

  @override
  Widget build(BuildContext context) {
    final fotoUrl = sanggar['foto_url']?.toString() ?? '';
    final l10n = AppLocalizations.of(context);
    final nama = localizedDataValue(
      context,
      sanggar,
      idKeys: const ['nama_sanggar'],
      enKeys: const [
        'nama_sanggar_en',
        'nama_sanggar_english',
        'nama_sanggar_inggris',
        'english_name',
      ],
      fallback: l10n.translate('defaultStudioName'),
    );
    final tagline = localizedDataValue(
      context,
      sanggar,
      idKeys: const ['tagline'],
      enKeys: const ['tagline_en', 'tagline_english'],
      fallback: '',
    );
    final grade = sanggar['grade']?.toString() ?? 'C';
    final rating = (sanggar['rating_average'] as num?)?.toDouble() ?? 0;
    final ratingCount = (sanggar['rating_count'] as num?)?.toInt() ?? 0;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: isGrid
            ? _gridCard(
                context,
                fotoUrl,
                nama,
                tagline,
                grade,
                rating,
                ratingCount,
              )
            : _listCard(
                context,
                fotoUrl,
                nama,
                tagline,
                grade,
                rating,
                ratingCount,
              ),
      ),
    );
  }

  // ============================================================
  // GRID CARD
  // ============================================================

  Widget _gridCard(
    BuildContext context,
    String fotoUrl,
    String nama,
    String tagline,
    String grade,
    double rating,
    int ratingCount,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // FOTO DIBUAT FIXED HEIGHT
          AspectRatio(
            aspectRatio: MediaQuery.sizeOf(context).width >= 700 ? 1.55 : 1.15,
            child: _foto(fotoUrl),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                if (tagline.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                ],

                const SizedBox(height: 7),

                Row(
                  children: [
                    _grade(context, grade),

                    const Spacer(),

                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: Colors.grey,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _rating(rating, ratingCount),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LIST CARD
  // ============================================================

  Widget _listCard(
    BuildContext context,
    String fotoUrl,
    String nama,
    String tagline,
    String grade,
    double rating,
    int ratingCount,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: MediaQuery.sizeOf(context).width >= 700 ? 150 : 110,
              height: MediaQuery.sizeOf(context).width >= 700 ? 140 : 120,
              child: _foto(fotoUrl),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                if (tagline.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    tagline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                ],

                const SizedBox(height: 9),

                Row(
                  children: [
                    _grade(context, grade),

                    const Spacer(),

                    const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                  ],
                ),
                const SizedBox(height: 6),
                _rating(rating, ratingCount),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // FOTO
  // ============================================================

  Widget _foto(String fotoUrl) {
    if (fotoUrl.isEmpty) {
      return _placeholder();
    }

    return Image.network(
      fotoUrl,
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) {
          return child;
        }

        return _placeholder(loading: true);
      },
      errorBuilder: (context, error, stackTrace) {
        return _placeholder();
      },
    );
  }

  // ============================================================
  // PLACEHOLDER
  // ============================================================

  Widget _placeholder({bool loading = false}) {
    return Container(
      color: const Color(0xFFF2E8DA),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.orange,
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }

  // ============================================================
  // GRADE
  // ============================================================

  Widget _grade(BuildContext context, String grade) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '${AppLocalizations.of(context).translate('gradeLabel')} $grade',
        style: const TextStyle(
          color: Colors.orange,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _rating(double rating, int count) {
    if (count == 0) {
      return const Text(
        'Belum ada ulasan',
        style: TextStyle(fontSize: 10, color: Colors.black45),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 15, color: Colors.amber.shade700),
        const SizedBox(width: 3),
        Text(
          '${rating.toStringAsFixed(1)} ($count)',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
