import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:katalog_disbud/auth/login_screen.dart';
import 'package:katalog_disbud/auth/register_screen.dart';
import 'package:katalog_disbud/auth/verify_email_screen.dart';
import 'package:katalog_disbud/l10n/app_localizations.dart';
import 'package:katalog_disbud/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Pendaftaran dengan 'Confirm email': pengguna tidak boleh masuk sebelum
// kode OTP benar. Server Supabase (GoTrue) tiruan, tanpa jaringan.

const _uid = '55555555-5555-5555-5555-555555555555';
const _email = 'budi@contoh.id';
const _waktu = '2030-01-01T00:00:00Z';

String _b64(Map<String, Object> data) =>
    base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');

Map<String, Object?> _user({
  bool terverifikasi = false,
  bool adaIdentitas = true,
}) => {
  'id': _uid,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': _email,
  'email_confirmed_at': terverifikasi ? _waktu : null,
  'confirmation_sent_at': _waktu,
  'app_metadata': {
    'provider': 'email',
    'providers': ['email'],
  },
  'user_metadata': {'nama': 'Budi'},
  // Email yang sudah terdaftar & terverifikasi: GoTrue membalas user
  // palsu tanpa identitas (tanpa galat, tanpa email).
  'identities': [
    if (adaIdentitas)
      {
        'id': _uid,
        'identity_id': 'identitas-1',
        'user_id': _uid,
        'identity_data': {'sub': _uid, 'email': _email},
        'provider': 'email',
        'created_at': _waktu,
        'last_sign_in_at': _waktu,
        'updated_at': _waktu,
      },
  ],
  'created_at': _waktu,
};

Map<String, Object?> _sesi(Map<String, Object?> user) {
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  return {
    'access_token':
        '${_b64({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${_b64({'sub': _uid, 'exp': exp, 'role': 'authenticated'})}.tanda',
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'segar',
    'user': user,
  };
}

class _ServerTiruan {
  Map<String, Object?> balasanDaftar = const {};
  int statusLogin = 200;
  Map<String, Object?> balasanLogin = const {};
  int daftar = 0;
  int kirimUlang = 0;
  int keluar = 0;

  void reset() {
    balasanDaftar = const {};
    statusLogin = 200;
    balasanLogin = const {};
    daftar = kirimUlang = keluar = 0;
  }

  Future<http.Response> tangani(http.Request r) async {
    http.Response json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
      request: r,
    );

    final path = r.url.path;
    if (path.endsWith('/auth/v1/signup')) {
      daftar++;
      return json(200, balasanDaftar);
    }
    if (path.endsWith('/auth/v1/token')) {
      return json(statusLogin, balasanLogin);
    }
    if (path.endsWith('/auth/v1/resend')) {
      kirimUlang++;
      return json(200, {});
    }
    if (path.endsWith('/auth/v1/logout')) {
      keluar++;
      return http.Response('', 204, request: r);
    }
    // Pengecekan peran setelah masuk (user_roles, RPC): bukan admin /
    // pengelola, jadi rutenya '/home'.
    return json(200, []);
  }
}

