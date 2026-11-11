import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/harga.dart';
import '../utils/tren_dashboard.dart';
import 'ornamen_budaya.dart';
import '../l10n/localized_text.dart';

// ============================================================
// KOMPONEN DASHBOARD (ADMIN PUSAT & PENGELOLA SANGGAR)
// ============================================================
//
// Satu bahasa visual untuk kedua dashboard: permukaan putih
// bersudut 16, garis rambut hangat, bayangan lembut, dan ikon
// bergradien. Jingga hanya untuk hal yang perlu perhatian.
//
//   HeroDashboard          kepala bergradien + pita gigi balang
//   JudulBagianDashboard   judul bagian + keterangan + aksi
//   GridKpi / KartuKpi     ringkasan angka (2 kolom, 4 di layar lebar)
//   LencanaLive            titik berdenyut untuk angka real-time
//   GrafikTren             pendapatan / pesanan, mingguan / bulanan
//   DaftarTindakan         kartu "Perlu Diproses"
//   KerangkaDashboard      kerangka statis selama data pertama dimuat
// ============================================================

// ============================================================
// KERANGKA DASHBOARD (placeholder memuat)
// ============================================================
//
// Pengganti spinner layar penuh selama data dashboard pertama dimuat:
// kotak-kotak abu hangat seukuran hero, KPI, dan daftar. Sepenuhnya
// statis dan const (tanpa animasi shimmer), jadi tidak ada repaint
// per frame selama transisi masuk dashboard, dan tata letak tidak
// melompat jauh saat data tiba.
// ============================================================

class KerangkaDashboard extends StatelessWidget {
  const KerangkaDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('Memuat dashboard', 'Loading dashboard'),
      // Tetap bisa ditarik (RefreshIndicator) dan tidak overflow di
      // layar pendek.
      child: const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _KotakKerangka(tinggi: 150, sudut: 20),
            SizedBox(height: 16),
            _BarisKerangka(),
            SizedBox(height: 12),
            _BarisKerangka(),
            SizedBox(height: 24),
            Align(
              alignment: Alignment.centerLeft,
              child: _KotakKerangka(tinggi: 18, lebar: 150, sudut: 6),
            ),
            SizedBox(height: 12),
            _KotakKerangka(tinggi: 64),
            SizedBox(height: 10),
            _KotakKerangka(tinggi: 64),
            SizedBox(height: 10),
            _KotakKerangka(tinggi: 64),
          ],
        ),
      ),
    );
  }
}

class _BarisKerangka extends StatelessWidget {
  const _BarisKerangka();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: _KotakKerangka(tinggi: 88)),
        SizedBox(width: 12),
        Expanded(child: _KotakKerangka(tinggi: 88)),
      ],
    );
  }
}

class _KotakKerangka extends StatelessWidget {
  const _KotakKerangka({required this.tinggi, this.lebar, this.sudut = 14});

  final double tinggi;
  final double? lebar;
  final double sudut;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: tinggi,
      width: lebar,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFF0EAE4),
          borderRadius: BorderRadius.all(Radius.circular(sudut)),
        ),
      ),
    );
  }
}

class GradienDashboard {
  GradienDashboard._();

  static const emas = [Color(0xFFE5A13A), Color(0xFFB8690C)];
  static const jingga = [AppColors.orange, AppColors.orangeDeep];
  static const terakota = [Color(0xFFD07462), AppColors.magenta];
  static const sage = [Color(0xFF7FA6A2), AppColors.blue];
  static const redup = [Color(0xFFD6CEC6), AppColors.muted];
  static const hero = [Color(0xFFC2611A), Color(0xFF8F3F07)];
}

/// Warna seri grafik: satu seri, satu warna (kontras 3,6:1 di putih).
const _warnaSeri = Color(0xFFD9650F);
const _hijau = Color(0xFF15803D);
const _radius = 16.0;

/// Isi dashboard dibatasi selebar [maks] di layar lebar, rata tengah.
EdgeInsets paddingDashboard(
  double lebarLayar, {
  double atas = 8,
  double bawah = 36,
  double maks = 1080,
}) {
  final samping = math.max(16.0, (lebarLayar - maks) / 2);
  return EdgeInsets.fromLTRB(samping, atas, samping, bawah);
}

// ============================================================
// PERMUKAAN & JUDUL
// ============================================================

class KartuDashboard extends StatelessWidget {
  const KartuDashboard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.warnaGaris,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? warnaGaris;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(_radius);
    final isi = Padding(padding: padding, child: child);

