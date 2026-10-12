import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/pengajuan_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../utils/lokasi.dart';

// ============================================================
// ADMIN PUSAT: VERIFIKASI KLAIM SANGGAR
// ============================================================
//
// Pengajuan dari SanggarClaimScreen. Admin membuka Dokumen Profil
// Sanggar (tautan sementara dari bucket privat), lalu:
//   Setujui  akun pengaju ditautkan sebagai pengelola sanggar itu dan
//            membuka Dashboard Sanggar saat login berikutnya
//   Tolak    wajib alasan; pengaju melihat alasannya dan boleh
//            mengajukan ulang
// Keputusan lewat RPC putuskan_pengajuan_sanggar (migrasi
// 20261012000000), dicek ulang di server.
// ============================================================

class AdminVerifikasiSanggarScreen extends StatefulWidget {
  const AdminVerifikasiSanggarScreen({super.key});

  @override
  State<AdminVerifikasiSanggarScreen> createState() =>
      _AdminVerifikasiSanggarScreenState();
}

class _AdminVerifikasiSanggarScreenState
    extends State<AdminVerifikasiSanggarScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(
    length: StatusPengajuan.values.length,
    vsync: this,
  )..addListener(_gantiTab);

  bool _memuat = true;
  String? _galat;
  List<Map<String, dynamic>> _daftar = const [];

  /// Pengajuan yang sedang diputuskan / dibuka dokumennya.
  final Set<String> _sibuk = {};

  StatusPengajuan get _status => StatusPengajuan.values[_tab.index];

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _gantiTab() {
    if (!_tab.indexIsChanging) _muat();
  }

  Future<void> _muat() async {
    final status = _status;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final data = await PengajuanSanggarService.daftarAdmin(status);
      if (!mounted || status != _status) return;
      setState(() {
        _daftar = data;
        _memuat = false;
      });
    } catch (e) {
      debugPrint('[VerifikasiSanggar] gagal dimuat: $e');
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat =
            PengajuanSanggarService.pesanGalat(e) ??
            'Pengajuan gagal dimuat: $e';
      });
    }
  }

  void _info(String teks) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  static String _id(Map<String, dynamic> p) => p['id'].toString();

  static String _namaSanggar(Map<String, dynamic> p) =>
      (p['sanggar'] as Map?)?['nama_sanggar']?.toString() ?? 'Sanggar';

  static String _pemohon(Map<String, dynamic> p) =>
      p['pemohon_nama']?.toString().trim().isNotEmpty == true
      ? '${p['pemohon_nama']} (${p['pemohon_email'] ?? '-'})'
      : p['pemohon_email']?.toString() ?? 'Akun tanpa email';

  // ------------------------------------------------------------
  // Aksi
  // ------------------------------------------------------------

  Future<void> _bukaDokumen(Map<String, dynamic> p) async {
    final path = p['dokumen_url']?.toString() ?? '';
    if (path.isEmpty) return _info('Dokumen tidak ditemukan.');

    final id = _id(p);
    setState(() => _sibuk.add(id));
    try {
      final url = await PengajuanSanggarService.tautanDokumen(path);
      final terbuka = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!terbuka) _info('Dokumen tidak dapat dibuka di perangkat ini.');
    } catch (e) {
      debugPrint('[VerifikasiSanggar] buka dokumen: $e');
      _info('Dokumen gagal dibuka: $e');
    } finally {
      if (mounted) setState(() => _sibuk.remove(id));
    }
  }

  Future<void> _setujui(Map<String, dynamic> p) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Setujui klaim sanggar?'),
        content: Text(
          '${_pemohon(p)} akan menjadi pengelola ${_namaSanggar(p)} dan '
          'dapat membuka Dashboard Sanggar untuk mengubah profil, tarian, '
          'paket, dan pesanan sanggar ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF15803D),
            ),
            child: const Text('Setujui'),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;
    await _putuskan(p, setuju: true);
  }

  Future<void> _tolak(Map<String, dynamic> p) async {
    final alasan = await showDialog<String>(
      context: context,
      builder: (_) => _DialogTolak(namaSanggar: _namaSanggar(p)),
    );
    if (alasan == null || !mounted) return;
    await _putuskan(p, setuju: false, alasan: alasan);
  }

  Future<void> _putuskan(
    Map<String, dynamic> p, {
    required bool setuju,
    String? alasan,
  }) async {
    final id = _id(p);
    setState(() => _sibuk.add(id));
    try {
      await PengajuanSanggarService.putuskan(
        id: id,
        setuju: setuju,
        alasan: alasan,
      );
      if (!mounted) return;
      _info(
        setuju
            ? '${_namaSanggar(p)} kini dikelola ${p['pemohon_email'] ?? 'pengaju'}.'
            : 'Pengajuan ditolak.',
      );
    } on TimeoutException {
      _info('Server tidak merespons. Periksa koneksi, lalu coba lagi.');
    } catch (e) {
      debugPrint('[VerifikasiSanggar] putuskan gagal: $e');
      _info(
        PengajuanSanggarService.pesanGalat(e) ?? 'Keputusan gagal disimpan: $e',
      );
    } finally {
      if (mounted) setState(() => _sibuk.remove(id));
    }
    // Disamakan dengan server, termasuk bila sudah diputuskan admin lain.
    if (mounted) await _muat();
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
        title: const Text('Verifikasi Klaim Sanggar'),
        bottom: TabBar(
          controller: _tab,
          labelColor: AppColors.orangeDeep,
          indicatorColor: AppColors.orange,
          unselectedLabelColor: AppColors.inkSoft,
          tabs: [for (final s in StatusPengajuan.values) Tab(text: s.label)],
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.orange,
        onRefresh: _muat,
        child: _memuat
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.orange),
              )
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  if (_galat != null)
                    _Kosong(_galat!)
                  else if (_daftar.isEmpty)
                    _Kosong(switch (_status) {
                      StatusPengajuan.pending =>
                        'Tidak ada klaim sanggar yang menunggu verifikasi.',
                      StatusPengajuan.approved =>
                        'Belum ada klaim yang disetujui.',
                      StatusPengajuan.rejected =>
                        'Belum ada klaim yang ditolak.',
                    })
                  else
                    for (final p in _daftar) ...[
                      _KartuPengajuan(
                        pengajuan: p,
                        pemohon: _pemohon(p),
                        sibuk: _sibuk.contains(_id(p)),
                        onDokumen: () => _bukaDokumen(p),
                        onSetujui: () => _setujui(p),
                        onTolak: () => _tolak(p),
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
      ),
    );
  }
}

