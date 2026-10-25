import 'package:flutter/material.dart';

// ============================================================
// KARTU KATEGORI
// ============================================================
//
// Kartu kecil berisi ikon di atas judul, untuk baris kategori
// (Sanggar, Pemusik, Komunitas, ...). [icon] berupa Widget agar bisa
// diisi Icon biasa maupun gambar/SVG.
// ============================================================

class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.icon,
    required this.title,
    required this.backgroundColor,
    this.onTap,
    this.size = 64,
  });

  final Widget icon;
  final String title;
  final Color backgroundColor;
  final VoidCallback? onTap;

  /// Lebar & tinggi kotak ikon.
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);

    return SizedBox(
      width: size + 16,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: radius,
                ),
                child: icon,
              ),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
