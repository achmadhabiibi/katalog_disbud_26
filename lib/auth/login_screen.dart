import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pinput/pinput.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_ui.dart';
import '../widgets/ornamen_budaya.dart';
import '../widgets/tombol_google.dart';
import 'admin_login_screen.dart';

// ============================================================
// LAYAR MASUK PENGGUNA (EMAIL OTP + GOOGLE)
// ============================================================
// Dua langkah dalam satu layar:
//   1. Email  : isi email -> "Kirim Kode OTP", atau masuk dengan Google
//   2. Kode   : 6 kotak PIN, hitung mundur kirim ulang 60 detik,
//               dan tautan untuk mengubah email
// Email yang belum terdaftar otomatis dibuatkan akun saat kode
// diverifikasi, jadi tidak ada lagi layar daftar/lupa sandi.
// Komponen bersama: widgets/auth_ui.dart & widgets/ornamen_budaya.dart
// (juga dipakai portal pengelola, yang tetap memakai kata sandi).
// ============================================================

const _jingga = Color(0xFFE0530A);
const _tinta = Color(0xFF1F2937);

/// Harus sama dengan "Email OTP Length" di Supabase > Authentication.
const _panjangKode = 6;

/// Jeda kirim ulang; sama dengan batas bawaan Supabase per email.
const _jedaKirimUlang = 60;

