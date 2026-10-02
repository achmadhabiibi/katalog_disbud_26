import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// ============================================================
// KOMPONEN LAYAR MASUK
// ============================================================
//
// Dipakai layar masuk pengguna dan portal pengelola: latar krem
// dengan cahaya jingga lembut, isian tanpa kartu, dan tombol utama
// bergradasi jingga-amber.
// ============================================================

/// Latar krem dengan cahaya jingga sangat lembut di bagian atas.
const latarMasuk = BoxDecoration(
  gradient: RadialGradient(
    center: Alignment(0, -0.75),
    radius: 1.1,
    colors: [Color(0xFFFFEEDC), AppColors.cream],
    stops: [0, 0.6],
  ),
);

const gayaIsian = TextStyle(
  fontSize: 14.5,
  color: AppColors.ink,
  fontWeight: FontWeight.w500,
);

/// Isian putih bergaris lembut; jingga saat fokus.
InputDecoration dekorasiIsian({required String hint}) {
  OutlineInputBorder garis(Color warna, [double tebal = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: warna, width: tebal),
      );

  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(
      color: AppColors.muted,
      fontSize: 13.5,
      fontWeight: FontWeight.w400,
    ),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    border: garis(AppColors.greyLight),
    enabledBorder: garis(AppColors.greyLight),
    focusedBorder: garis(AppColors.orange, 1.4),
    errorBorder: garis(AppColors.danger),
    focusedErrorBorder: garis(AppColors.danger, 1.4),
  );
}

/// Label di atas isian, dengan aksi opsional di kanan (mis. "Lupa sandi?").
class LabelIsian extends StatelessWidget {
  const LabelIsian(this.teks, {super.key, this.aksi});

  final String teks;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          ?aksi,
        ],
      ),
    );
  }
}

/// Tautan teks kecil berwarna jingga tua.
class TautanJingga extends StatelessWidget {
  const TautanJingga({
    super.key,
    required this.label,
    required this.onTap,
    this.ukuran = 12.5,
  });

  final String label;
  final VoidCallback onTap;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: ukuran,
            fontWeight: FontWeight.w700,
            color: AppColors.orangeDeep,
          ),
        ),
      ),
    );
  }
}

/// Tombol utama bergradasi jingga-amber dengan pendar lembut.
class TombolGradasi extends StatelessWidget {
  const TombolGradasi({
    super.key,
    required this.label,
    required this.onTap,
    this.memuat = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool memuat;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md);

    return Semantics(
      button: true,
      enabled: !memuat,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 52,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(
            colors: [AppColors.orange, AppColors.orangeDeep],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: memuat
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x33E87519),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: memuat ? null : onTap,
            child: Center(
              // RepaintBoundary: putaran spinner tidak melukis ulang
              // formulir di sekitarnya setiap frame.
              child: memuat
                  ? const RepaintBoundary(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      ),
                    )
                  : ExcludeSemantics(
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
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
