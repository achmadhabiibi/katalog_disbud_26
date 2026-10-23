import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../pengelola/dashboard_pemusik_screen.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/lokasi.dart';
import '../widgets/auth_ui.dart';
import '../widgets/form_kode_otp.dart';
import '../widgets/input_daftar_chip.dart';
import '../l10n/localized_text.dart';

// ============================================================
// DAFTAR MANDIRI PENGELOLA PEMUSIK
// ============================================================
//
// Pengelola pemusik membuat akun sekaligus profil pemusiknya:
//   A. akun didaftarkan (AuthService.register -> auth.signUp); bila
//      'Confirm email' aktif, kode OTP diminta di layar ini juga
//      (langkah B & C butuh sesi login);
//   B+C. AuthService.daftarPengelolaPemusik: baris pemusik baru dan
//      user_roles (role 'pemusik', pemusik_id) lewat satu RPC;
//   lalu langsung ke Dashboard Pemusik.
//
// Email yang sudah terdaftar (mis. akun pelanggan) dicoba masuk dengan
// kata sandi yang diisi, lalu ditautkan ke pemusik baru.
//
// Dibuka dari "Pilih Kategori Pengelolaan" (kartu Beranda / Pengaturan,
// widgets/kartu_pengelolaan.dart), oleh akun yang sudah masuk maupun
// tamu. Layar ini sendiri yang pindah ke dashboard setelah profil
// tersimpan.
// ============================================================

class RegisterPemusikScreen extends StatefulWidget {
  const RegisterPemusikScreen({super.key});

  @override
  State<RegisterPemusikScreen> createState() => _RegisterPemusikScreenState();
}

class _RegisterPemusikScreenState extends State<RegisterPemusikScreen> {
  static const _saranGenre = [
    'Tradisional Betawi',
    'Gambang Kromong',
    'Keroncong',
    'Tanjidor',
    'Orkes Melayu',
    'Dangdut',
    'Pop',
    'Jazz',
    'Gamelan',
    'Kontemporer',
  ];

  static const _saranAlat = [
    'Vokal',
    'Gitar',
    'Keyboard',
    'Biola',
    'Suling',
    'Gendang',
    'Rebana',
    'Gambang',
    'Tehyan',
    'Kecapi',
  ];

  final _auth = AuthService();
  final _formKey = GlobalKey<FormState>();

  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _konfirmasi = TextEditingController();
  final _namaMusisi = TextEditingController();
  final _namaPanggung = TextEditingController();
  final _kontakWa = TextEditingController();
  final _genre = DaftarChipController(null);
  final _alat = DaftarChipController(null);
  String? _wilayah;

  final _memuat = ValueNotifier<bool>(false);
  final _sandiTersembunyi = ValueNotifier<bool>(true);
  final _konfirmasiTersembunyi = ValueNotifier<bool>(true);

  /// Email yang menunggu kode OTP pendaftaran; null = langkah formulir.
  String? _emailVerifikasi;

  /// Profil tersimpan & sedang pindah ke dashboard: sesi dipertahankan.
  bool _selesai = false;

  /// Sesi dibuat layar ini (daftar / masuk akun lama / kode OTP).
  bool _sesiDariLayarIni = false;

  /// Sesi sudah ada (akun dibuat / masuk) tetapi profil belum tersimpan:
  /// isian akun dikunci, Kirim cukup mengulang langkah B & C.
  bool get _sudahMasuk => _auth.currentUser != null;

  @override
  void dispose() {
    // Keluar sebelum profil tersimpan: jangan tinggalkan sesi akun tanpa
    // peran (tamu yang batal mendaftar kembali menjadi tamu).
    if (_sesiDariLayarIni && !_selesai && _sudahMasuk) {
      unawaited(_auth.logout());
    }
    _email.dispose();
    _sandi.dispose();
    _konfirmasi.dispose();
    _namaMusisi.dispose();
    _namaPanggung.dispose();
    _kontakWa.dispose();
    _genre.dispose();
    _alat.dispose();
    _memuat.dispose();
    _sandiTersembunyi.dispose();
    _konfirmasiTersembunyi.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // Validasi
  // ------------------------------------------------------------

  static String? _validasiEmail(String? v) {
    final email = v?.trim() ?? '';
    if (email.isEmpty) return tr('Email wajib diisi', 'Email is required');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return tr('Format email tidak valid', 'Invalid email format');
    }
    return null;
  }

