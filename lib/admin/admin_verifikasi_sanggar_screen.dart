import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/pengajuan_pemusik_service.dart';
import '../services/pengajuan_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../utils/lokasi.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// ADMIN PUSAT: VERIFIKASI DAFTAR AKUN SANGGAR / PEMUSIK
// ============================================================
//
// Pengajuan dari SanggarClaimScreen ([JenisPengajuan.sanggar]) atau
// RegisterPemusikScreen ([JenisPengajuan.pemusik]). Admin membuka
// dokumen pengajuan (tautan sementara dari bucket privat), lalu:
//   Setujui  sanggar: akun pengaju ditautkan sebagai pengelola sanggar
//            itu; pemusik: profil pemusik dibuat dari isian pengajuan
//            dan akun ditautkan sebagai pengelolanya. Login berikutnya
//            membuka dashboard masing-masing.
//   Tolak    wajib alasan; pengaju melihat alasannya dan boleh
//            mengajukan ulang
// Keputusan lewat RPC putuskan_pengajuan_sanggar (migrasi
// 20261012000000) / putuskan_pengajuan_pemusik (20261023000100),
// dicek ulang di server.
// ============================================================

enum JenisPengajuan { sanggar, pemusik }

class AdminVerifikasiSanggarScreen extends StatefulWidget {
  const AdminVerifikasiSanggarScreen({
    super.key,
    this.jenis = JenisPengajuan.sanggar,
  });

  final JenisPengajuan jenis;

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

  bool get _pemusik => widget.jenis == JenisPengajuan.pemusik;