    // Material transparan di atas permukaan putih: efek ketuk InkWell
    // (termasuk InkWell di dalam [child]) terlihat dan terpotong rapi.
    // Garis digambar di depan supaya tidak tertimpa efek ketuk.
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        boxShadow: AppShadow.card,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: warnaGaris ?? AppColors.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? isi : InkWell(onTap: onTap, child: isi),
      ),
    );
  }
}

class JudulBagianDashboard extends StatelessWidget {
  const JudulBagianDashboard(
    this.judul, {
    super.key,
    this.keterangan,
    this.aksi,
    this.onAksi,
  });

  final String judul;
  final String? keterangan;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 30, 0, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: AppColors.ink,
                  ),
                ),
                if (keterangan != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    keterangan!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (aksi != null)
            TextButton(
              onPressed: onAksi,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.orangeDeep,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(aksi!),
            ),
        ],
      ),
    );
  }
}

/// Kepala dashboard: label kecil, judul besar, keterangan, dan [bawah]
/// (mis. strip ringkasan) di atas gradien hangat.
class HeroDashboard extends StatelessWidget {
  const HeroDashboard({
    super.key,
    required this.label,
    required this.judul,
    this.subjudul,
    this.lencana,
    this.bawah,
  });

  final String label;
  final String judul;
  final String? subjudul;
  final Widget? lencana;
  final Widget? bawah;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: GradienDashboard.hero,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: GradienDashboard.hero.first.withValues(alpha: 0.30),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Lingkaran samar di pojok: kedalaman tanpa gambar.
          Positioned(
            right: -48,
            top: -36,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: RepaintBoundary(
              child: PitaGigiBalang(warna: Colors.white, opasitas: 0.16),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
            child: Column(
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
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    ?lencana,
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  judul,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    height: 1.15,
                  ),
                ),
                if (subjudul != null && subjudul!.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    subjudul!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
                if (bawah != null) ...[const SizedBox(height: 18), bawah!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip kecil di pojok [HeroDashboard], mis. "Sistem Aktif".
class ChipHero extends StatelessWidget {
  const ChipHero(this.teks, {super.key});

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        teks,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Strip info tembus pandang untuk [HeroDashboard.bawah].
class StripHero extends StatelessWidget {
  const StripHero({super.key, required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(ikon, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              teks,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class IkonGradien extends StatelessWidget {
  const IkonGradien(this.ikon, {super.key, required this.gradien});

  final IconData ikon;
  final List<Color> gradien;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradien,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: gradien.last.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(ikon, color: Colors.white, size: 20),
    );
  }
}

// ============================================================
// LIVE
// ============================================================

/// "Live" dengan titik berdenyut saat [aktif] (langganan real-time
/// tersambung); "Menyambung" redup saat belum. Denyut berhenti bila
/// pengguna mematikan animasi di pengaturan aksesibilitas.
class LencanaLive extends StatefulWidget {
  const LencanaLive({super.key, required this.aktif});

  final bool aktif;

  @override
  State<LencanaLive> createState() => _LencanaLiveState();
}

class _LencanaLiveState extends State<LencanaLive>
    with SingleTickerProviderStateMixin {
  late final AnimationController _denyut = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _atur();
  }

  @override
  void didUpdateWidget(LencanaLive oldWidget) {
    super.didUpdateWidget(oldWidget);
    _atur();
  }

  void _atur() {
    final gerak =
        widget.aktif &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (gerak && !_denyut.isAnimating) {
      _denyut.repeat();
    } else if (!gerak && _denyut.isAnimating) {
      _denyut
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _denyut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final warna = widget.aktif ? _hijau : AppColors.muted;

    return Tooltip(
      message: widget.aktif
          ? tr(
              'Pesanan baru langsung terhitung',
              'New orders are counted instantly',
            )
          : tr(
              'Menghubungkan pembaruan otomatis',
              'Connecting automatic updates',
            ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 12,
              child: RepaintBoundary(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (widget.aktif)
                      AnimatedBuilder(
                        animation: _denyut,
                        builder: (context, _) {
                          final t = Curves.easeOut.transform(_denyut.value);
                          return Container(
                            width: 6 + 6 * t,
                            height: 6 + 6 * t,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: warna.withValues(alpha: 0.45 * (1 - t)),
                            ),
                          );
                        },
                      ),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: warna,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              widget.aktif ? 'Live' : tr('Menyambung', 'Connecting'),
              style: TextStyle(
                color: warna,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// KPI
// ============================================================

class KartuKpi extends StatelessWidget {
  const KartuKpi({
    super.key,
    required this.ikon,
    required this.gradien,
    required this.label,
    required this.nilai,
    this.keterangan = '',
    this.lencana,
    this.onTap,
  });

  final IconData ikon;
  final List<Color> gradien;
  final String label;
  final String nilai;
  final String keterangan;
  final Widget? lencana;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Angka tepat di bawah ikon (sejajar antarkartu), lalu label (boleh
    // dua baris di layar sempit) dan keterangan.
    return KartuDashboard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 14, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IkonGradien(ikon, gradien: gradien),
              const SizedBox(width: 8),
              // Lencana mengecil di kartu sempit, tidak meluap.
              Expanded(
                child: Align(
                  alignment: Alignment.topRight,
                  child: lencana == null
                      ? null
                      : FittedBox(fit: BoxFit.scaleDown, child: lencana),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Tinggi tetap: angka panjang mengecil, kartu tidak memendek.
          SizedBox(
            height: 30,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, animasi) => FadeTransition(
                opacity: animasi,
                child: ScaleTransition(
                  scale: Tween(begin: 0.9, end: 1.0).animate(animasi),
                  alignment: Alignment.centerLeft,
                  child: child,
                ),
              ),
              child: Align(
                key: ValueKey(nilai),
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    nilai,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.inkSoft,
            ),
          ),
          if (keterangan.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              keterangan,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dua kolom di ponsel, empat di layar >= 720 px; kartu sebaris
/// setinggi kartu tertinggi.
class GridKpi extends StatelessWidget {
  const GridKpi({super.key, required this.kartu});

  final List<Widget> kartu;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final kolom = box.maxWidth >= 720 ? 4 : 2;
        return Column(
          children: [
            for (var i = 0; i < kartu.length; i += kolom) ...[
              if (i > 0) const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = 0; j < kolom; j++) ...[
                      if (j > 0) const SizedBox(width: 12),
                      Expanded(
                        child: i + j < kartu.length
                            ? kartu[i + j]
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
    );
  }
}

// ============================================================
// SAKLAR SEGMEN
// ============================================================

class PilihanSegmen<T> extends StatelessWidget {
  const PilihanSegmen({
    super.key,
    required this.pilihan,
    required this.terpilih,
    required this.label,
    required this.onPilih,
  });

  final List<T> pilihan;
  final T terpilih;
  final String Function(T) label;
  final ValueChanged<T> onPilih;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF4EFE9),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in pilihan)
            Semantics(
              button: true,
              selected: p == terpilih,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPilih(p),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: p == terpilih ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: p == terpilih
                        ? const [
                            BoxShadow(
                              color: Color(0x1416130F),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    label(p),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: p == terpilih
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: p == terpilih ? AppColors.ink : AppColors.inkSoft,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// GRAFIK TREN
// ============================================================
//
// Satu sumbu, satu seri: pendapatan (Rp) dan jumlah pesanan berbeda
// skala, jadi tidak digambar bersama di dua sumbu. Tab metrik di atas
// grafik sekaligus menampilkan total periode (label langsung); ketuk
// titik / batang untuk nilai per periode.
// ============================================================

enum MetrikTren { pendapatan, pesanan }

class GrafikTren extends StatefulWidget {
  const GrafikTren({
    super.key,
    required this.transaksi,
    this.keteranganPendapatan,
    this.keteranganPesanan,
    this.polos = false,
    this.periode,
    this.onPeriodeChanged,
    this.tampilkanPilihanPeriode = true,
  });

  /// Sejak [PeriodeTren.awalData]; yang lebih lama diabaikan.
  final List<TransaksiTren> transaksi;
  final String? keteranganPendapatan;
  final String? keteranganPesanan;

  /// Tanpa garis tepi (dashboard eksekutif admin).
  final bool polos;

  /// Sinkronisasi periode dengan kontrol di luar kartu (bila diisi).
  final PeriodeTren? periode;
  final ValueChanged<PeriodeTren>? onPeriodeChanged;

  /// Tampilkan [PilihanSegmen] bawaan di pojok kanan kartu.
  final bool tampilkanPilihanPeriode;

  @override
  State<GrafikTren> createState() => _GrafikTrenState();
}

class _GrafikTrenState extends State<GrafikTren> {
  late PeriodeTren _periode = widget.periode ?? PeriodeTren.bulanan;
  MetrikTren _metrik = MetrikTren.pendapatan;
  late List<TitikTren> _titik = _susun();

  List<TitikTren> _susun() => susunTren(widget.transaksi, _periode);

  @override
  void didUpdateWidget(GrafikTren oldWidget) {
    super.didUpdateWidget(oldWidget);
    var perluSusun = !identical(oldWidget.transaksi, widget.transaksi);
    if (widget.periode != null && widget.periode != _periode) {
      _periode = widget.periode!;
      perluSusun = true;
    }
    if (perluSusun) _titik = _susun();
  }

  void _pilihPeriode(PeriodeTren periode) {
    if (periode == _periode) return;
    setState(() {
      _periode = periode;
      _titik = _susun();
    });
    widget.onPeriodeChanged?.call(periode);
  }

  @override
  Widget build(BuildContext context) {
    final totalPendapatan = _titik.fold<double>(0, (s, t) => s + t.pendapatan);
    final totalPesanan = _titik.fold<int>(0, (s, t) => s + t.pesanan);
    final pendapatan = _metrik == MetrikTren.pendapatan;
    final kosong = pendapatan ? totalPendapatan == 0 : totalPesanan == 0;

    return KartuDashboard(
      warnaGaris: widget.polos ? Colors.transparent : null,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _periode.rentang,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(
                        'Ketuk grafik untuk detail',
                        'Tap the chart for details',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.tampilkanPilihanPeriode) ...[
                const SizedBox(width: 10),
                PilihanSegmen<PeriodeTren>(
                  pilihan: PeriodeTren.values,
                  terpilih: _periode,
                  label: (p) => p.label,
                  onPilih: _pilihPeriode,
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _TabMetrik(
                  label: tr('Pendapatan', 'Revenue'),
                  nilai: IndonesianCurrencyFormatter.format(totalPendapatan),
                  keterangan:
                      widget.keteranganPendapatan ??
                      tr('Pembayaran terkonfirmasi', 'Confirmed payments'),
                  aktif: pendapatan,
                  onTap: () => setState(() => _metrik = MetrikTren.pendapatan),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TabMetrik(
                  label: tr('Pesanan', 'Orders'),
                  nilai: '$totalPesanan',
                  keterangan:
                      widget.keteranganPesanan ??
                      tr('Semua checkout', 'All checkouts'),
                  aktif: !pendapatan,
                  onTap: () => setState(() => _metrik = MetrikTren.pesanan),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Semantics(
            label: _ringkasanAksesibel(),
            child: ExcludeSemantics(
              child: SizedBox(
                height: 200,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: pendapatan
                            ? _GrafikGaris(
                                key: const ValueKey(MetrikTren.pendapatan),
                                titik: _titik,
                                periode: _periode,
                              )
                            : _GrafikBatang(
                                key: const ValueKey(MetrikTren.pesanan),
                                titik: _titik,
                                periode: _periode,
                              ),
                      ),
                    ),
                    if (kosong)
                      const Positioned.fill(
                        bottom: 28,
                        child: IgnorePointer(
                          child: Center(child: _PesanKosongGrafik()),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _ringkasanAksesibel() {
    final nilai = _titik
        .map((t) {
          final angka = _metrik == MetrikTren.pendapatan
              ? IndonesianCurrencyFormatter.format(t.pendapatan)
              : tr('${t.pesanan} pesanan', '${t.pesanan} orders');
          return '${labelTitikLengkap(t, _periode)}: $angka';
        })
        .join('; ');
    final judul = _metrik == MetrikTren.pendapatan
        ? tr('Pendapatan', 'Revenue')
        : tr('Pesanan', 'Orders');
    return tr(
      'Grafik $judul ${_periode.rentang}. $nilai',
      '$judul chart ${_periode.rentang}. $nilai',
    );
  }
}

class _TabMetrik extends StatelessWidget {
  const _TabMetrik({
    required this.label,
    required this.nilai,
    required this.keterangan,
    required this.aktif,
    required this.onTap,
  });

  final String label;
  final String nilai;
  final String keterangan;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);

    return Semantics(
      button: true,
      selected: aktif,
      child: Material(
        color: aktif ? AppColors.orangeTint : AppColors.field,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: aktif
                    ? _warnaSeri.withValues(alpha: 0.45)
                    : AppColors.line,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Penanda seri: warna ada di tanda, bukan di teks.
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: aktif ? _warnaSeri : AppColors.greyLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: aktif ? AppColors.ink : AppColors.inkSoft,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 22,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      nilai,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  keterangan,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PesanKosongGrafik extends StatelessWidget {
  const _PesanKosongGrafik();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Text(
        tr(
          'Belum ada transaksi pada periode ini',
          'No transactions in this period',
        ),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.inkSoft,
        ),
      ),
    );
  }
}

// ------------------------------------------------------------
// Bagian bersama grafik garis & batang
// ------------------------------------------------------------

const _gayaSumbu = TextStyle(fontSize: 10.5, color: AppColors.muted);

FlGridData _grid(double interval) => FlGridData(
  drawVerticalLine: false,
  horizontalInterval: interval,
  getDrawingHorizontalLine: (_) =>
      const FlLine(color: AppColors.line, strokeWidth: 1),
);

FlTitlesData _judulSumbu({
  required List<TitikTren> titik,
  required PeriodeTren periode,
  required double interval,
  required double lebarKiri,
  required String Function(double) labelKiri,
}) {
  const kosong = AxisTitles();
  return FlTitlesData(
    topTitles: kosong,
    rightTitles: kosong,
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: lebarKiri,
        interval: interval,
        getTitlesWidget: (nilai, meta) {
          // Label sumbu hanya di garis grid, bukan di batas atas sisa.
          final kelipatan = (nilai / interval).roundToDouble() * interval;
          if ((nilai - kelipatan).abs() > interval * 0.01) {
            return const SizedBox.shrink();
          }
          return SideTitleWidget(
            meta: meta,
            space: 6,
            child: Text(labelKiri(nilai), style: _gayaSumbu),
          );
        },
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 28,
        interval: 1,
        getTitlesWidget: (nilai, meta) {
          final i = nilai.round();
          if (i != nilai || i < 0 || i >= titik.length) {
            return const SizedBox.shrink();
          }
          final kini = i == titik.length - 1;
          return SideTitleWidget(
            meta: meta,
            space: 8,
            child: Text(
              labelTitik(titik[i], periode),
              style: _gayaSumbu.copyWith(
                color: kini ? AppColors.ink : AppColors.muted,
                fontWeight: kini ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          );
        },
      ),
    ),
  );
}

TextSpan _keteranganTooltip(TitikTren titik, PeriodeTren periode) => TextSpan(
  text: '\n${labelTitikLengkap(titik, periode)}',
  style: const TextStyle(
    color: Color(0xCCFFFFFF),
    fontSize: 11,
    fontWeight: FontWeight.w500,
  ),
);

const _gayaTooltip = TextStyle(
  color: Colors.white,
  fontSize: 12.5,
  fontWeight: FontWeight.w800,
  height: 1.4,
);

class _GrafikGaris extends StatelessWidget {
  const _GrafikGaris({super.key, required this.titik, required this.periode});

  final List<TitikTren> titik;
  final PeriodeTren periode;

  @override
  Widget build(BuildContext context) {
    final terakhir = titik.length - 1;
    final skala = skalaRapi(titik.map((t) => t.pendapatan).fold(0, math.max));

    FlDotCirclePainter titikBulat(double radius) => FlDotCirclePainter(
      radius: radius,
      color: _warnaSeri,
      strokeWidth: 2,
      strokeColor: Colors.white,
    );

    return LineChart(
      duration: const Duration(milliseconds: 350),
      LineChartData(
        // Sedikit ruang di kiri & kanan: titik ujung & labelnya tidak
        // menempel ke tepi.
        minX: -0.35,
        maxX: terakhir + 0.35,
        minY: 0,
        maxY: skala.maks,
        gridData: _grid(skala.interval),
        borderData: FlBorderData(show: false),
        titlesData: _judulSumbu(
          titik: titik,
          periode: periode,
          interval: skala.interval,
          lebarKiri: 44,
          labelKiri: angkaRingkas,
        ),
        lineTouchData: LineTouchData(
          getTouchedSpotIndicator: (bar, indeks) => [
            for (final _ in indeks)
              TouchedSpotIndicatorData(
                const FlLine(color: AppColors.greyLight, strokeWidth: 1),
                FlDotData(getDotPainter: (_, _, _, _) => titikBulat(5)),
              ),
          ],
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.ink,
            tooltipBorderRadius: BorderRadius.circular(10),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 7,
            ),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  IndonesianCurrencyFormatter.format(
                    titik[s.x.toInt()].pendapatan,
                  ),
                  _gayaTooltip,
                  children: [_keteranganTooltip(titik[s.x.toInt()], periode)],
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (var i = 0; i < titik.length; i++)
                FlSpot(i.toDouble(), titik[i].pendapatan),
            ],
            isCurved: true,
            curveSmoothness: 0.28,
            preventCurveOverShooting: true,
            color: _warnaSeri,
            barWidth: 2,
            isStrokeCapRound: true,
            isStrokeJoinRound: true,
            // Hanya titik terakhir (periode berjalan) yang diberi penanda.
            dotData: FlDotData(
              checkToShowDot: (spot, _) => spot.x == terakhir,
              getDotPainter: (_, _, _, _) => titikBulat(4),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _warnaSeri.withValues(alpha: 0.16),
                  _warnaSeri.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GrafikBatang extends StatelessWidget {
  const _GrafikBatang({super.key, required this.titik, required this.periode});

  final List<TitikTren> titik;
  final PeriodeTren periode;

  @override
  Widget build(BuildContext context) {
    final skala = skalaRapi(
      titik.map((t) => t.pesanan.toDouble()).fold(0, math.max),
      bulat: true,
    );

    return LayoutBuilder(
      builder: (context, box) {
        // Batang maksimal 24 px; sisa slot menjadi ruang napas.
        final slot = (box.maxWidth - 32) / titik.length;
        final lebar = math.min(24.0, slot * 0.55);

        return BarChart(
          duration: const Duration(milliseconds: 350),
          BarChartData(
            alignment: BarChartAlignment.spaceAround,
            minY: 0,
            maxY: skala.maks,
            gridData: _grid(skala.interval),
            borderData: FlBorderData(show: false),
            titlesData: _judulSumbu(
              titik: titik,
              periode: periode,
              interval: skala.interval,
              lebarKiri: 30,
              labelKiri: (v) => v.toInt().toString(),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => AppColors.ink,
                tooltipBorderRadius: BorderRadius.circular(10),
                tooltipPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItem: (grup, i, _, _) => BarTooltipItem(
                  tr(
                    '${titik[i].pesanan} pesanan',
                    '${titik[i].pesanan} orders',
                  ),
                  _gayaTooltip,
                  children: [_keteranganTooltip(titik[i], periode)],
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < titik.length; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: titik[i].pesanan.toDouble(),
                      color: _warnaSeri,
                      width: lebar,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
// PERLU DIPROSES
// ============================================================

/// Kartu tindakan: jumlah yang menunggu + ringkasan, ketuk untuk
/// membuka halaman kelola yang sudah tersaring.
class KartuTindakan extends StatelessWidget {
  const KartuTindakan({
    super.key,
    required this.ikon,
    required this.gradien,
    required this.judul,
    required this.keterangan,
    required this.jumlah,
    required this.onTap,
  });

  final IconData ikon;
  final List<Color> gradien;
  final String judul;
  final String keterangan;
  final int jumlah;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ada = jumlah > 0;

    return KartuDashboard(
      onTap: onTap,
      warnaGaris: ada ? AppColors.orange.withValues(alpha: 0.35) : null,
      padding: const EdgeInsets.fromLTRB(16, 15, 10, 15),
      child: Row(
        children: [
          IkonGradien(ikon, gradien: ada ? gradien : GradienDashboard.redup),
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
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  keterangan,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (ada) _LencanaAntre(jumlah) else const _LencanaBeres(),
          const Icon(
            Icons.chevron_right_rounded,
            size: 22,
            color: AppColors.muted,
          ),
        ],
      ),
    );
  }
}

class _LencanaAntre extends StatelessWidget {
  const _LencanaAntre(this.jumlah);

  final int jumlah;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 28),
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.orangeDeep,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        jumlah > 99 ? '99+' : '$jumlah',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Tidak ada yang menunggu: ikon + teks, bukan warna saja.
class _LencanaBeres extends StatelessWidget {
  const _LencanaBeres();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 4),
      decoration: BoxDecoration(
        color: _hijau.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_rounded, size: 14, color: _hijau),
          const SizedBox(width: 4),
          Text(
            tr('Beres', 'All done'),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _hijau,
            ),
          ),
        ],
      ),
    );
  }
}

/// Daftar di ponsel; berjajar (tinggi sama) di layar >= 640 px.
class DaftarTindakan extends StatelessWidget {
  const DaftarTindakan({super.key, required this.tindakan});

  final List<Widget> tindakan;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 640) {
          return Column(
            children: [
              for (final (i, kartu) in tindakan.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                kartu,
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, kartu) in tindakan.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: kartu),
              ],
            ],
          ),
        );
      },
    );
  }
}