  static String? _validasiSandi(String? v) {
    if (v == null || v.isEmpty) {
      return tr('Kata sandi wajib diisi', 'Password is required');
    }
    if (v.length < 6) return tr('Minimal 6 karakter', 'At least 6 characters');
    return null;
  }

  String? _validasiKonfirmasi(String? v) {
    if (v == null || v.isEmpty) {
      return tr(
        'Konfirmasi kata sandi wajib diisi',
        'Password confirmation is required',
      );
    }
    if (v != _sandi.text) {
      return tr('Kata sandi tidak sama', 'Passwords do not match');
    }
    return null;
  }

  static String? _validasiNama(String? v) {
    if (v == null || v.trim().isEmpty) {
      return tr('Nama musisi wajib diisi', 'Musician name is required');
    }
    return null;
  }

  static String? _validasiWa(String? v) {
    final angka = (v ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    if (angka.isEmpty) {
      return tr('Nomor WhatsApp wajib diisi', 'WhatsApp number is required');
    }
    if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(angka)) {
      return tr(
        'Nomor WhatsApp tidak valid (8-15 digit)',
        'Invalid WhatsApp number (8-15 digits)',
      );
    }
    return null;
  }

  // ------------------------------------------------------------
  // Aksi
  // ------------------------------------------------------------

