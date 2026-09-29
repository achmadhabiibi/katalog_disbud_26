import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../utils/localized_data.dart';

// ============================================================
// SANGGAR CARD
// ============================================================
//
// Kartu etalase sanggar: foto sebagai pusat perhatian, badge grade
// di atas foto, lalu nama, tagline, dan rating dengan hierarki
// tipografi yang jelas. Seluruh kartu adalah satu area ketuk.
// Tinggi kartu grid dihitung lewat [SanggarCard.gridExtent].
// ============================================================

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

  static const _fotoRatio = 1.0;

  /// Tinggi kartu grid untuk lebar [lebar], mengikuti skala teks.
  static double gridExtent(BuildContext context, double lebar) {
    final skala = MediaQuery.textScalerOf(context).scale(1);
    return lebar / _fotoRatio + 88 * skala;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final fotoUrl = sanggar['foto_url']?.toString() ?? '';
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
    final grade = sanggar['grade']?.toString() ?? '';
    final rating = (sanggar['rating_average'] as num?)?.toDouble() ?? 0;
    final ratingCount = (sanggar['rating_count'] as num?)?.toInt() ?? 0;
    final gradeLabel = grade.isEmpty
        ? null
        : '${l10n.translate('gradeLabel')} $grade';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: isGrid
              ? _grid(fotoUrl, nama, tagline, gradeLabel, rating, ratingCount)
              : _list(fotoUrl, nama, tagline, gradeLabel, rating, ratingCount),
        ),
      ),
    );
  }

  Widget _grid(
    String fotoUrl,
    String nama,
    String tagline,
    String? gradeLabel,
    double rating,
    int ratingCount,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: _fotoRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Foto(url: fotoUrl),
              if (gradeLabel != null)
                Positioned(
                  top: 10,
                  left: 10,
                  child: _GradeBadge(label: gradeLabel),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                tagline.isNotEmpty ? tagline : 'Sanggar seni budaya',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 10),
              _Rating(rating: rating, count: ratingCount),
            ],
          ),
        ),
      ],
    );
  }

  Widget _list(
    String fotoUrl,
    String nama,
    String tagline,
    String? gradeLabel,
    double rating,
    int ratingCount,
  ) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(width: 96, height: 96, child: _Foto(url: fotoUrl)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (gradeLabel != null) ...[
                  Text(
                    gradeLabel.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: AppColors.orangeDeep,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  nama,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                    letterSpacing: -0.2,
                    height: 1.3,
                  ),
                ),
                if (tagline.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                _Rating(rating: rating, count: ratingCount),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Foto extends StatelessWidget {
  const _Foto({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    const kosong = ColoredBox(color: AppColors.creamDeep);
    if (url.isEmpty) return kosong;

    // Foto memudar masuk saat siap, bukan muncul tiba-tiba.
    return Image.network(
      url,
      fit: BoxFit.cover,
      frameBuilder: (context, child, frame, sinkron) {
        if (sinkron) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          child: child,
        );
      },
      errorBuilder: (_, _, _) => kosong,
    );
  }
}

class _GradeBadge extends StatelessWidget {
  const _GradeBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.orangeDeep,
        ),
      ),
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.rating, required this.count});

  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) {
      return const Text(
        'Belum ada ulasan',
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      );
    }

    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: '★ ',
            style: TextStyle(color: AppColors.orange),
          ),
          TextSpan(
            text: rating.toStringAsFixed(1),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          TextSpan(
            text: '  ·  $count ulasan',
            style: const TextStyle(color: AppColors.muted),
          ),
        ],
      ),
      style: const TextStyle(fontSize: 12),
    );
  }
}
