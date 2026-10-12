import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../pengelola/dashboard_sanggar_screen.dart';
import '../services/auth_service.dart';
import '../services/pengajuan_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../utils/lokasi.dart';
import '../widgets/tombol_gradien.dart';

// ============================================================
// KLAIM SANGGAR
// ============================================================
//
// Akun pribadi memilih sanggarnya dari katalog dan mengunggah satu
// Dokumen Profil Sanggar (PDF / JPG / PNG, maks. 10 MB). Admin Pusat
// memverifikasi (AdminVerifikasiSanggarScreen); setelah disetujui akun
// ini membuka Dashboard Sanggar.
//
// Akun admin dan akun yang sudah mengelola sanggar tidak mengajukan.
// ============================================================

class SanggarClaimScreen extends StatefulWidget {
  const SanggarClaimScreen({super.key});

  @override
  State<SanggarClaimScreen> createState() => _SanggarClaimScreenState();
}

enum _Akses { memuat, boleh, admin, pengelola }

class _SanggarClaimScreenState extends State<SanggarClaimScreen> {
  final _auth = AuthService();
  final _catatan = TextEditingController();

  _Akses _akses = _Akses.memuat;
  String? _sanggarKelolaan;
  String? _galatMuat;

  List<Map<String, dynamic>> _sanggar = const [];
  List<Map<String, dynamic>> _pengajuan = const [];

