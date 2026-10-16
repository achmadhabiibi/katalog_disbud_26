import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/katalog_card.dart';
import 'package:katalog_disbud/widgets/terjual_teks.dart';

void main() {
  test('jumlah terjual: di bawah 100 tampil apa adanya', () {
    expect(TerjualTeks.singkat(0), '0');
    expect(TerjualTeks.singkat(24), '24');
    expect(TerjualTeks.singkat(99), '99');
  });

  test('jumlah terjual besar dibulatkan ke bawah ala Tokopedia', () {
    expect(TerjualTeks.singkat(100), '100+');
    expect(TerjualTeks.singkat(250), '200+');
    expect(TerjualTeks.singkat(999), '900+');
    expect(TerjualTeks.singkat(1000), '1rb+');
    expect(TerjualTeks.singkat(12500), '12rb+');
    expect(TerjualTeks.singkat(12500, inggris: true), '12k+');
  });

  test('angka ringkas kartu katalog: 1,2rb dibulatkan ke bawah', () {
    expect(TerjualTeks.ringkas(12), '12');
    expect(TerjualTeks.ringkas(999), '999');
    expect(TerjualTeks.ringkas(1000), '1rb');
    expect(TerjualTeks.ringkas(1250), '1,2rb');
    expect(TerjualTeks.ringkas(1299), '1,2rb');
    expect(TerjualTeks.ringkas(12500), '12,5rb');
    expect(TerjualTeks.ringkas(125900), '125rb');
    expect(TerjualTeks.ringkas(1250000), '1,2jt');
    expect(TerjualTeks.ringkas(1250, inggris: true), '1.2k');
  });

  group('baris info kartu katalog', () {
    // Bintang kini ikon (WidgetSpan): teks diambil tanpa placeholder.
    Future<String> baris(
      WidgetTester tester, {
      double rating = 0,
      int ulasan = 0,
      int? terjual,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: BarisUlasanKatalog(
              rating: rating,
              jumlahUlasan: ulasan,
              terjual: terjual,
            ),
          ),
        ),
      );
      return tester
          .widget<Text>(find.byType(Text))
          .textSpan!
          .toPlainText(includePlaceholders: false);
    }

    testWidgets('ada ulasan & terjual: ★ rating | ulasan · terjual', (
      tester,
    ) async {
      expect(
        await baris(tester, rating: 4.7, ulasan: 8, terjual: 12),
        '4.7 | 8 ulasan · 12 terjual',
      );
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
      expect(
        await baris(tester, rating: 5, ulasan: 30, terjual: 1250),
        '5.0 | 30 ulasan · 1,2rb terjual',
      );
    });

    testWidgets('belum ada ulasan: tanpa bintang', (tester) async {
      expect(await baris(tester, terjual: 15), 'Belum ada ulasan · 15 terjual');
      expect(find.byIcon(Icons.star_rounded), findsNothing);
    });

    testWidgets('belum terjual: jumlah ulasan / belum ada ulasan', (
      tester,
    ) async {
      expect(
        await baris(tester, rating: 4.5, ulasan: 3, terjual: 0),
        '4.5 | 3 ulasan · 0 terjual',
      );
      // Angka belum dimuat: tanpa bagian terjual.
      expect(await baris(tester), 'Belum ada ulasan');
    });

    testWidgets('dengan id: angka daftar dipakai selama peta belum dimuat', (
      tester,
    ) async {
      // Supabase tidak diinisialisasi: realtime gagal dimulai dengan aman.
      await tester.pumpWidget(
        const MaterialApp(
          home: Material(
            child: BarisUlasanKatalog(
              rating: 0,
              jumlahUlasan: 0,
              idPenyedia: 'sanggar-1',
              terjual: 7,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Belum ada ulasan · 7 terjual'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