  Future<void> _kirim() async {
    if (_memuat.value || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    if (_sudahMasuk) return _simpanProfil();

    _memuat.value = true;
    final email = _email.text.trim();
    try {
      // ---- A. Daftar akun ----
      final hasil = await _auth.register(
        email: email,
        password: _sandi.text,
        nama: _namaMusisi.text,
        dataTambahan: const {'daftar_pemusik': true},
      );
      _sesiDariLayarIni = !perluVerifikasiEmail(hasil);
      if (!mounted) return;
      if (perluVerifikasiEmail(hasil)) {
        _memuat.value = false;
        setState(() => _emailVerifikasi = email);
        return;
      }
    } catch (e) {
      debugPrint('[DaftarPemusik] signUp gagal: $e');
      if (!mounted) return;
      final terdaftar = e is AuthException && e.code == 'user_already_exists';
      if (!terdaftar || !await _masukAkunLama(email)) {
        _memuat.value = false;
        if (!terdaftar) {
          _galat(
            pesanGagalAuth(
              e,
              umum: tr(
                'Pendaftaran gagal. Silakan coba beberapa saat lagi.',
                'Registration failed. Please try again in a moment.',
              ),
            ),
          );
        }
        return;
      }
    }

    // Sesi sudah ada ('Confirm email' nonaktif / akun lama berhasil masuk).
    await _simpanProfil();
  }

  /// Email sudah terdaftar: coba masuk dengan kata sandi yang diisi agar
  /// akun itu ditautkan ke pemusik baru. true = sesi siap untuk langkah
  /// B & C. Selain itu pesan / layar kode sudah ditangani di sini.
  Future<bool> _masukAkunLama(String email) async {
    try {
      await _auth.login(email: email, password: _sandi.text);
      _sesiDariLayarIni = true;
      return true;
    } catch (e) {
      debugPrint('[DaftarPemusik] masuk akun lama gagal: $e');
      if (!mounted) return false;
      if (emailBelumDikonfirmasi(e)) {
        // Akun pernah didaftarkan tetapi kodenya belum dimasukkan.
        try {
          await _auth.kirimUlangKodeDaftar(email: email);
        } catch (e) {
          // Baru saja dikirim: kode itu masih berlaku.
          if (detikTungguKirimUlang(e) == null) {
            if (mounted) _galat(pesanGagalOtp(e));
            return false;
          }
        }
        if (mounted) setState(() => _emailVerifikasi = email);
        return false;
      }
      _galat(
        masalahKoneksi(e)
            ? pesanGagalAuth(e)
            : tr(
                'Email ini sudah terdaftar dan kata sandinya tidak sesuai. '
                    'Gunakan kata sandi akun tersebut atau email lain.',
                'This email is already registered and the password does '
                    'not match. Use that account\'s password or another email.',
              ),
      );
      return false;
    }
  }

  /// Kode OTP benar: kini ada sesi, jadi profil bisa disimpan.
  Future<void> _verifikasi(String kode) async {
    await _auth.verifikasiEmail(email: _emailVerifikasi!, kode: kode);
    _sesiDariLayarIni = true;
    if (!mounted) return;
    setState(() => _emailVerifikasi = null);
    // Di luar onVerifikasi: galat simpan profil tidak tampil sebagai
    // "kode salah" di formulir OTP.
    unawaited(_simpanProfil());
  }

  /// Langkah B & C, lalu ke Dashboard Pemusik.
  ///
  /// RPC daftar_pengelola_pemusik bersifat upsert untuk akun yang
  /// sedang login: akun yang sudah tertaut ke pemusik mendapat
  /// pemusik_id yang ada, jadi Daftar ulang (mis. setelah jaringan putus)
  /// aman dan langsung ke dashboard.
  Future<void> _simpanProfil() async {
    _memuat.value = true;
    try {
      final pemusikId = await _auth.daftarPengelolaPemusik(
        namaMusisi: _namaMusisi.text,
        namaPanggung: _namaPanggung.text,
        kontakWa: _kontakWa.text,
        wilayah: _wilayah,
        genreMusik: _genre.ambil(),
        alatMusik: _alat.ambil(),
      );
      if (!mounted) return;
      _selesai = true;
      // ScaffoldMessenger aplikasi: SnackBar tetap tampil di dashboard.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Profil pemusik berhasil disimpan. Selamat datang di '
                    'Dashboard Pemusik!',
                'Musician profile saved. Welcome to the Musician Dashboard!',
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      _bukaDashboard(pemusikId);
    } catch (e) {
      debugPrint('[DaftarPemusik] simpan profil gagal: $e');
      if (!mounted) return;
      _memuat.value = false;
      // Akun admin / pengelola sanggar ditolak server: jangan biarkan
      // akun itu tetap masuk di layar daftar.
      final aplikasi = e is AuthException && e.statusCode == null;
      if (aplikasi && AuthService.kodeDaftarPemusikDitolak.contains(e.code)) {
        await _auth.logout();
      }
      if (!mounted) return;
      // Isian akun terkunci / terbuka sesuai sesi terkini.
      setState(() {});
      _galat(
        aplikasi
            ? e.message
            : pesanGagalAuth(
                e,
                umum: tr(
                  'Profil pemusik gagal disimpan. Akun Anda sudah dibuat; '
                      'tekan Daftar lagi untuk mencoba ulang.',
                  'The musician profile could not be saved. Your account '
                      'was created; press Sign Up again to retry.',
                ),
              ),
      );
    }
  }

  void _bukaDashboard(String pemusikId) {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '/pemusik'),
        transitionDuration: const Duration(milliseconds: 150),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (_, _, _) => DashboardPemusikScreen(pemusikId: pemusikId),
        transitionsBuilder: (_, animasi, _, child) =>
            FadeTransition(opacity: animasi, child: child),
      ),
      (r) => false,
    );
  }

  void _galat(String pesan) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            pesan,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  // ------------------------------------------------------------
  // Tampilan
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.ink,
        leading: _emailVerifikasi == null
            ? null
            : IconButton(
                tooltip: tr('Kembali', 'Back'),
                onPressed: () => setState(() => _emailVerifikasi = null),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
      ),
      extendBodyBehindAppBar: true,
      body: DecoratedBox(
        decoration: latarMasuk,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: _emailVerifikasi == null
                    ? _buildForm()
                    : _buildVerifikasi(_emailVerifikasi!),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerifikasi(String email) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.mark_email_unread_outlined,
          color: AppColors.orange,
          size: 40,
        ),
        const SizedBox(height: 14),
        Text(
          tr('Verifikasi email Anda', 'Verify your email'),
          textAlign: TextAlign.center,
          style: gayaJudulMasuk,
        ),
        const SizedBox(height: 8),
        Text(
          tr(
            'Masukkan ${FormKodeOtp.panjang} digit kode yang kami kirim ke '
                '$email. Setelah terverifikasi, profil pemusik dibuat dan '
                'Dashboard Pemusik langsung terbuka.',
            'Enter the ${FormKodeOtp.panjang}-digit code we sent to $email. '
                'Once verified, the musician profile is created and the '
                'Musician Dashboard opens right away.',
          ),
          textAlign: TextAlign.center,
          style: gayaKeteranganMasuk,
        ),
        const SizedBox(height: 24),
        FormKodeOtp(
          onVerifikasi: _verifikasi,
          onKirimUlang: () => _auth.kirimUlangKodeDaftar(email: email),
          pesanTerkirim: tr(
            'Kode baru telah dikirim ke $email.',
            'A new code has been sent to $email.',
          ),
          labelTombol: tr('Verifikasi & Daftar', 'Verify & Sign Up'),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => setState(() => _emailVerifikasi = null),
          child: Text(
            tr(
              'Salah email? Ubah alamat email',
              'Wrong email? Change email address',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForm() {
    final terkunci = _sudahMasuk;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('PENGELOLA PEMUSIK', 'MUSICIAN MANAGER'),
            textAlign: TextAlign.center,
            style: gayaLabelAtasMasuk,
          ),
          const SizedBox(height: 10),
          Text(
            tr('Daftarkan Pemusik', 'Register a Musician'),
            textAlign: TextAlign.center,
            style: gayaJudulMasuk,
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Buat akun pengelola dan profil pemusik Anda. Profil, karya, '
                  'dan jasa dapat dilengkapi dari Dashboard Pemusik.',
              'Create a manager account and your musician profile. The '
                  'profile, works and services can be completed from the '
                  'Musician Dashboard.',
            ),
            textAlign: TextAlign.center,
            style: gayaKeteranganMasuk,
          ),

          // ---- Akun ----
          _JudulBagian(tr('Akun Pengelola', 'Manager Account')),
          const LabelIsian('Email'),
          TextFormField(
            controller: _email,
            enabled: !terkunci,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: tr('nama@email.com', 'name@email.com'),
            ),
            validator: terkunci ? null : _validasiEmail,
          ),
          if (!terkunci) ...[
            const SizedBox(height: 16),
            LabelIsian(tr('Kata Sandi', 'Password')),
            _IsianSandi(
              controller: _sandi,
              tersembunyi: _sandiTersembunyi,
              hint: tr('Minimal 6 karakter', 'At least 6 characters'),
              validator: _validasiSandi,
            ),
            const SizedBox(height: 16),
            LabelIsian(tr('Konfirmasi Kata Sandi', 'Confirm Password')),
            _IsianSandi(
              controller: _konfirmasi,
              tersembunyi: _konfirmasiTersembunyi,
              hint: tr('Masukkan kembali kata sandi', 'Re-enter password'),
              validator: _validasiKonfirmasi,
            ),
          ],

          // ---- Profil ----
          _JudulBagian(tr('Profil Pemusik', 'Musician Profile')),
          LabelIsian(tr('Nama Musisi', 'Musician Name')),
          TextFormField(
            controller: _namaMusisi,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: tr('Nama lengkap / nama grup', 'Full name / group name'),
            ),
            validator: _validasiNama,
          ),
          const SizedBox(height: 16),
          LabelIsian(tr('Nama Panggung (opsional)', 'Stage Name (optional)')),
          TextFormField(
            controller: _namaPanggung,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: tr('Nama yang dikenal penonton', 'Name known to fans'),
            ),
          ),
          const SizedBox(height: 16),
          LabelIsian(tr('Nomor WhatsApp', 'WhatsApp Number')),
          TextFormField(
            controller: _kontakWa,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            style: gayaIsian,
            decoration: dekorasiIsian(hint: '08xxxxxxxxxx'),
            validator: _validasiWa,
          ),
          const SizedBox(height: 16),
          LabelIsian(tr('Wilayah', 'Area')),
          DropdownButtonFormField<String>(
            initialValue: _wilayah,
            style: gayaIsian,
            decoration: dekorasiIsian(hint: tr('Pilih wilayah', 'Select area')),
            items: [
              for (final w in daftarWilayahJakarta)
                DropdownMenuItem(value: w, child: Text(w)),
            ],
            onChanged: (w) => _wilayah = w,
            validator: (w) => w == null
                ? tr('Wilayah wajib dipilih', 'Area is required')
                : null,
          ),
          const SizedBox(height: 16),
          LabelIsian(tr('Genre Musik', 'Music Genres')),
          _PemilihChip(
            controller: _genre,
            saran: _saranGenre,
            hintLainnya: tr('Genre lain…', 'Other genre…'),
          ),
          const SizedBox(height: 16),
          LabelIsian(tr('Alat Musik', 'Instruments')),
          _PemilihChip(
            controller: _alat,
            saran: _saranAlat,
            hintLainnya: tr('Alat musik lain…', 'Other instrument…'),
          ),
          const SizedBox(height: 28),
          ValueListenableBuilder<bool>(
            valueListenable: _memuat,
            builder: (_, memuat, _) => TombolUtamaMasuk(
              label: tr('Daftar & Buka Dashboard', 'Sign Up & Open Dashboard'),
              memuat: memuat,
              onTap: _kirim,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: TautanJingga(
              label: tr(
                'Sudah punya akun? Masuk',
                'Already have an account? Sign in',
              ),
              ukuran: 13,
              onTap: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _JudulBagian extends StatelessWidget {
  const _JudulBagian(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 30, bottom: 14),
      child: Row(
        children: [
          Text(
            teks,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider(color: AppColors.greyLight, height: 1)),
        ],
      ),
    );
  }
}

/// Isian sandi dengan tombol tampil/sembunyikan; hanya isian ini yang
/// dibangun ulang saat tombol mata ditekan.
class _IsianSandi extends StatelessWidget {
  const _IsianSandi({
    required this.controller,
    required this.tersembunyi,
    required this.hint,
    required this.validator,
  });

  final TextEditingController controller;
  final ValueNotifier<bool> tersembunyi;
  final String hint;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: tersembunyi,
      builder: (_, sembunyi, _) => TextFormField(
        controller: controller,
        obscureText: sembunyi,
        textInputAction: TextInputAction.next,
        style: gayaIsian,
        decoration: dekorasiIsian(hint: hint).copyWith(
          suffixIcon: IconButton(
            tooltip: sembunyi
                ? tr('Perlihatkan kata sandi', 'Show password')
                : tr('Sembunyikan kata sandi', 'Hide password'),
            onPressed: () => tersembunyi.value = !sembunyi,
            icon: Icon(
              sembunyi
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              color: AppColors.muted,
              size: 20,
            ),
          ),
        ),
        validator: validator,
      ),
    );
  }
}

