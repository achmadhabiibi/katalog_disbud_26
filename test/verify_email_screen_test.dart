import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:katalog_disbud/auth/verify_email_screen.dart';
import 'package:katalog_disbud/services/auth_service.dart';
import 'package:pinput/pinput.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Galat yang dikirim Supabase (GoTrue) untuk kode OTP salah/kedaluwarsa
// dan untuk kirim ulang yang terlalu cepat.
const _kodeSalah = AuthException(
  'Token has expired or is invalid',
  statusCode: '403',
  code: 'otp_expired',
);
const _terlaluCepat = AuthException(
  'For security purposes, you can only request this after 42 seconds.',
  statusCode: '429',
  code: 'over_email_send_rate_limit',
);

class _AuthPalsu implements AuthService {
  _AuthPalsu({this.galatVerifikasi, this.galatKirimUlang});

  final Object? galatVerifikasi;
  final Object? galatKirimUlang;
  final verifikasi = <(String, String)>[];
  int kirimUlang = 0;

  @override
  Future<AuthResponse> verifikasiEmail({
    required String email,
    required String kode,
  }) async {
    verifikasi.add((email, kode));
    if (galatVerifikasi case final galat?) throw galat;
    return AuthResponse();
  }

  @override
  Future<void> kirimUlangKodeDaftar({required String email}) async {
    kirimUlang++;
    if (galatKirimUlang case final galat?) throw galat;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Ponsel sempit (320 x 640 dp): enam kotak kode harus muat tanpa overflow.
Future<void> _pasang(WidgetTester tester, _AuthPalsu auth) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: VerifyEmailScreen(email: 'budi@contoh.id', authService: auth),
    ),
  );
  await tester.pump();
}

void main() {
  group('pesanGagalOtp', () {
    test('kode salah / kedaluwarsa', () {
      expect(pesanGagalOtp(_kodeSalah), startsWith('Kode salah atau sudah'));
      expect(
        pesanGagalOtp(const AuthException('Token has expired or is invalid')),
        startsWith('Kode salah atau sudah'),
      );
    });

    test('batas kirim, jaringan, dan galat lain', () {
      expect(pesanGagalOtp(_terlaluCepat), startsWith('Terlalu banyak'));
      expect(
        pesanGagalOtp(ClientException('Failed host lookup')),
        startsWith('Koneksi internet bermasalah'),
      );
      expect(
        pesanGagalOtp(
          const AuthException('boom', statusCode: '500', code: 'unexpected'),
        ),
        'Verifikasi gagal. Silakan coba beberapa saat lagi.',
      );
    });
  });

  test('detikTungguKirimUlang membaca sisa detik dari Supabase', () {
    expect(detikTungguKirimUlang(_terlaluCepat), 42);
    expect(detikTungguKirimUlang(_kodeSalah), isNull);
    expect(detikTungguKirimUlang(Exception('x')), isNull);
  });

  group('VerifyEmailScreen', () {
    testWidgets('menampilkan email & hitung mundur kirim ulang', (
      tester,
    ) async {
      await _pasang(tester, _AuthPalsu());

      expect(
        find.textContaining('budi@contoh.id', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Kirim ulang kode dalam 60s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Kirim ulang kode dalam 59s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Kirim ulang kode'), findsOneWidget);
    });

    testWidgets('kode salah: pesan galat, isian dikosongkan', (tester) async {
      final auth = _AuthPalsu(galatVerifikasi: _kodeSalah);
      await _pasang(tester, auth);

      await tester.enterText(find.byType(Pinput), '000000');
      await tester.pump();
      await tester.pump();

      expect(auth.verifikasi, [('budi@contoh.id', '000000')]);
      expect(find.textContaining('Kode salah atau sudah'), findsOneWidget);
      final pin = tester.widget<Pinput>(find.byType(Pinput));
      expect(pin.controller!.text, isEmpty);
      expect(pin.forceErrorState, isTrue);

      // Mengetik lagi menghapus pesan galat.
      await tester.enterText(find.byType(Pinput), '1');
      await tester.pump();
      expect(find.textContaining('Kode salah atau sudah'), findsNothing);
    });

    testWidgets('kode kurang dari 6 digit tidak dikirim', (tester) async {
      final auth = _AuthPalsu();
      await _pasang(tester, auth);

      await tester.enterText(find.byType(Pinput), '123');
      await tester.tap(find.text('Verifikasi').last);
      await tester.pump();

      expect(auth.verifikasi, isEmpty);
      expect(find.text('Masukkan 6 digit kode dari email.'), findsOneWidget);
    });

    testWidgets('kode benar: SnackBar berhasil', (tester) async {
      final auth = _AuthPalsu();
      await _pasang(tester, auth);

      await tester.enterText(find.byType(Pinput), '123456');
      await tester.pump();
      await tester.pump();

      expect(auth.verifikasi, [('budi@contoh.id', '123456')]);
      expect(
        find.text('Email berhasil diverifikasi. Selamat datang!'),
        findsOneWidget,
      );
    });

    testWidgets('kirim ulang: kode dikirim, hitung mundur mulai lagi', (
      tester,
    ) async {
      final auth = _AuthPalsu();
      await _pasang(tester, auth);

      await tester.pump(const Duration(seconds: 60));
      await tester.tap(find.text('Kirim ulang kode'));
      await tester.pump();

      expect(auth.kirimUlang, 1);
      expect(find.text('Kirim ulang kode dalam 60s'), findsOneWidget);
      expect(
        find.text('Kode baru telah dikirim ke budi@contoh.id.'),
        findsOneWidget,
      );
    });

    testWidgets('kirim ulang terlalu cepat: ikuti sisa detik Supabase', (
      tester,
    ) async {
      final auth = _AuthPalsu(galatKirimUlang: _terlaluCepat);
      await _pasang(tester, auth);

      await tester.pump(const Duration(seconds: 60));
      await tester.tap(find.text('Kirim ulang kode'));
      await tester.pump();

      expect(find.text('Kirim ulang kode dalam 42s'), findsOneWidget);
      expect(find.textContaining('Terlalu banyak percobaan'), findsOneWidget);
    });
  });
}
