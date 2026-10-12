import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:katalog_disbud/utils/tren_dashboard.dart';
import 'package:katalog_disbud/widgets/dashboard_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  // Senin, 12 Oktober 2026.
  final kini = DateTime(2026, 10, 12, 10);

  group('susunTren', () {
    test('mingguan: 8 minggu Senin-Minggu, terakhir minggu berjalan', () {
      final titik = susunTren(const [], PeriodeTren.mingguan, sekarang: kini);

      expect(titik, hasLength(8));
      expect(titik.last.awal, DateTime(2026, 10, 12));
      expect(titik.last.akhir, DateTime(2026, 10, 19));
      expect(titik.first.awal, DateTime(2026, 8, 24));
      expect(titik.every((t) => t.awal.weekday == DateTime.monday), isTrue);
    });

    test('bulanan: 6 bulan kalender melewati batas tahun', () {
      final titik = susunTren(
        const [],
        PeriodeTren.bulanan,
        sekarang: DateTime(2026, 2, 3),
      );

      expect(titik.map((t) => t.awal), [
        DateTime(2025, 9),
        DateTime(2025, 10),
        DateTime(2025, 11),
        DateTime(2025, 12),
        DateTime(2026, 1),
        DateTime(2026, 2),
      ]);
    });

    test('pesanan dihitung semua, pendapatan hanya yang masuk hitungan', () {
      final titik = susunTren(
        [
          (waktu: DateTime(2026, 10, 12, 8), pendapatan: 500000),
          (waktu: DateTime(2026, 10, 18, 23, 59), pendapatan: 0),
          (waktu: DateTime(2026, 10, 11, 23, 59), pendapatan: 250000),
          // Di luar rentang: diabaikan.
          (waktu: DateTime(2026, 10, 19), pendapatan: 999),
          (waktu: DateTime(2026, 1, 1), pendapatan: 999),
        ],
        PeriodeTren.mingguan,
        sekarang: kini,
      );

      expect(titik.last.pesanan, 2);
      expect(titik.last.pendapatan, 500000);
      expect(titik[6].pesanan, 1);
      expect(titik[6].pendapatan, 250000);
      expect(titik.fold<int>(0, (s, t) => s + t.pesanan), 3);
    });

    test('awalData mencakup kedua periode', () {
      expect(PeriodeTren.awalData(kini), DateTime(2026, 5));
    });
  });

  group('label & skala', () {
    test('label titik', () {
      final minggu = susunTren(const [], PeriodeTren.mingguan, sekarang: kini);
      expect(labelTitik(minggu.last, PeriodeTren.mingguan), '12/10');
      expect(
        labelTitikLengkap(minggu.last, PeriodeTren.mingguan),
        '12 - 18 Okt',
      );
      // Minggu yang melewati pergantian bulan.
      expect(
        labelTitikLengkap(minggu[1], PeriodeTren.mingguan),
        '31 Agu - 6 Sep',
      );

      final bulan = susunTren(const [], PeriodeTren.bulanan, sekarang: kini);
      expect(labelTitik(bulan.last, PeriodeTren.bulanan), 'Okt');
      expect(
        labelTitikLengkap(bulan.last, PeriodeTren.bulanan),
        'Oktober 2026',
      );
    });

    test('angkaRingkas', () {
      expect(angkaRingkas(0), '0');
      expect(angkaRingkas(750000), '750 rb');
      expect(angkaRingkas(12500000), '12,5 jt');
      expect(angkaRingkas(2000000000), '2 M');
    });

    test('skalaRapi memberi ruang di atas nilai tertinggi', () {
      final rupiah = skalaRapi(12500000);
      expect(rupiah.interval, 5000000);
      expect(rupiah.maks, 15000000);

      final jumlah = skalaRapi(3, bulat: true);
      expect(jumlah.interval, 1);
      expect(jumlah.maks, 4);

      expect(skalaRapi(0, bulat: true), (maks: 4.0, interval: 1.0));
    });
  });

  group('komponen dashboard', () {
    Widget halaman({
      required List<TransaksiTren> transaksi,
      VoidCallback? onTindakan,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const HeroDashboard(
                label: 'Panel Administrator',
                judul: 'Selamat datang',
                subjudul: 'administrator.disbud@jakarta.go.id',
                lencana: ChipHero('Sistem Aktif'),
                bawah: StripHero(
                  ikon: Icons.auto_awesome_mosaic_rounded,
                  teks: 'Katalog: 24 sanggar · 18 pemusik terdaftar',
                ),
              ),
              const JudulBagianDashboard(
                'Ringkasan Kinerja',
                keterangan: 'Diperbarui otomatis setiap ada pesanan',
              ),
              GridKpi(
                kartu: [
                  const KartuKpi(
                    ikon: Icons.account_balance_wallet_rounded,
                    gradien: GradienDashboard.emas,
                    label: 'Total Pendapatan',
                    nilai: 'Rp 1.250.000.000',
                    keterangan: 'Pembayaran terkonfirmasi',
                  ),
                  const KartuKpi(
                    ikon: Icons.receipt_long_rounded,
                    gradien: GradienDashboard.jingga,
                    label: 'Pesanan Masuk Hari Ini',
                    nilai: '12',
                    keterangan: 'Semua sanggar & pemusik',
                    lencana: LencanaLive(aktif: true),
                  ),
                  const KartuKpi(
                    ikon: Icons.theater_comedy_rounded,
                    gradien: GradienDashboard.terakota,
                    label: 'Pentas / Jasa Selesai',
                    nilai: '48',
                  ),
                  KartuKpi(
                    ikon: Icons.groups_rounded,
                    gradien: GradienDashboard.sage,
                    label: 'Total Pelanggan',
                    nilai: '230',
                    onTap: () {},
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GrafikTren(transaksi: transaksi),
              const SizedBox(height: 16),
              DaftarTindakan(
                tindakan: [
                  KartuTindakan(
                    ikon: Icons.fact_check_rounded,
                    gradien: GradienDashboard.jingga,
                    judul: 'Verifikasi Pembayaran',
                    keterangan: 'Cek bukti transfer, lalu konfirmasi',
                    jumlah: 3,
                    onTap: onTindakan ?? () {},
                  ),
                  KartuTindakan(
                    ikon: Icons.event_available_rounded,
                    gradien: GradienDashboard.terakota,
                    judul: 'Konfirmasi Jadwal Pentas',
                    keterangan: 'Tidak ada pentas dalam 7 hari ke depan',
                    jumlah: 0,
                    onTap: () {},
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final contoh = [
      for (var i = 0; i < 40; i++)
        (
          waktu: DateTime.now().subtract(Duration(days: i * 4)),
          pendapatan: i.isEven ? 1500000 + i * 100000 : 0,
        ),
    ];

    for (final lebar in [320.0, 412.0, 1024.0]) {
      testWidgets('tanpa overflow selebar ${lebar.toInt()} px', (tester) async {
        tester.view.physicalSize = Size(lebar, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(halaman(transaksi: contoh));
        await tester.pump(const Duration(milliseconds: 400));

        // Ganti periode & metrik: tiap kombinasi tetap tergambar.
        await tester.tap(find.text('Mingguan'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Pesanan'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('8 minggu terakhir'), findsOneWidget);

        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('kartu tindakan bisa diketuk; nol tampil "Beres"', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var diketuk = 0;
      await tester.pumpWidget(
        halaman(transaksi: const [], onTindakan: () => diketuk++),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Belum ada transaksi pada periode ini'), findsOneWidget);
      expect(find.text('Beres'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      await tester.ensureVisible(find.text('Verifikasi Pembayaran'));
      await tester.tap(find.text('Verifikasi Pembayaran'));
      expect(diketuk, 1);
    });
  });
}
