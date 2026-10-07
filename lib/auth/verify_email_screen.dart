import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/form_kode_otp.dart';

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

  static const panjangKode = FormKodeOtp.panjang;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  static const _orange = Color(0xFFFF7A00);
  static const _background = Color(0xFFFFFAF4);

  late final AuthService _auth = widget.authService ?? AuthService();

  Timer? _cadanganNavigasi;

  @override
  void dispose() {
    _cadanganNavigasi?.cancel();
    super.dispose();
  }

  Future<void> _verifikasi(String kode) async {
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
        Navigator.of(context).pushNamedAndRemoveUntil('/home', (r) => false);
      }
    });
  }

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

              FormKodeOtp(
                onVerifikasi: _verifikasi,
                onKirimUlang: () =>
                    _auth.kirimUlangKodeDaftar(email: widget.email),
                pesanTerkirim: 'Kode baru telah dikirim ke ${widget.email}.',
              ),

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
}
