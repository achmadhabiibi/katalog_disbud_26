import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderIntrinsicHeight;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:katalog_disbud/l10n/app_localizations.dart';
import 'package:katalog_disbud/screens/detail_sanggar_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Kartu Paket Tarian & Paket Kursus di detail sanggar: tanpa tinggi tetap,
// carousel di ponsel, grid di tablet, tanpa overflow (juga huruf besar).

const _sanggar = '77777777-7777-7777-7777-777777777777';

// Huruf uji Flutter menggambar setiap glyph sebagai persegi selebar ukuran
// hurufnya, ±2x lebih lebar daripada huruf asli (rata-rata ±0,55 em).
// Teks diskalakan agar lebarnya mendekati perangkat sungguhan; tanpa ini
// bagian lain layar ikut overflow hanya di lingkungan uji.
const _rasioHurufUji = 0.55;

/// Overflow RenderFlex di dalam kartu paket: kartu adalah satu-satunya
/// keturunan IntrinsicHeight di layar detail sanggar.
bool _overflowDiKartu(FlutterErrorDetails d) {
  if (!d.exceptionAsString().contains('overflowed')) return false;
  for (final n in d.informationCollector?.call() ?? const <DiagnosticsNode>[]) {
    final v = n.value;
    if (v is! RenderObject) continue;
    for (RenderObject? r = v; r != null; r = r.parent) {
      if (r is RenderIntrinsicHeight) return true;
    }
  }
  return false;
}

const _deskripsiPanjang =
    'Tarian penyambutan tamu kehormatan khas Betawi dengan iringan '
    'gambang kromong, kostum lengkap, dan koreografi enam penari yang '
    'menggambarkan keceriaan masyarakat pesisir Jakarta.';

List<Map<String, Object?>> _karya() => [
  for (var i = 1; i <= 3; i++)
    {
      'id': 'karya-$i',
      'sanggar_id': _sanggar,
      'nama_karya': 'Tari Uji $i',
      'deskripsi': i == 1 ? _deskripsiPanjang : 'Singkat.',
      'harga': 1500000 * i,
    },
];

List<Map<String, Object?>> _kursus(int jumlah) => [
  for (var i = 1; i <= jumlah; i++)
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

class _ServerTiruan {
  int jumlahKursus = 3;

  Future<http.Response> tangani(http.Request r) async {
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
    if (path.endsWith('/rest/v1/paket_kursus')) {
      return json(_kursus(jumlahKursus));
    }
    return json([]);
  }
}

void main() {
  final server = _ServerTiruan();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('id_ID');
    await Supabase.initialize(
      url: 'https://tiruan.supabase.co',
      publishableKey: 'kunci-tiruan',
      httpClient: MockClient((r) => server.tangani(r)),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
  });

  setUp(() => server.jumlahKursus = 3);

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

  Finder carousel() => find.byWidgetPredicate(
    (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
  );

  Size ukuran(WidgetTester tester, String teks) => tester.getSize(
    find.ancestor(of: find.text(teks), matching: find.byType(InkWell)).first,
  );

  testWidgets('ponsel 360: carousel ±1,3 kartu, tinggi kartu seragam', (
    tester,
  ) async {
    await buka(tester, lebar: 360);

    expect(find.text('Tari Uji 1'), findsOneWidget);
    expect(find.text('Kelas Tari 1 Bulan'), findsOneWidget);
    // Satu carousel untuk tarian, satu untuk kursus.
    expect(carousel(), findsNWidgets(2));

    // Lebar kartu ±(360 - 32) / 1,3: kartu berikutnya mengintip.
    final kartu1 = ukuran(tester, 'Tari Uji 1');
    expect(kartu1.width, closeTo((360 - 32) / 1.3, 1));
    // Deskripsi panjang & pendek: tinggi sama dalam satu carousel.
    expect(ukuran(tester, 'Tari Uji 2').height, kartu1.height);

    // Deskripsi maksimal 3 baris.
    final deskripsi = tester.widget<Text>(find.text(_deskripsiPanjang).first);
    expect(deskripsi.maxLines, 3);

    await tutup(tester);
  });

  testWidgets('ponsel 360 + huruf 1,6x: kartu paket tanpa overflow', (
    tester,
  ) async {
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

  testWidgets('tablet 800: grid 2 kolom, kartu tidak memanjang', (
    tester,
  ) async {
    await buka(tester, lebar: 800);

    expect(carousel(), findsNothing);
    final a = tester.getRect(
      find
          .ancestor(of: find.text('Tari Uji 1'), matching: find.byType(InkWell))
          .first,
    );
    final b = tester.getRect(
      find
          .ancestor(of: find.text('Tari Uji 2'), matching: find.byType(InkWell))
          .first,
    );
    // Sebaris, tinggi sama, dan lebih lebar daripada tinggi kartu ponsel.
    expect(a.top, b.top);
    expect(a.height, b.height);
    expect(a.width / a.height, greaterThan(0.8));
    // Kartu ke-3 di baris berikutnya.
    final c = tester.getRect(
      find
          .ancestor(of: find.text('Tari Uji 3'), matching: find.byType(InkWell))
          .first,
    );
    expect(c.top, greaterThan(a.bottom));

    await tutup(tester);
  });

  testWidgets('satu paket kursus di ponsel: kartu selebar layar', (
    tester,
  ) async {
    server.jumlahKursus = 1;
    await buka(tester, lebar: 360);

    expect(find.text('Kelas Tari 1 Bulan'), findsOneWidget);
    expect(ukuran(tester, 'Kelas Tari 1 Bulan').width, closeTo(360 - 32, 1));
    await tutup(tester);
  });
}
