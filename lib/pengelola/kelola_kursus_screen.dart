import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/kursus_sanggar.dart';
import '../screens/detail_sanggar_screen.dart';
import '../services/kursus_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pilih_jam_dialog.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// KELOLA KURSUS & LATIHAN (dashboard pengelola sanggar)
// ============================================================
//
// Pengelola menambah, mengubah, menyembunyikan, dan menghapus kelas
// tari, kursus, atau latihan rutin sanggarnya. Kelas yang tampil
// langsung muncul di bagian "Kursus & Latihan Tari" halaman publik
// sanggar; pelanggan mendaftar lewat WhatsApp.
//
// Semua perubahan dibatasi RLS ke sanggar milik akun (migrasi
// 20260930000000_kursus_sanggar).
// ============================================================

String _rupiah(num value) => NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
).format(value);

String _pesanGalat(Object e) {
  if (e is PostgrestException) {
    // Tabel / kolom belum ada: migrasi belum dijalankan.
    const belumMigrasi = {'PGRST204', 'PGRST205', '42P01', '42703'};
    if (belumMigrasi.contains(e.code)) {
      return tr(
        'Data kursus belum siap di server. Jalankan migrasi '
            '20260930000000_kursus_sanggar.sql di Supabase.',
        'Course data is not ready on the server yet. Run the 20260930000000_kursus_sanggar.sql migration in Supabase.',
      );
    }
    if (e.code == '42501') {
      return tr(
        'Akun ini tidak berhak mengubah kelas sanggar ini.',
        'This account is not allowed to change this studio\'s classes.',
      );
    }
    return e.message;
  }
  if (e is StorageException) {
    return tr(
      'Foto gagal diunggah: ${e.message}',
      'The photo failed to upload: ${e.message}',
    );
  }
  if (e is StateError) return e.message;
  return tr(
    'Terjadi kendala. Coba lagi.',
    'Something went wrong. Please try again.',
  );
}

// ============================================================
// DAFTAR KELAS
// ============================================================

class KelolaKursusScreen extends StatefulWidget {
  const KelolaKursusScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
    this.langsungTambah = false,
  });

  final String sanggarId;
  final String namaSanggar;

  /// Buka formulir kelas baru begitu layar tampil.
  final bool langsungTambah;

  @override
  State<KelolaKursusScreen> createState() => _KelolaKursusScreenState();
}

class _KelolaKursusScreenState extends State<KelolaKursusScreen> {
  bool loading = true;
  String? errorMessage;
  List<KursusSanggar> kursus = [];

