import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/katalog_hero_carousel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dummyKoleksi = <KoleksiFoto>[
    (judul: 'Utama', urls: ['https://example.com/utama.jpg']),
    (judul: 'Grup Tari', urls: ['https://example.com/grup.jpg']),
    (judul: 'Ketua Sanggar', urls: ['https://example.com/ketua.jpg']),
    (
      judul: 'Aktivitas',
      urls: [
        'https://example.com/act1.jpg',
        'https://example.com/act2.jpg',
      ],
    ),
  ];

  final dummySemua = <String>[
    'https://example.com/utama.jpg',
    'https://example.com/grup.jpg',
    'https://example.com/ketua.jpg',
    'https://example.com/act1.jpg',
    'https://example.com/act2.jpg',
  ];

  final dummyCaptions = <String, String>{
    'https://example.com/utama.jpg': 'Foto profil utama Sanggar Gandrung',
    'https://example.com/grup.jpg': 'Grup penari dan pengisi pentas',
    'https://example.com/ketua.jpg': 'Ketua / Pimpinan Sanggar: Budi Santoso',
    'https://example.com/act1.jpg': 'Latihan rutin mingguan',
    'https://example.com/act2.jpg': 'Gladi resik pementasan festival',
  };

  Widget buildTestWidget({
    List<KoleksiFoto>? koleksi,
    List<String>? semua,
    Map<String, String>? captions,
    void Function(List<String>, int)? onBukaGaleri,
    ValueChanged<String>? onTakeDown,
    bool isAdmin = false,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: KatalogHeroCarousel(
            koleksi: koleksi ?? dummyKoleksi,
            semuaFoto: semua ?? dummySemua,
            captions: captions ?? dummyCaptions,
            isAdmin: isAdmin,
            onBukaGaleri: onBukaGaleri ?? (_, _) {},
            onTakeDownFoto: onTakeDown,
          ),
        ),
      ),
    );
  }

  group('KatalogHeroCarousel Tests', () {
    testWidgets('menampilkan foto pertama, chip aktif, tanpa kartu caption', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Page counter 1/5
      expect(find.text('1/5'), findsOneWidget);

      // Chips displayed
      expect(find.text('Utama (1)'), findsOneWidget);
      expect(find.text('Grup Tari (1)'), findsOneWidget);
      expect(find.text('Ketua Sanggar (1)'), findsOneWidget);
      expect(find.text('Aktivitas (2)'), findsOneWidget);

      // Caption card should not be displayed
      expect(find.text('Foto profil utama Sanggar Gandrung'), findsNothing);
    });

    testWidgets('mengetuk chip menggeser foto tanpa menampilkan caption', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tap on "Ketua Sanggar" chip
      await tester.tap(find.text('Ketua Sanggar (1)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Counter should be 3/5 (index 2)
      expect(find.text('3/5'), findsOneWidget);

      // Caption should not be displayed
      expect(
        find.text('Ketua / Pimpinan Sanggar: Budi Santoso'),
        findsNothing,
      );
    });

    testWidgets('menggeser PageView memperbarui counter tanpa caption', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Drag left to swipe to photo 2 (Grup Tari)
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Counter should be 2/5
      expect(find.text('2/5'), findsOneWidget);

      // Caption should not be displayed
      expect(find.text('Grup penari dan pengisi pentas'), findsNothing);
    });

    testWidgets('membuka galeri saat foto diketuk', (tester) async {
      int? tappedIndex;
      await tester.pumpWidget(
        buildTestWidget(
          onBukaGaleri: (photos, idx) {
            tappedIndex = idx;
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tap on the PageView area
      await tester.tap(find.byType(PageView));
      await tester.pump();

      expect(tappedIndex, 0);
    });
  });
}
