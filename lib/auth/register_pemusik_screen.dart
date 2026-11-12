import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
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
import '../widgets/form_kode_otp.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/kotak_unggah_dokumen.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';

// ============================================================
// DAFTAR AKUN PEMUSIK (KLAIM KATALOG / DAFTAR BARU)
// ============================================================
//
// Struktur, pengelompokan kartu, dan bahasa visual diselaraskan 100%
// dengan pendaftaran akun sanggar (SanggarClaimScreen).
// Alur utama:
//   1. Mode Utama (Default): Pilih profil pemusik / komunitas dari katalog.
//      Mode Alternatif: Daftarkan profil baru (kompak, tanpa kisi multi-chip).
//   2. Isi Informasi Pendaftar / PIC dan unggah Dokumen Profil / Portofolio.
//   3. Admin Pusat memverifikasi. Setelah disetujui, akun membuka Dashboard Pemusik.
//
// Tamu dapat mendaftar akun langsung dengan email & kata sandi (tanpa
// konfirmasi kata sandi berulang). Akun yang sudah login terhubung secara mulus.
// ============================================================

class RegisterPemusikScreen extends StatefulWidget {
  const RegisterPemusikScreen({super.key});

  @override
  State<RegisterPemusikScreen> createState() => _RegisterPemusikScreenState();
}

enum _Akses { memuat, tamu, boleh, admin, pengelola }

class _RegisterPemusikScreenState extends State<RegisterPemusikScreen> {
  final _auth = AuthService();

  // Controller Akun (untuk tamu / info prefill)
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  bool _sandiTersembunyi = true;

  // Controller Profil Baru (Mode Sekunder)
  final _namaMusisi = TextEditingController();
  String _kategori = 'Pemusik Perorangan';
  String? _wilayah;
  String? _genreUtama;
  bool _daftarBaru = false;

  // Pilihan Musisi / Komunitas dari Katalog (Mode Utama / Klaim)
  Map<String, dynamic>? _pilihan;
  List<Map<String, dynamic>> _katalog = const [];

  // Informasi Pendaftar / PIC
  final _picNama = TextEditingController();
  final _picTelepon = TextEditingController();
  String? _picJabatan;

  // Dokumen & Catatan
  DokumenTerpilih? _dokumen;
  final _catatan = TextEditingController();

  // Status & Navigasi
  _Akses _akses = _Akses.memuat;
  Map<String, dynamic>? _kelolaan;
  List<Map<String, dynamic>> _pengajuan = const [];
  String? _galatMuat;
  bool _mengirim = false;

  /// Email yang menunggu kode OTP pendaftaran; null = langkah formulir.
  String? _emailVerifikasi;

  static const _pilihanJabatan = [
    'Pemusik Utama / Leader',
    'Pengurus',
    'Anggota',
  ];

  static const _daftarGenrePilihan = [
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
    'Lainnya',
  ];