/// Pilihan ganda berupa chip: saran siap pilih + isian "lainnya" untuk
/// nilai sendiri (ikut tampil sebagai chip terpilih).
class _PemilihChip extends StatelessWidget {
  const _PemilihChip({
    required this.controller,
    required this.saran,
    required this.hintLainnya,
  });

  final DaftarChipController controller;
  final List<String> saran;
  final String hintLainnya;

  static bool _sama(String a, String b) => a.toLowerCase() == b.toLowerCase();

  void _ubah(String item) {
    final dipilih = controller.value;
    controller.value = dipilih.any((d) => _sama(d, item))
        ? dipilih.where((d) => !_sama(d, item)).toList()
        : [...dipilih, item];
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: controller,
      builder: (_, dipilih, _) {
        final tambahan = dipilih.where((d) => !saran.any((s) => _sama(s, d)));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in [...saran, ...tambahan])
                  FilterChip(
                    label: Text(item),
                    selected: dipilih.any((d) => _sama(d, item)),
                    onSelected: (_) => _ubah(item),
                    showCheckmark: true,
                    checkmarkColor: AppColors.orangeDeep,
                    selectedColor: AppColors.orangeSoft,
                    backgroundColor: Colors.white,
                    labelStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                    side: const BorderSide(color: AppColors.greyLight),
                    shape: const StadiumBorder(),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller.input,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => controller.tambahDariInput(),
              style: gayaIsian,
              decoration: dekorasiIsian(hint: hintLainnya).copyWith(
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: tr('Tambah', 'Add'),
                  onPressed: controller.tambahDariInput,
                  icon: const Icon(
                    Icons.add_circle_rounded,
                    color: AppColors.orange,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
