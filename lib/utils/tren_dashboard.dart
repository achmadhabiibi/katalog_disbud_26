import 'dart:math' as math;

import 'package:intl/intl.dart';
import '../l10n/localized_text.dart';

// ============================================================
// TREN DASHBOARD (pendapatan & pesanan per minggu / bulan)
// ============================================================
//
// Dipakai grafik tren di dashboard Admin Pusat dan pengelola
// sanggar. Satu transaksi = satu pesanan: kapan dibuat, dan berapa
// yang masuk hitungan pendapatan (0 bila belum dibayar / ditolak).
// Pesanan tetap terhitung di grafik "Pesanan" walau pendapatannya 0.
//
//   Mingguan  8 minggu terakhir, Senin - Minggu
//   Bulanan   6 bulan terakhir, bulan kalender
//
// Titik terakhir selalu periode yang sedang berjalan.
// ============================================================

typedef TransaksiTren = ({DateTime waktu, num pendapatan});

enum PeriodeTren {
  mingguan('Mingguan', 'Weekly', '8 minggu terakhir', 'last 8 weeks', 8),
  bulanan('Bulanan', 'Monthly', '6 bulan terakhir', 'last 6 months', 6);

  const PeriodeTren(
    this._labelId,
    this._labelEn,
    this._rentangId,
    this._rentangEn,
    this.jumlahTitik,
  );

  final String _labelId, _labelEn, _rentangId, _rentangEn;

  String get label => tr(_labelId, _labelEn);
  String get rentang => tr(_rentangId, _rentangEn);
  final int jumlahTitik;

  /// Awal periode ke-[i] (0 = paling lama) yang berakhir di [sekarang].
  DateTime _awal(int i, DateTime sekarang) {
    final mundur = jumlahTitik - 1 - i;
    return switch (this) {
      // DateTime(y, m, d - n) aman melewati batas bulan & tahun.
      PeriodeTren.mingguan => DateTime(
        sekarang.year,
        sekarang.month,
        sekarang.day - (sekarang.weekday - DateTime.monday) - 7 * mundur,
      ),
      PeriodeTren.bulanan => DateTime(sekarang.year, sekarang.month - mundur),
    };
  }

  DateTime _akhir(DateTime awal) => switch (this) {
    PeriodeTren.mingguan => DateTime(awal.year, awal.month, awal.day + 7),
    PeriodeTren.bulanan => DateTime(awal.year, awal.month + 1),
  };

  /// Waktu paling awal yang perlu dimuat agar kedua periode terisi.
  static DateTime awalData([DateTime? sekarang]) {
    final kini = sekarang ?? DateTime.now();
    return values.map((p) => p._awal(0, kini)).reduce((a, b) {
      return a.isBefore(b) ? a : b;
    });
  }
}

class TitikTren {
  const TitikTren({
    required this.awal,
    required this.akhir,
    required this.pendapatan,
    required this.pesanan,
  });

  /// Inklusif.
  final DateTime awal;

  /// Eksklusif (awal periode berikutnya).
  final DateTime akhir;

  final double pendapatan;
  final int pesanan;
}

List<TitikTren> susunTren(
  Iterable<TransaksiTren> transaksi,
  PeriodeTren periode, {
  DateTime? sekarang,
}) {
  final kini = sekarang ?? DateTime.now();
  final awal = [
    for (var i = 0; i < periode.jumlahTitik; i++) periode._awal(i, kini),
  ];
  final akhir = [for (final a in awal) periode._akhir(a)];
  final pendapatan = List<double>.filled(awal.length, 0);
  final pesanan = List<int>.filled(awal.length, 0);

  for (final t in transaksi) {
    if (t.waktu.isBefore(awal.first) || !t.waktu.isBefore(akhir.last)) {
      continue;
    }
    for (var i = awal.length - 1; i >= 0; i--) {
      if (!t.waktu.isBefore(awal[i])) {
        pendapatan[i] += t.pendapatan;
        pesanan[i]++;
        break;
      }
    }
  }

  return [
    for (var i = 0; i < awal.length; i++)
      TitikTren(
        awal: awal[i],
        akhir: akhir[i],
        pendapatan: pendapatan[i],
        pesanan: pesanan[i],
      ),
  ];
}

/// Label sumbu-x: "14/9" (mingguan) atau "Sep" (bulanan).
String labelTitik(TitikTren titik, PeriodeTren periode) => switch (periode) {
  PeriodeTren.mingguan => '${titik.awal.day}/${titik.awal.month}',
  PeriodeTren.bulanan => DateFormat('MMM', lokalTanggal).format(titik.awal),
};

/// Label tooltip: "14 - 20 Sep" (mingguan) atau "September 2026".
String labelTitikLengkap(TitikTren titik, PeriodeTren periode) {
  if (periode == PeriodeTren.bulanan) {
    return DateFormat('MMMM y', lokalTanggal).format(titik.awal);
  }
  final terakhir = titik.akhir.subtract(const Duration(days: 1));
  final bulan = DateFormat('MMM', lokalTanggal);
  return titik.awal.month == terakhir.month
      ? '${titik.awal.day} - ${terakhir.day} ${bulan.format(terakhir)}'
      : '${titik.awal.day} ${bulan.format(titik.awal)} - '
            '${terakhir.day} ${bulan.format(terakhir)}';
}

/// Angka ringkas untuk sumbu: 12500000 -> "12,5 jt", 750000 -> "750 rb".
String angkaRingkas(num nilai) {
  final format = NumberFormat('#,##0.#', 'id_ID');
  final mutlak = nilai.abs();
  if (mutlak >= 1e9) return '${format.format(nilai / 1e9)} M';
  if (mutlak >= 1e6) {
    return tr(
      '${format.format(nilai / 1e6)} jt',
      '${format.format(nilai / 1e6)}M',
    );
  }
  if (mutlak >= 1e3) {
    return tr(
      '${format.format(nilai / 1e3)} rb',
      '${format.format(nilai / 1e3)}K',
    );
  }
  return format.format(nilai);
}

/// Skala sumbu-y yang rapi (kelipatan 1 / 2 / 2,5 / 5 x 10^n) dengan
/// ruang sekitar 10% di atas nilai tertinggi. [bulat]: jarak garis
/// minimal 1 (untuk jumlah pesanan).
({double maks, double interval}) skalaRapi(
  double nilaiMaks, {
  int garis = 4,
  bool bulat = false,
}) {
  if (nilaiMaks <= 0) {
    return bulat
        ? (maks: 4.0, interval: 1.0)
        : (maks: 1000000.0, interval: 250000.0);
  }

  final target = nilaiMaks * 1.1;
  final kasar = target / garis;
  final pangkat = math.pow(10, (math.log(kasar) / math.ln10).floor());
  final normal = kasar / pangkat;
  final langkah = normal <= 1
      ? 1.0
      : normal <= 2
      ? 2.0
      : normal <= 2.5
      ? 2.5
      : normal <= 5
      ? 5.0
      : 10.0;

  var interval = langkah * pangkat;
  if (bulat) interval = math.max(1, interval.ceilToDouble());
  return (maks: interval * (target / interval).ceil(), interval: interval);
}
