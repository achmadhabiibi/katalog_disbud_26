import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../theme/app_theme.dart';

// ============================================================
// KOMPONEN DASHBOARD EKSEKUTIF (ADMIN PUSAT)
// ============================================================
//
// Bahasa visual yang lebih tenang dari dashboard_ui.dart: sedikit
// permukaan, tanpa garis tepi per kartu, ikon polos (tanpa kotak
// bergradien), angka besar dengan huruf tabular, dan jingga hanya
// untuk aksi utama atau hal yang perlu perhatian.
//
//   PermukaanEksekutif  permukaan putih bersudut 14, bayangan halus
//   KepalaEksekutif     kepala gelap + fakta katalog + aksi utama
//   PanelMetrik         4 angka utama dalam satu panel bergaris rambut
//   PanelBaris          daftar baris yang bisa diketuk
// ============================================================

const _radius = 14.0;
const _angkaTabular = [FontFeature.tabularFigures()];

class PermukaanEksekutif extends StatelessWidget {
  const PermukaanEksekutif({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D16130F),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: Color(0x0816130F),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      // Material transparan: efek ketuk baris di dalamnya terpotong rapi.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(_radius),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

// ============================================================
// KEPALA
// ============================================================

/// Kepala dashboard berwarna arang dengan aksen jingga tipis di kiri.
/// [aksi] (mis. tombol export) pindah ke kanan judul di layar lebar.
class KepalaEksekutif extends StatelessWidget {
  const KepalaEksekutif({
    super.key,
    required this.label,
    required this.judul,
    this.subjudul,
    this.status,
    this.fakta = const [],
    this.aksi,
  });

  final String label;
  final String judul;
  final String? subjudul;
  final Widget? status;

  /// (nilai, label), mis. ('12', 'Sanggar').
  final List<(String, String)> fakta;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final judulBlok = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          judul,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.2,
          ),
        ),
        if (subjudul != null && subjudul!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            subjudul!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.62),
              fontSize: 13,
            ),
          ),
        ],
      ],
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2A2420), AppColors.dark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(_radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2916130F),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Aksen jingga tipis di tepi kiri.
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.orange, AppColors.orangeDeep],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 20, 20),
            child: LayoutBuilder(
              builder: (context, box) {
                final lebar = box.maxWidth >= 620;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                        ),
                        if (status != null) ...[
                          const SizedBox(width: 10),
                          status!,
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (lebar && aksi != null)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(child: judulBlok),
                          const SizedBox(width: 16),
                          aksi!,
                        ],
                      )
                    else
                      judulBlok,
                    if (fakta.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                      const SizedBox(height: 14),
                      _BarisFakta(fakta),
                    ],
                    if (!lebar && aksi != null) ...[
                      const SizedBox(height: 18),
                      SizedBox(width: double.infinity, child: aksi),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BarisFakta extends StatelessWidget {
  const _BarisFakta(this.fakta);

  final List<(String, String)> fakta;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        children: [
          for (final (i, (nilai, label)) in fakta.indexed) ...[
            if (i > 0)
              VerticalDivider(
                width: 28,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nilai,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      fontFeatures: _angkaTabular,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Status kecil di kepala gelap: titik + teks, mis. "Diperbarui 14:02".
class StatusKepala extends StatelessWidget {
  const StatusKepala({super.key, required this.teks, this.aktif = true});

  final String teks;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    final warna = aktif ? const Color(0xFF4ADE80) : Colors.white54;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          teks,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFeatures: _angkaTabular,
          ),
        ),
      ],
    );
  }
}

/// Tombol aksi utama di kepala gelap (jingga, sudut 10).
class TombolKepala extends StatelessWidget {
  const TombolKepala({
    super.key,
    required this.ikon,
    required this.label,
    required this.onPressed,
    this.memuat = false,
    this.labelMemuat,
  });

  final IconData ikon;
  final String label;
  final VoidCallback? onPressed;
  final bool memuat;
  final String? labelMemuat;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: memuat ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.orange.withValues(alpha: 0.55),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
      icon: memuat
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(ikon, size: 18),
      label: Text(memuat ? (labelMemuat ?? label) : label),
    );
  }
}

// ============================================================
// METRIK
// ============================================================

class MetrikEksekutif {
  const MetrikEksekutif({
    required this.ikon,
    required this.label,
    required this.nilai,
    this.keterangan = '',
    this.lencana,
    this.onTap,
  });

  final IconData ikon;
  final String label;
  final String nilai;
  final String keterangan;
  final Widget? lencana;
  final VoidCallback? onTap;
}

/// Satu panel berisi beberapa metrik dipisah garis rambut: dua kolom
/// di ponsel, empat di layar >= 720 px.
class PanelMetrik extends StatelessWidget {
  const PanelMetrik({super.key, required this.metrik});