void main() {
  final server = _ServerTiruan();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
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

  setUp(server.reset);

  tearDown(() async {
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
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

  Future<void> pasang(WidgetTester tester, Widget layar) async {
    tester.view.physicalSize = const Size(400, 1400);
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
        home: layar,
        // Tujuan setelah benar-benar masuk.
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (_) => const Scaffold(body: Text('BERANDA')),
        ),
      ),
    );
    await tunggu(tester);
  }

  Future<void> isiDaftar(WidgetTester tester) async {
    final isian = find.descendant(
      of: find.byType(RegisterScreen),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(isian.at(0), 'Budi');
    await tester.enterText(isian.at(1), _email);
    await tester.enterText(isian.at(2), 'rahasia123');
    await tester.enterText(isian.at(3), 'rahasia123');
    await tester.tap(
      find.descendant(
        of: find.byType(RegisterScreen),
        matching: find.widgetWithText(ElevatedButton, 'Daftar'),
      ),
    );
    await tunggu(tester);
  }

  group('perluVerifikasiEmail', () {
    User user(String? konfirmasi) => User(
      id: _uid,
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: _waktu,
      email: _email,
      emailConfirmedAt: konfirmasi,
    );
    Session sesi(User u) =>
        Session(accessToken: 'x', tokenType: 'bearer', user: u);

    test('tanpa sesi', () {
      expect(perluVerifikasiEmail(AuthResponse(user: user(null))), isTrue);
    });
    test('sesi ada tetapi email belum terverifikasi', () {
      expect(
        perluVerifikasiEmail(AuthResponse(session: sesi(user(null)))),
        isTrue,
      );
    });
    test('sesi ada dan email terverifikasi', () {
      expect(
        perluVerifikasiEmail(AuthResponse(session: sesi(user(_waktu)))),
        isFalse,
      );
    });
  });

  testWidgets('daftar tanpa sesi: layar kode OTP, belum masuk', (tester) async {
    server.balasanDaftar = _user();
    await pasang(tester, const RegisterScreen());

    await isiDaftar(tester);

    expect(server.daftar, 1);
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(find.textContaining(_email, findRichText: true), findsOneWidget);
    // Hitung mundur kirim ulang berjalan (tunggu() memajukan jam ±2 detik).
    expect(find.textContaining('Kirim ulang kode dalam'), findsOneWidget);
    expect(Supabase.instance.client.auth.currentSession, isNull);
  });

  testWidgets('sesi untuk email belum terverifikasi dihapus, tidak masuk', (
    tester,
  ) async {
    server.balasanDaftar = _sesi(_user());
    // Seperti di aplikasi: layar daftar dibuka dari layar login, yang
    // bernavigasi ke beranda saat ada event signedIn.
    await pasang(tester, const LoginScreen(mulaiDariDaftar: true));

    await isiDaftar(tester);
    await tunggu(tester);

    expect(Supabase.instance.client.auth.currentSession, isNull);
    expect(server.keluar, 1);
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(find.text('BERANDA'), findsNothing);
  });

  testWidgets('email sudah terdaftar: pesan galat, tanpa layar kode', (
    tester,
  ) async {
    server.balasanDaftar = _user(terverifikasi: true, adaIdentitas: false);
    await pasang(tester, const RegisterScreen());

    await isiDaftar(tester);

    expect(find.text('Email ini sudah terdaftar. Silakan masuk.'), findsOne);
    expect(find.byType(VerifyEmailScreen), findsNothing);
  });

  testWidgets("'Confirm email' nonaktif: email terverifikasi langsung masuk", (
    tester,
  ) async {
    server.balasanDaftar = _sesi(_user(terverifikasi: true));
    await pasang(tester, const LoginScreen(mulaiDariDaftar: true));

    await isiDaftar(tester);
    await tunggu(tester);

    expect(find.byType(VerifyEmailScreen), findsNothing);
    expect(find.text('BERANDA'), findsOneWidget);
  });

  testWidgets('login dengan email belum terverifikasi: kode dikirim, '
      'layar OTP dibuka', (tester) async {
    server
      ..statusLogin = 400
      ..balasanLogin = {
        'code': 400,
        'error_code': 'email_not_confirmed',
        'msg': 'Email not confirmed',
      };
    await pasang(tester, const LoginScreen());

    final isian = find.byType(TextFormField);
    await tester.enterText(isian.at(0), _email);
    await tester.enterText(isian.at(1), 'rahasia123');
    await tester.tap(find.text('Masuk ke Akun'));
    await tunggu(tester);

    expect(server.kirimUlang, 1);
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(find.textContaining(_email, findRichText: true), findsOneWidget);
    expect(Supabase.instance.client.auth.currentSession, isNull);
  });
}
