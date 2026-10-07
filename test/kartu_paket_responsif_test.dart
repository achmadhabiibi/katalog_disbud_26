import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderSliverGrid;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:katalog_disbud/l10n/app_localizations.dart';
import 'package:katalog_disbud/screens/detail_sanggar_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Etalase Paket Tarian & Paket Kursus di detail sanggar: grid yang tidak
// menggulir sendiri (2 kolom ponsel, 3 tablet, 4 web), harga & tombol di
// dasar kartu, tanpa overflow (juga dengan huruf besar).

const _sanggar = '77777777-7777-7777-7777-777777777777';

// Huruf uji Flutter menggambar setiap glyph sebagai persegi selebar ukuran
// hurufnya, ±2x lebih lebar daripada huruf asli (rata-rata ±0,55 em).
// Teks diskalakan agar lebarnya mendekati perangkat sungguhan; tanpa ini
// bagian lain layar ikut overflow hanya di lingkungan uji.
const _rasioHurufUji = 0.55;

/// Overflow RenderFlex di dalam kartu paket: grid etalase adalah
/// satu-satunya grid di layar detail sanggar.
bool _overflowDiKartu(FlutterErrorDetails d) {
  if (!d.exceptionAsString().contains('overflowed')) return false;
  for (final n in d.informationCollector?.call() ?? const <DiagnosticsNode>[]) {
    final v = n.value;
    if (v is! RenderObject) continue;
    for (RenderObject? r = v; r != null; r = r.parent) {
      if (r is RenderSliverGrid) return true;
    }
  }
  return false;
}

const _deskripsiPanjang =
    'Tarian penyambutan tamu kehormatan khas Betawi dengan iringan '
    'gambang kromong, kostum lengkap, dan koreografi enam penari yang '
    'menggambarkan keceriaan masyarakat pesisir Jakarta.';

List<Map<String, Object?>> _karya() => [
  for (var i = 1; i <= 4; i++)
    {
      'id': 'karya-$i',
      'sanggar_id': _sanggar,
      'nama_karya': 'Tari Uji $i',
      'deskripsi': i == 1 ? _deskripsiPanjang : 'Singkat.',
      'harga': 1500000 * i,
    },
];

List<Map<String, Object?>> _kursus() => [
  for (var i = 1; i <= 3; i++)
    {
      'id': 'kursus-$i',
      'sanggar_id': _sanggar,
      'nama_paket': 'Kelas Tari $i Bulan',
      'durasi_bulan': i,
      'jumlah_pertemuan': i * 8,
      'harga': 300000 * i,
      'deskripsi': i == 2 ? _deskripsiPanjang : null,
      'is_aktif': true,
    },
];

