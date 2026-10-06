import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/daftar_fasilitas.dart';

// Layar ponsel sempit (320 x 640 dp) dengan padding halaman detail (16).
Future<void> _pasang(WidgetTester tester, List<String> items) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: DaftarFasilitas(items: items, warna: Colors.orange),
        ),
      ),
    ),
  );
}

void main() {
  const panjang =
      'Pelatihan Tari Tradisional Betawi untuk Anak, Remaja, dan Dewasa '
      'termasuk Kostum Lengkap, Rias Wajah, dan Pendampingan Pentas Besar';

  testWidgets('nama layanan sangat panjang tidak overflow di layar 320 dp', (
    tester,
  ) async {
    await _pasang(tester, [panjang, 'Sewa Kostum']);

    expect(tester.takeException(), isNull);
    final chip = tester.getRect(find.textContaining('Pelatihan Tari'));
    expect(chip.right, lessThanOrEqualTo(320 - 16));
    expect(find.textContaining('Lihat Selengkapnya'), findsNothing);
  });

  testWidgets('lebih dari 4: tampil 4, tombol membuka & menutup sisanya', (
    tester,
  ) async {
    final items = [for (var i = 1; i <= 7; i++) 'Fasilitas $i', panjang];
    await _pasang(tester, items);

    expect(find.text('Fasilitas 4'), findsOneWidget);
    expect(find.text('Fasilitas 5'), findsNothing);
    expect(
      find.text('Lihat Selengkapnya (+4 fasilitas lainnya)'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);

    await tester.tap(find.textContaining('Lihat Selengkapnya'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Fasilitas 7'), findsOneWidget);
    expect(find.textContaining('Pelatihan Tari'), findsOneWidget);

    await tester.tap(find.text('Sembunyikan'));
    await tester.pumpAndSettle();
    expect(find.text('Fasilitas 5'), findsNothing);
  });
}