  String? _pesanGalat(Object e) => _pemusik
      ? PengajuanPemusikService.pesanGalat(e)
      : PengajuanSanggarService.pesanGalat(e);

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
      final data = _pemusik
          ? await PengajuanPemusikService.daftarAdmin(status)
          : await PengajuanSanggarService.daftarAdmin(status);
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
            _pesanGalat(e) ??
            tr(
              'Pengajuan gagal dimuat: ${pesanGalatUmum(e)}',
              'Failed to load requests: ${pesanGalatUmum(e)}',
            );
      });
    }
  }

  void _info(String teks) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  static String _id(Map<String, dynamic> p) => p['id'].toString();

  /// Nama yang diajukan: sanggar (dari katalog) atau pemusik baru.
  String _namaSanggar(Map<String, dynamic> p) => _pemusik
      ? p['nama_musisi']?.toString() ?? tr('Pemusik', 'Musician')
      : (p['sanggar'] as Map?)?['nama_sanggar']?.toString() ??
            tr('Sanggar', 'Studio');

  static String _pemohon(Map<String, dynamic> p) =>
      p['pemohon_nama']?.toString().trim().isNotEmpty == true
      ? '${p['pemohon_nama']} (${p['pemohon_email'] ?? '-'})'
      : p['pemohon_email']?.toString() ??
            tr('Akun tanpa email', 'Account without email');

  // ------------------------------------------------------------
  // Aksi
  // ------------------------------------------------------------

  Future<void> _bukaDokumen(Map<String, dynamic> p) async {
    final path = p['dokumen_url']?.toString() ?? '';
    if (path.isEmpty) {
      return _info(tr('Dokumen tidak ditemukan.', 'Document not found.'));
    }

    final id = _id(p);
    setState(() => _sibuk.add(id));
    try {
      final url = _pemusik
          ? await PengajuanPemusikService.tautanDokumen(path)
          : await PengajuanSanggarService.tautanDokumen(path);
      final terbuka = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!terbuka) {
        _info(
          tr(
            'Dokumen tidak dapat dibuka di perangkat ini.',
            'The document cannot be opened on this device.',
          ),
        );
      }
    } catch (e) {
      debugPrint('[VerifikasiSanggar] buka dokumen: $e');
      _info(
        tr(
          'Dokumen gagal dibuka: ${pesanGalatUmum(e)}',
          'Failed to open document: ${pesanGalatUmum(e)}',
        ),
      );
    } finally {
      if (mounted) setState(() => _sibuk.remove(id));
    }
  }

  Future<void> _setujui(Map<String, dynamic> p) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _pemusik
              ? tr(
                  'Setujui pendaftaran akun pemusik?',
                  'Approve musician account registration?',
                )
              : tr(
                  'Setujui pendaftaran akun sanggar?',
                  'Approve studio account registration?',
                ),
        ),
        content: Text(
          _pemusik
              ? tr(
                  'Profil pemusik ${_namaSanggar(p)} dibuat di katalog dan '
                      '${_pemohon(p)} menjadi pengelolanya: dapat membuka '
                      'Dashboard Pemusik untuk mengubah profil, karya, dan jasa.',
                  'The musician profile ${_namaSanggar(p)} is created in the '
                      'catalog and ${_pemohon(p)} becomes its manager, able to '
                      'open the Musician Dashboard to edit the profile, works '
                      'and services.',
                )
              : tr(
                  '${_pemohon(p)} akan menjadi pengelola ${_namaSanggar(p)} dan '
                      'dapat membuka Dashboard Sanggar untuk mengubah profil, tarian, '
                      'paket, dan pesanan sanggar ini.',
                  '${_pemohon(p)} will become the manager of ${_namaSanggar(p)} and can open the Studio Dashboard to edit this studio\'s profile, dances, packages and orders.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
            child: Text(tr('Batal', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF15803D),
            ),
            child: Text(tr('Setujui', 'Approve')),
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
      builder: (_) =>
          _DialogTolak(namaSanggar: _namaSanggar(p), pemusik: _pemusik),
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
      if (_pemusik) {
        await PengajuanPemusikService.putuskan(
          id: id,
          setuju: setuju,
          alasan: alasan,
        );
      } else {
        await PengajuanSanggarService.putuskan(
          id: id,
          setuju: setuju,
          alasan: alasan,
        );
      }
      if (!mounted) return;
      _info(
        setuju
            ? tr(
                '${_namaSanggar(p)} kini dikelola ${p['pemohon_email'] ?? 'pengaju'}.',
                '${_namaSanggar(p)} is now managed by ${p['pemohon_email'] ?? 'the applicant'}.',
              )
            : tr('Pengajuan ditolak.', 'Request rejected.'),
      );
    } on TimeoutException {
      _info(
        tr(
          'Server tidak merespons. Periksa koneksi, lalu coba lagi.',
          'The server is not responding. Check your connection, then try again.',
        ),
      );
    } catch (e) {
      debugPrint('[VerifikasiSanggar] putuskan gagal: $e');
      _info(
        _pesanGalat(e) ??
            tr(
              'Keputusan gagal disimpan: ${pesanGalatUmum(e)}',
              'Failed to save decision: ${pesanGalatUmum(e)}',
            ),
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
        title: Text(
          _pemusik
              ? tr(
                  'Verifikasi Daftar Akun Pemusik',
                  'Musician Account Registration Verification',
                )
              : tr(
                  'Verifikasi Daftar Akun Sanggar',
                  'Studio Account Registration Verification',
                ),
        ),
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
            : _galat != null
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [_Kosong(_galat!)],
              )
            : _daftar.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  _Kosong(switch (_status) {
                    StatusPengajuan.pending when _pemusik => tr(
                      'Tidak ada pendaftaran akun pemusik yang menunggu verifikasi.',
                      'No musician account registrations awaiting verification.',
                    ),
                    StatusPengajuan.pending => tr(
                      'Tidak ada pendaftaran akun sanggar yang menunggu verifikasi.',
                      'No studio account registrations awaiting verification.',
                    ),
                    StatusPengajuan.approved => tr(
                      'Belum ada pengajuan yang disetujui.',
                      'No approved requests yet.',
                    ),
                    StatusPengajuan.rejected => tr(
                      'Belum ada pengajuan yang ditolak.',
                      'No rejected requests yet.',
                    ),
                  }),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                itemCount: _daftar.length,
                itemBuilder: (context, index) {
                  final p = _daftar[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _KartuPengajuan(
                      pengajuan: p,
                      pemusik: _pemusik,
                      pemohon: _pemohon(p),
                      sibuk: _sibuk.contains(_id(p)),
                      onDokumen: () => _bukaDokumen(p),
                      onSetujui: () => _setujui(p),
                      onTolak: () => _tolak(p),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _KartuPengajuan extends StatelessWidget {
  const _KartuPengajuan({
    required this.pengajuan,
    required this.pemusik,
    required this.pemohon,
    required this.sibuk,
    required this.onDokumen,
    required this.onSetujui,
    required this.onTolak,
  });

  final Map<String, dynamic> pengajuan;

  /// Pengajuan pemusik baru (bukan klaim sanggar di katalog).
  final bool pemusik;
  final String pemohon;
  final bool sibuk;
  final VoidCallback onDokumen;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  static String _waktu(Object? nilai) {
    final w = DateTime.tryParse(nilai?.toString() ?? '')?.toLocal();
    return w == null
        ? '-'
        : DateFormat('d MMM y, HH:mm', lokalTanggal).format(w);
  }

  @override
  Widget build(BuildContext context) {
    final p = pengajuan;
    final status = StatusPengajuan.dari(p['status']);
    final sanggar = (p['sanggar'] as Map?) ?? const {};
    String daftar(String kolom) =>
        (p[kolom] is List ? p[kolom] as List : const [])
            .map((e) => e.toString())
            .join(', ');
    final judul = pemusik
        ? p['nama_musisi']?.toString() ?? tr('Pemusik', 'Musician')
        : sanggar['nama_sanggar']?.toString() ?? tr('Sanggar', 'Studio');
    // Sanggar: lokasi di katalog. Pemusik: nama panggung · wilayah.
    final keterangan = pemusik
        ? [
            p['nama_panggung']?.toString().trim() ?? '',
            p['wilayah']?.toString().trim() ?? '',
          ].where((s) => s.isNotEmpty).join(' · ')
        : lokasiSingkat(sanggar['alamat_sanggar']);
    final genre = pemusik ? daftar('genre_musik') : '';
    final alat = pemusik ? daftar('alat_musik') : '';
    final namaDokumen =
        p['nama_dokumen']?.toString() ??
        tr('Dokumen Profil', 'Profile Document');
    final pdf = namaDokumen.toLowerCase().endsWith('.pdf');
    final catatan = p['catatan']?.toString().trim() ?? '';
    final alasan = p['alasan_penolakan']?.toString().trim() ?? '';
    // Informasi Pendaftar / PIC (migrasi 20261022000000); kosong untuk
    // pengajuan lama.
    String isian(String kolom) => p[kolom]?.toString().trim() ?? '';
    final picNama = isian('pic_nama');
    final picJabatan = isian('pic_jabatan');
    final picTelepon = isian('pic_telepon');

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
            judul,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          if (keterangan.isNotEmpty)
            Text(
              keterangan,
              style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
            ),
          const SizedBox(height: 12),
          if (genre.isNotEmpty)
            _Baris(ikon: Icons.library_music_outlined, teks: genre),
          if (alat.isNotEmpty) _Baris(ikon: Icons.piano_outlined, teks: alat),
          _Baris(ikon: Icons.person_outline_rounded, teks: pemohon),
          if (picNama.isNotEmpty)
            _Baris(
              ikon: Icons.badge_outlined,
              teks:
                  'PIC: $picNama${picJabatan.isEmpty ? '' : ' · $picJabatan'}',
            ),
          if (picTelepon.isNotEmpty)
            _Baris(ikon: Icons.phone_outlined, teks: picTelepon),
          _Baris(
            ikon: Icons.schedule_rounded,
            teks: tr(
              'Diajukan ${_waktu(p['created_at'])}',
              'Submitted ${_waktu(p['created_at'])}',
            ),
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
                          Text(
                            pemusik
                                ? tr(
                                    'Lihat / unduh Dokumen Profil / Portofolio',
                                    'View / download Profile / Portfolio Document',
                                  )
                                : tr(
                                    'Lihat / unduh Dokumen Profil Sanggar',
                                    'View / download Studio Profile Document',
                                  ),
                            style: const TextStyle(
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
                      child: Text(tr('Tolak', 'Reject')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: onSetujui,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D),
                      ),
                      child: Text(tr('Setujui', 'Approve')),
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
  const _DialogTolak({required this.namaSanggar, required this.pemusik});

  final String namaSanggar;
  final bool pemusik;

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
      title: Text(
        widget.pemusik
            ? tr(
                'Tolak pendaftaran akun pemusik?',
                'Reject musician account registration?',
              )
            : tr(
                'Tolak pendaftaran akun sanggar?',
                'Reject studio account registration?',
              ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'Alasan dikirim ke pengaju klaim ${widget.namaSanggar}.',
              'The reason will be sent to the claimant of ${widget.namaSanggar}.',
            ),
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
              labelText: tr('Alasan penolakan', 'Rejection reason'),
              hintText: widget.pemusik
                  ? tr(
                      'Mis. dokumen tidak memuat contoh karya',
                      'E.g. the document does not include sample works',
                    )
                  : tr(
                      'Mis. dokumen tidak memuat daftar tarian',
                      'E.g. the document does not include the list of dances',
                    ),
              errorText: _kosong
                  ? tr('Alasan wajib diisi', 'Reason is required')
                  : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
          child: Text(tr('Batal', 'Cancel')),
        ),
        FilledButton(
          onPressed: _kirim,
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          child: Text(tr('Tolak', 'Reject')),
        ),
      ],
    );
  }
}