Future<http.Response> _tangani(http.Request r) async {
  http.Response json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
    request: r,
  );

  final path = r.url.path;
  if (path.endsWith('/rest/v1/sanggar')) {
    return json({
      'id': _sanggar,
      'nama_sanggar': 'Sanggar Uji',
      'alamat': 'Jakarta',
      'grade': 'A',
    });
  }
  if (path.endsWith('/rest/v1/sanggar_karya')) return json(_karya());
  if (path.endsWith('/rest/v1/paket_kursus')) return json(_kursus());
  return json([]);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('id_ID');
    await Supabase.initialize(
      url: 'https://tiruan.supabase.co',
      publishableKey: 'kunci-tiruan',
      httpClient: MockClient(_tangani),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
  });

  Future<void> buka(
    WidgetTester tester, {
    required double lebar,
    double skalaHuruf = 1,
  }) async {
    // Sangat tinggi: semua bagian (termasuk yang dibangun malas) tampil.
    tester.view.physicalSize = Size(lebar, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        supportedLocales: const [Locale('id'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(skalaHuruf * _rasioHurufUji),
          ),
          child: child!,
        ),
        home: const DetailSanggarScreen(sanggarId: _sanggar),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // Tutup layar dan koneksi real-time supaya tidak ada timer tersisa.
  Future<void> tutup(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () async => Supabase.instance.client.realtime.disconnect(),
    );
    await tester.pump(const Duration(minutes: 2));
  }

  Rect kartu(WidgetTester tester, String judul) => tester.getRect(
    find.ancestor(of: find.text(judul), matching: find.byType(InkWell)).first,
  );

  /// Tombol aksi kartu (Pesan / Daftar) yang berada di dalam [kotak].
  /// Label const dipakai di banyak kartu: posisi dibaca per elemen.
  Rect tombolDi(WidgetTester tester, String label, Rect kotak) => find
      .text(label)
      .evaluate()
      .map((e) {
        final box = e.renderObject! as RenderBox;
        return box.localToGlobal(Offset.zero) & box.size;
      })
      .firstWhere((r) => kotak.contains(r.center));

  testWidgets('ponsel 360: grid 2 kolom 0,72, tanpa gulir mendatar', (
    tester,
  ) async {
    await buka(tester, lebar: 360);

    expect(
      find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
      ),
      findsNothing,
    );

    final a = kartu(tester, 'Tari Uji 1');
    final b = kartu(tester, 'Tari Uji 2');
    final c = kartu(tester, 'Tari Uji 3');
    // Dua kolom: kartu 1 & 2 sebaris, kartu 3 di baris berikutnya.
    expect(a.top, b.top);
    expect(b.left, greaterThan(a.right));
    expect(c.top, greaterThan(a.bottom));
    expect(a.width / a.height, closeTo(0.72, 0.01));
    // Deskripsi panjang & pendek: ukuran kartu sama.
    expect(b.size, a.size);

    // Tombol (tinggi 30, label di tengahnya) rata di dasar kartu (padding
    // 8) pada semua kartu: pusat label 8 + 15 dari dasar, tanpa celah.
    for (final k in [a, b]) {
      expect(
        tombolDi(tester, 'Pesan', k).center.dy,
        closeTo(k.bottom - 23, 1.5),
      );
    }
    final kursus = kartu(tester, 'Kelas Tari 1 Bulan');
    expect(
      tombolDi(tester, 'Daftar', kursus).center.dy,
      closeTo(kursus.bottom - 23, 1.5),
    );

    await tutup(tester);
  });

  testWidgets('ponsel 360 + huruf 1,6x: kartu tanpa overflow', (tester) async {
    // Hanya overflow di dalam kartu paket/kursus yang dinilai; bagian lain
    // layar (ulasan, info sanggar) di luar cakupan uji ini.
    final overflowKartu = <FlutterErrorDetails>[];
    final asli = FlutterError.onError;
    FlutterError.onError = (d) {
      if (_overflowDiKartu(d)) {
        overflowKartu.add(d);
      } else if (!d.exceptionAsString().contains('overflowed')) {
        asli?.call(d);
      }
    };
    try {
      await buka(tester, lebar: 360, skalaHuruf: 1.6);
      expect(find.text('Tari Uji 1'), findsOneWidget);
      expect(find.text('Kelas Tari 1 Bulan'), findsOneWidget);
    } finally {
      FlutterError.onError = asli;
    }
    expect(overflowKartu, isEmpty);
    await tutup(tester);
  });

  testWidgets('tablet 800: 3 kolom, rasio 0,85', (tester) async {
    await buka(tester, lebar: 800);

    final a = kartu(tester, 'Tari Uji 1');
    final c = kartu(tester, 'Tari Uji 3');
    final d = kartu(tester, 'Tari Uji 4');
    expect(c.top, a.top);
    expect(d.top, greaterThan(a.bottom));
    expect(a.width / a.height, closeTo(0.85, 0.01));

    await tutup(tester);
  });

  testWidgets('web 1200: 4 kolom', (tester) async {
    await buka(tester, lebar: 1200);

    final a = kartu(tester, 'Tari Uji 1');
    final d = kartu(tester, 'Tari Uji 4');
    expect(d.top, a.top);
    expect(a.width / a.height, closeTo(0.85, 0.01));

    await tutup(tester);
  });
}
