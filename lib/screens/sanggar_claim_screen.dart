import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../auth/auth_guard.dart';
import '../pengelola/dashboard_sanggar_screen.dart';
import '../services/auth_service.dart';
import '../services/kontak_profil.dart';
import '../services/pengajuan_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../utils/foto_sanggar.dart';
import '../utils/lokasi.dart';
import '../widgets/form_kode_otp.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';

// ============================================================
// KLAIM SANGGAR (DAFTAR AKUN + PENGAJUAN)
// ============================================================
//
// Pengelola sanggar memilih sanggarnya dari katalog dan mengunggah
// satu Dokumen Profil Sanggar (PDF / JPG / PNG, maks. 10 MB). Admin
// Pusat memverifikasi (AdminVerifikasiSanggarScreen); setelah
// disetujui akun ini membuka Dashboard Sanggar.
//
// Tamu tidak dipaksa masuk lebih dulu: di layar ini juga mengisi email
// & kata sandi. Saat dikirim:
//   1. akun didaftarkan (metadata klaim_sanggar: 'pending');
//   2. bila 'Confirm email' aktif, kode OTP diminta di layar ini juga
//      (unggah dokumen & simpan pengajuan butuh sesi login);
//   3. pengajuan disimpan berstatus 'pending'.
// Sanggar & dokumen yang dipilih tetap tersimpan selama langkah kode.
//
// Akun admin dan akun yang sudah mengelola sanggar tidak mengajukan.
// ============================================================

class SanggarClaimScreen extends StatefulWidget {
  const SanggarClaimScreen({super.key});

  @override
  State<SanggarClaimScreen> createState() => _SanggarClaimScreenState();
}

enum _Akses { memuat, tamu, boleh, admin, pengelola }

class _SanggarClaimScreenState extends State<SanggarClaimScreen> {
  final _auth = AuthService();
  final _catatan = TextEditingController();
  final _email = TextEditingController();
  final _sandi = TextEditingController();

  // Informasi Pendaftar / PIC (kolom pic_* pengajuan_sanggar). Nama PIC
  // juga menjadi nama akun baru bagi tamu.
  final _picNama = TextEditingController();
  final _picTelepon = TextEditingController();
  String? _picJabatan;

  static const _pilihanJabatan = ['Ketua Sanggar', 'Pengurus', 'Anggota'];

  _Akses _akses = _Akses.memuat;
  String? _sanggarKelolaan;
  String? _galatMuat;

  List<Map<String, dynamic>> _sanggar = const [];
  List<Map<String, dynamic>> _pengajuan = const [];

  Map<String, dynamic>? _pilihan;
  DokumenTerpilih? _dokumen;
  bool _mengirim = false;
  bool _sandiTersembunyi = true;

  /// Email yang menunggu kode OTP pendaftaran; null = langkah formulir.
  String? _emailVerifikasi;

  @override
  void initState() {
    super.initState();
    _isiOtomatisPic();
    _muat();
  }

