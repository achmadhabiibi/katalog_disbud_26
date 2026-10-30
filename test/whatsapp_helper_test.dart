import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/screens/detail_sanggar_widgets/sanggar_kontak_section.dart';
import 'package:katalog_disbud/services/whatsapp_helper.dart';

void main() {
  group('WhatsAppHelper Unit Tests', () {
    test('sanitize converts leading 0 to 62 and strips non-digits', () {
      expect(WhatsAppHelper.sanitize('0811154457'), '62811154457');
      expect(WhatsAppHelper.sanitize('+62 811-1544-57'), '62811154457');
      expect(WhatsAppHelper.sanitize('62811154457'), '62811154457');
      expect(WhatsAppHelper.sanitize('0889-0591-8253'), '6288905918253');
    });

    test('parseNumbers correctly splits combined string with slash', () {
      final result =
          WhatsAppHelper.parseNumbers('0811154457 / 088905918253');
      expect(result.primary, '62811154457');
      expect(result.secondary, '6288905918253');
    });

    test('parseNumbers handles single number without secondary', () {
      final result = WhatsAppHelper.parseNumbers('0811154457');
      expect(result.primary, '62811154457');
      expect(result.secondary, isNull);
    });

    test('parseNumbers handles secondary parameter separately', () {
      final result =
          WhatsAppHelper.parseNumbers('0811154457', '088905918253');
      expect(result.primary, '62811154457');
      expect(result.secondary, '6288905918253');
    });

    test('parseRawNumbers splits input without sanitization for form editing',
        () {
      final result =
          WhatsAppHelper.parseRawNumbers('0811154457 / 088905918253');
      expect(result.primary, '0811154457');
      expect(result.secondary, '088905918253');
    });
  });

  group('SanggarKontakSection Widget Tests', () {
    testWidgets(
        'renders both Primary and Secondary WA buttons when slash separated',
        (tester) async {
      String? tappedNumber;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SanggarKontakSection(
              sanggar: const {
                'nomor_pic': '0811154457 / 088905918253',
              },
              namaSanggar: 'Sanggar Tari Betawi',
              alamatSanggar: 'Jl. Merdeka No. 10',
              onWhatsApp: ([number]) {
                tappedNumber = number;
              },
            ),
          ),
        ),
      );

      // Verify buttons exist
      final primaryFinder = find.byKey(const ValueKey('btn_primary_wa'));
      final secondaryFinder = find.byKey(const ValueKey('btn_secondary_wa'));

      expect(primaryFinder, findsOneWidget);
      expect(secondaryFinder, findsOneWidget);

      expect(find.text('Contact Primary WA'), findsOneWidget);
      expect(find.text('Contact Secondary WA'), findsOneWidget);

      // Tap Primary WA
      await tester.tap(primaryFinder);
      expect(tappedNumber, '62811154457');

      // Tap Secondary WA
      await tester.tap(secondaryFinder);
      expect(tappedNumber, '6288905918253');
    });

    testWidgets('renders only Primary WA button when single number provided',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SanggarKontakSection(
              sanggar: const {
                'nomor_pic': '0811154457',
              },
              namaSanggar: 'Sanggar Tari Betawi',
              alamatSanggar: 'Jl. Merdeka No. 10',
              onWhatsApp: ([_]) {},
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('btn_primary_wa')), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_secondary_wa')), findsNothing);
      expect(find.text('Contact Primary WA'), findsOneWidget);
      expect(find.text('Contact Secondary WA'), findsNothing);
    });

    testWidgets('renders both buttons when nomor_pic and nomor_pic_2 provided',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SanggarKontakSection(
              sanggar: const {
                'nomor_pic': '0811154457',
                'nomor_pic_2': '088905918253',
              },
              namaSanggar: 'Sanggar Tari Betawi',
              alamatSanggar: 'Jl. Merdeka No. 10',
              onWhatsApp: ([_]) {},
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('btn_primary_wa')), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_secondary_wa')), findsOneWidget);
      expect(find.text('Contact Primary WA'), findsOneWidget);
      expect(find.text('Contact Secondary WA'), findsOneWidget);
    });
  });
}