  Map<String, dynamic>? _pilihan;
  DokumenTerpilih? _dokumen;
  bool _mengirim = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    setState(() => _galatMuat = null);
    try {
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
        _akses = _Akses.boleh;
        _galatMuat =
            PengajuanSanggarService.pesanGalat(e) ??
            'Data belum dapat dimuat. Periksa koneksi internet.';
      });
    }
  }

  void _info(String teks) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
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
      dialogTitle: 'Pilih Dokumen Profil Sanggar',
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
      _info('Format dokumen harus PDF, JPG, atau PNG.');
      return;
    }
    if (dokumen.bytes.length > PengajuanSanggarService.ukuranMaks) {
      _info('Ukuran dokumen melebihi 10 MB.');
      return;
    }
    setState(() => _dokumen = dokumen);
  }

  Future<void> _kirim() async {
    final sanggar = _pilihan;
    final dokumen = _dokumen;
    if (sanggar == null) return _info('Pilih sanggar yang ingin diklaim.');
    if (dokumen == null) {
      return _info('Unggah Dokumen Profil Sanggar terlebih dahulu.');
    }

    setState(() => _mengirim = true);
    try {
      await PengajuanSanggarService.ajukan(
        sanggarId: sanggar['id'].toString(),
        dokumen: dokumen,
        catatan: _catatan.text,
      );
      if (!mounted) return;
      setState(() {
        _pilihan = null;
        _dokumen = null;
        _catatan.clear();
      });
      _info('Pengajuan terkirim. Admin Pusat akan memverifikasi dokumenmu.');
      await _muat();
    } catch (e) {
      debugPrint('[KlaimSanggar] kirim gagal: $e');
      if (!mounted) return;
      _info(
        e is ArgumentError
            ? '${e.message}'
            : PengajuanSanggarService.pesanGalat(e) ??
                  'Pengajuan gagal dikirim. Coba lagi.',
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
        title: const Text('Klaim Sanggar'),
      ),
      body: switch (_akses) {
        _Akses.memuat => const Center(
          child: CircularProgressIndicator(color: AppColors.orange),
        ),
        _Akses.admin => const _Pesan(
          ikon: Icons.admin_panel_settings_outlined,
          judul: 'Akun admin',
          isi:
              'Klaim sanggar hanya untuk akun pribadi pengelola sanggar. '
              'Akun Admin Pusat memverifikasi pengajuan dari menu '
              'Verifikasi Klaim Sanggar.',
        ),
        _Akses.pengelola => _Pesan(
          ikon: Icons.verified_rounded,
          judul: 'Sanggar sudah tertaut',
          isi:
              'Akun ini sudah mengelola ${_sanggarKelolaan ?? 'sebuah sanggar'}.',
          aksi: 'Buka Dashboard Sanggar',
          onAksi: _bukaDashboard,
        ),
        _Akses.boleh => RefreshIndicator(
          color: AppColors.orange,
          onRefresh: _muat,
          child: _buildForm(),
        ),
      },
    );
  }

  Widget _buildForm() {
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
          const _JudulBagian('Pengajuan Saya'),
          for (final p in _pengajuan.take(3)) ...[
            _KartuPengajuan(
              pengajuan: p,
              onDashboard: disetujui ? _bukaDashboard : null,
            ),
            const SizedBox(height: 10),
          ],
        ],
        if (menunggu == null && !disetujui) ...[
          _JudulBagian(_pengajuan.isEmpty ? 'Ajukan Klaim' : 'Ajukan Lagi'),
          _Kotak(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Label('Sanggar'),
                _PilihanSanggar(
                  sanggar: _pilihan,
                  onTap: _sanggar.isEmpty ? null : _pilihSanggar,
                ),
                const SizedBox(height: 18),
                const _Label('Dokumen Profil Sanggar'),
                _KotakUnggah(
                  dokumen: _dokumen,
                  onPilih: _mengirim ? null : _pilihDokumen,
                  onHapus: _mengirim
                      ? null
                      : () => setState(() => _dokumen = null),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Berisi wilayah, tagline, deskripsi, dan daftar tarian '
                  'sanggar. PDF, JPG, atau PNG, maksimal 10 MB.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 18),
                const _Label('Catatan untuk Admin (opsional)'),
                TextField(
                  controller: _catatan,
                  maxLines: 3,
                  maxLength: 500,
                  enabled: !_mengirim,
                  decoration: const InputDecoration(
                    hintText: 'Mis. jabatan Anda di sanggar & nomor kontak',
                  ),
                ),
                const SizedBox(height: 8),
                TombolGradien(
                  onPressed: _mengirim ? null : _kirim,
                  memuat: _mengirim,
                  child: const Text('Kirim Pengajuan'),
                ),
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
          const Text(
            'Kelola sanggar Anda di Katalog Disbud',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.orangeDeep,
            ),
          ),
          langkah('1', 'Pilih sanggar Anda dari katalog.'),
          langkah('2', 'Unggah Dokumen Profil Sanggar.'),
          langkah(
            '3',
            'Admin Pusat memverifikasi. Setelah disetujui, akun ini '
                'membuka Dashboard Sanggar.',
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
              const Icon(
                Icons.theater_comedy_rounded,
                color: AppColors.orange,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: s == null
                    ? const Text(
                        'Cari & pilih sanggar',
                        style: TextStyle(fontSize: 14, color: AppColors.muted),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s['nama_sanggar']?.toString() ?? 'Sanggar',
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
            child: const Column(
              children: [
                Icon(
                  Icons.upload_file_rounded,
                  color: AppColors.orangeDeep,
                  size: 30,
                ),
                SizedBox(height: 8),
                Text(
                  'Pilih dokumen',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.orangeDeep,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'PDF, JPG, atau PNG',
                  style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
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
          TextButton(onPressed: onPilih, child: const Text('Ganti')),
          IconButton(
            tooltip: 'Hapus dokumen',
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
        'Sanggar';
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
              'Diajukan ${DateFormat('d MMM y, HH:mm', 'id_ID').format(dibuat)}',
              style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            switch (status) {
              StatusPengajuan.pending =>
                'Dokumen sedang diperiksa Admin Pusat.',
              StatusPengajuan.approved =>
                'Akun ini sekarang pengelola sanggar tersebut.',
              StatusPengajuan.rejected =>
                alasan.isEmpty ? 'Pengajuan ditolak.' : 'Alasan: $alasan',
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
              child: const Text('Buka Dashboard Sanggar'),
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
                decoration: const InputDecoration(
                  hintText: 'Cari nama sanggar atau wilayah',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            Expanded(
              child: hasil.isEmpty
                  ? const Center(
                      child: Text(
                        'Sanggar tidak ditemukan',
                        style: TextStyle(color: AppColors.inkSoft),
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
                          title: Text(
                            s['nama_sanggar']?.toString() ?? 'Sanggar',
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
