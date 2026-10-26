import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/kartu_feed.dart';
import 'package:katalog_disbud/widgets/katalog_card.dart';
import 'package:katalog_disbud/widgets/sliver_masonry.dart';

const _rasio = [4 / 5, 1.0, 3 / 4];

const _isiPanjang = IsiKatalog(
  fotoUrl: '',
  judul:
      'Sanggar Tari Betawi Lenggang Jakarta Nusantara Gemilang Abadi Sentosa',
  deskripsi: 'Tari tradisional, gambang kromong, dan lenong untuk acara',
  harga: 'Rp 1.000.000 - Rp 20.000.000 / paket',
  rating: 4.8,
  jumlahUlasan: 1234,
  lokasi: 'Kecamatan Kebayoran Baru, Jakarta Selatan',
  labelFoto: 'Grade A',
  terjual: 98765,
);

Widget _aplikasi(Size layar, Widget sliver, {double skalaTeks = 1}) {
  return MediaQuery(
    data: MediaQueryData(
      size: layar,
      textScaler: TextScaler.linear(skalaTeks),
    ),
    child: MaterialApp(
      home: Scaffold(body: CustomScrollView(slivers: [sliver])),
    ),
  );
}

Future<void> _aturLayar(WidgetTester tester, Size ukuran) async {
  tester.view.physicalSize = ukuran;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('bagiKolom: tiap item ke kolom terpendek, seri ke kiri', () {
    final kolom = SliverMasonry.bagiKolom(
      itemCount: 5,
      kolom: 2,
      tinggi: (i) => const <double>[300, 200, 100, 100, 50][i],
    );
    // 0 -> kiri (300); 1 -> kanan (200); 2 -> kanan (300);
    // 3 -> seri 300/300 -> kiri (400); 4 -> kanan (350).
    expect(kolom, [
      [0, 3],
      [1, 2, 4],
    ]);
  });

  test('jumlah kolom mengikuti lebar', () {
    expect(SliverMasonry.kolomBawaan(360), 2);
    expect(SliverMasonry.kolomBawaan(679), 2);
    expect(SliverMasonry.kolomBawaan(800), 3);
    expect(SliverMasonry.kolomBawaan(1200), 4);
  });

  for (final (lebar, kolom) in [(390.0, 2), (800.0, 3), (1200.0, 4)]) {
    testWidgets('$kolom kolom sama lebar di layar $lebar dp', (tester) async {
      await _aturLayar(tester, Size(lebar, 900));
      await tester.pumpWidget(
        _aplikasi(
          Size(lebar, 900),
          SliverMasonry(
            itemCount: 12,
            perkiraanTinggi: (i, w) => w,
            itemBuilder: (_, i) => SizedBox(key: ValueKey(i), height: 100),
          ),
        ),
      );
      final harapan = (lebar - 2 * 16 - (kolom - 1) * 12) / kolom;
      final kiri = <double>{};
      for (var i = 0; i < kolom; i++) {
        final kotak = tester.getRect(find.byKey(ValueKey(i)));
        expect(kotak.width, moreOrLessEquals(harapan, epsilon: 0.01));
        kiri.add(kotak.left);
      }
      // Item pertama tiap kolom mengisi kolom berbeda, mulai dari tepi 16.
      expect(kiri.length, kolom);
      expect(kiri.reduce((a, b) => a < b ? a : b), 16);
    });
  }

  testWidgets('dibangun malas: 100 item, hanya yang terlihat', (
    tester,
  ) async {
    await _aturLayar(tester, const Size(390, 800));
    var dibangun = 0;
    await tester.pumpWidget(
      _aplikasi(
        const Size(390, 800),
        SliverMasonry(
          itemCount: 100,
          perkiraanTinggi: (i, w) => 250,
          itemBuilder: (_, i) {
            dibangun++;
            return const SizedBox(height: 250);
          },
        ),
      ),
    );
    expect(dibangun, lessThan(20));
  });

  for (final skala in [1.0, 1.3]) {
    testWidgets('KartuFeed teks panjang tanpa overflow (skala $skala)', (
      tester,
    ) async {
      await _aturLayar(tester, const Size(360, 2000));
      await tester.pumpWidget(
        _aplikasi(
          const Size(360, 2000),
          SliverMasonry(
            itemCount: 6,
            perkiraanTinggi: (i, w) => w / _rasio[i % 3] + 150,
            itemBuilder: (_, i) => KartuFeed(
              isi: _isiPanjang,
              labelJenis: 'Sanggar',
              rasioFoto: _rasio[i % 3],
              onTap: () {},
            ),
          ),
          skalaTeks: skala,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(KartuFeed), findsWidgets);
      expect(find.text('Grade A'), findsWidgets);
    });
  }

  testWidgets('KatalogCard menampilkan aksi jelajah dan tetap bisa diketuk', (
    tester,
  ) async {
    await _aturLayar(tester, const Size(390, 900));
    var diketuk = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 180,
              child: KatalogCard.dariIsi(_isiPanjang, onTap: () => diketuk++),
            ),
          ),
        ),
      ),
    );

    final indikator = find.byType(IndikatorJelajahKatalog);
    expect(indikator, findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(tester.getSize(indikator), const Size(32, 32));
    final kartuRect = tester.getRect(find.byType(KatalogCard));
    final indikatorRect = tester.getRect(indikator);
    expect(indikatorRect.top, kartuRect.top + 8);
    expect(indikatorRect.right, kartuRect.right - 8);
    final badgeRect = tester.getRect(find.text('Grade A'));
    expect(badgeRect.top, kartuRect.top + 11);
    expect(badgeRect.left, kartuRect.left + 16);
    await tester.tap(indikator);
    expect(diketuk, 1);
  });

  testWidgets('kerangka memuat beranimasi lalu bersih', (tester) async {
    await _aturLayar(tester, const Size(390, 900));
    await tester.pumpWidget(
      _aplikasi(
        const Size(390, 900),
        SliverMasonry(
          itemCount: 4,
          perkiraanTinggi: (i, w) => w + 80,
          itemBuilder: (_, i) => const KartuFeedKerangka(),
        ),
      ),
    );
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(tester.hasRunningAnimations, isFalse);
  });
}
