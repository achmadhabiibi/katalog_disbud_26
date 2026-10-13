import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pinput/pinput.dart';

import '../services/auth_service.dart';
import '../l10n/localized_text.dart';

// ============================================================
// FORM KODE OTP (6 DIGIT)
// ============================================================
//
// Isian kode dari email + tombol + "Kirim ulang kode dalam 60s".
// Dipakai verifikasi email pendaftaran (VerifyEmailScreen) dan reset
// password (ResetPasswordScreen). Pemanggil cukup menyediakan cara
// memverifikasi dan mengirim ulang; galat ditampilkan di sini lewat
// pesanGagalOtp.
// ============================================================

class FormKodeOtp extends StatefulWidget {
  const FormKodeOtp({
    super.key,
    required this.onVerifikasi,
    required this.onKirimUlang,
    required this.pesanTerkirim,
    this.labelTombol,
  });

  /// Melempar galat bila kode ditolak. Bila berhasil, tombol tetap
  /// memutar: pemanggil yang berpindah layar / langkah.
  final Future<void> Function(String kode) onVerifikasi;

  /// Kirim kode baru ke email.
  final Future<void> Function() onKirimUlang;

  /// SnackBar setelah kode baru terkirim.
  final String pesanTerkirim;

  final String? labelTombol;

  static const panjang = 6;

  /// Jeda kirim ulang, sama dengan batas bawaan Supabase. Hitung mundur
  /// dimulai saat form tampil karena kode baru saja dikirim.
  static const jedaKirimUlang = 60;

  @override
  State<FormKodeOtp> createState() => _FormKodeOtpState();
}

class _FormKodeOtpState extends State<FormKodeOtp> {
  static const _orange = Color(0xFFFF7A00);

  final _kode = TextEditingController();
  final _fokus = FocusNode();

  // Hanya bagian yang berubah yang dibangun ulang.
  final _memuat = ValueNotifier<bool>(false);
  final _mengirimUlang = ValueNotifier<bool>(false);
  final _galat = ValueNotifier<String?>(null);
  final _sisaDetik = ValueNotifier<int>(FormKodeOtp.jedaKirimUlang);

  Timer? _hitungMundur;

  @override
  void initState() {
    super.initState();
    _mulaiHitungMundur(FormKodeOtp.jedaKirimUlang);
  }

  @override
  void dispose() {
    _hitungMundur?.cancel();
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

  Future<void> _verifikasi() async {
    final kode = _kode.text.trim();
    if (_memuat.value) return;
    if (kode.length != FormKodeOtp.panjang) {
      _galat.value = tr(
        'Masukkan ${FormKodeOtp.panjang} digit kode dari email.',
        'Enter the ${FormKodeOtp.panjang}-digit code from the email.',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    _galat.value = null;
    _memuat.value = true;

    try {
      await widget.onVerifikasi(kode);
    } catch (e) {
      debugPrint('[KodeOtp] Verifikasi gagal: $e');
      if (!mounted) return;
      _memuat.value = false;
      // Kosongkan dulu: onChanged('') tidak menghapus pesan galat.
      _kode.clear();
      _galat.value = pesanGagalOtp(e);
      _fokus.requestFocus();
    }
  }

  Future<void> _kirimUlang() async {
    if (_mengirimUlang.value || _sisaDetik.value > 0) return;

    _mengirimUlang.value = true;
    try {
      await widget.onKirimUlang();
      if (!mounted) return;
      _galat.value = null;
      _kode.clear();
      _mulaiHitungMundur(FormKodeOtp.jedaKirimUlang);
      _info(widget.pesanTerkirim);
    } catch (e) {
      debugPrint('[KodeOtp] Kirim ulang gagal: $e');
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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _isianKode(),
        const SizedBox(height: 28),
        _tombolVerifikasi(),
        const SizedBox(height: 18),
        Center(child: _kirimUlangBaris()),
      ],
    );
  }

  /// Enam kotak kode; lebar kotak menyesuaikan layar (muat di 320 dp).
  Widget _isianKode() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const jarak = 8.0;
        const n = FormKodeOtp.panjang;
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
                : Text(
                    widget.labelTombol ?? tr('Verifikasi', 'Verify'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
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
              tr('Kirim ulang kode dalam ${sisa}s', 'Resend code in ${sisa}s'),
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
          );
        }
        return ValueListenableBuilder<bool>(
          valueListenable: _mengirimUlang,
          builder: (context, mengirim, _) => TextButton(
            onPressed: mengirim ? null : _kirimUlang,
            child: Text(
              mengirim
                  ? tr('Mengirim...', 'Sending...')
                  : tr('Kirim ulang kode', 'Resend code'),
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
