import 'dart:math' as math;

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/theme/app_theme.dart';

double _kontras(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

Future<void> _muatHuruf(String keluarga, List<String> berkas) async {
  final loader = FontLoader(keluarga);
  for (final b in berkas) {
    loader.addFont(rootBundle.load('assets/fonts/$b.ttf'));
  }
  await loader.load();
}

double _lebar(String teks, TextStyle gaya) {
  final tp = TextPainter(
    text: TextSpan(text: teks, style: gaya),
    textDirection: TextDirection.ltr,
  )..layout();
  return tp.width;
}

void main() {
  testWidgets('judul Plus Jakarta Sans, isi & komponen Inter', (tester) async {
    late ThemeData tema;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Builder(
          builder: (context) {
            tema = Theme.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    final t = tema.textTheme;
    for (final g in [
      t.displayLarge,
      t.displaySmall,
      t.headlineLarge,
      t.headlineMedium,
      t.headlineSmall,
      t.titleLarge,
    ]) {
      expect(g!.fontFamily, AppFonts.judul);
    }
    for (final g in [
      t.titleMedium,
      t.titleSmall,
      t.bodyLarge,
      t.bodyMedium,
      t.bodySmall,
      t.labelLarge,
      t.labelMedium,
      t.labelSmall,
    ]) {
      expect(g!.fontFamily, AppFonts.isi);
    }
    expect(tema.appBarTheme.titleTextStyle!.fontFamily, AppFonts.judul);
    expect(tema.dialogTheme.titleTextStyle!.fontFamily, AppFonts.judul);
    expect(
      tema.elevatedButtonTheme.style!.textStyle!.resolve({})!.fontFamily,
      AppFonts.isi,
    );
  });

  testWidgets('tinggi baris title/label sama dengan bawaan M3 sebelumnya', (
    tester,
  ) async {
    late TextTheme t;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Builder(
          builder: (context) {
            t = Theme.of(context).textTheme;
            return const SizedBox();
          },
        ),
      ),
    );
    const m3 = Typography.englishLike2021;
    expect(t.titleLarge!.height, m3.titleLarge!.height);
    expect(t.titleMedium!.height, m3.titleMedium!.height);
    expect(t.titleSmall!.height, m3.titleSmall!.height);
    expect(t.labelLarge!.height, m3.labelLarge!.height);
    expect(t.labelMedium!.height, m3.labelMedium!.height);
    expect(t.labelSmall!.height, m3.labelSmall!.height);
  });

  test('kontras teks memenuhi WCAG AA (4.5:1)', () {
    const terang = [
      AppColors.canvas,
      AppColors.surface,
      AppColors.field,
      AppColors.cream,
      AppColors.orangeTint,
    ];
    for (final latar in terang) {
      expect(_kontras(AppColors.ink, latar), greaterThan(4.5));
      expect(_kontras(AppColors.textMuted, latar), greaterThan(4.5));
      expect(_kontras(AppColors.orangeDeep, latar), greaterThan(4.5));
    }
    expect(_kontras(AppColors.inkSoft, AppColors.surface), greaterThan(4.5));
    expect(_kontras(AppColors.inkSoft, AppColors.canvas), greaterThan(4.5));
    expect(_kontras(AppColors.orangeOnDark, AppColors.ink), greaterThan(4.5));
    expect(_kontras(Colors.white, AppColors.ink), greaterThan(4.5));
  });

  testWidgets('huruf terbundel termuat & ketebalan 800 punya berkas sendiri', (
    tester,
  ) async {
    const teks = 'Sanggar Tari Betawi';
    const ukuran = 20.0;
    final cadangan = _lebar(teks, const TextStyle(fontSize: ukuran));

    await _muatHuruf(AppFonts.isi, [
      'Inter-Regular',
      'Inter-Bold',
      'Inter-ExtraBold',
    ]);
    await _muatHuruf(AppFonts.judul, ['PlusJakartaSans-Bold']);

    TextStyle gaya(String f, FontWeight w) =>
        TextStyle(fontFamily: f, fontSize: ukuran, fontWeight: w);
    final inter400 = _lebar(teks, gaya(AppFonts.isi, FontWeight.w400));
    final inter700 = _lebar(teks, gaya(AppFonts.isi, FontWeight.w700));
    final inter800 = _lebar(teks, gaya(AppFonts.isi, FontWeight.w800));
    final pjs700 = _lebar(teks, gaya(AppFonts.judul, FontWeight.w700));

    expect(inter400, isNot(cadangan));
    expect(pjs700, isNot(cadangan));
    expect(pjs700, isNot(inter700));
    expect(inter700, greaterThan(inter400));
    expect(inter800, greaterThan(inter700));
  });

  test('lisensi OFL kedua huruf terdaftar', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AppFonts.daftarkanLisensi();
    final paket = <String>{};
    await for (final l in LicenseRegistry.licenses) {
      paket.addAll(l.packages);
    }
    expect(paket, containsAll(['Inter', 'Plus Jakarta Sans']));
  });
}
