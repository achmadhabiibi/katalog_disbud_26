import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../auth/auth_guard.dart';
import '../pengelola/dashboard_pemusik_screen.dart';
import '../services/auth_service.dart';
import '../services/kontak_profil.dart';
import '../services/pengajuan_pemusik_service.dart';
import '../services/pengajuan_sanggar_service.dart'
    show DokumenTerpilih, StatusPengajuan;
import '../theme/app_theme.dart';
import '../utils/lokasi.dart';
import '../widgets/auth_ui.dart';
import '../widgets/form_kode_otp.dart';
import '../widgets/input_daftar_chip.dart';
import '../widgets/kotak_unggah_dokumen.dart';
import '../l10n/localized_text.dart';

// ============================================================
// DAFTAR AKUN PEMUSIK (PENGAJUAN, DIVERIFIKASI ADMIN PUSAT)
// ============================================================
//
// Alurnya sama dengan Daftar Akun Sanggar (SanggarClaimScreen):
//   A. akun didaftarkan (AuthService.register -> auth.signUp); bila
//      'Confirm email' aktif, kode OTP diminta di layar ini juga
//      (unggah dokumen & simpan pengajuan butuh sesi login);
//   B. Dokumen Profil / Portofolio diunggah dan pengajuan_pemusik
//      disimpan berstatus 'pending' (menunggu verifikasi), beserta
//      profil awal pemusik dan Informasi Pendaftar / PIC
//      (PengajuanPemusikService, migrasi 20261023000100);
//   C. Admin Pusat menyetujui (AdminVerifikasiSanggarScreen, jenis
//      pemusik): profil pemusik dibuat dan akun ditautkan sebagai
//      pengelolanya, jadi login berikutnya ke Dashboard Pemusik.
//
// Email yang sudah terdaftar (mis. akun pelanggan) dicoba masuk dengan
// kata sandi yang diisi, lalu pengajuannya dikirim dari akun itu.
//
// Dibuka dari "Pilih Kategori Pengelolaan" (Profil > Daftar Pengelola /
// kartu Beranda, widgets/kartu_pengelolaan.dart), oleh akun yang sudah
// masuk maupun tamu.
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

  /// Jabatan / peran pendaftar di grup musik (kolom pic_jabatan).
  static const _pilihanJabatan = [
    ('Leader / Musisi Utama', 'Leader / Lead Musician'),
    ('Pengurus', 'Manager'),
    ('Anggota', 'Member'),
  ];

  final _auth = AuthService();
  final _formKey = GlobalKey<FormState>();

  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _konfirmasi = TextEditingController();
  final _namaMusisi = TextEditingController();
  final _namaPanggung = TextEditingController();
  final _genre = DaftarChipController(null);
  final _alat = DaftarChipController(null);
  String? _wilayah;

  // Informasi Pendaftar / PIC. Nomor PIC juga menjadi kontak WhatsApp
  // pemusik saat pengajuan disetujui.
  final _picNama = TextEditingController();
  final _picTelepon = TextEditingController();
  String? _picJabatan;

  // Dokumen & catatan untuk Admin Pusat.
  DokumenTerpilih? _dokumen;
  final _catatan = TextEditingController();

  final _memuat = ValueNotifier<bool>(false);
  final _sandiTersembunyi = ValueNotifier<bool>(true);
  final _konfirmasiTersembunyi = ValueNotifier<bool>(true);

  /// Email yang menunggu kode OTP pendaftaran; null = langkah formulir.
  String? _emailVerifikasi;

  /// Pengajuan tersimpan: sesi dipertahankan saat layar ditutup.
  bool _selesai = false;

  /// Sesi dibuat layar ini (daftar / masuk akun lama / kode OTP).
  bool _sesiDariLayarIni = false;

  /// Pengajuan milik akun yang login (terbaru dulu) dan pemusik yang
  /// sudah dikelolanya; dimuat ulang setiap akun masuk / mengirim.
  List<Map<String, dynamic>> _pengajuan = const [];
  Map<String, dynamic>? _kelolaan;
  bool _memuatStatus = false;

  /// Sesi sudah ada (akun dibuat / masuk) tetapi pengajuan belum
  /// tersimpan: isian akun dikunci, Kirim cukup mengulang langkah B.
  bool get _sudahMasuk => _auth.currentUser != null;

  Map<String, dynamic>? get _menunggu => _pengajuan
      .where(
        (p) => StatusPengajuan.dari(p['status']) == StatusPengajuan.pending,
      )
      .firstOrNull;

  /// Pengajuan terakhir ditolak: alasannya ditampilkan di atas formulir.
  Map<String, dynamic>? get _ditolak {
    final terakhir = _pengajuan.firstOrNull;
    return terakhir != null &&
            StatusPengajuan.dari(terakhir['status']) == StatusPengajuan.rejected
        ? terakhir
        : null;
  }

  @override
  void initState() {
    super.initState();
    _isiOtomatisPic();
    _muatStatus();
  }

  @override
  void dispose() {
    // Keluar sebelum pengajuan tersimpan: jangan tinggalkan sesi akun
    // baru tanpa pengajuan (tamu yang batal mendaftar kembali menjadi tamu).
    if (_sesiDariLayarIni && !_selesai && _sudahMasuk) {
      unawaited(_auth.logout());
    }
    _email.dispose();
    _sandi.dispose();
    _konfirmasi.dispose();
    _namaMusisi.dispose();
    _namaPanggung.dispose();
    _genre.dispose();
    _alat.dispose();
    _picNama.dispose();
    _picTelepon.dispose();
    _catatan.dispose();
    _memuat.dispose();
    _sandiTersembunyi.dispose();
    _konfirmasiTersembunyi.dispose();
    super.dispose();
  }

  /// Nama & nomor dari Profil (atau akun Google) mengisi isian PIC yang
  /// masih kosong; tidak menimpa yang sudah diketik.
  void _isiOtomatisPic() {
    if (_picNama.text.trim().isEmpty) _picNama.text = KontakProfil.nama ?? '';
    if (_picTelepon.text.trim().isEmpty) {
      _picTelepon.text = KontakProfil.nomor ?? '';
    }
  }

  /// Pengajuan & pemusik kelolaan akun yang login (tamu: kosong).
  Future<void> _muatStatus() async {
    if (!_sudahMasuk) return;
    setState(() => _memuatStatus = true);
    final (pengajuan, kelolaan) = await (
      PengajuanPemusikService.milikSaya().catchError((Object e) {
        debugPrint('[DaftarPemusik] pengajuan tidak dimuat: $e');
        return <Map<String, dynamic>>[];
      }),
      _auth.pemusikKelolaan(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _pengajuan = pengajuan;
      _kelolaan = kelolaan;
      _memuatStatus = false;
    });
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

  static String? _validasiPicNama(String? v) {
    if (v == null || v.trim().isEmpty) {
      return tr(
        'Nama lengkap pendaftar wajib diisi',
        'Applicant full name is required',
      );
    }
    return null;
  }

  static String? _validasiWa(String? v) {
    final angka = (v ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    if (angka.isEmpty) {
      return tr(
        'Nomor WhatsApp / telepon wajib diisi',
        'WhatsApp / phone number is required',
      );
    }
    if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(angka)) {
      return tr(
        'Nomor WhatsApp / telepon tidak valid (8-15 digit)',
        'Invalid WhatsApp / phone number (8-15 digits)',
      );
    }
    return null;
  }

  // ------------------------------------------------------------
  // Aksi
  // ------------------------------------------------------------

  Future<void> _pilihDokumen() async {
    final dokumen = await pilihDokumenPengajuan(
      context,
      judul: tr(
        'Pilih Dokumen Profil / Portofolio Pemusik',
        'Select Musician Profile / Portfolio Document',
      ),
    );
    if (dokumen != null && mounted) setState(() => _dokumen = dokumen);
  }

  /// "Sudah punya akun? Masuk": buka layar login, lalu kembali ke
  /// formulir ini (isian akun terkunci, status pengajuan dimuat).
  Future<void> _masuk() async {
    final berhasil = await bukaLogin(
      context,
      alasan: tr(
        'Masuk untuk mendaftarkan akun pemusik.',
        'Sign in to register a musician account.',
      ),
    );
    if (!berhasil || !mounted) return;
    _isiOtomatisPic();
    setState(() {});
    await _muatStatus();
  }

  Future<void> _kirim() async {
    if (_memuat.value || !_formKey.currentState!.validate()) return;
    if (_dokumen == null) {
      return _galat(
        tr(
          'Unggah Dokumen Profil / Portofolio Pemusik terlebih dahulu.',
          'Upload the Musician Profile / Portfolio Document first.',
        ),
      );
    }
    FocusScope.of(context).unfocus();

    if (_sudahMasuk) return _ajukan();

    _memuat.value = true;
    final email = _email.text.trim();
    try {
      // ---- A. Daftar akun ----
      final hasil = await _auth.register(
        email: email,
        password: _sandi.text,
        nama: _picNama.text.trim(),
        dataTambahan: const {'daftar_pemusik': 'pending'},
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
    await _ajukan();
  }

  /// Email sudah terdaftar: coba masuk dengan kata sandi yang diisi agar
  /// pengajuan dikirim dari akun itu. true = sesi siap untuk langkah B.
  /// Selain itu pesan / layar kode sudah ditangani di sini.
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

  /// Kode OTP benar: kini ada sesi, jadi dokumen bisa diunggah.
  Future<void> _verifikasi(String kode) async {
    await _auth.verifikasiEmail(email: _emailVerifikasi!, kode: kode);
    _sesiDariLayarIni = true;
    if (!mounted) return;
    setState(() => _emailVerifikasi = null);
    // Di luar onVerifikasi: galat pengajuan tidak tampil sebagai
    // "kode salah" di formulir OTP.
    unawaited(_ajukan());
  }

  /// Langkah B: unggah dokumen & simpan pengajuan (menunggu verifikasi).
  Future<void> _ajukan() async {
    final dokumen = _dokumen;
    if (dokumen == null) return;

    _memuat.value = true;
    try {
      // Akun yang sudah mengelola pemusik / sanggar tidak mengajukan.
      final kelolaan = await _auth.pemusikKelolaan();
      if (kelolaan != null) {
        _selesai = true;
        if (mounted) setState(() => _kelolaan = kelolaan);
        return;
      }

      await PengajuanPemusikService.ajukan(
        namaMusisi: _namaMusisi.text,
        namaPanggung: _namaPanggung.text,
        wilayah: _wilayah,
        genreMusik: _genre.ambil(),
        alatMusik: _alat.ambil(),
        picNama: _picNama.text,
        picTelepon: _picTelepon.text,
        picJabatan: _picJabatan,
        dokumen: dokumen,
        catatan: _catatan.text,
      );
      _selesai = true;
      // Nama & nomor PIC melengkapi Profil yang masih kosong (latar).
      unawaited(
        KontakProfil.lengkapiBilaKosong(
          nama: _picNama.text,
          nomor: _picTelepon.text,
        ),
      );
      if (!mounted) return;
      setState(() {
        _dokumen = null;
        _catatan.clear();
        _sandi.clear();
        _konfirmasi.clear();
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Pengajuan terkirim. Admin Pusat akan memverifikasi dokumenmu.',
                'Request sent. The Central Admin will verify your document.',
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      await _muatStatus();
    } catch (e) {
      debugPrint('[DaftarPemusik] kirim pengajuan gagal: $e');
      if (!mounted) return;
      // Isian akun terkunci / terbuka sesuai sesi terkini; isian lain
      // tetap ada, jadi cukup menekan Kirim lagi.
      setState(() {});
      _galat(
        e is ArgumentError
            ? '${e.message}'
            : PengajuanPemusikService.pesanGalat(e) ??
                  tr(
                    'Pengajuan gagal dikirim. Coba lagi.',
                    'The request could not be sent. Please try again.',
                  ),
      );
    } finally {
      if (mounted) _memuat.value = false;
    }
  }

  void _bukaDashboard() {
    final id = _kelolaan?['id']?.toString();
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '/pemusik'),
        transitionDuration: const Duration(milliseconds: 150),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (_, _, _) => DashboardPemusikScreen(pemusikId: id),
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
    final menunggu = _menunggu;
    final Widget isi;
    if (_emailVerifikasi case final email?) {
      isi = _buildVerifikasi(email);
    } else if (_memuatStatus && _pengajuan.isEmpty && _kelolaan == null) {
      isi = const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.orange),
        ),
      );
    } else if (_kelolaan != null) {
      isi = _buildStatus(
        ikon: Icons.verified_rounded,
        judul: tr('Akun pemusik sudah aktif', 'Musician account is active'),
        isi: tr(
          'Akun ini sudah mengelola '
              '${_kelolaan!['nama_musisi'] ?? 'seorang pemusik'}. Kelola '
              'profil, karya, dan jasa dari Dashboard Pemusik.',
          'This account already manages '
              '${_kelolaan!['nama_musisi'] ?? 'a musician'}. Manage the '
              'profile, works and services from the Musician Dashboard.',
        ),
        aksi: tr('Buka Dashboard Pemusik', 'Open Musician Dashboard'),
        onAksi: _bukaDashboard,
      );
    } else if (menunggu != null) {
      isi = _buildStatus(
        ikon: Icons.hourglass_top_rounded,
        judul: tr(
          'Pengajuan menunggu verifikasi',
          'Request awaiting verification',
        ),
        isi: tr(
          'Pengajuan akun pemusik ${menunggu['nama_musisi'] ?? ''} '
              '(${_waktu(menunggu['created_at'])}) sedang diperiksa Admin '
              'Pusat. Setelah disetujui, akun ini langsung masuk ke '
              'Dashboard Pemusik.',
          'The musician account request for ${menunggu['nama_musisi'] ?? ''} '
              '(${_waktu(menunggu['created_at'])}) is being reviewed by the '
              'Central Admin. Once approved, this account opens the '
              'Musician Dashboard.',
        ),
        aksi: tr('Kembali ke Beranda', 'Back to Home'),
        onAksi: () => Navigator.of(context).popUntil((route) => route.isFirst),
      );
    } else {
      isi = _buildForm();
    }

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
                child: isi,
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _waktu(Object? nilai) {
    final w = DateTime.tryParse(nilai?.toString() ?? '')?.toLocal();
    return w == null ? '-' : DateFormat('d MMM y', lokalTanggal).format(w);
  }

  /// Keadaan setelah mengajukan / sudah aktif: ikon, judul, keterangan,
  /// satu tombol.
  Widget _buildStatus({
    required IconData ikon,
    required String judul,
    required String isi,
    required String aksi,
    required VoidCallback onAksi,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: const BoxDecoration(
              color: AppColors.orangeTint,
              shape: BoxShape.circle,
            ),
            child: Icon(ikon, color: AppColors.orangeDeep, size: 36),
          ),
        ),
        const SizedBox(height: 18),
        Text(judul, textAlign: TextAlign.center, style: gayaJudulMasuk),
        const SizedBox(height: 8),
        Text(isi, textAlign: TextAlign.center, style: gayaKeteranganMasuk),
        const SizedBox(height: 28),
        TombolUtamaMasuk(label: aksi, memuat: false, onTap: onAksi),
      ],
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
                '$email. Setelah terverifikasi, pengajuan akun pemusik '
                'langsung dikirim ke Admin Pusat.',
            'Enter the ${FormKodeOtp.panjang}-digit code we sent to $email. '
                'Once verified, your musician account request is sent to '
                'the Central Admin right away.',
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
          labelTombol: tr(
            'Verifikasi & Kirim Pengajuan',
            'Verify & Submit Request',
          ),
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
    final ditolak = _ditolak;
    final alasanDitolak = ditolak?['alasan_penolakan']?.toString().trim() ?? '';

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
            tr('Daftar Akun Pemusik', 'Register Musician Account'),
            textAlign: TextAlign.center,
            style: gayaJudulMasuk,
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Isi profil pemusik dan unggah dokumen profil / portofolio. '
                  'Admin Pusat memverifikasi pengajuan sebelum Dashboard '
                  'Pemusik dibuka.',
              'Fill in the musician profile and upload a profile / '
                  'portfolio document. The Central Admin verifies the '
                  'request before the Musician Dashboard opens.',
            ),
            textAlign: TextAlign.center,
            style: gayaKeteranganMasuk,
          ),

          if (ditolak != null) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                tr(
                  'Pengajuan sebelumnya ditolak'
                      '${alasanDitolak.isEmpty ? '' : ': $alasanDitolak'}. '
                      'Perbaiki lalu ajukan lagi.',
                  'Your previous request was rejected'
                      '${alasanDitolak.isEmpty ? '' : ': $alasanDitolak'}. '
                      'Fix it and submit again.',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.danger,
                ),
              ),
            ),
          ],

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
              hint: terkunci
                  ? _auth.currentUser?.email ?? ''
                  : tr('nama@email.com', 'name@email.com'),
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
          LabelIsian(tr('Nama Musisi / Grup *', 'Musician / Group Name *')),
          TextFormField(
            controller: _namaMusisi,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            maxLength: 120,
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: tr('Nama lengkap / nama grup', 'Full name / group name'),
            ).copyWith(counterText: ''),
            validator: _validasiNama,
          ),
          const SizedBox(height: 16),
          LabelIsian(tr('Nama Panggung (opsional)', 'Stage Name (optional)')),
          TextFormField(
            controller: _namaPanggung,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            maxLength: 120,
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: tr('Nama yang dikenal penonton', 'Name known to fans'),
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 16),
          LabelIsian(tr('Wilayah *', 'Area *')),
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

          // ---- Informasi Pendaftar / PIC ----
          _JudulBagian(
            tr('Informasi Pendaftar / PIC', 'Applicant / PIC Information'),
          ),
          LabelIsian(
            tr('Nama Lengkap Pendaftar / PIC *', 'Applicant / PIC Full Name *'),
          ),
          TextFormField(
            controller: _picNama,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            maxLength: 120,
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: tr('Sesuai KTP', 'As on ID card'),
            ).copyWith(counterText: ''),
            validator: _validasiPicNama,
          ),
          const SizedBox(height: 16),
          LabelIsian(
            tr('Nomor WhatsApp / Telepon *', 'WhatsApp / Phone Number *'),
          ),
          TextFormField(
            controller: _picTelepon,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            maxLength: 20,
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: '08xxxxxxxxxx',
            ).copyWith(counterText: ''),
            validator: _validasiWa,
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              'Juga dipakai sebagai kontak WhatsApp pemusik untuk pemesanan.',
              'Also used as the musician\'s WhatsApp contact for bookings.',
            ),
            style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 16),
          LabelIsian(
            tr('Jabatan / Peran di Musik', 'Position / Role in the Music'),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (id, en) in _pilihanJabatan)
                ChoiceChip(
                  label: Text(tr(id, en)),
                  selected: _picJabatan == id,
                  onSelected: (pilih) =>
                      setState(() => _picJabatan = pilih ? id : null),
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

          // ---- Dokumen ----
          _JudulBagian(tr('Dokumen', 'Document')),
          LabelIsian(
            tr(
              'Dokumen Profil / Portofolio Pemusik *',
              'Musician Profile / Portfolio Document *',
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _memuat,
            builder: (_, memuat, _) => KotakUnggahDokumen(
              dokumen: _dokumen,
              onPilih: memuat ? null : _pilihDokumen,
              onHapus: memuat ? null : () => setState(() => _dokumen = null),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Berisi profil, pengalaman tampil, dan contoh karya / foto '
                  'penampilan, untuk verifikasi Admin Pusat. PDF, JPG, atau '
                  'PNG, maksimal 10 MB.',
              'Contains the profile, performance experience and sample works '
                  '/ performance photos, for Central Admin verification. PDF, '
                  'JPG or PNG, max 10 MB.',
            ),
            style: const TextStyle(
              fontSize: 12,
              height: 1.45,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 18),
          LabelIsian(
            tr('Catatan untuk Admin (opsional)', 'Notes for Admin (optional)'),
          ),
          TextFormField(
            controller: _catatan,
            maxLines: 3,
            // Penghitung karakter bawaan TextFormField ("12/500").
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            style: gayaIsian,
            decoration: dekorasiIsian(
              hint: tr(
                'Informasi tambahan untuk Admin Pusat',
                'Additional information for the Central Admin',
              ),
            ),
          ),
          const SizedBox(height: 20),
          ValueListenableBuilder<bool>(
            valueListenable: _memuat,
            builder: (_, memuat, _) => TombolUtamaMasuk(
              label: tr('Kirim Pengajuan', 'Submit Request'),
              memuat: memuat,
              onTap: _kirim,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            tr(
              'Akun berstatus menunggu verifikasi sampai Admin Pusat '
                  'menyetujui pengajuan. Setelah disetujui, akun ini masuk ke '
                  'Dashboard Pemusik.',
              'The account stays pending verification until the Central '
                  'Admin approves the request. Once approved, this account '
                  'opens the Musician Dashboard.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              height: 1.45,
              color: AppColors.inkSoft,
            ),
          ),
          if (!terkunci) ...[
            const SizedBox(height: 16),
            Center(
              child: TautanJingga(
                label: tr(
                  'Sudah punya akun? Masuk',
                  'Already have an account? Sign in',
                ),
                ukuran: 13,
                // Buka LoginScreen; setelah masuk kembali ke formulir ini.
                onTap: _masuk,
              ),
            ),
          ],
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