  final List<Widget> metrik;

  @override
  Widget build(BuildContext context) {
    return PermukaanEksekutif(
      child: LayoutBuilder(
        builder: (context, box) {
          final kolom = box.maxWidth >= 720 ? 4 : 2;
          return Column(
            children: [
              for (var i = 0; i < metrik.length; i += kolom) ...[
                if (i > 0) const Divider(height: 1, color: AppColors.line),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var j = 0; j < kolom; j++) ...[
                        if (j > 0)
                          const VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: AppColors.line,
                          ),
                        Expanded(
                          child: i + j < metrik.length
                              ? metrik[i + j]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Sel metrik di [PanelMetrik]. Bisa diketuk bila [MetrikEksekutif.onTap]
/// diisi (ditandai panah kecil di pojok bawah).
class SelMetrik extends StatelessWidget {
  const SelMetrik(this.data, {super.key});

  final MetrikEksekutif data;

  @override
  Widget build(BuildContext context) {
    final isi = Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(data.ikon, size: 17, color: AppColors.orangeDeep),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  data.label.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Tinggi tetap: angka panjang mengecil, sel tidak memendek.
          SizedBox(
            height: 32,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: Align(
                key: ValueKey(data.nilai),
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    data.nilai,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                      color: AppColors.ink,
                      fontFeatures: _angkaTabular,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          const SizedBox(height: 8),
          Row(
            children: [
              if (data.lencana != null) ...[
                FittedBox(fit: BoxFit.scaleDown, child: data.lencana),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  data.keterangan,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
              if (data.onTap != null)
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 15,
                  color: AppColors.muted,
                ),
            ],
          ),
        ],
      ),
    );

    if (data.onTap == null) return isi;
    return Semantics(
      button: true,
      label: '${data.label}: ${data.nilai}',
      child: InkWell(onTap: data.onTap, child: isi),
    );
  }
}

// ============================================================
// DAFTAR
// ============================================================

/// Baris-baris dalam satu permukaan, dipisah garis rambut.
class PanelBaris extends StatelessWidget {
  const PanelBaris({super.key, required this.baris, this.kaki});

  final List<Widget> baris;

  /// Mis. tautan "Lihat semua" di bawah daftar.
  final Widget? kaki;

  @override
  Widget build(BuildContext context) {
    return PermukaanEksekutif(
      child: Column(
        children: [
          for (final (i, b) in baris.indexed) ...[
            if (i > 0)
              const Divider(height: 1, indent: 54, color: AppColors.line),
            b,
          ],
          if (kaki != null) ...[
            const Divider(height: 1, color: AppColors.line),
            kaki!,
          ],
        ],
      ),
    );
  }
}

class BarisEksekutif extends StatelessWidget {
  const BarisEksekutif({
    super.key,
    required this.ikon,
    required this.judul,
    this.keterangan,
    this.ujung,
    this.onTap,
    this.sorot = false,
  });

  final IconData ikon;
  final String judul;
  final String? keterangan;

  /// Isi di kanan sebelum chevron (mis. jumlah antrean atau status).
  final Widget? ujung;
  final VoidCallback? onTap;

  /// Ikon berwarna jingga (perlu perhatian), selain itu abu-abu tinta.
  final bool sorot;

  @override
  Widget build(BuildContext context) {
    final isi = Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Icon(
              ikon,
              size: 20,
              color: sorot ? AppColors.orangeDeep : AppColors.inkSoft,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                if (keterangan != null && keterangan!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    keterangan!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (ujung != null) ...[const SizedBox(width: 10), ujung!],
          if (onTap != null) ...[
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: AppColors.muted,
            ),
          ],
        ],
      ),
    );

    return onTap == null ? isi : InkWell(onTap: onTap, child: isi);
  }
}

/// Jumlah antrean: angka di latar jingga muda, atau "Beres" bila nol.
class JumlahAntre extends StatelessWidget {
  const JumlahAntre(this.jumlah, {super.key});

  final int jumlah;

  @override
  Widget build(BuildContext context) {
    if (jumlah <= 0) {
      return Text(
        tr('Beres', 'All clear'),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF15803D),
        ),
      );
    }
    return Container(
      constraints: const BoxConstraints(minWidth: 26),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.orangeTint,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        jumlah > 99 ? '99+' : '$jumlah',
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: AppColors.orangeDeep,
          fontFeatures: _angkaTabular,
        ),
      ),
    );
  }
}

/// Status ringkas: titik berwarna + label (warna tidak sendirian).
class LabelStatus extends StatelessWidget {
  const LabelStatus({super.key, required this.label, required this.warna});

  final String label;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSoft,
          ),
        ),
      ],
    );
  }
}