  /// Kelas yang sedang diubah statusnya atau dihapus.
  final Set<String> _memproses = {};

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.langsungTambah) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bukaForm());
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => errorMessage = null);
    try {
      final data = await KursusSanggarService.muat(widget.sanggarId);
      if (!mounted) return;
      setState(() {
        kursus = data;
        loading = false;
      });
    } catch (e) {
      debugPrint('[KelolaKursus] muat gagal: $e');
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = _pesanGalat(e);
      });
    }
  }

  bool _menambahStandar = false;

  /// Simpan tiga paket standar (1/2/3 bulan) sebagai kelas sungguhan.
  Future<void> _pakaiPaketStandar() async {
    if (_menambahStandar) return;
    setState(() => _menambahStandar = true);
    try {
      await KursusSanggarService.tambahBanyak(
        KursusSanggar.paketStandar(widget.sanggarId),
      );
      await _load();
      _info(
        tr(
          '3 paket standar ditambahkan. Atur hari latihan & fotonya.',
          '3 standard packages added. Set the practice days & photos.',
        ),
      );
    } catch (e) {
      debugPrint('[KelolaKursus] paket standar gagal: $e');
      _info(_pesanGalat(e));
    } finally {
      if (mounted) setState(() => _menambahStandar = false);
    }
  }

  void _info(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  Future<void> _bukaForm([KursusSanggar? awal]) async {
    final hasil = await Navigator.push<_HasilForm>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _FormKursusScreen(sanggarId: widget.sanggarId, awal: awal),
      ),
    );
    if (!mounted || hasil == null) return;

    switch (hasil) {
      case _HasilForm.disimpan:
        _info(
          awal == null
              ? tr('Kelas baru ditambahkan.', 'New class added.')
              : tr('Perubahan disimpan.', 'Changes saved.'),
        );
        await _load();
      case _HasilForm.hapus:
        await _hapus(awal!);
    }
  }

  Future<void> _ubahAktif(KursusSanggar k, bool aktif) async {
    final id = k.id!;
    setState(() => _memproses.add(id));
    try {
      await KursusSanggarService.ubahAktif(id, aktif);
      await _load();
      _info(
        aktif
            ? tr(
                '"${k.nama}" kini tampil di halaman publik.',
                '"${k.nama}" is now shown on the public page.',
              )
            : tr(
                '"${k.nama}" disembunyikan dari pelanggan.',
                '"${k.nama}" is hidden from customers.',
              ),
      );
    } catch (e) {
      debugPrint('[KelolaKursus] ubah status gagal: $e');
      _info(_pesanGalat(e));
    } finally {
      if (mounted) setState(() => _memproses.remove(id));
    }
  }

  Future<void> _hapus(KursusSanggar k) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Hapus kelas ini?', 'Delete this class?')),
        content: Text(
          tr(
            '"${k.nama}" beserta foto sampulnya akan dihapus permanen. '
                'Untuk menyembunyikannya '
                'sementara, matikan "Tampil" saja.',
            '"${k.nama}" and its cover photo will be permanently deleted. To hide it temporarily, just turn off "Shown".',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;

    final id = k.id!;
    setState(() => _memproses.add(id));
    try {
      await KursusSanggarService.hapus(k);
      await _load();
      _info(tr('"${k.nama}" dihapus.', '"${k.nama}" deleted.'));
    } catch (e) {
      debugPrint('[KelolaKursus] hapus gagal: $e');
      _info(_pesanGalat(e));
    } finally {
      if (mounted) setState(() => _memproses.remove(id));
    }
  }

  void _lihatPublik() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailSanggarScreen(sanggarId: widget.sanggarId),
      ),
    );
  }

  Widget _kartu(KursusSanggar k) => _KartuKursus(
    kursus: k,
    memproses: _memproses.contains(k.id),
    onUbah: () => _bukaForm(k),
    onAktif: (aktif) => _ubahAktif(k, aktif),
    onHapus: () => _hapus(k),
  );

  @override
  Widget build(BuildContext context) {
    final tampil = kursus.where((k) => k.isAktif).toList();
    final tersembunyi = kursus.where((k) => !k.isAktif).toList();
    final adaFab = !loading && errorMessage == null && kursus.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Kursus & Latihan', 'Courses & Training')),
        actions: [
          IconButton(
            tooltip: tr('Lihat halaman publik', 'View public page'),
            onPressed: _lihatPublik,
            icon: const Icon(Icons.storefront_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: adaFab
          ? TombolGradien(
              onPressed: _bukaForm,
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add_rounded, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    tr('Tambah Kelas', 'Add Class'),
                    style: const TextStyle(fontSize: 15),
                  ),
                ],
              ),
            )
          : null,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
                children: [
                  _Kepala(
                    namaSanggar: widget.namaSanggar,
                    tampil: tampil.length,
                    tersembunyi: tersembunyi.length,
                  ),
                  const SizedBox(height: 22),
                  if (errorMessage != null)
                    _KartuPesan(
                      ikon: Icons.cloud_off_rounded,
                      judul: tr('Kelas gagal dimuat', 'Classes failed to load'),
                      pesan: errorMessage!,
                      aksi: tr('Coba Lagi', 'Try Again'),
                      onAksi: _load,
                    )
                  else if (kursus.isEmpty)
                    _KartuPesan(
                      ikon: Icons.school_outlined,
                      judul: tr('Belum ada kelas', 'No classes yet'),
                      pesan: tr(
                        'Tambahkan kelas tari, kursus, atau jadwal latihan '
                            'rutin. Kelas yang tampil langsung terlihat di '
                            'halaman publik sanggar.',
                        'Add dance classes, courses or regular practice schedules. Shown classes appear immediately on the studio\'s public page.',
                      ),
                      aksi: tr('Tambah Kelas Pertama', 'Add First Class'),
                      onAksi: _bukaForm,
                      utama: true,
                      aksiKedua: _menambahStandar
                          ? tr(
                              'Menambahkan paket standar...',
                              'Adding standard packages...',
                            )
                          : tr(
                              'Atau pakai 3 paket standar (1, 2, 3 bulan)',
                              'Or use 3 standard packages (1, 2, 3 months)',
                            ),
                      onAksiKedua: _menambahStandar ? null : _pakaiPaketStandar,
                    )
                  else ...[
                    if (tampil.isNotEmpty) ...[
                      _LabelBagian(
                        tr('Tampil di halaman publik', 'Shown on public page'),
                        tampil.length,
                      ),
                      for (final k in tampil) _kartu(k),
                    ],
                    if (tersembunyi.isNotEmpty) ...[
                      _LabelBagian(
                        tr('Disembunyikan', 'Hidden'),
                        tersembunyi.length,
                      ),
                      for (final k in tersembunyi) _kartu(k),
                    ],
                  ],
                ],
              ),
            ),
    );
  }
}

