import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:katalog_disbud/pengelola/dashboard_sanggar_screen.dart';
import 'package:katalog_disbud/theme/app_theme.dart';
import 'package:katalog_disbud/widgets/tombol_gradien.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Uji ujung-ke-ujung tombol "Setujui Pesanan" di layar Pesanan &
// Jadwal, dengan server Supabase tiruan: ketuk tombol -> dialog
// konfirmasi -> RPC putuskan_pesanan_sanggar -> daftar disegarkan ->
// kartu pindah ke Disetujui -> snackbar "Pesanan berhasil disetujui".

const _sanggar = '11111111-1111-1111-1111-111111111111';
const _itemId = '22222222-2222-2222-2222-222222222222';

class _ServerTiruan {
  String statusItem = 'pending';
  String statusGroup = 'menunggu_konfirmasi';
  final panggilanRpc = <Map<String, dynamic>>[];

  /// Bila diisi, RPC gagal dengan pesan ini (seperti `raise exception`).
  String? galatRpc;

  List<Map<String, dynamic>> get _pesanan => [
    {
      'id': _itemId,
      'sanggar_id': _sanggar,
      'status': statusItem,
      'nama_pemesan': 'Budi Santoso',
      'nomor_telepon': '08123456789',
      'jumlah_tarian': 1,
      'harga': 1500000,
      'tanggal_acara': '2031-01-10',
      'waktu_acara': '19:00:00',
      'lokasi_acara': 'Jakarta',
      'catatan': 'Metode pembayaran: Bayar di Tempat',
      'created_at': '2030-12-01T03:00:00Z',
      'diputuskan_at': statusItem == 'pending' ? null : '2030-12-02T03:00:00Z',
      'pesanan_group': {
        'id': '33333333-3333-3333-3333-333333333333',
        'order_code': 'ORD-TEST',
        'status': statusGroup,
        'created_at': '2030-12-01T03:00:00Z',
      },
      'pesanan_item_tarian': [
        {'nama_tarian': 'Tari Topeng'},
      ],
    },
  ];

  Future<http.Response> tangani(http.Request request) async {
    const json = {'content-type': 'application/json; charset=utf-8'};
    final path = request.url.path;

    if (path.endsWith('/rpc/putuskan_pesanan_sanggar')) {
      panggilanRpc.add(Map<String, dynamic>.from(jsonDecode(request.body)));
      if (galatRpc != null) {
        return http.Response(
          jsonEncode({'code': 'P0001', 'message': galatRpc}),
          400,
          headers: json,
          request: request,
        );
      }
      statusItem = 'diterima';
      statusGroup = 'dibayar';
      return http.Response(
        jsonEncode('diterima'),
        200,
        headers: json,
        request: request,
      );
    }
    if (path.endsWith('/rest/v1/pesanan_item')) {
      return http.Response(
        jsonEncode(_pesanan),
        200,
        headers: json,
        request: request,
      );
    }
    return http.Response('[]', 200, headers: json, request: request);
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

  setUp(() {
    server
      ..statusItem = 'pending'
      ..statusGroup = 'menunggu_konfirmasi'
      ..galatRpc = null
      ..panggilanRpc.clear();
  });

  // Permintaan jaringan memakai async sungguhan (bukan jam tiruan uji).
  Future<void> tunggu(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 200));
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

  Future<void> buka(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: const PesananSanggarMasukScreen(
          sanggarId: _sanggar,
          namaSanggar: 'Sanggar Uji',
        ),
      ),
    );
    await tunggu(tester);
  }

  testWidgets('Setujui Pesanan: tersimpan, kartu pindah, snackbar tampil', (
    tester,
  ) async {
    await buka(tester);

    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(find.text('Menunggu Keputusan'), findsOneWidget);
    final tombol = find.widgetWithText(TombolGradien, 'Setujui Pesanan');
    expect(tombol, findsOneWidget);

    await tester.tap(tombol);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Setujui pesanan ini?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Setujui'));
    await tunggu(tester);

    // Server menerima tepat satu panggilan dengan item yang benar.
    expect(server.panggilanRpc, hasLength(1));
    expect(server.panggilanRpc.single['p_item'], _itemId);
    expect(server.panggilanRpc.single['p_setuju'], true);

    // Kartu tidak lagi menunggu: tombol hilang, status Disetujui.
    expect(find.text('Pesanan berhasil disetujui'), findsOneWidget);
    expect(find.widgetWithText(TombolGradien, 'Setujui Pesanan'), findsNothing);
    expect(find.text('Menunggu Keputusan'), findsNothing);
    expect(find.text('Disetujui'), findsWidgets);

    await tutup(tester);
  });

  testWidgets(
    'Server menolak: pesan server tampil, tombol tetap bisa dipakai',
    (tester) async {
      server.galatRpc = 'Pesanan ini sudah diputuskan.';
      await buka(tester);

      await tester.tap(find.widgetWithText(TombolGradien, 'Setujui Pesanan'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(TextButton, 'Setujui'));
      await tunggu(tester);

      expect(server.panggilanRpc, hasLength(1));
      expect(find.text('Pesanan ini sudah diputuskan.'), findsOneWidget);
      expect(find.text('Pesanan berhasil disetujui'), findsNothing);

      // Tidak menggantung: tombol aktif kembali.
      final tombol = tester.widget<TombolGradien>(
        find.widgetWithText(TombolGradien, 'Setujui Pesanan'),
      );
      expect(tombol.onPressed, isNotNull);
      expect(tombol.memuat, isFalse);

      await tutup(tester);
    },
  );
}
