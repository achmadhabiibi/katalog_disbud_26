import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/auth/lupa_password_screen.dart';
import 'package:katalog_disbud/auth/reset_password_screen.dart';
import 'package:katalog_disbud/services/auth_service.dart';
import 'package:pinput/pinput.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Reset password dengan kode OTP di aplikasi:
// LupaPasswordScreen -> kode 6 digit -> password baru -> kembali login.

const _email = 'budi@contoh.id';

class _AuthPalsu implements AuthService {
  Object? galatKode;
  final kirim = <String>[];
  final kode = <(String, String)>[];
  final sandi = <String>[];
  int keluar = 0;

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    kirim.add(email);
  }

  @override
  Future<AuthResponse> verifikasiPemulihan({
    required String email,
    required String kode,
  }) async {
    this.kode.add((email, kode));
    if (galatKode case final galat?) throw galat;
    return AuthResponse();
  }

  @override
  Future<UserResponse> updatePassword({required String password}) async {
    sandi.add(password);
    return UserResponse.fromJson({
      'id': '66666666-6666-6666-6666-666666666666',
      'aud': 'authenticated',
      'app_metadata': <String, Object>{},
      'user_metadata': <String, Object>{},
      'created_at': '2030-01-01T00:00:00Z',
    });
  }

  @override
  Future<void> logout() async => keluar++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Layar login tiruan: tempat kembali setelah reset berhasil.
class _LayarLogin extends StatelessWidget {
  const _LayarLogin({required this.tujuan});

  final Widget tujuan;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => tujuan)),
        child: const Text('LAYAR LOGIN'),
      ),
    ),
  );
}

Future<void> _lanjut(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pasang(WidgetTester tester, Widget tujuan) async {
  tester.view.physicalSize = const Size(360, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: _LayarLogin(tujuan: tujuan)));
  await tester.tap(find.text('LAYAR LOGIN'));
  await _lanjut(tester);
}

Future<void> _isiKode(WidgetTester tester, String kode) async {
  await tester.enterText(find.byType(Pinput), kode);
  await _lanjut(tester);
}

Future<void> _isiSandiBaru(WidgetTester tester) async {
  final isian = find.byType(TextFormField);
  await tester.enterText(isian.at(0), 'RahasiaBaru1');
  await tester.enterText(isian.at(1), 'RahasiaBaru1');
  await tester.tap(find.text('Simpan Password Baru'));
  await _lanjut(tester);
}

void main() {
  testWidgets('lupa password: kirim kode lalu buka langkah kode', (
    tester,
  ) async {
    final auth = _AuthPalsu();
    await _pasang(tester, LupaPasswordScreen(authService: auth));

    await tester.enterText(find.byType(TextFormField), _email);
    await tester.tap(find.text('Kirim Kode'));
    await _lanjut(tester);

    expect(auth.kirim, [_email]);
    expect(find.text('Masukkan Kode'), findsOneWidget);
    expect(find.textContaining(_email, findRichText: true), findsOneWidget);
    expect(find.textContaining('Kirim ulang kode dalam'), findsOneWidget);
  });

  testWidgets('kode salah: tetap di langkah kode dengan pesan galat', (
    tester,
  ) async {
    final auth = _AuthPalsu()
      ..galatKode = const AuthException(
        'Token has expired or is invalid',
        statusCode: '403',
        code: 'otp_expired',
      );
    await _pasang(
      tester,
      ResetPasswordScreen(email: _email, authService: auth),
    );

    await _isiKode(tester, '000000');

    expect(auth.kode, [(_email, '000000')]);
    expect(find.textContaining('Kode salah atau sudah'), findsOneWidget);
    expect(find.text('Buat Password Baru'), findsNothing);
  });

  testWidgets('kode benar -> password baru -> keluar -> kembali ke login', (
    tester,
  ) async {
    final auth = _AuthPalsu();
    await _pasang(tester, LupaPasswordScreen(authService: auth));

    await tester.enterText(find.byType(TextFormField), _email);
    await tester.tap(find.text('Kirim Kode'));
    await _lanjut(tester);

    await _isiKode(tester, '123456');
    expect(auth.kode, [(_email, '123456')]);
    expect(find.text('Buat Password Baru'), findsOneWidget);

    await _isiSandiBaru(tester);
    expect(auth.sandi, ['RahasiaBaru1']);
    // Sesi pemulihan diakhiri: masuk lagi dengan password baru.
    expect(auth.keluar, 1);
    expect(find.text('Password Diperbarui'), findsOneWidget);

    await tester.tap(find.text('Masuk Sekarang'));
    await _lanjut(tester);

    expect(find.text('LAYAR LOGIN'), findsOneWidget);
    expect(find.byType(ResetPasswordScreen), findsNothing);
    expect(find.byType(LupaPasswordScreen), findsNothing);
    // Tidak keluar dua kali saat layar ditutup.
    expect(auth.keluar, 1);
  });

  testWidgets('keluar sebelum menyimpan password: sesi pemulihan diakhiri', (
    tester,
  ) async {
    final auth = _AuthPalsu();
    await _pasang(
      tester,
      ResetPasswordScreen(email: _email, authService: auth),
    );

    await _isiKode(tester, '123456');
    expect(find.text('Buat Password Baru'), findsOneWidget);

    await tester.pageBack();
    await _lanjut(tester);

    expect(find.text('LAYAR LOGIN'), findsOneWidget);
    expect(auth.sandi, isEmpty);
    expect(auth.keluar, 1);
  });

  testWidgets('kirim ulang kode memanggil reset password lagi', (tester) async {
    final auth = _AuthPalsu();
    await _pasang(
      tester,
      ResetPasswordScreen(email: _email, authService: auth),
    );

    await tester.pump(const Duration(seconds: 60));
    await tester.tap(find.text('Kirim ulang kode'));
    await tester.pump();

    expect(auth.kirim, [_email]);
    expect(find.text('Kode baru telah dikirim ke $_email.'), findsOneWidget);
  });

  testWidgets('sedangTerbuka: main.dart tidak membuka layar kedua', (
    tester,
  ) async {
    expect(ResetPasswordScreen.sedangTerbuka, isFalse);
    await _pasang(
      tester,
      ResetPasswordScreen(email: _email, authService: _AuthPalsu()),
    );
    expect(ResetPasswordScreen.sedangTerbuka, isTrue);

    await tester.pageBack();
    await _lanjut(tester);
    expect(ResetPasswordScreen.sedangTerbuka, isFalse);
  });

  testWidgets('tanpa email (tautan lama): langsung password baru', (
    tester,
  ) async {
    final auth = _AuthPalsu();
    await _pasang(tester, ResetPasswordScreen(authService: auth));

    expect(find.byType(Pinput), findsNothing);
    expect(find.text('Buat Password Baru'), findsOneWidget);

    // Bukan sesi dari kode: keluar dari layar tidak mengakhiri sesi.
    await tester.pageBack();
    await _lanjut(tester);
    expect(auth.keluar, 0);
  });
}