class _Kepala extends StatelessWidget {
  const _Kepala({
    required this.namaSanggar,
    required this.tampil,
    required this.tersembunyi,
  });

  final String namaSanggar;
  final int tampil;
  final int tersembunyi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('KELAS SANGGAR', 'STUDIO CLASSES'),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
              color: AppColors.orangeDeep,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            namaSanggar,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.6,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Kelola kelas tari, kursus, dan latihan rutin. Pelanggan '
                  'mendaftar lewat WhatsApp dari halaman publik sanggar.',
              'Manage dance classes, courses and regular practice. Customers register via WhatsApp from the studio\'s public page.',
            ),
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.inkSoft,
              height: 1.45,
            ),
          ),
          if (tampil + tersembunyi > 0) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Pil(tr('$tampil tampil', '$tampil shown'), aktif: true),
                if (tersembunyi > 0)
                  _Pil(tr('$tersembunyi disembunyikan', '$tersembunyi hidden')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Pil extends StatelessWidget {
  const _Pil(this.label, {this.aktif = false});

  final String label;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: aktif ? AppColors.orangeTint : Colors.white,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: aktif ? AppColors.orangeTint : AppColors.greyLight,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: aktif ? AppColors.orangeDeep : AppColors.inkSoft,
        ),
      ),
    );
  }
}

class _LabelBagian extends StatelessWidget {
  const _LabelBagian(this.label, this.jumlah);

  final String label;
  final int jumlah;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 12),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$jumlah',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.orangeDeep,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }
}

class _KartuKursus extends StatelessWidget {
  const _KartuKursus({
    required this.kursus,
    required this.memproses,
    required this.onUbah,
    required this.onAktif,
    required this.onHapus,
  });

  final KursusSanggar kursus;
  final bool memproses;
  final VoidCallback onUbah;
  final ValueChanged<bool> onAktif;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    final k = kursus;
    final jadwal = k.jadwal;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: memproses ? null : onUbah,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Sampul ──
              AspectRatio(
                aspectRatio: 16 / 7,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 250),
                      opacity: k.isAktif ? 1 : 0.4,
                      child: _Sampul(url: k.fotoUrl),
                    ),
                    Positioned(
                      left: 14,
                      top: 14,
                      child: _Lencana(
                        tr(
                          '${k.durasiBulan} Bulan · ${k.pertemuan} Pertemuan',
                          '${k.durasiBulan} Months · ${k.pertemuan} Sessions',
                        ),
                      ),
                    ),
                    if (!k.isAktif)
                      Positioned(
                        right: 14,
                        top: 14,
                        child: _Lencana(
                          tr('Disembunyikan', 'Hidden'),
                          gelap: true,
                        ),
                      ),
                  ],
                ),
              ),

              // ── Nama & menu ──
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 6, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          k.nama,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.2,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Ubah kelas', 'Edit class'),
                      onPressed: memproses ? null : onUbah,
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Hapus kelas', 'Delete class'),
                      onPressed: memproses ? null : onHapus,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: AppColors.danger,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Jadwal, pelatih, deskripsi ──
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _BarisIkon(
                      Icons.calendar_month_outlined,
                      jadwal ?? tr('Jadwal belum diatur', 'Schedule not set'),
                      redup: jadwal == null,
                    ),
                    if (k.pelatih != null)
                      _BarisIkon(
                        Icons.person_outline_rounded,
                        tr('Pelatih: ${k.pelatih}', 'Instructor: ${k.pelatih}'),
                      ),
                    if (k.deskripsi != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        k.deskripsi!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.inkSoft,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: Divider(),
              ),

              // ── Harga & status tampil ──
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _rupiah(k.harga),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.orangeDeep,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            tr(
                              'per paket ${k.durasiBulan} bulan',
                              'per ${k.durasiBulan}-month package',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (memproses)
                      const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else ...[
                      Text(
                        k.isAktif
                            ? tr('Tampil', 'Shown')
                            : tr('Tersembunyi', 'Hidden'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkSoft,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Switch(value: k.isAktif, onChanged: onAktif),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sampul extends StatelessWidget {
  const _Sampul({this.url, this.bytes});

  final String? url;
  final Uint8List? bytes;

  static Widget kosong() => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.orangeSoft, AppColors.orangeTint],
      ),
    ),
    child: Center(
      child: Icon(
        Icons.school_outlined,
        size: 38,
        color: AppColors.orange.withValues(alpha: 0.55),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (bytes != null) return GambarMemori(bytes!);
    if (url == null) return kosong();
    return GambarJaringan(url!, saatGagal: kosong());
  }
}

class _Lencana extends StatelessWidget {
  const _Lencana(this.label, {this.gelap = false});

  final String label;
  final bool gelap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: gelap
            ? AppColors.ink.withValues(alpha: 0.78)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: gelap ? Colors.white : AppColors.orangeDeep,
        ),
      ),
    );
  }
}

