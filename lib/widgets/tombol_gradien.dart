import 'package:flutter/material.dart';

// ============================================================
// TOMBOL GRADIEN (CTA UTAMA)
// ============================================================
//
// Gaya satu-satunya untuk tombol aksi utama ("Pesan Tarian", "Pesan
// Pemusik", "Checkout", "Pesan Sekarang", ...): gradien oranye hangat
// kiri -> kanan, bayangan bawah halus, sudut 10, teks putih w600.
//
// Nonaktif (onPressed null) atau [memuat]: abu-abu tanpa bayangan.
// [ringkas] untuk tombol kecil di kartu grid: bayangan lebih tipis.
// ============================================================

class TombolGradien extends StatelessWidget {
  const TombolGradien({
    super.key,
    required this.onPressed,
    required this.child,
    this.height = 44,
    this.width,
    this.radius = 10,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.memuat = false,
    this.ringkas = false,
  }) : ikon = null;

  /// Tombol dengan ikon di kiri label; parameternya sama dengan
  /// ElevatedButton.icon agar mudah menggantinya.
  const TombolGradien.ikon({
    super.key,
    required this.onPressed,
    required Widget icon,
    required Widget label,
    this.height = 44,
    this.width,
    this.radius = 10,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.memuat = false,
    this.ringkas = false,
  }) : ikon = icon,
       child = label;

  final VoidCallback? onPressed;
  final Widget child;
  final Widget? ikon;
  final double height;
  final double? width;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool memuat;
  final bool ringkas;

  static const warnaAwal = Color(0xFFE0530A);
  static const warnaAkhir = Color(0xFFBF3C00);

  static const gradien = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [warnaAwal, warnaAkhir],
  );

  static const bayangan = BoxShadow(
    color: Color(0x29E0530A),
    blurRadius: 10,
    offset: Offset(0, 4),
  );

  static const _bayanganRingkas = BoxShadow(
    color: Color(0x29E0530A),
    blurRadius: 6,
    offset: Offset(0, 2),
  );

  @override
  Widget build(BuildContext context) {
    final aktif = onPressed != null && !memuat;
    final sudut = BorderRadius.circular(radius);
    final warnaIsi = aktif ? Colors.white : const Color(0xFF9CA3AF);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: sudut,
        gradient: aktif ? gradien : null,
        color: aktif ? null : const Color(0xFFE5E7EB),
        boxShadow: aktif ? [ringkas ? _bayanganRingkas : bayangan] : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: aktif ? onPressed : null,
          borderRadius: sudut,
          splashColor: Colors.white24,
          highlightColor: Colors.white10,
          child: Padding(
            padding: padding,
            child: Center(
              // Menyusut ke isi bila lebarnya bebas (mis. di dalam Row).
              widthFactor: 1,
              child: memuat
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: warnaAkhir,
                      ),
                    )
                  : IconTheme.merge(
                      data: IconThemeData(color: warnaIsi, size: 18),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          color: warnaIsi,
                          fontWeight: FontWeight.w600,
                        ),
                        child: ikon == null
                            ? child
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ikon!,
                                  const SizedBox(width: 8),
                                  Flexible(child: child),
                                ],
                              ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
