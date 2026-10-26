import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/screens/home_screen.dart';

void main() {
  testWidgets(
    'Jelajahi menampilkan kategori dan tidak overflow di layar kecil',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: JelajahiMenu(
                onSanggar: () {},
                onPemusik: () {},
                onKomunitas: () {},
                onBooking: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Jelajahi'), findsOneWidget);
      expect(
        find.text('Temukan berbagai seni dan budaya Jakarta'),
        findsOneWidget,
      );
      for (final label in ['Studios', 'Musicians', 'Community', 'Bookings']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tombol Jelajahi memanggil aksi kategori masing-masing', (
    tester,
  ) async {
    final aksi = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JelajahiMenu(
            onSanggar: () => aksi.add('Sanggar'),
            onPemusik: () => aksi.add('Pemusik'),
            onKomunitas: () => aksi.add('Komunitas'),
            onBooking: () => aksi.add('Booking'),
          ),
        ),
      ),
    );

    for (final label in ['Studios', 'Musicians', 'Community', 'Bookings']) {
      await tester.tap(find.text(label));
    }

    expect(aksi, ['Sanggar', 'Pemusik', 'Komunitas', 'Booking']);
  });
}
