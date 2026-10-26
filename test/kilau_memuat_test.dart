import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/kilau_memuat.dart';

void main() {
  Widget bungkus(Widget anak, {bool tanpaAnimasi = false}) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: tanpaAnimasi),
      child: Directionality(textDirection: TextDirection.ltr, child: anak),
    );
  }

  testWidgets('ukuran sama dengan ColoredBox pada constraint ketat & longgar', (
    tester,
  ) async {
    for (final constraints in const [
      BoxConstraints.tightFor(width: 170, height: 120),
      BoxConstraints(maxWidth: 300, maxHeight: 200),
    ]) {
      await tester.pumpWidget(
        bungkus(
          Center(
            child: ConstrainedBox(
              constraints: constraints,
              child: const KilauMemuat(key: Key('k')),
            ),
          ),
        ),
      );
      final kilau = tester.getSize(find.byKey(const Key('k')));

      await tester.pumpWidget(
        bungkus(
          Center(
            child: ConstrainedBox(
              constraints: constraints,
              child: const ColoredBox(
                key: Key('c'),
                color: Color(0xFFF3F4F6),
              ),
            ),
          ),
        ),
      );
      expect(kilau, tester.getSize(find.byKey(const Key('c'))));
    }
  });

  testWidgets('beranimasi lalu bersih saat dibuang', (tester) async {
    await tester.pumpWidget(
      bungkus(const SizedBox(width: 100, height: 100, child: KilauMemuat())),
    );
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpWidget(bungkus(const SizedBox()));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('diam saat animasi dimatikan pengguna', (tester) async {
    await tester.pumpWidget(
      bungkus(
        const SizedBox(width: 100, height: 100, child: KilauMemuat()),
        tanpaAnimasi: true,
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
    expect(
      find.descendant(
        of: find.byType(KilauMemuat),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });

  test('sorot latar gelap lebih halus daripada latar terang', () {
    final gelap = KilauMemuat.sorotUntuk(Colors.black);
    final terang = KilauMemuat.sorotUntuk(const Color(0xFFF3F4F6));
    expect(gelap.computeLuminance(), lessThan(0.05));
    expect(terang.computeLuminance(), greaterThan(0.9));
    expect(
      KilauMemuat.sorotUntuk(Colors.orange.withValues(alpha: 0.08)).a,
      closeTo(0.08, 0.01),
    );
  });
}