class _BarisIkon extends StatelessWidget {
  const _BarisIkon(this.ikon, this.teks, {this.redup = false});

  final IconData ikon;
  final String teks;
  final bool redup;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(
            ikon,
            size: 17,
            color: redup ? AppColors.muted : AppColors.orange,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              teks,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: redup ? FontWeight.w500 : FontWeight.w600,
                color: redup ? AppColors.muted : AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuPesan extends StatelessWidget {
  const _KartuPesan({
    required this.ikon,
    required this.judul,
    required this.pesan,
    required this.aksi,
    required this.onAksi,
    this.utama = false,
    this.aksiKedua,
    this.onAksiKedua,
  });

  final IconData ikon;
  final String judul;
  final String pesan;
  final String aksi;
  final VoidCallback onAksi;

  /// Tombol utama (jingga) alih-alih tombol garis.
  final bool utama;

  /// Tautan teks opsional di bawah tombol (mis. paket standar).
  final String? aksiKedua;
  final VoidCallback? onAksiKedua;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.orangeTint,
              shape: BoxShape.circle,
            ),
            child: Icon(ikon, size: 30, color: AppColors.orangeDeep),
          ),
          const SizedBox(height: 18),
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
            pesan,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.inkSoft,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: utama
                ? TombolGradien(
                    onPressed: onAksi,
                    height: 52,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add_rounded, size: 22),
                        const SizedBox(width: 8),
                        Text(aksi, style: const TextStyle(fontSize: 15)),
                      ],
                    ),
                  )
                : OutlinedButton(onPressed: onAksi, child: Text(aksi)),
          ),
          if (aksiKedua case final kedua?) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onAksiKedua,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.orangeDeep,
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              child: Text(kedua, textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// FORMULIR KELAS
// ============================================================

enum _HasilForm { disimpan, hapus }

class _FormKursusScreen extends StatefulWidget {
  const _FormKursusScreen({required this.sanggarId, this.awal});

  final String sanggarId;

  /// null untuk kelas baru.
  final KursusSanggar? awal;

  @override
  State<_FormKursusScreen> createState() => _FormKursusScreenState();
}

class _FormKursusScreenState extends State<_FormKursusScreen> {
  final _formKey = GlobalKey<FormState>();
  final _kunciHari = GlobalKey<FormFieldState<void>>();
  final _kunciJam = GlobalKey<FormFieldState<void>>();

  late final TextEditingController _nama;
  late final TextEditingController _pelatih;
  late final TextEditingController _deskripsi;
  late final TextEditingController _pertemuan;
  late final TextEditingController _harga;

  late final Set<int> _hari;
  TimeOfDay? _jamMulai;
  TimeOfDay? _jamSelesai;
  late int _durasi;
  late bool _aktif;

  /// false: jumlah pertemuan dihitung ulang dari hari & durasi.
  late bool _pertemuanManual;

  String? _fotoUrl;
  Uint8List? _fotoBaru;

  bool _berubah = false;
  bool _sudahKirim = false;
  bool _menyimpan = false;

  bool get _baru => widget.awal == null;

  @override
  void initState() {
    super.initState();
    final k = widget.awal;
    _nama = TextEditingController(text: k?.nama);
    _pelatih = TextEditingController(text: k?.pelatih);
    _deskripsi = TextEditingController(text: k?.deskripsi);
    _harga = TextEditingController(
      text: k == null ? '' : _FormatRibuan.format(k.harga),
    );
    _hari = {...?k?.hariLatihan};
    _jamMulai = k?.jamMulai;
    _jamSelesai = k?.jamSelesai;
    _durasi = k?.durasiBulan ?? 1;
    _aktif = k?.isAktif ?? true;
    _fotoUrl = k?.fotoUrl;

    final perkiraan = KursusSanggar.perkiraanPertemuan(_hari.length, _durasi);
    _pertemuanManual = k != null && k.pertemuan != perkiraan;
    _pertemuan = TextEditingController(text: '${k?.pertemuan ?? perkiraan}');
  }

  @override
  void dispose() {
    _nama.dispose();
    _pelatih.dispose();
    _deskripsi.dispose();
    _pertemuan.dispose();
    _harga.dispose();
    super.dispose();
  }

  void _info(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  void _tandaiBerubah() {
    if (!_berubah) setState(() => _berubah = true);
  }

  void _hitungPertemuan() {
    if (_pertemuanManual) return;
    _pertemuan.text =
        '${KursusSanggar.perkiraanPertemuan(_hari.length, _durasi)}';
  }

  void _ubahHari(int hari) {
    setState(() {
      if (!_hari.remove(hari)) _hari.add(hari);
      _hitungPertemuan();
    });
    _kunciHari.currentState?.didChange(null);
  }

  void _ubahDurasi(int bulan) {
    setState(() {
      _durasi = bulan;
      _hitungPertemuan();
    });
    _tandaiBerubah();
  }

  Future<void> _pilihJam({required bool mulai}) async {
    FocusScope.of(context).unfocus();
    final awal =
        (mulai ? _jamMulai : _jamSelesai) ??
        (mulai
            ? const TimeOfDay(hour: 16, minute: 0)
            : _tambahDuaJam(_jamMulai) ?? const TimeOfDay(hour: 18, minute: 0));

    final jam = await pilihJam24(
      context,
      initialTime: awal,
      helpText: mulai
          ? tr('Jam Mulai Latihan (WIB)', 'Practice Start Time (WIB)')
          : tr('Jam Selesai Latihan (WIB)', 'Practice End Time (WIB)'),
    );
    if (jam == null || !mounted) return;

    setState(() {
      if (mulai) {
        _jamMulai = jam;
        _jamSelesai ??= _tambahDuaJam(jam);
      } else {
        _jamSelesai = jam;
      }
    });
    _kunciJam.currentState?.didChange(null);
  }

  /// Usulan jam selesai: dua jam setelah mulai, bila masih di hari yang sama.
  static TimeOfDay? _tambahDuaJam(TimeOfDay? jam) =>
      jam == null || jam.hour > 21
      ? null
      : TimeOfDay(hour: jam.hour + 2, minute: jam.minute);

  void _hapusJam({required bool mulai}) {
    setState(() {
      if (mulai) {
        _jamMulai = null;
      } else {
        _jamSelesai = null;
      }
    });
    _kunciJam.currentState?.didChange(null);
  }

  String? _validasiJam() {
    final mulai = _jamMulai, selesai = _jamSelesai;
    if (mulai == null && selesai == null) return null;
    if (mulai == null || selesai == null) {
      return tr(
        'Lengkapi jam mulai dan jam selesai',
        'Fill in both start and end times',
      );
    }
    final menitMulai = mulai.hour * 60 + mulai.minute;
    if (selesai.hour * 60 + selesai.minute <= menitMulai) {
      return tr(
        'Jam selesai harus setelah jam mulai',
        'End time must be after the start time',
      );
    }
    return null;
  }

  Future<void> _pilihFoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 78,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _fotoBaru = bytes;
        _berubah = true;
      });
    } catch (e) {
      _info(
        tr(
          'Foto gagal dipilih: ${pesanGalatUmum(e)}',
          'Failed to select photo: ${pesanGalatUmum(e)}',
        ),
      );
    }
  }

  void _hapusFoto() {
    setState(() {
      _fotoBaru = null;
      _fotoUrl = null;
      _berubah = true;
    });
  }

  Future<void> _simpan() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      setState(() => _sudahKirim = true);
      _info(
        tr(
          'Periksa kembali isian yang ditandai.',
          'Check the highlighted fields again.',
        ),
      );
      return;
    }

    setState(() => _menyimpan = true);
    String? fotoTerunggah;
    try {
      var fotoUrl = _fotoUrl;
      if (_fotoBaru != null) {
        fotoUrl = fotoTerunggah = await KursusSanggarService.unggahFoto(
          widget.sanggarId,
          _fotoBaru!,
        );
      }

      String? isi(TextEditingController c) =>
          c.text.trim().isEmpty ? null : c.text.trim();

      await KursusSanggarService.simpan(
        KursusSanggar(
          id: widget.awal?.id,
          sanggarId: widget.sanggarId,
          nama: _nama.text.trim(),
          pelatih: isi(_pelatih),
          deskripsi: isi(_deskripsi),
          hariLatihan: _hari.toList()..sort(),
          jamMulai: _jamMulai,
          jamSelesai: _jamSelesai,
          durasiBulan: _durasi,
          jumlahPertemuan: int.parse(_pertemuan.text),
          harga: _FormatRibuan.nilai(_harga.text),
          fotoUrl: fotoUrl,
          isAktif: _aktif,
        ),
      );

      // Foto lama diganti atau dihapus: bersihkan dari Storage setelah
      // kelas tersimpan (bukan sebelumnya, agar tidak ada sampul hilang).
      final fotoLama = widget.awal?.fotoUrl;
      if (fotoLama != null && fotoLama != fotoUrl) {
        await KursusSanggarService.hapusFoto(fotoLama);
      }

      if (!mounted) return;
      Navigator.pop(context, _HasilForm.disimpan);
    } catch (e) {
      debugPrint('[KelolaKursus] simpan gagal: $e');
      // Kelas gagal disimpan: foto yang baru diunggah tidak terpakai.
      await KursusSanggarService.hapusFoto(fotoTerunggah);
      _info(_pesanGalat(e));
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _konfirmasiKeluar() async {
    final buang = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Buang perubahan?', 'Discard changes?')),
        content: Text(
          tr(
            'Isian kelas ini belum disimpan.',
            'This class has not been saved yet.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
            child: Text(tr('Lanjut Mengisi', 'Keep Editing')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(tr('Buang', 'Discard')),
          ),
        ],
      ),
    );
    if (buang == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final perHari = _hari.isEmpty ? 1 : _hari.length;

    return PopScope<_HasilForm>(
      canPop: !_berubah && !_menyimpan,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_menyimpan) _konfirmasiKeluar();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _baru
                ? tr('Kelas Baru', 'New Class')
                : tr('Ubah Kelas', 'Edit Class'),
          ),
        ),
        body: Form(
          key: _formKey,
          onChanged: _tandaiBerubah,
          autovalidateMode: _sudahKirim
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          // Bukan ListView: field di luar layar harus tetap terpasang,
          // kalau tidak Form.validate() melewatinya.
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PemilihSampul(
                  bytes: _fotoBaru,
                  url: _fotoUrl,
                  onPilih: _menyimpan ? null : _pilihFoto,
                  onHapus: _menyimpan ? null : _hapusFoto,
                ),
                const SizedBox(height: 16),

                // ── Informasi ──
                _BagianForm(
                  judul: tr('Informasi kelas', 'Class information'),
                  children: [
                    TextFormField(
                      controller: _nama,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [LengthLimitingTextInputFormatter(80)],
                      decoration: InputDecoration(
                        labelText: tr('Nama kelas', 'Class name'),
                        hintText: tr(
                          'Contoh: Kelas Tari Bali Anak',
                          'Example: Balinese Dance Class for Kids',
                        ),
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? tr(
                              'Nama kelas wajib diisi',
                              'Class name is required',
                            )
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _pelatih,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [LengthLimitingTextInputFormatter(80)],
                      decoration: InputDecoration(
                        labelText: tr('Pelatih', 'Instructor'),
                        hintText: tr(
                          'Nama pelatih atau tim pengajar',
                          'Instructor or teaching team name',
                        ),
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _deskripsi,
                      minLines: 3,
                      maxLines: 6,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [LengthLimitingTextInputFormatter(600)],
                      decoration: InputDecoration(
                        labelText: tr('Deskripsi', 'Description'),
                        hintText: tr(
                          'Materi, tingkat kemampuan, usia peserta, '
                              'perlengkapan yang perlu dibawa',
                          'Material, skill level, participant age, equipment to bring',
                        ),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),

                // ── Jadwal ──
                _BagianForm(
                  judul: tr('Jadwal latihan', 'Practice schedule'),
                  keterangan: tr(
                    'Hari latihan rutin setiap minggu.',
                    'Regular weekly practice days.',
                  ),
                  children: [
                    FormField<void>(
                      key: _kunciHari,
                      validator: (_) => _hari.isEmpty
                          ? tr(
                              'Pilih minimal satu hari latihan',
                              'Select at least one practice day',
                            )
                          : null,
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              for (var h = 1; h <= 7; h++) ...[
                                if (h > 1) const SizedBox(width: 6),
                                Expanded(
                                  child: _ChipHari(
                                    label: KursusSanggar.namaHariPendek[h - 1],
                                    dipilih: _hari.contains(h),
                                    galat: field.hasError,
                                    onTap: _menyimpan
                                        ? null
                                        : () => _ubahHari(h),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (field.hasError) _TeksGalat(field.errorText!),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    FormField<void>(
                      key: _kunciJam,
                      validator: (_) => _validasiJam(),
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _KolomJam(
                                  label: tr('Mulai', 'Start'),
                                  jam: _jamMulai,
                                  galat: field.hasError,
                                  onTap: () => _pilihJam(mulai: true),
                                  onHapus: () => _hapusJam(mulai: true),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _KolomJam(
                                  label: tr('Selesai', 'End'),
                                  jam: _jamSelesai,
                                  galat: field.hasError,
                                  onTap: () => _pilihJam(mulai: false),
                                  onHapus: () => _hapusJam(mulai: false),
                                ),
                              ),
                            ],
                          ),
                          if (field.hasError)
                            _TeksGalat(field.errorText!)
                          else
                            _TeksBantu(
                              tr(
                                'Opsional. Kosongkan bila jam latihan menyesuaikan.',
                                'Optional. Leave empty if practice hours are flexible.',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),

                // ── Paket & harga ──
                _BagianForm(
                  judul: tr('Paket & harga', 'Package & price'),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _PenghitungBulan(
                            nilai: _durasi,
                            onUbah: _menyimpan ? null : _ubahDurasi,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _pertemuan,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onChanged: (_) {
                              if (!_pertemuanManual) {
                                setState(() => _pertemuanManual = true);
                              }
                            },
                            decoration: InputDecoration(
                              labelText: tr('Pertemuan', 'Sessions'),
                              suffixIcon: _pertemuanManual
                                  ? IconButton(
                                      tooltip: tr(
                                        'Hitung otomatis',
                                        'Calculate automatically',
                                      ),
                                      icon: const Icon(
                                        Icons.autorenew_rounded,
                                        size: 20,
                                      ),
                                      onPressed: () => setState(() {
                                        _pertemuanManual = false;
                                        _hitungPertemuan();
                                      }),
                                    )
                                  : null,
                            ),
                            validator: (v) {
                              final n = int.tryParse(v ?? '') ?? 0;
                              return n < 1
                                  ? tr('Minimal 1', 'Minimum 1')
                                  : null;
                            },
                          ),
                        ),
                      ],
                    ),
                    _TeksBantu(
                      _pertemuanManual
                          ? tr(
                              'Jumlah pertemuan diisi manual.',
                              'Number of sessions entered manually.',
                            )
                          : tr(
                              'Otomatis: $perHari× seminggu × 4 minggu × '
                                  '$_durasi bulan.',
                              'Automatic: $perHari× a week × 4 weeks × $_durasi months.',
                            ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _harga,
                      keyboardType: TextInputType.number,
                      inputFormatters: [_FormatRibuan()],
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                      decoration: InputDecoration(
                        labelText: tr('Harga paket', 'Package price'),
                        prefixText: 'Rp ',
                        prefixStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkSoft,
                        ),
                        helperText: tr(
                          'Harga untuk seluruh paket $_durasi bulan.',
                          'Price for the whole $_durasi-month package.',
                        ),
                      ),
                      validator: (v) => _FormatRibuan.nilai(v ?? '') < 1
                          ? tr(
                              'Masukkan harga paket',
                              'Enter the package price',
                            )
                          : null,
                    ),
                  ],
                ),

                // ── Tampil ──
                _BagianForm(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr(
                                  'Tampilkan di halaman publik',
                                  'Show on public page',
                                ),
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                tr(
                                  'Matikan untuk menyimpan sebagai draf.',
                                  'Turn off to save as a draft.',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.inkSoft,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _aktif,
                          onChanged: _menyimpan
                              ? null
                              : (v) {
                                  setState(() => _aktif = v);
                                  _tandaiBerubah();
                                },
                        ),
                      ],
                    ),
                  ],
                ),

                if (!_baru)
                  Center(
                    child: TextButton.icon(
                      onPressed: _menyimpan
                          ? null
                          : () => Navigator.pop(context, _HasilForm.hapus),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(tr('Hapus kelas ini', 'Delete this class')),
                    ),
                  ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: TombolGradien(
                onPressed: _simpan,
                memuat: _menyimpan,
                height: 52,
                width: double.infinity,
                child: Text(
                  _baru
                      ? tr('Simpan Kelas', 'Save Class')
                      : tr('Simpan Perubahan', 'Save Changes'),
                  style: const TextStyle(fontSize: 15),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BagianForm extends StatelessWidget {
  const _BagianForm({this.judul, this.keterangan, required this.children});

  final String? judul;
  final String? keterangan;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (judul != null) ...[
            Text(
              judul!,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                letterSpacing: -0.2,
              ),
            ),
            if (keterangan != null) ...[
              const SizedBox(height: 3),
              Text(
                keterangan!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSoft,
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],
          ...children,
        ],
      ),
    );
  }
}

class _PemilihSampul extends StatelessWidget {
  const _PemilihSampul({
    required this.bytes,
    required this.url,
    required this.onPilih,
    required this.onHapus,
  });

  final Uint8List? bytes;
  final String? url;
  final VoidCallback? onPilih;
  final VoidCallback? onHapus;

  @override
  Widget build(BuildContext context) {
    final adaFoto = bytes != null || url != null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: AspectRatio(
        aspectRatio: 16 / 7,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (adaFoto)
              _Sampul(url: url, bytes: bytes)
            else
              Container(
                decoration: BoxDecoration(
                  color: AppColors.orangeTint,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.orangeSoft, width: 1.4),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 30,
                      color: AppColors.orangeDeep,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr('Tambah foto sampul', 'Add cover photo'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.orangeDeep,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(
                        'Opsional · tampil di kartu kelas',
                        'Optional · shown on the class card',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(onTap: onPilih),
            ),
            if (adaFoto)
              Positioned(
                right: 12,
                bottom: 12,
                child: Row(
                  children: [
                    _TombolFoto(
                      ikon: Icons.photo_library_outlined,
                      label: tr('Ganti', 'Change'),
                      onTap: onPilih,
                    ),
                    const SizedBox(width: 8),
                    _TombolFoto(
                      ikon: Icons.delete_outline_rounded,
                      label: tr('Hapus', 'Delete'),
                      onTap: onHapus,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TombolFoto extends StatelessWidget {
  const _TombolFoto({
    required this.ikon,
    required this.label,
    required this.onTap,
  });

  final IconData ikon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.ink.withValues(alpha: 0.72),
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(ikon, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChipHari extends StatelessWidget {
  const _ChipHari({
    required this.label,
    required this.dipilih,
    required this.galat,
    required this.onTap,
  });

  final String label;
  final bool dipilih;
  final bool galat;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: dipilih,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: dipilih ? AppColors.orange : AppColors.field,
            borderRadius: BorderRadius.circular(AppRadius.sm + 2),
            border: Border.all(
              color: dipilih
                  ? AppColors.orange
                  : galat
                  ? AppColors.danger
                  : AppColors.greyLight,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: dipilih ? Colors.white : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _KolomJam extends StatelessWidget {
  const _KolomJam({
    required this.label,
    required this.jam,
    required this.galat,
    required this.onTap,
    required this.onHapus,
  });

  final String label;
  final TimeOfDay? jam;
  final bool galat;
  final VoidCallback onTap;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: InputDecorator(
        isEmpty: jam == null,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.schedule_rounded, size: 20),
          error: galat ? const SizedBox.shrink() : null,
          suffixIcon: jam == null
              ? null
              : IconButton(
                  tooltip: tr('Hapus jam', 'Remove time'),
                  onPressed: onHapus,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
        ),
        child: Text(
          jam == null ? '' : KursusSanggar.formatJam(jam!),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ),
    );
  }
}

class _PenghitungBulan extends StatelessWidget {
  const _PenghitungBulan({required this.nilai, required this.onUbah});

  static const _maks = 24;

  final int nilai;
  final ValueChanged<int>? onUbah;

  @override
  Widget build(BuildContext context) {
    final ubah = onUbah;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: tr('Durasi', 'Duration'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      ),
      child: Row(
        children: [
          _TombolBulat(
            ikon: Icons.remove_rounded,
            tooltip: tr('Kurangi', 'Decrease'),
            onTap: ubah == null || nilai <= 1 ? null : () => ubah(nilai - 1),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                tr('$nilai bulan', '$nilai months'),
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
          ),
          _TombolBulat(
            ikon: Icons.add_rounded,
            tooltip: tr('Tambah', 'Increase'),
            onTap: ubah == null || nilai >= _maks
                ? null
                : () => ubah(nilai + 1),
          ),
        ],
      ),
    );
  }
}

class _TombolBulat extends StatelessWidget {
  const _TombolBulat({
    required this.ikon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData ikon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      iconSize: 18,
      icon: Icon(ikon),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.orangeTint,
        foregroundColor: AppColors.orangeDeep,
        disabledBackgroundColor: AppColors.line,
        disabledForegroundColor: AppColors.muted,
        fixedSize: const Size.square(32),
        minimumSize: const Size.square(32),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _TeksGalat extends StatelessWidget {
  const _TeksGalat(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 12, color: AppColors.danger),
      ),
    );
  }
}

class _TeksBantu extends StatelessWidget {
  const _TeksBantu(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 12, color: AppColors.muted),
      ),
    );
  }
}

/// Harga dengan pemisah ribuan saat diketik: 300000 -> 300.000.
class _FormatRibuan extends TextInputFormatter {
  static final _pola = NumberFormat.decimalPattern('id_ID');

  static String format(num nilai) => _pola.format(nilai);

  static int nilai(String teks) =>
      int.tryParse(teks.replaceAll(RegExp(r'\D'), '')) ?? 0;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digit = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digit.isEmpty) return TextEditingValue.empty;
    if (digit.length > 12) return oldValue;
    final teks = format(int.parse(digit));
    return TextEditingValue(
      text: teks,
      selection: TextSelection.collapsed(offset: teks.length),
    );
  }
}