  Map<String, dynamic>? get _menunggu => _pengajuan
      .where(
        (p) => StatusPengajuan.dari(p['status']) == StatusPengajuan.pending,
      )
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    _isiOtomatisPic();
    if (_auth.currentUser?.email != null) {
      _email.text = _auth.currentUser!.email!;
    }
    _muat();
  }

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    _namaMusisi.dispose();
    _picNama.dispose();
    _picTelepon.dispose();
    _catatan.dispose();
    super.dispose();
  }

  void _isiOtomatisPic() {
    if (_picNama.text.trim().isEmpty) _picNama.text = KontakProfil.nama ?? '';
    if (_picTelepon.text.trim().isEmpty) {
      _picTelepon.text = KontakProfil.nomor ?? '';
    }
  }

  Future<void> _muat() async {
    setState(() => _galatMuat = null);
    try {
      if (!sudahLogin) {
        // Tamu: muat katalog pemusik & komunitas
        final katalog = await PengajuanPemusikService.daftarKatalog();
        if (!mounted) return;
        setState(() {
          _akses = _Akses.tamu;
          _katalog = katalog;
          _pengajuan = const [];
        });
        return;
      }

      final (admin, kelolaan) = await (
        _auth.isAdmin(),
        _auth.pemusikKelolaan(),
      ).wait;

      if (admin) {
        if (mounted) setState(() => _akses = _Akses.admin);
        return;
      }
      if (kelolaan != null) {
        if (!mounted) return;
        setState(() {
          _akses = _Akses.pengelola;
          _kelolaan = kelolaan;
        });
        return;
      }

      final hasil = await Future.wait([
        PengajuanPemusikService.daftarKatalog(),
        PengajuanPemusikService.milikSaya(),
      ], eagerError: true);

      if (!mounted) return;
      setState(() {
        _akses = _Akses.boleh;
        _katalog = hasil[0];
        _pengajuan = hasil[1];
      });
    } catch (e) {
      debugPrint('[RegisterPemusik] gagal dimuat: $e');
      if (!mounted) return;
      setState(() {
        _galatMuat = PengajuanPemusikService.pesanGalat(e) ??
            tr(
              'Gagal memuat data pendaftaran pemusik. Tarik ke bawah untuk memuat ulang.',
              'Failed to load musician registration data. Pull down to refresh.',
            );
        _akses = sudahLogin ? _Akses.boleh : _Akses.tamu;
      });
    }
  }

  Future<void> _pilihDokumen() async {
    final dokumen = await pilihDokumenPengajuan(
      context,
      judul: tr(
        'Pilih Dokumen Profil / Portofolio Pemusik',
        'Select Musician Profile / Portfolio Document',
      ),
    );
    if (dokumen != null && mounted) {
      setState(() => _dokumen = dokumen);
    }
  }

  Future<void> _bukaPemilihKatalog() async {
    final pilihan = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PemilihPemusikSheet(katalog: _katalog),
    );
    if (pilihan != null && mounted) {
      setState(() {
        _pilihan = pilihan;
      });
    }
  }

  Future<void> _masuk() async {
    final berhasil = await bukaLogin(
      context,
      alasan: tr(
        'Masuk dengan akun pribadi untuk mendaftarkan akun pemusik.',
        'Sign in with a personal account to register a musician account.',
      ),
    );
    if (berhasil && mounted) {
      _isiOtomatisPic();
      if (_auth.currentUser?.email != null) {
        _email.text = _auth.currentUser!.email!;
      }
      await _muat();
    }
  }

  void _bukaDashboard() {
    final id = _kelolaan?['id']?.toString();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => DashboardPemusikScreen(pemusikId: id),
      ),
      (route) => false,
    );
  }

  void _info(String pesan, {SnackBarAction? aksi}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(pesan),
          action: aksi,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _kirim() async {
    // 1. Validasi Mode Profil
    String namaMusisi = '';
    String? namaPanggung;
    String? wilayah;
    List<String> genreMusik = [];

    if (!_daftarBaru) {
      if (_pilihan == null) {
        return _info(
          tr(
            'Pilih profil pemusik atau komunitas dari katalog terlebih dahulu.',
            'Select a musician or community profile from the catalog first.',
          ),
        );
      }
      namaMusisi = (_pilihan!['nama'] ?? '').toString().trim();
      namaPanggung = _pilihan!['nama_panggung']?.toString();
      wilayah = _pilihan!['wilayah']?.toString();
      final g = _pilihan!['genre_musik'];
      if (g is List) {
        genreMusik = List<String>.from(g.map((e) => e.toString()));
      } else if (g != null && g.toString().isNotEmpty) {
        genreMusik = [g.toString()];
      }
    } else {
      namaMusisi = _namaMusisi.text.trim();
      if (namaMusisi.isEmpty) {
        return _info(
          tr(
            'Nama Musisi / Komunitas wajib diisi.',
            'Musician / Community Name is required.',
          ),
        );
      }
      if (_wilayah == null || _wilayah!.isEmpty) {
        return _info(
          tr('Pilih wilayah DKI Jakarta.', 'Select DKI Jakarta area.'),
        );
      }
      if (_genreUtama == null || _genreUtama!.isEmpty) {
        return _info(
          tr('Pilih genre musik utama.', 'Select main music genre.'),
        );
      }
      wilayah = _wilayah;
      genreMusik = [_genreUtama!];
    }

    // 2. Validasi PIC & Dokumen
    final picNama = _picNama.text.trim();
    if (picNama.isEmpty) {
      return _info(
        tr(
          'Nama lengkap pendaftar / PIC wajib diisi.',
          'Applicant / PIC full name is required.',
        ),
      );
    }
    final waBersih = _picTelepon.text.replaceAll(RegExp(r'[^0-9+]'), '');
    if (waBersih.isEmpty || !RegExp(r'^\+?[0-9]{8,15}$').hasMatch(waBersih)) {
      return _info(
        tr(
          'Nomor WhatsApp / telepon tidak valid (8-15 digit).',
          'Invalid WhatsApp / phone number (8-15 digits).',
        ),
      );
    }
    if (_dokumen == null) {
      return _info(
        tr(
          'Unggah Dokumen Profil / Portofolio Pemusik terlebih dahulu.',
          'Upload the Musician Profile / Portfolio Document first.',
        ),
      );
    }

    // 3. Akun Pengelola: jika sudah login, langsung kirim pengajuan
    if (sudahLogin) {
      return _ajukan(
        namaMusisi: namaMusisi,
        namaPanggung: namaPanggung,
        wilayah: wilayah,
        genreMusik: genreMusik,
      );
    }

    // 4. Tamu: Validasi email & sandi (minimal 6 karakter)
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return _info(
        tr('Masukkan alamat email yang valid.', 'Enter a valid email address.'),
      );
    }
    if (_sandi.text.length < 6) {
      return _info(
        tr(
          'Kata sandi minimal 6 karakter.',
          'Password must be at least 6 characters.',
        ),
      );
    }

    FocusScope.of(context).unfocus();
    setState(() => _mengirim = true);

    try {
      final hasil = await _auth.register(
        email: email,
        password: _sandi.text,
        nama: picNama,
        dataTambahan: const {'daftar_pemusik': 'pending'},
      );
      if (!mounted) return;
      if (perluVerifikasiEmail(hasil)) {
        setState(() => _emailVerifikasi = email);
        return;
      }
    } catch (e) {
      debugPrint('[RegisterPemusik] daftar gagal: $e');
      if (!mounted) return;
      final terdaftar = e is AuthException && e.code == 'user_already_exists';
      _info(
        terdaftar
            ? tr(
                'Email ini sudah terdaftar. Masuk untuk melanjutkan pendaftaran.',
                'This email is already registered. Sign in to continue registration.',
              )
            : pesanGagalAuth(
                e,
                umum: tr(
                  'Pendaftaran akun gagal. Silakan coba beberapa saat lagi.',
                  'Account registration failed. Please try again in a moment.',
                ),
              ),
        aksi: terdaftar
            ? SnackBarAction(label: tr('Masuk', 'Sign In'), onPressed: _masuk)
            : null,
      );
      return;
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }

    await _ajukan(
      namaMusisi: namaMusisi,
      namaPanggung: namaPanggung,
      wilayah: wilayah,
      genreMusik: genreMusik,
    );
  }

  Future<void> _verifikasi(String kode) async {
    await _auth.verifikasiEmail(email: _emailVerifikasi!, kode: kode);
    if (!mounted) return;
    setState(() => _emailVerifikasi = null);

    // Ambil data form yang sedang aktif
    final namaMusisi = _daftarBaru
        ? _namaMusisi.text.trim()
        : (_pilihan?['nama'] ?? '').toString().trim();
    final namaPanggung =
        _daftarBaru ? null : _pilihan?['nama_panggung']?.toString();
    final wilayah = _daftarBaru ? _wilayah : _pilihan?['wilayah']?.toString();
    final List<String> genreMusik = _daftarBaru
        ? (_genreUtama != null ? [_genreUtama!] : [])
        : (_pilihan?['genre_musik'] is List
            ? List<String>.from(_pilihan!['genre_musik'])
            : []);

    unawaited(
      _ajukan(
        namaMusisi: namaMusisi,
        namaPanggung: namaPanggung,
        wilayah: wilayah,
        genreMusik: genreMusik,
      ),
    );
  }

  Future<void> _ajukan({
    required String namaMusisi,
    String? namaPanggung,
    String? wilayah,
    List<String> genreMusik = const [],
  }) async {
    final dokumen = _dokumen;
    if (dokumen == null) return;

    setState(() => _mengirim = true);
    try {
      // Tambahkan info klaim / kategori pada catatan internal untuk Admin Pusat
      final prefixCatatan = _daftarBaru
          ? '[Kategori Baru: $_kategori]'
          : (_pilihan?['is_komunitas'] == true
              ? '[Klaim Komunitas: ${_pilihan?['nama']}]'
              : '[Klaim Pemusik: ${_pilihan?['nama']}]');
      final isiCatatan = _catatan.text.trim();
      final catatanLengkap = isiCatatan.isEmpty
          ? prefixCatatan
          : '$prefixCatatan $isiCatatan';

      await PengajuanPemusikService.ajukan(
        namaMusisi: namaMusisi,
        namaPanggung: namaPanggung,
        wilayah: wilayah,
        genreMusik: genreMusik,
        alatMusik: const [],
        picNama: _picNama.text.trim(),
        picTelepon: _picTelepon.text.trim(),
        picJabatan: _picJabatan,
        dokumen: dokumen,
        catatan: catatanLengkap,
      );

      unawaited(
        KontakProfil.lengkapiBilaKosong(
          nama: _picNama.text.trim(),
          nomor: _picTelepon.text.trim(),
        ),
      );

      if (!mounted) return;
      setState(() {
        _pilihan = null;
        _dokumen = null;
        _catatan.clear();
        _sandi.clear();
        _namaMusisi.clear();
      });

      _info(
        tr(
          'Pengajuan akun pemusik terkirim. Admin Pusat akan memverifikasi dokumen Anda.',
          'Musician account request submitted. The Central Admin will verify your document.',
        ),
      );
      await _muat();
    } catch (e) {
      debugPrint('[RegisterPemusik] kirim pengajuan gagal: $e');
      if (!mounted) return;
      _info(
        e is ArgumentError
            ? '${e.message}'
            : PengajuanPemusikService.pesanGalat(e) ??
                tr(
                  'Pengajuan gagal dikirim. Silakan periksa kembali berkas dan isian Anda.',
                  'Request could not be sent. Please check your document and inputs.',
                ),
      );
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  // ------------------------------------------------------------
  // Tampilan
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        title: Text(tr('Daftar Akun Pemusik', 'Register Musician Account')),
      ),
      body: switch (_akses) {
        _Akses.memuat => const Center(
          child: CircularProgressIndicator(color: AppColors.orange),
        ),
        _Akses.admin => _Pesan(
          ikon: Icons.admin_panel_settings_outlined,
          judul: tr('Akun admin', 'Admin account'),
          isi: tr(
            'Pendaftaran akun pemusik hanya untuk akun pribadi musisi atau perwakilan komunitas musik. '
                'Akun Admin Pusat memverifikasi pengajuan dari menu '
                'Verifikasi Daftar Akun Pemusik.',
            'Musician account registrations are only for personal accounts of musicians or music community representatives. The Central Admin verifies requests from the Musician Account Verification menu.',
          ),
        ),
        _Akses.pengelola => _Pesan(
          ikon: Icons.verified_rounded,
          judul: tr('Pemusik sudah tertaut', 'Musician already linked'),
          isi: tr(
            'Akun ini sudah mengelola ${_kelolaan?['nama_musisi'] ?? 'seorang pemusik'}.',
            'This account already manages ${_kelolaan?['nama_musisi'] ?? 'a musician'}.',
          ),
          aksi: tr('Buka Dashboard Pemusik', 'Open Musician Dashboard'),
          onAksi: _bukaDashboard,
        ),
        _Akses.tamu when _emailVerifikasi != null => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _buildVerifikasi(),
          ),
        ),
        _Akses.tamu || _Akses.boleh => RefreshIndicator(
          color: AppColors.orange,
          onRefresh: _muat,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _buildForm(),
            ),
          ),
        ),
      },
    );
  }

  Widget _buildVerifikasi() {
    final email = _emailVerifikasi!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        const Icon(
          Icons.mark_email_unread_outlined,
          color: AppColors.orange,
          size: 40,
        ),
        const SizedBox(height: 14),
        Text(
          tr('Verifikasi email Anda', 'Verify your email'),
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            text: tr(
              'Masukkan ${FormKodeOtp.panjang} digit kode yang kami kirim ke ',
              'Enter the ${FormKodeOtp.panjang}-digit code we sent to ',
            ),
            children: [
              TextSpan(
                text: email,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              TextSpan(
                text: tr(
                  '. Setelah terverifikasi, pengajuan pendaftaran langsung dikirim.',
                  '. Once verified, your registration request is submitted right away.',
                ),
              ),
            ],
          ),
          style: const TextStyle(height: 1.5, color: AppColors.inkSoft),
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
    final tamu = _akses == _Akses.tamu;
    final menunggu = _menunggu;
    final disetujui = _pengajuan.any(
      (p) => StatusPengajuan.dari(p['status']) == StatusPengajuan.approved,
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        // 1. TOP INSTRUCTION BANNER (Matching Daftar Akun Sanggar)
        const _Pengantar(),

        if (_galatMuat != null) ...[
          const SizedBox(height: 14),
          _Peringatan(_galatMuat!),
        ],

        if (_pengajuan.isNotEmpty) ...[
          _JudulBagian(tr('Pengajuan Saya', 'My Requests')),
          for (final p in _pengajuan.take(3)) ...[
            _KartuPengajuan(
              pengajuan: p,
              onDashboard: disetujui ? _bukaDashboard : null,
            ),
            const SizedBox(height: 10),
          ],
        ],

        if (menunggu == null && !disetujui) ...[
          // 2. CARD 1 — AKUN PENGELOLA (Minimal & Clean)
          _JudulBagian(tr('Akun Pengelola', 'Manager Account')),
          _Kotak(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Label(tr('Email pribadi', 'Personal email')),
                TextField(
                  controller: _email,
                  enabled: tamu && !_mengirim,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    hintText: tamu
                        ? tr('nama@email.com', 'name@email.com')
                        : (_auth.currentUser?.email ?? ''),
                    prefixIcon: const Icon(Icons.email_outlined),
                    suffixIcon: !tamu
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF15803D),
                            size: 20,
                          )
                        : null,
                  ),
                ),
                if (tamu) ...[
                  const SizedBox(height: 14),
                  _Label(tr('Kata sandi', 'Password')),
                  TextField(
                    controller: _sandi,
                    enabled: !_mengirim,
                    obscureText: _sandiTersembunyi,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      hintText: tr(
                        'Minimal 6 karakter',
                        'At least 6 characters',
                      ),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        tooltip: _sandiTersembunyi
                            ? tr('Tampilkan sandi', 'Show password')
                            : tr('Sembunyikan sandi', 'Hide password'),
                        onPressed: () => setState(
                          () => _sandiTersembunyi = !_sandiTersembunyi,
                        ),
                        icon: Icon(
                          _sandiTersembunyi
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 3. CARD 2 — FORMULIR PENDAFTARAN PEMUSIK (Streamlined Catalog-First)
          _JudulBagian(
            tamu || _pengajuan.isEmpty
                ? tr('Formulir Pendaftaran Pemusik', 'Musician Registration Form')
                : tr('Ajukan Lagi', 'Submit Again'),
          ),
          _Kotak(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_daftarBaru) ...[
                  // Mode Utama (Klaim dari Katalog)
                  _Label(
                    tr(
                      'Pemusik / Komunitas',
                      'Musician / Community',
                    ),
                  ),
                  _PilihanPemusik(
                    pemusik: _pilihan,
                    onTap: _katalog.isEmpty || _mengirim
                        ? null
                        : _bukaPemilihKatalog,
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _mengirim
                          ? null
                          : () {
                              setState(() {
                                _daftarBaru = true;
                                _pilihan = null;
                              });
                            },
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 16,
                        color: AppColors.orangeDeep,
                      ),
                      label: Text(
                        tr(
                          'Profil pemusik belum ada di katalog? Daftarkan profil baru',
                          'Musician profile not in catalog? Register new profile',
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.orangeDeep,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ] else ...[
                  // Mode Sekunder (Profil Baru Kompak)
                  _Label(
                    tr(
                      'Nama Musisi / Komunitas *',
                      'Musician / Community Name *',
                    ),
                  ),
                  TextField(
                    controller: _namaMusisi,
                    enabled: !_mengirim,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    maxLength: 120,
                    decoration: InputDecoration(
                      hintText: tr(
                        'Nama lengkap / nama grup / komunitas',
                        'Full name / group / community name',
                      ),
                      counterText: '',
                      prefixIcon: const Icon(Icons.music_note_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Label(tr('Kategori *', 'Category *')),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final kat in [
                        'Pemusik Perorangan',
                        'Komunitas Musik',
                      ])
                        ChoiceChip(
                          label: Text(kat),
                          selected: _kategori == kat,
                          onSelected: _mengirim
                              ? null
                              : (sel) {
                                  if (sel) setState(() => _kategori = kat);
                                },
                          selectedColor: AppColors.orangeTint,
                          backgroundColor: Colors.white,
                          labelStyle: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _kategori == kat
                                ? AppColors.orangeDeep
                                : AppColors.ink,
                          ),
                          side: BorderSide(
                            color: _kategori == kat
                                ? AppColors.orange
                                : AppColors.line,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _Label(tr('Wilayah *', 'Area *')),
                  DropdownButtonFormField<String>(
                    initialValue: _wilayah,
                    decoration: InputDecoration(
                      hintText: tr(
                        'Pilih wilayah DKI Jakarta',
                        'Select DKI Jakarta area',
                      ),
                      prefixIcon: const Icon(Icons.location_on_outlined),
                    ),
                    items: [
                      for (final w in daftarWilayahJakarta)
                        DropdownMenuItem(value: w, child: Text(w)),
                    ],
                    onChanged: _mengirim
                        ? null
                        : (w) => setState(() => _wilayah = w),
                  ),
                  const SizedBox(height: 14),
                  _Label(tr('Genre Utama *', 'Main Genre *')),
                  DropdownButtonFormField<String>(
                    initialValue: _genreUtama,
                    decoration: InputDecoration(
                      hintText: tr(
                        'Pilih genre musik utama',
                        'Select main music genre',
                      ),
                      prefixIcon: const Icon(Icons.album_outlined),
                    ),
                    items: [
                      for (final g in _daftarGenrePilihan)
                        DropdownMenuItem(value: g, child: Text(g)),
                    ],
                    onChanged: _mengirim
                        ? null
                        : (g) => setState(() => _genreUtama = g),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _mengirim
                          ? null
                          : () {
                              setState(() {
                                _daftarBaru = false;
                              });
                            },
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        size: 16,
                        color: AppColors.orangeDeep,
                      ),
                      label: Text(
                        tr(
                          'Sudah ada di katalog? Pilih dari katalog',
                          'Already in catalog? Select from catalog',
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.orangeDeep,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 4. CARD 3 — INFORMASI PENDAFTAR / PIC & DOKUMEN (Identik Sanggar)
          _JudulBagian(
            tr(
              'Informasi Pendaftar & Dokumen',
              'Applicant Information & Document',
            ),
          ),
          _Kotak(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Label(
                  tr(
                    'Nama Lengkap Pendaftar / PIC *',
                    'Applicant / PIC Full Name *',
                  ),
                ),
                TextField(
                  controller: _picNama,
                  enabled: !_mengirim,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  maxLength: 120,
                  decoration: InputDecoration(
                    hintText: tr('Sesuai KTP', 'As on ID card'),
                    counterText: '',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                _Label(
                  tr('Nomor WhatsApp / Telepon *', 'WhatsApp / Phone Number *'),
                ),
                TextField(
                  controller: _picTelepon,
                  enabled: !_mengirim,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  maxLength: 20,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
                  ],
                  decoration: const InputDecoration(
                    hintText: '08xxxxxxxxxx',
                    counterText: '',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'Juga dipakai sebagai kontak WhatsApp pemusik untuk pemesanan.',
                    'Also used as the musician\'s WhatsApp contact for bookings.',
                  ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 14),
                _Label(tr('Jabatan / Peran', 'Position / Role')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final jabatan in _pilihanJabatan)
                      ChoiceChip(
                        label: Text(jabatan),
                        selected: _picJabatan == jabatan,
                        onSelected: _mengirim
                            ? null
                            : (pilih) => setState(
                                () => _picJabatan = pilih ? jabatan : null,
                              ),
                        selectedColor: AppColors.orangeTint,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _picJabatan == jabatan
                              ? AppColors.orangeDeep
                              : AppColors.ink,
                        ),
                        side: BorderSide(
                          color: _picJabatan == jabatan
                              ? AppColors.orange
                              : AppColors.line,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                  ],
                ),
                _SubJudul(tr('Dokumen', 'Document')),
                _Label(
                  tr(
                    'Dokumen Profil / Portofolio Pemusik *',
                    'Musician Profile / Portfolio Document *',
                  ),
                ),
                KotakUnggahDokumen(
                  dokumen: _dokumen,
                  onPilih: _mengirim ? null : _pilihDokumen,
                  onHapus: _mengirim
                      ? null
                      : () => setState(() => _dokumen = null),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'Berisi profil, pengalaman tampil, atau portofolio karya musik. PDF, JPG, atau PNG, maksimal 10 MB.',
                    'Contains profile, performance experience, or music portfolio. PDF, JPG or PNG, max 10 MB.',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 18),
                _Label(
                  tr(
                    'Catatan untuk Admin (opsional)',
                    'Notes for Admin (optional)',
                  ),
                ),
                TextField(
                  controller: _catatan,
                  maxLines: 3,
                  maxLength: 500,
                  enabled: !_mengirim,
                  decoration: InputDecoration(
                    hintText: tr(
                      'Informasi tambahan untuk Admin Pusat',
                      'Additional information for the Central Admin',
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 5. SUBMIT FOOTER
          const SizedBox(height: 20),
          TombolGradien(
            onPressed: _mengirim ? null : _kirim,
            memuat: _mengirim,
            width: double.infinity,
            height: 50,
            radius: 12,
            child: Text(
              tamu
                  ? tr('Daftar & Kirim Pengajuan', 'Register & Submit Request')
                  : tr('Kirim Pengajuan', 'Submit Request'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            tr(
              'Akun berstatus menunggu verifikasi sampai Admin Pusat menyetujui pengajuan. Setelah disetujui, akun ini masuk ke Dashboard Pemusik.',
              'The account stays pending verification until the Central Admin approves the request. Once approved, this account opens the Musician Dashboard.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              height: 1.45,
              color: AppColors.inkSoft,
            ),
          ),
          if (tamu) ...[
            const SizedBox(height: 16),
            Center(
              child: TextButton(
                onPressed: _mengirim ? null : _masuk,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                child: Text.rich(
                  TextSpan(
                    text: tr('Sudah punya akun? ', 'Already have an account? '),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.inkSoft,
                    ),
                    children: [
                      TextSpan(
                        text: tr('Masuk', 'Sign In'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFD35400),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

// ============================================================
// KOMPONEN PENDUKUNG
// ============================================================

class _Kotak extends StatelessWidget {
  const _Kotak({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: child,
    );
  }
}

class _JudulBagian extends StatelessWidget {
  const _JudulBagian(this.judul);

  final String judul;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
      child: Text(
        judul,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

class _SubJudul extends StatelessWidget {
  const _SubJudul(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 12),
      child: Row(
        children: [
          Text(
            teks,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.orangeDeep,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(color: AppColors.line, height: 1)),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        teks,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

/// 3-Step Instruction Callout Banner (Persis SanggarClaimScreen)
class _Pengantar extends StatelessWidget {
  const _Pengantar();

  @override
  Widget build(BuildContext context) {
    Widget langkah(String nomor, String teks) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Text(
              nomor,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppColors.orangeDeep,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.orangeTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.orangeSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'Kelola profil pemusik Anda di Katalog Disbud',
              'Manage your musician profile on Katalog Disbud',
            ),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.orangeDeep,
            ),
          ),
          langkah(
            '1',
            tr(
              'Pilih profil pemusik atau komunitas Anda dari katalog (atau daftarkan baru jika belum terdaftar).',
              'Select your musician or community profile from the catalog (or register a new one if not listed).',
            ),
          ),
          langkah(
            '2',
            tr(
              'Unggah Dokumen Profil / Portofolio Pemusik.',
              'Upload Musician Profile / Portfolio Document.',
            ),
          ),
          langkah(
            '3',
            tr(
              'Admin Pusat memverifikasi. Setelah disetujui, akun ini membuka Dashboard Pemusik.',
              'The Central Admin verifies it. Once approved, this account opens the Musician Dashboard.',
            ),
          ),
        ],
      ),
    );
  }
}

class _Peringatan extends StatelessWidget {
  const _Peringatan(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFCEEEE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 13, color: AppColors.danger),
      ),
    );
  }
}

class _PilihanPemusik extends StatelessWidget {
  const _PilihanPemusik({required this.pemusik, required this.onTap});

  final Map<String, dynamic>? pemusik;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = pemusik;
    final nama = p?['nama']?.toString() ?? '';
    final wilayah = p?['wilayah']?.toString() ?? '';
    final kategori = p?['kategori']?.toString() ?? '';

    return Material(
      color: AppColors.field,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.greyLight),
          ),
          child: Row(
            children: [
              _ThumbnailPemusik(pemusik: p, ukuran: 40),
              const SizedBox(width: 12),
              Expanded(
                child: p == null
                    ? Text(
                        tr(
                          'Cari & pilih pemusik / komunitas',
                          'Search & select a musician / community',
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.muted,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            kategori.isNotEmpty && wilayah.isNotEmpty
                                ? '$kategori • $wilayah'
                                : (kategori.isNotEmpty
                                    ? kategori
                                    : (wilayah.isNotEmpty
                                        ? wilayah
                                        : 'DKI Jakarta')),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
              ),
              const Icon(Icons.unfold_more_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThumbnailPemusik extends StatelessWidget {
  const _ThumbnailPemusik({required this.pemusik, required this.ukuran});

  final Map<String, dynamic>? pemusik;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final url = pemusik?['foto_url']?.toString().trim() ?? '';
    final fallback = Container(
      width: ukuran,
      height: ukuran,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.creamDeep,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(
        Icons.music_note_rounded,
        color: AppColors.orangeDeep,
        size: 20,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox.square(
        dimension: ukuran,
        child: url.isEmpty || !url.startsWith('http')
            ? fallback
            : GambarJaringan(
                url,
                latar: AppColors.creamDeep,
                saatGagal: fallback,
                lebarTampil: ukuran,
                tinggiTampil: ukuran,
                rasioDecodeMaks: GambarJaringan.rasioFotoKamera,
                pudarMasuk: Duration.zero,
              ),
      ),
    );
  }
}

class _KartuPengajuan extends StatelessWidget {
  const _KartuPengajuan({required this.pengajuan, this.onDashboard});

  final Map<String, dynamic> pengajuan;
  final VoidCallback? onDashboard;

  @override
  Widget build(BuildContext context) {
    final status = StatusPengajuan.dari(pengajuan['status']);
    final nama = pengajuan['nama_musisi']?.toString() ??
        tr('Pemusik', 'Musician');
    final dibuat = DateTime.tryParse(
      pengajuan['created_at']?.toString() ?? '',
    )?.toLocal();
    final alasan = pengajuan['alasan_penolakan']?.toString().trim() ?? '';

    final (warna, latar, ikon) = switch (status) {
      StatusPengajuan.pending => (
        AppColors.orangeDeep,
        AppColors.orangeTint,
        Icons.hourglass_top_rounded,
      ),
      StatusPengajuan.approved => (
        const Color(0xFF15803D),
        const Color(0xFFE8F5EC),
        Icons.verified_rounded,
      ),
      StatusPengajuan.rejected => (
        AppColors.danger,
        const Color(0xFFFCEEEE),
        Icons.cancel_rounded,
      ),
    };

    return _Kotak(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
                decoration: BoxDecoration(
                  color: latar,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(ikon, size: 14, color: warna),
                    const SizedBox(width: 4),
                    Text(
                      status.label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: warna,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (dibuat != null) ...[
            const SizedBox(height: 4),
            Text(
              tr(
                'Diajukan ${DateFormat('d MMM y, HH:mm', lokalTanggal).format(dibuat)}',
                'Submitted ${DateFormat('d MMM y, HH:mm', 'en_US').format(dibuat)}',
              ),
              style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            switch (status) {
              StatusPengajuan.pending => tr(
                'Dokumen sedang diperiksa Admin Pusat.',
                'The document is being reviewed by the Central Admin.',
              ),
              StatusPengajuan.approved => tr(
                'Akun ini sekarang mengelola profil pemusik tersebut.',
                'This account now manages the musician profile.',
              ),
              StatusPengajuan.rejected =>
                alasan.isEmpty
                    ? tr('Pengajuan ditolak.', 'Request rejected.')
                    : tr('Alasan: $alasan', 'Reason: $alasan'),
            },
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: status == StatusPengajuan.rejected
                  ? AppColors.danger
                  : AppColors.ink,
            ),
          ),
          if (status == StatusPengajuan.approved && onDashboard != null) ...[
            const SizedBox(height: 12),
            TombolGradien(
              onPressed: onDashboard,
              child: Text(
                tr('Buka Dashboard Pemusik', 'Open Musician Dashboard'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pesan extends StatelessWidget {
  const _Pesan({
    required this.ikon,
    required this.judul,
    required this.isi,
    this.aksi,
    this.onAksi,
  });

  final IconData ikon;
  final String judul;
  final String isi;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, size: 44, color: AppColors.orange),
            const SizedBox(height: 14),
            Text(
              judul,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isi,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.inkSoft,
              ),
            ),
            if (aksi != null) ...[
              const SizedBox(height: 20),
              TombolGradien(onPressed: onAksi, child: Text(aksi!)),
            ],
          ],
        ),
      ),
    );
  }
}

class _PemilihPemusikSheet extends StatefulWidget {
  const _PemilihPemusikSheet({required this.katalog});

  final List<Map<String, dynamic>> katalog;

  @override
  State<_PemilihPemusikSheet> createState() => _PemilihPemusikSheetState();
}

class _PemilihPemusikSheetState extends State<_PemilihPemusikSheet> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final kata = _cari.trim().toLowerCase();
    final hasil = kata.isEmpty
        ? widget.katalog
        : widget.katalog.where((item) {
            final teks =
                '${item['nama'] ?? ''} ${item['kategori'] ?? ''} ${item['wilayah'] ?? ''}'
                    .toLowerCase();
            return teks.contains(kata);
          }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.greyLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _cari = v),
                decoration: InputDecoration(
                  hintText: tr(
                    'Cari nama pemusik, komunitas, atau wilayah',
                    'Search musician, community, or area',
                  ),
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
              ),
            ),
            Expanded(
              child: hasil.isEmpty
                  ? Center(
                      child: Text(
                        tr(
                          'Pemusik / komunitas tidak ditemukan',
                          'Musician / community not found',
                        ),
                        style: const TextStyle(color: AppColors.inkSoft),
                      ),
                    )
                  : ListView.separated(
                      controller: scroll,
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: hasil.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: AppColors.line,
                      ),
                      itemBuilder: (context, i) {
                        final item = hasil[i];
                        final nama = item['nama']?.toString() ?? '';
                        final wilayah = item['wilayah']?.toString() ?? '';
                        final kategori = item['kategori']?.toString() ?? '';

                        return ListTile(
                          onTap: () => Navigator.of(context).pop(item),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          leading: _ThumbnailPemusik(
                            pemusik: item,
                            ukuran: 44,
                          ),
                          title: Text(
                            nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          subtitle: Text(
                            kategori.isNotEmpty && wilayah.isNotEmpty
                                ? '$kategori • $wilayah'
                                : (kategori.isNotEmpty
                                    ? kategori
                                    : (wilayah.isNotEmpty
                                        ? wilayah
                                        : 'DKI Jakarta')),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSoft,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.muted,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