enum _Langkah { email, kode }

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.kembaliSetelahLogin = false,
    this.alasan,
    this.mulaiDariDaftar = false,
  });

  /// true saat dibuka dari pastikanLogin(): setelah login berhasil layar
  /// ini ditutup dengan hasil `true` sehingga pengguna kembali ke
  /// halaman sebelumnya dan aksinya (pesan, booking, dll) berlanjut.
  final bool kembaliSetelahLogin;

  /// Penjelasan singkat kenapa login diperlukan (mode kembali).
  final String? alasan;

  /// Dibuka dari tombol "Daftar Akun Baru": alurnya sama (OTP membuat
  /// akun otomatis), hanya judulnya yang menyesuaikan.
  final bool mulaiDariDaftar;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService();

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _kodeController = TextEditingController();
  final _kodeFocus = FocusNode();

  _Langkah _langkah = _Langkah.email;

  /// Email yang terakhir dikirimi kode (ditampilkan di langkah kode).
  String _emailTerkirim = '';

  bool _mengirim = false;
  bool _memverifikasi = false;
  String? _errorKode;

  Timer? _timer;
  int _sisaDetik = 0;

  // Dipakai supaya navigasi setelah login tidak dobel dijalankan
  // (pemanggilan langsung + event signedIn).
  bool _sudahNavigasiDariAuthState = false;
  StreamSubscription<AuthState>? _authStateSub;

  bool get _sibuk => _mengirim || _memverifikasi;

  @override
  void initState() {
    super.initState();

    // Login Google lewat browser (web / Web Client ID kosong) hanya
    // terdeteksi dari event ini.
    _authStateSub = Supabase.instance.client.auth.onAuthStateChange.listen((
      data,
    ) {
      if (data.event == AuthChangeEvent.signedIn) {
        _lanjutkanSetelahLogin();
      }
    });
  }

  @override
  void dispose() {
    _authStateSub?.cancel();
    _timer?.cancel();
    _emailController.dispose();
    _kodeController.dispose();
    _kodeFocus.dispose();
    super.dispose();
  }

  /// Tutup layar login lalu kembali ke halaman asal dengan hasil [berhasil].
  void _kembali(bool berhasil) {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    navigator.popUntil((r) => r == route || r.isFirst);
    if (navigator.canPop()) navigator.pop(berhasil);
  }

  // =========================================================
  // NAVIGASI SETELAH LOGIN BERHASIL
  // =========================================================

  Future<void> _lanjutkanSetelahLogin() async {
    if (_sudahNavigasiDariAuthState || !mounted) return;

    _sudahNavigasiDariAuthState = true;
    _timer?.cancel();

    try {
      final rute = await _authService.ruteAwal();

      if (!mounted) return;

      // Pelanggan yang login di tengah jalan dikembalikan ke halaman
      // asal; admin/pengelola tetap diarahkan ke dashboard-nya.
      if (widget.kembaliSetelahLogin && rute == '/home') {
        debugPrint('[Login] Kembali ke halaman sebelumnya');
        _kembali(true);
        return;
      }

      Navigator.of(context).pushNamedAndRemoveUntil(rute, (route) => false);
    } catch (e, st) {
      debugPrint('[Login] Gagal menentukan rute setelah login: $e\n$st');
      if (!mounted) return;
      if (widget.kembaliSetelahLogin) {
        _kembali(true);
        return;
      }
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
    }
  }

  // =========================================================
  // KIRIM KODE OTP
  // =========================================================

  Future<void> _kirimKode() async {
    if (_sibuk) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim().toLowerCase();

    // Masih dalam jeda untuk email yang sama: cukup buka langkah kode.
    if (email == _emailTerkirim && _sisaDetik > 0) {
      _bukaLangkahKode();
      return;
    }

    setState(() => _mengirim = true);
    try {
      await _authService.kirimKodeOtp(email: email);
      if (!mounted) return;

      _emailTerkirim = email;
      _mulaiHitungMundur(_jedaKirimUlang);
      _bukaLangkahKode();
      _tampilkanPesan('Kode verifikasi dikirim ke $email', sukses: true);
    } on AuthException catch (e) {
      debugPrint('[OTP] Kirim gagal: ${e.statusCode} ${e.code} ${e.message}');
      if (!mounted) return;
      final tunggu = _detikTunggu(e);
      if (tunggu != null && email == _emailTerkirim) {
        // Kode sebelumnya masih berlaku; lanjutkan saja dengan jeda dari server.
        _mulaiHitungMundur(tunggu);
        _bukaLangkahKode();
        return;
      }
      _tampilkanPesan(_pesanError(e));
    } catch (e) {
      debugPrint('[OTP] Kirim gagal: $e');
      if (!mounted) return;
      _tampilkanPesan(
        'Gagal mengirim kode. Periksa koneksi internet Anda lalu coba lagi.',
      );
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  Future<void> _kirimUlang() async {
    if (_sibuk || _sisaDetik > 0) return;

    setState(() {
      _mengirim = true;
      _errorKode = null;
    });
    try {
      await _authService.kirimKodeOtp(email: _emailTerkirim);
      if (!mounted) return;
      _kodeController.clear();
      _mulaiHitungMundur(_jedaKirimUlang);
      _kodeFocus.requestFocus();
      _tampilkanPesan('Kode baru telah dikirim', sukses: true);
    } on AuthException catch (e) {
      debugPrint('[OTP] Kirim ulang gagal: ${e.statusCode} ${e.message}');
      if (!mounted) return;
      final tunggu = _detikTunggu(e);
      if (tunggu != null) _mulaiHitungMundur(tunggu);
      _tampilkanPesan(_pesanError(e));
    } catch (e) {
      debugPrint('[OTP] Kirim ulang gagal: $e');
      if (!mounted) return;
      _tampilkanPesan('Gagal mengirim ulang kode. Periksa koneksi internet.');
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  // =========================================================
  // VERIFIKASI KODE
  // =========================================================

  Future<void> _verifikasi([String? isian]) async {
    if (_sibuk) return;

    final kode = (isian ?? _kodeController.text).trim();
    if (kode.length != _panjangKode) {
      setState(() => _errorKode = 'Masukkan $_panjangKode digit kode');
      return;
    }

    setState(() {
      _memverifikasi = true;
      _errorKode = null;
    });
    try {
      await _authService.verifikasiKodeOtp(email: _emailTerkirim, kode: kode);
      if (!mounted) return;
      _tampilkanPesan('Berhasil masuk. Selamat datang!', sukses: true);
      await _lanjutkanSetelahLogin();
    } on AuthException catch (e) {
      debugPrint(
        '[OTP] Verifikasi gagal: ${e.statusCode} ${e.code} '
        '${e.message}',
      );
      if (!mounted) return;
      setState(() => _errorKode = _pesanError(e));
      _kodeController.clear();
      _kodeFocus.requestFocus();
    } catch (e) {
      debugPrint('[OTP] Verifikasi gagal: $e');
      if (!mounted) return;
      _tampilkanPesan(
        'Gagal memverifikasi kode. Periksa koneksi internet Anda.',
      );
    } finally {
      if (mounted) setState(() => _memverifikasi = false);
    }
  }

  // =========================================================
  // PERPINDAHAN LANGKAH & HITUNG MUNDUR
  // =========================================================

  void _bukaLangkahKode() {
    setState(() {
      _langkah = _Langkah.kode;
      _errorKode = null;
      _kodeController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _kodeFocus.requestFocus();
    });
  }

  /// Kembali ke langkah email. Hitung mundur tetap berjalan supaya
  /// email yang sama tidak bisa langsung meminta kode lagi.
  void _ubahEmail() {
    if (_memverifikasi) return;
    setState(() {
      _langkah = _Langkah.email;
      _errorKode = null;
    });
  }

  void _mulaiHitungMundur(int detik) {
    _timer?.cancel();
    setState(() => _sisaDetik = detik);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _sisaDetik--);
      if (_sisaDetik <= 0) timer.cancel();
    });
  }

  // =========================================================
  // PESAN ERROR
  // =========================================================

  /// Supabase menolak permintaan kode yang terlalu cepat dengan pesan
  /// "...only request this after 42 seconds."; ambil angkanya.
  int? _detikTunggu(AuthException e) {
    if (e.statusCode != '429') return null;
    final cocok = RegExp(r'(\d+)\s*second').firstMatch(e.message);
    final detik = int.tryParse(cocok?.group(1) ?? '');
    return detik ?? _jedaKirimUlang;
  }

  String _pesanError(AuthException e) {
    final pesan = e.message.toLowerCase();
    final code = e.code ?? '';

    if (code == 'otp_expired' ||
        pesan.contains('expired') ||
        pesan.contains('invalid') && pesan.contains('token')) {
      return 'Kode salah atau sudah kedaluwarsa.';
    }
    if (e.statusCode == '429' || code.contains('rate_limit')) {
      final detik = _detikTunggu(e);
      return detik != null
          ? 'Terlalu sering meminta kode. Coba lagi dalam $detik detik.'
          : 'Terlalu sering meminta kode. Tunggu sebentar lalu coba lagi.';
    }
    if (code == 'email_address_invalid' || pesan.contains('invalid email')) {
      return 'Alamat email tidak valid.';
    }
    if (code == 'otp_disabled' ||
        code == 'signup_disabled' ||
        pesan.contains('signups not allowed')) {
      return 'Masuk dengan kode email sedang tidak tersedia.';
    }
    return e.message;
  }

  void _tampilkanPesan(String pesan, {bool sukses = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              sukses
                  ? Icons.check_circle_outline_rounded
                  : Icons.info_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                pesan,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: sukses ? _tinta : AppColors.danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Tombol kembali di langkah kode kembali ke langkah email.
      canPop: _langkah == _Langkah.email,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _ubahEmail();
      },
      child: Scaffold(
        backgroundColor: AppColors.cream,
        extendBodyBehindAppBar: true,
        // Mode kembali: bisa ditutup untuk lanjut menjelajah sebagai tamu.
        appBar: widget.kembaliSetelahLogin
            ? AppBar(
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                automaticallyImplyLeading: false,
                actions: [
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => _kembali(false),
                    icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                  ),
                  const SizedBox(width: 4),
                ],
              )
            : null,
        body: DecoratedBox(
          decoration: latarMasuk,
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(28, 28, 28, 20),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ..._buildKepala(),
                            const SizedBox(height: 32),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, animasi) =>
                                  FadeTransition(
                                    opacity: animasi,
                                    child: SlideTransition(
                                      position: Tween(
                                        begin: const Offset(0.06, 0),
                                        end: Offset.zero,
                                      ).animate(animasi),
                                      child: child,
                                    ),
                                  ),
                              child: _langkah == _Langkah.email
                                  ? _buildLangkahEmail()
                                  : _buildLangkahKode(),
                            ),
                            const SizedBox(height: 28),
                            ..._buildTautan(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const PitaGigiBalang(opasitas: 0.22),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Kepala: logo ringkas melayang tanpa kotak ──
  List<Widget> _buildKepala() {
    final langkahKode = _langkah == _Langkah.kode;
    final judul = langkahKode
        ? 'Cek Email Anda'
        : widget.mulaiDariDaftar
        ? 'Buat Akun Baru'
        : 'Selamat Datang';
    final subjudul = langkahKode
        ? 'Masukkan kode $_panjangKode digit yang kami kirim ke email Anda.'
        : widget.alasan ??
              'Masuk atau daftar dengan email untuk memesan pertunjukan '
                  'sanggar dan karya tari pilihan.';

    return [
      Center(
        child: Image.asset(
          'assets/images/logo.png',
          width: 104,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const SizedBox(
            height: 48,
            child: Icon(
              Icons.account_balance_rounded,
              size: 34,
              color: AppColors.orangeDeep,
            ),
          ),
        ),
      ),
      const SizedBox(height: 22),
      const Center(child: GarisOrnamen(lebar: 104)),
      const SizedBox(height: 20),
      const Text(
        'KATALOG SENI & BUDAYA',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 3,
          color: AppColors.orangeDeep,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        judul,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: _tinta,
          letterSpacing: -0.5,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        subjudul,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13.5,
          height: 1.55,
          color: AppColors.inkSoft,
        ),
      ),
    ];
  }

  // ── Langkah 1: email + Google ──
  Widget _buildLangkahEmail() {
    return Form(
      key: _formKey,
      child: Column(
        key: const ValueKey(_Langkah.email),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LabelIsian('Email'),
          TextFormField(
            controller: _emailController,
            enabled: !_mengirim,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            onFieldSubmitted: (_) => _kirimKode(),
            style: gayaIsian.copyWith(color: _tinta),
            decoration: dekorasiIsian(hint: 'nama@email.com').copyWith(
              prefixIcon: const Icon(
                Icons.mail_outline_rounded,
                color: AppColors.muted,
                size: 20,
              ),
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isEmpty) return 'Silakan isi alamat email Anda';
              final pola = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
              if (!pola.hasMatch(email)) return 'Format email tidak valid';
              return null;
            },
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.only(left: 2),
            child: Text(
              'Belum punya akun? Akun dibuat otomatis saat kode diverifikasi.',
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: AppColors.muted,
              ),
            ),
          ),
          const SizedBox(height: 26),
          TombolGradasi(
            label: 'Kirim Kode OTP',
            memuat: _mengirim,
            onTap: _kirimKode,
          ),
          const SizedBox(height: 22),
          const _PemisahAtau(),
          const SizedBox(height: 22),
          TombolMasukGoogle(
            aktif: !_sibuk,
            onBerhasil: _lanjutkanSetelahLogin,
            onGagal: _tampilkanPesan,
          ),
        ],
      ),
    );
  }

  // ── Langkah 2: kode OTP ──
  Widget _buildLangkahKode() {
    final radius = BorderRadius.circular(12);
    final kotakDasar = PinTheme(
      textStyle: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: _tinta,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(color: AppColors.greyLight),
      ),
    );

    return Column(
      key: const ValueKey(_Langkah.kode),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Email tujuan + tombol ubah
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: radius,
            border: Border.all(color: AppColors.greyLight),
          ),
          child: Row(
            children: [
              const Icon(Icons.mail_outline_rounded, size: 18, color: _jingga),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _emailTerkirim,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _tinta,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _memverifikasi ? null : _ubahEmail,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Ubah'),
                style: TextButton.styleFrom(
                  foregroundColor: _jingga,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 36),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        LayoutBuilder(
          builder: (context, batas) {
            // 6 kotak + 5 jarak harus muat di layar 320-360 dp.
            const jarak = 8.0;
            final lebar =
                ((batas.maxWidth - jarak * (_panjangKode - 1)) / _panjangKode)
                    .clamp(36.0, 50.0);
            final kotak = kotakDasar.copyWith(width: lebar, height: lebar + 8);

            return Center(
              child: Pinput(
                length: _panjangKode,
                controller: _kodeController,
                focusNode: _kodeFocus,
                enabled: !_memverifikasi,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                separatorBuilder: (_) => const SizedBox(width: jarak),
                hapticFeedbackType: HapticFeedbackType.lightImpact,
                closeKeyboardWhenCompleted: false,
                defaultPinTheme: kotak,
                focusedPinTheme: kotak.copyDecorationWith(
                  color: const Color(0xFFFFF4EE),
                  border: Border.all(color: _jingga, width: 2),
                ),
                submittedPinTheme: kotak.copyDecorationWith(
                  border: Border.all(color: _jingga.withValues(alpha: 0.5)),
                ),
                errorPinTheme: kotak.copyDecorationWith(
                  color: const Color(0xFFFFF1F0),
                  border: Border.all(color: AppColors.danger, width: 1.5),
                ),
                forceErrorState: _errorKode != null,
                errorText: _errorKode,
                errorTextStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.danger,
                ),
                // Error tetap tampil sampai pengguna mengetik digit baru
                // (clear() setelah kode salah juga memicu onChanged('')).
                onChanged: (isian) {
                  if (_errorKode != null && isian.isNotEmpty) {
                    setState(() => _errorKode = null);
                  }
                },
                onCompleted: _verifikasi,
              ),
            );
          },
        ),
        const SizedBox(height: 26),
        TombolGradasi(
          label: 'Verifikasi & Masuk',
          memuat: _memverifikasi,
          onTap: _verifikasi,
        ),
        const SizedBox(height: 18),
        _buildKirimUlang(),
      ],
    );
  }

  Widget _buildKirimUlang() {
    if (_mengirim) {
      return const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: _jingga),
        ),
      );
    }

    if (_sisaDetik > 0) {
      final menit = _sisaDetik ~/ 60;
      final detik = (_sisaDetik % 60).toString().padLeft(2, '0');
      return Text.rich(
        TextSpan(
          text: 'Kirim ulang kode dalam ',
          children: [
            TextSpan(
              text: '$menit:$detik',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: _jingga,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
      );
    }

    // Wrap: turun baris di layar sempit / ukuran huruf besar.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      children: [
        const Text(
          'Tidak menerima kode?',
          style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
        ),
        TautanJingga(
          label: 'Kirim ulang',
          ukuran: 13,
          onTap: _memverifikasi ? () {} : _kirimUlang,
        ),
      ],
    );
  }

  // ── Tautan: jelajah sebagai tamu, portal pengelola ──
  List<Widget> _buildTautan() => [
    if (!widget.kembaliSetelahLogin)
      Center(
        child: TextButton(
          onPressed: () => Navigator.of(
            context,
          ).pushNamedAndRemoveUntil('/home', (r) => false),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.ink,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          child: const Text(
            'Jelajahi tanpa masuk',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    const SizedBox(height: 12),
    Center(
      child: TextButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.muted,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        child: const Text(
          'Masuk sebagai Pengelola / Admin',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    ),
  ];
}

class _PemisahAtau extends StatelessWidget {
  const _PemisahAtau();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Divider(color: AppColors.greyLight, height: 1)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'atau',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(child: Divider(color: AppColors.greyLight, height: 1)),
      ],
    );
  }
}