  @override
  void dispose() {
    _catatan.dispose();
    _email.dispose();
    _sandi.dispose();
    _picNama.dispose();
    _picTelepon.dispose();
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

  Future<void> _muat() async {
    setState(() => _galatMuat = null);
    try {
      if (!sudahLogin) {
        // Tamu: cukup daftar sanggar (katalog dapat dibaca tanpa login).
        final sanggar = await PengajuanSanggarService.daftarSanggar();
        if (!mounted) return;
        setState(() {
          _akses = _Akses.tamu;
          _sanggar = sanggar;
          _pengajuan = const [];
        });
        return;
      }

      final (admin, cek) = await (
        _auth.isAdmin(),
        _auth.cekPengelolaSanggar(),
      ).wait;
      if (admin) {
        if (mounted) setState(() => _akses = _Akses.admin);
        return;
      }
      if (cek.sanggar != null) {
        if (!mounted) return;
        setState(() {
          _akses = _Akses.pengelola;
          _sanggarKelolaan = cek.sanggar!['nama_sanggar']?.toString();
        });
        return;
      }

      // Galat pertama langsung dilempar (eagerError), bukan dibungkus.
      final hasil = await Future.wait([
        PengajuanSanggarService.daftarSanggar(),
        PengajuanSanggarService.milikSaya(),
      ], eagerError: true);
      if (!mounted) return;
      setState(() {
        _akses = _Akses.boleh;
        _sanggar = hasil[0];
        _pengajuan = hasil[1];
      });
    } catch (e) {
      debugPrint('[KlaimSanggar] gagal dimuat: $e');
      if (!mounted) return;
      setState(() {
        _akses = sudahLogin ? _Akses.boleh : _Akses.tamu;
        _galatMuat =
            PengajuanSanggarService.pesanGalat(e) ??
            tr(
              'Data belum dapat dimuat. Periksa koneksi internet.',
              'Data could not be loaded. Check your internet connection.',
            );
      });
    }
  }

  void _info(String teks, {SnackBarAction? aksi}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks), action: aksi));
  }

  Map<String, dynamic>? get _menunggu => _pengajuan
      .where(
        (p) => StatusPengajuan.dari(p['status']) == StatusPengajuan.pending,
      )
      .firstOrNull;

  // ------------------------------------------------------------
  // Aksi
  // ------------------------------------------------------------

  Future<void> _pilihSanggar() async {
    final hasil = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PemilihSanggar(sanggar: _sanggar),
    );
    if (hasil != null && mounted) setState(() => _pilihan = hasil);
  }

  Future<void> _pilihDokumen() async {
    final berkas = await FilePicker.pickFile(
      dialogTitle: tr(
        'Pilih Dokumen Profil Sanggar',
        'Select Studio Profile Document',
      ),
      type: FileType.custom,
      allowedExtensions: PengajuanSanggarService.ekstensiDiizinkan,
    );
    if (berkas == null || !mounted) return;

    final dokumen = DokumenTerpilih(
      nama: berkas.name,
      bytes: await berkas.readAsBytes(),
    );
    if (!mounted) return;
    if (PengajuanSanggarService.tipeKonten(dokumen.ekstensi) == null) {
      _info(
        tr(
          'Format dokumen harus PDF, JPG, atau PNG.',
          'The document must be a PDF, JPG or PNG.',
        ),
      );
      return;
    }
    if (dokumen.bytes.length > PengajuanSanggarService.ukuranMaks) {
      _info(
        tr(
          'Ukuran dokumen melebihi 10 MB.',
          'The document size exceeds 10 MB.',
        ),
      );
      return;
    }
    setState(() => _dokumen = dokumen);
  }

  /// Sudah punya akun: masuk, lalu kembali ke layar ini.
  Future<void> _masuk() async {
    final berhasil = await bukaLogin(
      context,
      alasan: tr(
        'Masuk dengan akun pribadi untuk mendaftarkan akun sanggar.',
        'Sign in with a personal account to register a studio account.',
      ),
    );
    if (berhasil && mounted) {
      _isiOtomatisPic();
      await _muat();
    }
  }

  Future<void> _kirim() async {
    if (_pilihan == null) {
      return _info(
        tr(
          'Pilih sanggar yang ingin didaftarkan.',
          'Select the studio you want to register.',
        ),
      );
    }
    if (_picNama.text.trim().isEmpty) {
      return _info(
        tr(
          'Isi nama lengkap pendaftar / PIC.',
          'Enter the full name of the applicant / PIC.',
        ),
      );
    }
    if (!KontakProfil.nomorValid(_picTelepon.text)) {
      return _info(
        tr(
          'Isi nomor WhatsApp / telepon yang valid (9-15 digit).',
          'Enter a valid WhatsApp / phone number (9-15 digits).',
        ),
      );
    }
    if (_dokumen == null) {
      return _info(
        tr(
          'Unggah Dokumen Profil Sanggar terlebih dahulu.',
          'Upload the Studio Profile Document first.',
        ),
      );
    }
    if (sudahLogin) return _ajukan();

    // ---- Tamu: daftar akun lebih dulu ----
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
        nama: _picNama.text.trim(),
        dataTambahan: const {'klaim_sanggar': 'pending'},
      );
      if (!mounted) return;
      if (perluVerifikasiEmail(hasil)) {
        setState(() => _emailVerifikasi = email);
        return;
      }
    } catch (e) {
      debugPrint('[KlaimSanggar] daftar gagal: $e');
      if (!mounted) return;
      final terdaftar = e is AuthException && e.code == 'user_already_exists';
      _info(
        terdaftar
            ? tr(
                'Email ini sudah terdaftar. Masuk untuk melanjutkan klaim.',
                'This email is already registered. Sign in to continue the claim.',
              )
            : pesanGagalAuth(
                e,
                umum: tr(
                  'Pendaftaran gagal. Silakan coba beberapa saat lagi.',
                  'Registration failed. Please try again in a moment.',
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

    // 'Confirm email' nonaktif: sudah masuk, langsung ajukan.
    await _ajukan();
  }

  /// Kode OTP benar: kini ada sesi, jadi dokumen bisa diunggah.
  Future<void> _verifikasi(String kode) async {
    await _auth.verifikasiEmail(email: _emailVerifikasi!, kode: kode);
    if (!mounted) return;
    setState(() => _emailVerifikasi = null);
    // Di luar onVerifikasi: galat pengajuan tidak tampil sebagai "kode
    // salah" di formulir OTP.
    unawaited(_ajukan());
  }

  Future<void> _ajukan() async {
    final sanggar = _pilihan;
    final dokumen = _dokumen;
    if (sanggar == null || dokumen == null) return;

    setState(() => _mengirim = true);
    try {
      await PengajuanSanggarService.ajukan(
        sanggarId: sanggar['id'].toString(),
        dokumen: dokumen,
        picNama: _picNama.text,
        picTelepon: _picTelepon.text,
        picJabatan: _picJabatan,
        catatan: _catatan.text,
      );
      // Nama & nomor PIC melengkapi Profil yang masih kosong (latar).
      unawaited(
        KontakProfil.lengkapiBilaKosong(
          nama: _picNama.text,
          nomor: _picTelepon.text,
        ),
      );
      if (!mounted) return;
      setState(() {
        _pilihan = null;
        _dokumen = null;
        _catatan.clear();
        _sandi.clear();
      });
      _info(
        tr(
          'Pengajuan terkirim. Admin Pusat akan memverifikasi dokumenmu.',
          'Request sent. The Central Admin will verify your document.',
        ),
      );
      await _muat();
    } catch (e) {
      debugPrint('[KlaimSanggar] kirim gagal: $e');
      if (!mounted) return;
      // Akun sudah masuk: layar berganti ke mode akun, isian tetap ada,
      // jadi pengguna cukup menekan Kirim lagi.
      await _muat();
      if (!mounted) return;
      _info(
        e is ArgumentError
            ? '${e.message}'
            : PengajuanSanggarService.pesanGalat(e) ??
                  tr(
                    'Pengajuan gagal dikirim. Coba lagi.',
                    'The request could not be sent. Please try again.',
                  ),
      );
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  void _bukaDashboard() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DashboardSanggarScreen()),
      (route) => false,
    );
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
        title: Text(tr('Daftar Akun Sanggar', 'Register Studio Account')),
      ),
      body: switch (_akses) {
        _Akses.memuat => const Center(
          child: CircularProgressIndicator(color: AppColors.orange),
        ),
        _Akses.admin => _Pesan(
          ikon: Icons.admin_panel_settings_outlined,
          judul: tr('Akun admin', 'Admin account'),
          isi: tr(
            'Pendaftaran akun sanggar hanya untuk akun pribadi pengelola sanggar. '
                'Akun Admin Pusat memverifikasi pengajuan dari menu '
                'Verifikasi Daftar Akun Sanggar.',
            'Studio account registrations are only for personal accounts of studio managers. The Central Admin account verifies requests from the Studio Account Registration Verification menu.',
          ),
        ),
        _Akses.pengelola => _Pesan(
          ikon: Icons.verified_rounded,
          judul: tr('Sanggar sudah tertaut', 'Studio already linked'),
          isi: tr(
            'Akun ini sudah mengelola ${_sanggarKelolaan ?? 'sebuah sanggar'}.',
            'This account already manages ${_sanggarKelolaan ?? 'a studio'}.',
          ),
          aksi: tr('Buka Dashboard Sanggar', 'Open Studio Dashboard'),
          onAksi: _bukaDashboard,
        ),
        _Akses.tamu when _emailVerifikasi != null => _buildVerifikasi(),
        _Akses.tamu || _Akses.boleh => RefreshIndicator(
          color: AppColors.orange,
          onRefresh: _muat,
          child: _buildForm(),
        ),
      },
    );
  }

  Widget _buildVerifikasi() {
    final email = _emailVerifikasi!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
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
              'Masukkan ${FormKodeOtp.panjang} digit kode yang kami kirim '
                  'ke ',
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
                  '. Setelah terverifikasi, pengajuan klaim langsung '
                      'dikirim.',
                  '. Once verified, your claim request is sent right away.',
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
          if (tamu) ...[
            _JudulBagian(tr('Akun Pengelola', 'Manager Account')),
            _Kotak(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Label(tr('Email pribadi', 'Personal email')),
                  TextField(
                    controller: _email,
                    enabled: !_mengirim,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: tr('nama@email.com', 'name@email.com'),
                    ),
                  ),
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
                  const SizedBox(height: 10),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        tr('Sudah punya akun?', 'Already have an account?'),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.inkSoft,
                        ),
                      ),
                      TextButton(
                        onPressed: _mengirim ? null : _masuk,
                        child: Text(tr('Masuk', 'Sign In')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          _JudulBagian(
            tamu || _pengajuan.isEmpty
                ? tr('Formulir Pendaftaran Sanggar', 'Studio Registration Form')
                : tr('Ajukan Lagi', 'Submit Again'),
          ),
          _Kotak(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Label(tr('Sanggar', 'Studio')),
                _PilihanSanggar(
                  sanggar: _pilihan,
                  onTap: _sanggar.isEmpty || _mengirim ? null : _pilihSanggar,
                ),

                // ---- Informasi Pendaftar / PIC (sebelum dokumen) ----
                _SubJudul(
                  tr(
                    'Informasi Pendaftar / PIC',
                    'Applicant / PIC Information',
                  ),
                ),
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
                const SizedBox(height: 14),
                _Label(tr('Jabatan di Sanggar', 'Position at the Studio')),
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
                      ),
                  ],
                ),

                _SubJudul(tr('Dokumen', 'Document')),
                _Label(tr('Dokumen Profil Sanggar', 'Studio Profile Document')),
                _KotakUnggah(
                  dokumen: _dokumen,
                  onPilih: _mengirim ? null : _pilihDokumen,
                  onHapus: _mengirim
                      ? null
                      : () => setState(() => _dokumen = null),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'Berisi wilayah, tagline, deskripsi, dan daftar tarian '
                        'sanggar. PDF, JPG, atau PNG, maksimal 10 MB.',
                    'Contains the studio\'s area, tagline, description and list of dances. PDF, JPG or PNG, max 10 MB.',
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
                const SizedBox(height: 8),
                TombolGradien(
                  onPressed: _mengirim ? null : _kirim,
                  memuat: _mengirim,
                  child: Text(
                    tamu
                        ? tr(
                            'Daftar & Kirim Pengajuan',
                            'Register & Submit Request',
                          )
                        : tr('Kirim Pengajuan', 'Submit Request'),
                  ),
                ),
                if (tamu) ...[
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      'Akun berstatus menunggu verifikasi sampai Admin Pusat '
                          'menyetujui klaim. Setelah disetujui, akun ini masuk ke '
                          'Dashboard Sanggar.',
                      'The account stays pending verification until the Central Admin approves the claim. Once approved, this account opens the Studio Dashboard.',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ============================================================
// KOMPONEN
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

/// Pemisah bagian di dalam satu kotak formulir.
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
              'Kelola sanggar Anda di Katalog Disbud',
              'Manage your studio on Katalog Disbud',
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
              'Pilih sanggar Anda dari katalog.',
              'Select your studio from the catalog.',
            ),
          ),
          langkah(
            '2',
            tr(
              'Unggah Dokumen Profil Sanggar.',
              'Upload the Studio Profile Document.',
            ),
          ),
          langkah(
            '3',
            tr(
              'Admin Pusat memverifikasi. Setelah disetujui, akun ini '
                  'membuka Dashboard Sanggar.',
              'The Central Admin verifies it. Once approved, this account opens the Studio Dashboard.',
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

class _PilihanSanggar extends StatelessWidget {
  const _PilihanSanggar({required this.sanggar, required this.onTap});

  final Map<String, dynamic>? sanggar;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = sanggar;
    final lokasi = s == null ? '' : lokasiSingkat(s['alamat_sanggar']);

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
              _ThumbnailSanggar(sanggar: s, ukuran: 40),
              const SizedBox(width: 12),
              Expanded(
                child: s == null
                    ? Text(
                        tr('Cari & pilih sanggar', 'Search & select a studio'),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.muted,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s['nama_sanggar']?.toString() ??
                                tr('Sanggar', 'Studio'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          if (lokasi.isNotEmpty)
                            Text(
                              lokasi,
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

/// Foto / logo sanggar (lihat fotoSanggar); logo resmi Dinas
/// Kebudayaan bila belum ada sanggar terpilih atau sanggar tanpa foto.
class _ThumbnailSanggar extends StatelessWidget {
  const _ThumbnailSanggar({required this.sanggar, required this.ukuran});

  final Map<String, dynamic>? sanggar;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final url = sanggar == null ? '' : fotoSanggar(sanggar!);
    const logo = LogoCadangan(latar: Colors.white, skala: 0.78);

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox.square(
        dimension: ukuran,
        child: url.isEmpty
            ? logo
            : GambarJaringan(
                url,
                latar: AppColors.creamDeep,
                saatGagal: logo,
                lebarTampil: ukuran,
                tinggiTampil: ukuran,
                rasioDecodeMaks: GambarJaringan.rasioFotoKamera,
                pudarMasuk: Duration.zero,
              ),
      ),
    );
  }
}

class _KotakUnggah extends StatelessWidget {
  const _KotakUnggah({
    required this.dokumen,
    required this.onPilih,
    required this.onHapus,
  });

  final DokumenTerpilih? dokumen;
  final VoidCallback? onPilih;
  final VoidCallback? onHapus;

  static String _ukuran(int byte) => byte >= 1024 * 1024
      ? '${(byte / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(byte / 1024).ceil()} KB';

  @override
  Widget build(BuildContext context) {
    final d = dokumen;
    final radius = BorderRadius.circular(12);

    if (d == null) {
      return Material(
        color: AppColors.orangeTint.withValues(alpha: 0.5),
        borderRadius: radius,
        child: InkWell(
          onTap: onPilih,
          borderRadius: radius,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: AppColors.orange.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.upload_file_rounded,
                  color: AppColors.orangeDeep,
                  size: 30,
                ),
                const SizedBox(height: 8),
                Text(
                  tr('Pilih dokumen', 'Select document'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.orangeDeep,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tr('PDF, JPG, atau PNG', 'PDF, JPG or PNG'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.field,
        borderRadius: radius,
        border: Border.all(color: AppColors.greyLight),
      ),
      child: Row(
        children: [
          Icon(
            d.pdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
            color: d.pdf ? AppColors.danger : AppColors.blue,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  _ukuran(d.bytes.length),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onPilih, child: Text(tr('Ganti', 'Change'))),
          IconButton(
            tooltip: tr('Hapus dokumen', 'Remove document'),
            onPressed: onHapus,
            icon: const Icon(Icons.close_rounded, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

/// Status satu pengajuan milik pengguna.
class _KartuPengajuan extends StatelessWidget {
  const _KartuPengajuan({required this.pengajuan, this.onDashboard});

  final Map<String, dynamic> pengajuan;
  final VoidCallback? onDashboard;

  @override
  Widget build(BuildContext context) {
    final status = StatusPengajuan.dari(pengajuan['status']);
    final nama =
        (pengajuan['sanggar'] as Map?)?['nama_sanggar']?.toString() ??
        tr('Sanggar', 'Studio');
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
                'Akun ini sekarang pengelola sanggar tersebut.',
                'This account now manages the studio.',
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
                tr('Buka Dashboard Sanggar', 'Open Studio Dashboard'),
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

/// Lembar bawah: cari sanggar berdasarkan nama / alamat.
class _PemilihSanggar extends StatefulWidget {
  const _PemilihSanggar({required this.sanggar});

  final List<Map<String, dynamic>> sanggar;

  @override
  State<_PemilihSanggar> createState() => _PemilihSanggarState();
}

class _PemilihSanggarState extends State<_PemilihSanggar> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final kata = _cari.trim().toLowerCase();
    final hasil = kata.isEmpty
        ? widget.sanggar
        : widget.sanggar.where((s) {
            final teks =
                '${s['nama_sanggar'] ?? ''} ${s['alamat_sanggar'] ?? ''}'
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
                    'Cari nama sanggar atau wilayah',
                    'Search studio name or area',
                  ),
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
              ),
            ),
            Expanded(
              child: hasil.isEmpty
                  ? Center(
                      child: Text(
                        tr('Sanggar tidak ditemukan', 'Studio not found'),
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
                        final s = hasil[i];
                        final lokasi = lokasiSingkat(s['alamat_sanggar']);
                        final grade = s['grade']?.toString() ?? '';
                        return ListTile(
                          leading: _ThumbnailSanggar(sanggar: s, ukuran: 40),
                          title: Text(
                            s['nama_sanggar']?.toString() ??
                                tr('Sanggar', 'Studio'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          subtitle: lokasi.isEmpty ? null : Text(lokasi),
                          trailing: grade.isEmpty
                              ? null
                              : Text(
                                  'Grade $grade',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.orangeDeep,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                          onTap: () => Navigator.pop(context, s),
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
