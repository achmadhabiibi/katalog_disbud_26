import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pinput/pinput.dart';

import '../services/auth_service.dart';

// ============================================================
// VERIFIKASI EMAIL (KODE OTP PENDAFTARAN)
// ============================================================
//
// Dibuka RegisterScreen bila 'Confirm email' aktif di Supabase
// (signUp tanpa sesi). Pengguna memasukkan kode 6 digit dari email;
// verifyOTP yang berhasil membuat sesi (event signedIn), lalu
// LoginScreen di bawah layar ini yang bernavigasi -- ke beranda /
// dashboard, atau kembali ke halaman asal -- dan ikut menutup layar
// daftar & layar ini, sama seperti pendaftaran tanpa verifikasi.
//
// Supabase: template email 'Confirm signup' harus memuat {{ .Token }}
// dan 'Email OTP Length' = [VerifyEmailScreen.panjangKode].
// ============================================================

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, required this.email, this.authService});

  final String email;

  /// Untuk pengujian; bawaannya [AuthService].
  final AuthService? authService;

  static const panjangKode = 6;

  /// Jeda kirim ulang, sama dengan batas bawaan Supabase.
  static const jedaKirimUlang = 60;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  static const _orange = Color(0xFFFF7A00);
  static const _background = Color(0xFFFFFAF4);

  late final AuthService _auth = widget.authService ?? AuthService();

  final _kode = TextEditingController();
  final _fokus = FocusNode();

  // Seperti layar daftar: hanya bagian yang berubah yang dibangun ulang.
  final _memuat = ValueNotifier<bool>(false);
  final _mengirimUlang = ValueNotifier<bool>(false);
  final _galat = ValueNotifier<String?>(null);
  final _sisaDetik = ValueNotifier<int>(VerifyEmailScreen.jedaKirimUlang);

  Timer? _hitungMundur;
  Timer? _cadanganNavigasi;

  @override
  void initState() {
    super.initState();
    // Kode baru saja dikirim saat mendaftar.
    _mulaiHitungMundur(VerifyEmailScreen.jedaKirimUlang);
  }

  @override
  void dispose() {
    _hitungMundur?.cancel();
    _cadanganNavigasi?.cancel();
    _kode.dispose();
    _fokus.dispose();
    _memuat.dispose();
    _mengirimUlang.dispose();
    _galat.dispose();
    _sisaDetik.dispose();
    super.dispose();
  }

  void _mulaiHitungMundur(int detik) {
    _hitungMundur?.cancel();
    _sisaDetik.value = detik;
    _hitungMundur = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_sisaDetik.value <= 1) {
        t.cancel();
        _sisaDetik.value = 0;
      } else {
        _sisaDetik.value--;
      }
    });
  }

  // ---------------------------------------------------------
  // Verifikasi
  // ---------------------------------------------------------

  Future<void> _verifikasi() async {
    final kode = _kode.text.trim();
    if (_memuat.value) return;
    if (kode.length != VerifyEmailScreen.panjangKode) {
      _galat.value =
          'Masukkan ${VerifyEmailScreen.panjangKode} digit kode dari email.';
      return;
    }

    FocusScope.of(context).unfocus();
    _galat.value = null;
    _memuat.value = true;

    try {
      await _auth.verifikasiEmail(email: widget.email, kode: kode);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Email berhasil diverifikasi. Selamat datang!'),
          backgroundColor: Colors.green,
        ),
      );

      // Tombol tetap memutar sampai LoginScreen bernavigasi (lihat
      // keterangan di atas). Cadangan bila tidak ada yang bernavigasi,
      // mis. jaringan putus saat menentukan rute akun.
      _cadanganNavigasi = Timer(const Duration(seconds: 8), () {
        if (mounted) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil('/home', (route) => false);
        }
      });
    } catch (e) {
      debugPrint('[VerifikasiEmail] Gagal: $e');
      if (!mounted) return;
      _memuat.value = false;
      _kode.clear();
      _galat.value = pesanGagalOtp(e);
      _fokus.requestFocus();
    }
  }

  // ---------------------------------------------------------
  // Kirim ulang
  // ---------------------------------------------------------

  Future<void> _kirimUlang() async {
    if (_mengirimUlang.value || _sisaDetik.value > 0) return;

    _mengirimUlang.value = true;
    try {
      await _auth.kirimUlangKodeDaftar(email: widget.email);
      if (!mounted) return;
      _galat.value = null;
      _kode.clear();
      _mulaiHitungMundur(VerifyEmailScreen.jedaKirimUlang);
      _info('Kode baru telah dikirim ke ${widget.email}.');
    } catch (e) {
      debugPrint('[VerifikasiEmail] Kirim ulang gagal: $e');
      if (!mounted) return;
      // Terlalu cepat: ikuti sisa waktu dari Supabase.
      final tunggu = detikTungguKirimUlang(e);
      if (tunggu != null) _mulaiHitungMundur(tunggu);
      _info(pesanGagalOtp(e), galat: true);
    } finally {
      if (mounted) _mengirimUlang.value = false;
    }
  }

  void _info(String pesan, {bool galat = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: galat ? Colors.red.shade700 : null,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ---------------------------------------------------------
  // Tampilan
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        title: const Text(
          'Verifikasi Email',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: _orange.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.mark_email_unread_outlined,
                  color: _orange,
                  size: 32,
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                'Cek email Anda',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
              ),

              const SizedBox(height: 8),

              Text.rich(
                TextSpan(
                  text:
                      'Masukkan ${VerifyEmailScreen.panjangKode} digit kode '
                      'yang kami kirim ke ',
                  children: [
                    TextSpan(
                      text: widget.email,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
                style: TextStyle(color: Colors.grey.shade600, height: 1.5),
              ),

              const SizedBox(height: 30),

              _isianKode(),

              const SizedBox(height: 28),

              _tombolVerifikasi(),

              const SizedBox(height: 18),

              Center(child: _kirimUlangBaris()),

              const SizedBox(height: 22),

              Text(
                'Tidak menerima email? Periksa folder spam atau promosi.',
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 4),

              TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: const Text(
                  'Salah email? Ubah alamat email',
                  style: TextStyle(color: _orange, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Enam kotak kode; lebar kotak menyesuaikan layar (muat di 320 dp).
  Widget _isianKode() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const jarak = 8.0;
        const n = VerifyEmailScreen.panjangKode;
        final lebar = ((constraints.maxWidth - jarak * (n - 1)) / n).clamp(
          36.0,
          52.0,
        );

        final dasar = PinTheme(
          width: lebar,
          height: 58,
          textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade300),
          ),
        );

        return ValueListenableBuilder<String?>(
          valueListenable: _galat,
          builder: (context, galat, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Pinput(
                length: n,
                controller: _kode,
                focusNode: _fokus,
                autofocus: true,
                defaultPinTheme: dasar,
                focusedPinTheme: dasar.copyBorderWith(
                  border: Border.all(color: _orange, width: 2),
                ),
                errorPinTheme: dasar.copyBorderWith(
                  border: Border.all(color: Colors.red.shade700, width: 1.5),
                ),
                separatorBuilder: (_) => const SizedBox(width: jarak),
                forceErrorState: galat != null,
                // Pesan galat hilang saat pengguna mulai mengetik lagi,
                // bukan saat isian dikosongkan setelah kode salah.
                onChanged: (nilai) {
                  if (nilai.isNotEmpty && _galat.value != null) {
                    _galat.value = null;
                  }
                },
                onCompleted: (_) => _verifikasi(),
              ),
              if (galat != null) ...[
                const SizedBox(height: 12),
                Text(
                  galat,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _tombolVerifikasi() {
    return RepaintBoundary(
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ValueListenableBuilder<bool>(
          valueListenable: _memuat,
          builder: (context, memuat, _) => ElevatedButton(
            onPressed: memuat ? null : _verifikasi,
            style: ElevatedButton.styleFrom(
              backgroundColor: _orange,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _orange,
              disabledForegroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: memuat
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : const Text(
                    'Verifikasi',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ),
    );
  }

  /// "Kirim ulang kode dalam 60s", lalu tombol kirim ulang.
  Widget _kirimUlangBaris() {
    return ValueListenableBuilder<int>(
      valueListenable: _sisaDetik,
      builder: (context, sisa, _) {
        if (sisa > 0) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Kirim ulang kode dalam ${sisa}s',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
          );
        }
        return ValueListenableBuilder<bool>(
          valueListenable: _mengirimUlang,
          builder: (context, mengirim, _) => TextButton(
            onPressed: mengirim ? null : _kirimUlang,
            child: Text(
              mengirim ? 'Mengirim...' : 'Kirim ulang kode',
              style: const TextStyle(
                color: _orange,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      },
    );
  }
}