class _KartuPengajuan extends StatelessWidget {
  const _KartuPengajuan({
    required this.pengajuan,
    required this.pemohon,
    required this.sibuk,
    required this.onDokumen,
    required this.onSetujui,
    required this.onTolak,
  });

  final Map<String, dynamic> pengajuan;
  final String pemohon;
  final bool sibuk;
  final VoidCallback onDokumen;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  static String _waktu(Object? nilai) {
    final w = DateTime.tryParse(nilai?.toString() ?? '')?.toLocal();
    return w == null ? '-' : DateFormat('d MMM y, HH:mm', 'id_ID').format(w);
  }

  @override
  Widget build(BuildContext context) {
    final p = pengajuan;
    final status = StatusPengajuan.dari(p['status']);
    final sanggar = (p['sanggar'] as Map?) ?? const {};
    final lokasi = lokasiSingkat(sanggar['alamat_sanggar']);
    final namaDokumen = p['nama_dokumen']?.toString() ?? 'Dokumen Profil';
    final pdf = namaDokumen.toLowerCase().endsWith('.pdf');
    final catatan = p['catatan']?.toString().trim() ?? '';
    final alasan = p['alasan_penolakan']?.toString().trim() ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sanggar['nama_sanggar']?.toString() ?? 'Sanggar',
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          if (lokasi.isNotEmpty)
            Text(
              lokasi,
              style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
            ),
          const SizedBox(height: 12),
          _Baris(ikon: Icons.person_outline_rounded, teks: pemohon),
          _Baris(
            ikon: Icons.schedule_rounded,
            teks: 'Diajukan ${_waktu(p['created_at'])}',
          ),
          if (catatan.isNotEmpty)
            _Baris(ikon: Icons.notes_rounded, teks: catatan),
          if (status != StatusPengajuan.pending)
            _Baris(
              ikon: status == StatusPengajuan.approved
                  ? Icons.verified_rounded
                  : Icons.cancel_outlined,
              teks:
                  '${status.label} ${_waktu(p['diputuskan_at'])}'
                  '${alasan.isEmpty ? '' : '\nAlasan: $alasan'}',
            ),
          const SizedBox(height: 12),

          // Dokumen Profil Sanggar
          Material(
            color: AppColors.field,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: sibuk ? null : onDokumen,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.greyLight),
                ),
                child: Row(
                  children: [
                    Icon(
                      pdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                      color: pdf ? AppColors.danger : AppColors.blue,
                      size: 26,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            namaDokumen,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const Text(
                            'Lihat / unduh Dokumen Profil Sanggar',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.orangeDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.open_in_new_rounded,
                      size: 20,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),

          if (status == StatusPengajuan.pending) ...[
            const SizedBox(height: 14),
            if (sibuk)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: AppColors.orange,
                    ),
                  ),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onTolak,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: const BorderSide(color: AppColors.danger),
                      ),
                      child: const Text('Tolak'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: onSetujui,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D),
                      ),
                      child: const Text('Setujui'),
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _Baris extends StatelessWidget {
  const _Baris({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 16, color: AppColors.muted),
          const SizedBox(width: 8),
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
  }
}

class _Kosong extends StatelessWidget {
  const _Kosong(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
      child: Text(
        teks,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13.5, color: AppColors.inkSoft),
      ),
    );
  }
}

/// Alasan penolakan wajib diisi.
class _DialogTolak extends StatefulWidget {
  const _DialogTolak({required this.namaSanggar});

  final String namaSanggar;

  @override
  State<_DialogTolak> createState() => _DialogTolakState();
}

class _DialogTolakState extends State<_DialogTolak> {
  final _alasan = TextEditingController();
  bool _kosong = false;

  @override
  void dispose() {
    _alasan.dispose();
    super.dispose();
  }

  void _kirim() {
    final teks = _alasan.text.trim();
    if (teks.isEmpty) {
      setState(() => _kosong = true);
      return;
    }
    Navigator.pop(context, teks);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tolak klaim sanggar?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Alasan dikirim ke pengaju klaim ${widget.namaSanggar}.',
            style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _alasan,
            autofocus: true,
            maxLines: 3,
            maxLength: 300,
            onChanged: (_) {
              if (_kosong) setState(() => _kosong = false);
            },
            decoration: InputDecoration(
              labelText: 'Alasan penolakan',
              hintText: 'Mis. dokumen tidak memuat daftar tarian',
              errorText: _kosong ? 'Alasan wajib diisi' : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _kirim,
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          child: const Text('Tolak'),
        ),
      ],
    );
  }
}
