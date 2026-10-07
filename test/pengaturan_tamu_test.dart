import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:katalog_disbud/auth/login_screen.dart';
import 'package:katalog_disbud/l10n/app_localizations.dart';
import 'package:katalog_disbud/screens/profile_menu_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Layar Pengaturan untuk tamu vs akun yang login, dengan server
// Supabase tiruan (tanpa jaringan).

const _uid = '44444444-4444-4444-4444-444444444444';

String _b64(Map<String, Object> data) =>
    base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');

/// Sesi tiruan yang belum kedaluwarsa: recoverSession memakainya
/// langsung tanpa menghubungi server.
String _sesiTiruan() {
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  final jwt =
      '${_b64({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${_b64({'sub': _uid, 'exp': exp, 'role': 'authenticated'})}.tanda';
  return jsonEncode({
    'access_token': jwt,
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'segar',
    'user': {
      'id': _uid,
      'aud': 'authenticated',
      'email': 'budi@contoh.id',
      'app_metadata': <String, Object>{},
      'user_metadata': <String, Object>{},
      'created_at': '2030-01-01T00:00:00Z',
    },
  });
}

Future<void> _masuk(WidgetTester tester) async {
  await tester.runAsync(
    () => Supabase.instance.client.auth.recoverSession(_sesiTiruan()),
  );
  await tester.pump();
}

// Ponsel lebar 360 dp, cukup tinggi agar tombol bawah ikut dibangun.
Future<void> _buka(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Bahasa Indonesia seperti bawaan aplikasi (lihat main.dart).
  await tester.pumpWidget(
    const MaterialApp(
      locale: Locale('id'),
      supportedLocales: [Locale('id'), Locale('en')],
      localizationsDelegates: [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: SettingsScreen(),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://tiruan.supabase.co',
      publishableKey: 'kunci-tiruan',
      httpClient: MockClient((r) async => http.Response('{}', 200, request: r)),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
  });

  tearDown(() async {
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  });

  testWidgets('tamu: tombol Masuk / Daftar, tanpa Keluar Akun', (tester) async {
    await _buka(tester);

    expect(find.text('Keluar Akun'), findsNothing);
    expect(find.text('Masuk / Daftar'), findsOneWidget);

    // Profil, keamanan, alamat terkunci; preferensi tetap terbuka.
    expect(find.text('Masuk untuk mengakses'), findsNWidgets(3));
    expect(find.byIcon(Icons.lock_outline_rounded), findsWidgets);
    expect(find.text('Pilih bahasa aplikasi'), findsOneWidget);
  });

  testWidgets('tamu: menu akun meminta masuk, tidak membuka layar', (
    tester,
  ) async {
    await _buka(tester);

    await tester.tap(find.text('Ubah Profil'));
    await tester.pumpAndSettle();

    expect(find.text('Masuk untuk melanjutkan'), findsOneWidget);
    expect(find.text('Masuk untuk mengubah profil kamu.'), findsOneWidget);
    expect(find.byType(EditProfileScreen), findsNothing);

    // "Nanti saja": tetap di Pengaturan.
    await tester.tap(find.text('Nanti saja'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk untuk melanjutkan'), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('tamu: Masuk / Daftar membuka layar login', (tester) async {
    await _buka(tester);

    await tester.ensureVisible(find.text('Masuk / Daftar'));
    await tester.tap(find.text('Masuk / Daftar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('login: Keluar Akun tampil, menu akun terbuka', (tester) async {
    await _masuk(tester);
    await _buka(tester);

    expect(find.text('Keluar Akun'), findsOneWidget);
    expect(find.text('Masuk / Daftar'), findsNothing);
    expect(find.text('Masuk untuk mengakses'), findsNothing);
    expect(find.text('Nama, WhatsApp, dan lokasi default'), findsOneWidget);
  });

  testWidgets('tamu lalu masuk: layar langsung berganti', (tester) async {
    await _buka(tester);
    expect(find.text('Masuk / Daftar'), findsOneWidget);

    await _masuk(tester);
    await tester.pump();

    expect(find.text('Masuk / Daftar'), findsNothing);
    expect(find.text('Keluar Akun'), findsOneWidget);
  });
}
