import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/kursus_sanggar.dart';
import '../services/kursus_sanggar_service.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// KURSUS & LATIHAN DI DASHBOARD SANGGAR
// ============================================================
//
// Bagian "Kursus & Latihan" dashboard pengelola: daftar kelas yang
// hidup (StreamBuilder atas paket_kursus via Supabase Realtime, migrasi
// 20261001000400), dengan Ubah & Hapus di tiap kartu, serta formulir
// tambah/ubah dalam bottom sheet.
//
// Tabelnya paket_kursus (migrasi 20260930000000_kursus_sanggar.sql),
// yang juga dibaca halaman publik sanggar:
//   nama_paket   = nama kelas      durasi_bulan = durasi paket
//   hari_latihan = 1..7 (Sen..Min) foto_url     = foto sampul
// Foto diunggah ke bucket kursus_images (migrasi 20261001000300).
//
// Kolom lanjutan (jam latihan, pelatih, jumlah pertemuan, tampil /
// sembunyikan) tetap diatur di layar "Kelola semua"
// (kelola_kursus_screen.dart); formulir ringkas ini mempertahankan
// nilainya saat mengubah kelas.
// ============================================================

abstract final class _Warna {
  static const ink = Color(0xFF1F1A16);
  static const inkSoft = Color(0xFF6B625B);
  static const muted = Color(0xFFA39A92);
  static const line = Color(0xFFEFE9E3);
  static const tint = Color(0xFFFFF3E8);
  static const oranye = TombolGradien.warnaAwal;
  static const oranyeTua = TombolGradien.warnaAkhir;
  static const bahaya = Color(0xFFB3261E);
}

String _rupiah(num nilai) => NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
).format(nilai);

class KursusDashboard extends StatefulWidget {
  const KursusDashboard({super.key, required this.sanggarId});

  final String sanggarId;

  @override
  State<KursusDashboard> createState() => _KursusDashboardState();
}

class _KursusDashboardState extends State<KursusDashboard> {
  late Stream<List<Map<String, dynamic>>> _aliran = _buatAliran();
  final Set<String> _memproses = {};

  Stream<List<Map<String, dynamic>>> _buatAliran() => Supabase.instance.client
      .from('paket_kursus')
      .stream(primaryKey: ['id'])
      .eq('sanggar_id', widget.sanggarId)
      .order('created_at');

  /// Realtime tidak mengirim DELETE untuk aliran yang difilter, jadi
  /// setelah perubahan dari sini aliran dibuat ulang (memuat ulang data).
  void _segarkan() {
    if (mounted) setState(() => _aliran = _buatAliran());
  }

  Future<void> _bukaForm([KursusSanggar? awal]) async {
    final tersimpan = await bukaFormKursus(
      context,
      sanggarId: widget.sanggarId,
      awal: awal,
    );
    if (tersimpan != true || !mounted) return;
    _segarkan();
    _info(
      awal == null
          ? tr('Kelas ditambahkan.', 'Class added.')
          : tr('Perubahan kelas disimpan.', 'Class changes saved.'),
    );
  }

  Future<void> _hapus(KursusSanggar k) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Hapus kelas ini?', 'Delete this class?')),
        content: Text(
          tr(
            '"${k.nama}" beserta foto sampulnya akan dihapus permanen dan '
                'tidak tampil lagi di halaman sanggar.',
            '"${k.nama}" and its cover photo will be permanently deleted and no longer shown on the studio page.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: _Warna.inkSoft),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: _Warna.bahaya),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;

    setState(() => _memproses.add(k.id!));
    try {
      await KursusSanggarService.hapus(k);
      if (!mounted) return;
      _info(tr('"${k.nama}" dihapus.', '"${k.nama}" deleted.'));
      _segarkan();
    } catch (e) {
      debugPrint('[KursusDashboard] hapus gagal: $e');
      _info(
        tr(
          'Kelas gagal dihapus. Coba lagi.',
          'The class failed to delete. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _memproses.remove(k.id));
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
      if (!mounted) return;
      _info(
        tr(
          '3 paket standar ditambahkan. Atur hari latihan & fotonya.',
          '3 standard packages added. Set the practice days & photos.',
        ),
      );
      _segarkan();
    } catch (e) {
      debugPrint('[KursusDashboard] paket standar gagal: $e');
      _info(
        tr(
          'Paket standar gagal ditambahkan. Coba lagi.',
          'Standard packages failed to add. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _menambahStandar = false);
    }
  }

  void _info(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(pesan)));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _aliran,
      builder: (context, snap) {
        if (snap.hasError) {
          debugPrint('[KursusDashboard] aliran gagal: ${snap.error}');
          return _Pesan(
            teks: tr(
              'Kelas gagal dimuat. Periksa koneksi, lalu coba lagi.',
              'Classes failed to load. Check your connection, then try again.',
            ),
            aksi: tr('Coba Lagi', 'Try Again'),
            onAksi: _segarkan,
          );
        }
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          );
        }

        final kursus = [
          for (final row in snap.data!) KursusSanggar.fromMap(row),
        ];
        // Kelas yang tampil di atas, yang disembunyikan di bawah.
        final urut = [
          ...kursus.where((k) => k.isAktif),
          ...kursus.where((k) => !k.isAktif),
        ];

        if (urut.isEmpty) {
          return _Ajakan(
            onTambah: () => _bukaForm(),
            onPakaiStandar: _pakaiPaketStandar,
            memproses: _menambahStandar,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, k) in urut.indexed) ...[
              if (i > 0) const Divider(height: 1, color: _Warna.line),
              _KartuKursus(
                kursus: k,
                memproses: _memproses.contains(k.id),
                onUbah: () => _bukaForm(k),
                onHapus: () => _hapus(k),
              ),
            ],
            const Divider(height: 1, color: _Warna.line),
            TextButton.icon(
              onPressed: () => _bukaForm(),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(tr('Tambah Kelas', 'Add Class')),
              style: TextButton.styleFrom(
                foregroundColor: _Warna.oranye,
                minimumSize: const Size.fromHeight(50),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------
// Kartu kelas
// ------------------------------------------------------------

class _KartuKursus extends StatelessWidget {
  const _KartuKursus({
    required this.kursus,
    required this.memproses,
    required this.onUbah,
    required this.onHapus,
  });

  final KursusSanggar kursus;
  final bool memproses;
  final VoidCallback onUbah;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    final k = kursus;
    final hari = KursusSanggar.ringkasHari(k.hariLatihan);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: k.isAktif ? 1 : 0.45,
            child: _Sampul(url: k.fotoUrl, ukuran: 64),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  k.nama,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: k.isAktif ? _Warna.ink : _Warna.inkSoft,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _Tag(
                      tr(
                        '${k.durasiBulan} Bulan · ${k.pertemuan} Pertemuan',
                        '${k.durasiBulan} Months · ${k.pertemuan} Sessions',
                      ),
                      aksen: true,
                    ),
                    if (!k.isAktif) _Tag(tr('Disembunyikan', 'Hidden')),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  hari.isEmpty
                      ? tr('Hari latihan belum diatur', 'Practice days not set')
                      : hari,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: hari.isEmpty ? _Warna.muted : _Warna.inkSoft,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _rupiah(k.harga),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _Warna.oranyeTua,
                  ),
                ),
              ],
            ),
          ),
          if (memproses)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else ...[
            IconButton(
              tooltip: tr('Ubah kelas', 'Edit class'),
              onPressed: onUbah,
              icon: const Icon(
                Icons.edit_outlined,
                size: 20,
                color: _Warna.inkSoft,
              ),
            ),
            IconButton(
              tooltip: tr('Hapus kelas', 'Delete class'),
              onPressed: onHapus,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: _Warna.bahaya,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Sampul extends StatelessWidget {
  const _Sampul({required this.url, required this.ukuran});

  final String? url;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    const kosong = ColoredBox(
      color: _Warna.tint,
      child: Center(
        child: Icon(Icons.school_outlined, size: 24, color: _Warna.oranyeTua),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: ukuran,
        child: url == null
            ? kosong
            : GambarJaringan(
                url!,
                lebarTampil: ukuran,
                tinggiTampil: ukuran,
                saatGagal: kosong,
              ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.teks, {this.aksen = false});

  final String teks;
  final bool aksen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: aksen ? _Warna.tint : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        teks,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: aksen ? _Warna.oranyeTua : _Warna.inkSoft,
        ),
      ),
    );
  }
}

class _Ajakan extends StatelessWidget {
  const _Ajakan({
    required this.onTambah,
    required this.onPakaiStandar,
    required this.memproses,
  });

  final VoidCallback onTambah;
  final VoidCallback onPakaiStandar;
  final bool memproses;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Belum ada kelas', 'No classes yet'),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: _Warna.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              'Buka kelas tari & latihan rutin: atur nama kelas, durasi, hari '
                  'latihan, harga, dan foto. Kelas langsung tampil di halaman '
                  'sanggar.',
              'Open dance classes & regular practice: set the class name, duration, practice days, price and photo. Classes appear immediately on the studio page.',
            ),
            style: const TextStyle(
              fontSize: 12.5,
              color: _Warna.inkSoft,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          TombolGradien.ikon(
            onPressed: memproses ? null : onTambah,
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: Text(tr('Tambah Kelas', 'Add Class')),
          ),
          const SizedBox(height: 14),
          // Paket standar: tiga paket siap pakai yang bisa diubah setelahnya.
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF8F6),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _Warna.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          'Mulai dari paket standar',
                          'Start from standard packages',
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _Warna.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(
                          '1 Bulan Rp 300.000 · 2 Bulan Rp 550.000 · '
                              '3 Bulan Rp 750.000. Bisa diubah kapan saja.',
                          '1 Month Rp 300,000 · 2 Months Rp 550,000 · 3 Months Rp 750,000. Can be changed anytime.',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: _Warna.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                if (memproses)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  TextButton(
                    onPressed: onPakaiStandar,
                    style: TextButton.styleFrom(
                      foregroundColor: _Warna.oranye,
                      textStyle: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    child: Text(tr('Pakai', 'Use')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pesan extends StatelessWidget {
  const _Pesan({required this.teks, this.aksi, this.onAksi});

  final String teks;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(fontSize: 13, color: _Warna.inkSoft),
            ),
          ),
          if (aksi != null)
            TextButton(
              onPressed: onAksi,
              style: TextButton.styleFrom(foregroundColor: _Warna.oranye),
              child: Text(aksi!),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// FORMULIR TAMBAH / UBAH KELAS (BOTTOM SHEET)
// ============================================================

/// Membuka formulir kelas; selesai dengan true bila kelas tersimpan.
Future<bool?> bukaFormKursus(
  BuildContext context, {
  required String sanggarId,
  KursusSanggar? awal,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FormKursusSheet(sanggarId: sanggarId, awal: awal),
  );
}

class _FormKursusSheet extends StatefulWidget {
  const _FormKursusSheet({required this.sanggarId, this.awal});

  final String sanggarId;
  final KursusSanggar? awal;

  @override
  State<_FormKursusSheet> createState() => _FormKursusSheetState();
}

class _FormKursusSheetState extends State<_FormKursusSheet> {
  static const _pilihanDurasi = [1, 2, 3, 6, 12];

  final _formKey = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _harga = TextEditingController();
  final _deskripsi = TextEditingController();

  late int _durasi;
  late final Set<int> _hari;
  String? _fotoUrl;
  Uint8List? _fotoBaru;
  bool _menyimpan = false;
  String? _galat;

  bool get _baru => widget.awal == null;

  @override
  void initState() {
    super.initState();
    final a = widget.awal;
    _nama.text = a?.nama ?? '';
    _harga.text = a == null || a.harga == 0
        ? ''
        : _FormatRibuan.format(a.harga);
    _deskripsi.text = a?.deskripsi ?? '';
    _durasi = a?.durasiBulan ?? 1;
    _hari = {...?a?.hariLatihan};
    _fotoUrl = a?.fotoUrl;
  }

  @override
  void dispose() {
    _nama.dispose();
    _harga.dispose();
    _deskripsi.dispose();
    super.dispose();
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
        _galat = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _galat = tr(
            'Foto gagal dipilih: ${pesanGalatUmum(e)}',
            'Failed to select photo: ${pesanGalatUmum(e)}',
          ),
        );
      }
    }
  }

  Future<void> _simpan() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_hari.isEmpty) {
      setState(
        () => _galat = tr(
          'Pilih minimal satu hari latihan.',
          'Select at least one practice day.',
        ),
      );
      return;
    }

    setState(() {
      _menyimpan = true;
      _galat = null;
    });

    final a = widget.awal;
    String? fotoTerunggah;
    try {
      var fotoUrl = _fotoUrl;
      if (_fotoBaru != null) {
        fotoUrl = fotoTerunggah = await KursusSanggarService.unggahFoto(
          widget.sanggarId,
          _fotoBaru!,
        );
      }

      final hari = _hari.toList()..sort();
      // Jumlah pertemuan diatur di layar lengkap; bila durasi atau hari
      // berubah, perkirakan ulang dari jadwal baru.
      final jadwalSama =
          a != null &&
          a.durasiBulan == _durasi &&
          a.hariLatihan.length == hari.length;

      await KursusSanggarService.simpan(
        KursusSanggar(
          id: a?.id,
          sanggarId: widget.sanggarId,
          nama: _nama.text.trim(),
          deskripsi: _deskripsi.text.trim().isEmpty
              ? null
              : _deskripsi.text.trim(),
          pelatih: a?.pelatih,
          hariLatihan: hari,
          jamMulai: a?.jamMulai,
          jamSelesai: a?.jamSelesai,
          durasiBulan: _durasi,
          jumlahPertemuan: jadwalSama ? a.jumlahPertemuan : null,
          harga: _FormatRibuan.nilai(_harga.text),
          fotoUrl: fotoUrl,
          isAktif: a?.isAktif ?? true,
        ),
      );

      // Foto lama diganti / dihapus: bersihkan setelah kelas tersimpan.
      final fotoLama = a?.fotoUrl;
      if (fotoLama != null && fotoLama != fotoUrl) {
        await KursusSanggarService.hapusFoto(fotoLama);
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('[KursusDashboard] simpan gagal: $e');
      await KursusSanggarService.hapusFoto(fotoTerunggah);
      if (!mounted) return;
      setState(() {
        _menyimpan = false;
        _galat = e is StorageException
            ? tr(
                'Foto gagal diunggah. Pastikan migrasi kursus_images sudah '
                    'dijalankan, lalu coba lagi.',
                'The photo failed to upload. Make sure the kursus_images migration has been run, then try again.',
              )
            : tr(
                'Kelas gagal disimpan. Periksa koneksi, lalu coba lagi.',
                'The class failed to save. Check your connection, then try again.',
              );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bawah = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bawah),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Kepala lembar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _Warna.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _baru
                              ? tr('Tambah Kelas', 'Add Class')
                              : tr('Ubah Kelas', 'Edit Class'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: _Warna.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Tutup', 'Close'),
                        onPressed: _menyimpan
                            ? null
                            : () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Flexible(
              child: Form(
                key: _formKey,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  children: [
                    _pemilihFoto(),
                    const SizedBox(height: 18),
                    _Label(tr('Nama Kelas / Paket', 'Class / Package Name')),
                    TextFormField(
                      controller: _nama,
                      enabled: !_menyimpan,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.words,
                      decoration: _dekorasi(
                        tr(
                          'Contoh: Kelas Tari Jaipong Anak',
                          'Example: Jaipong Dance Class for Kids',
                        ),
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? tr(
                              'Nama kelas wajib diisi',
                              'Class name is required',
                            )
                          : null,
                    ),
                    const SizedBox(height: 6),
                    _Label(tr('Durasi Paket', 'Package Duration')),
                    DropdownButtonFormField<int>(
                      initialValue: _pilihanDurasi.contains(_durasi)
                          ? _durasi
                          : null,
                      items: [
                        for (final d in {
                          ..._pilihanDurasi,
                          _durasi,
                        }.toList()..sort())
                          DropdownMenuItem(
                            value: d,
                            child: Text(tr('$d Bulan', '$d Months')),
                          ),
                      ],
                      onChanged: _menyimpan
                          ? null
                          : (v) => setState(() => _durasi = v ?? _durasi),
                      decoration: _dekorasi(''),
                    ),
                    const SizedBox(height: 18),
                    _Label(tr('Hari Latihan', 'Practice Days')),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var h = 1; h <= 7; h++)
                          FilterChip(
                            label: Text(KursusSanggar.namaHariPendek[h - 1]),
                            selected: _hari.contains(h),
                            showCheckmark: false,
                            onSelected: _menyimpan
                                ? null
                                : (pilih) => setState(() {
                                    pilih ? _hari.add(h) : _hari.remove(h);
                                    _galat = null;
                                  }),
                            backgroundColor: Colors.white,
                            selectedColor: _Warna.tint,
                            side: BorderSide(
                              color: _hari.contains(h)
                                  ? _Warna.oranye
                                  : _Warna.line,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            labelStyle: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _hari.contains(h)
                                  ? _Warna.oranyeTua
                                  : _Warna.inkSoft,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _Label(tr('Harga Paket', 'Package Price')),
                    TextFormField(
                      controller: _harga,
                      enabled: !_menyimpan,
                      keyboardType: TextInputType.number,
                      inputFormatters: [_FormatRibuan()],
                      decoration: _dekorasi('0').copyWith(
                        prefixText: 'Rp ',
                        helperText: tr(
                          'Harga untuk seluruh durasi paket',
                          'Price for the whole package duration',
                        ),
                      ),
                      validator: (v) => _FormatRibuan.nilai(v ?? '') <= 0
                          ? tr('Harga wajib diisi', 'Price is required')
                          : null,
                    ),
                    const SizedBox(height: 18),
                    _Label(
                      tr('Deskripsi (Opsional)', 'Description (Optional)'),
                    ),
                    TextFormField(
                      controller: _deskripsi,
                      enabled: !_menyimpan,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 400,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: _dekorasi(
                        tr(
                          'Materi, usia peserta, atau perlengkapan yang dibawa',
                          'Material, participant age, or equipment to bring',
                        ),
                      ),
                    ),
                    if (_galat != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _galat!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _Warna.bahaya,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _Warna.line)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: TombolGradien(
                    onPressed: _simpan,
                    memuat: _menyimpan,
                    height: 50,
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
          ],
        ),
      ),
    );
  }

  Widget _pemilihFoto() {
    final adaFoto = _fotoBaru != null || _fotoUrl != null;
    final Widget gambar = _fotoBaru != null
        ? GambarMemori(_fotoBaru!)
        : _fotoUrl != null
        ? GambarJaringan(_fotoUrl!, saatGagal: const SizedBox.shrink())
        : const SizedBox.shrink();

    return InkWell(
      onTap: _menyimpan ? null : _pilihFoto,
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 16 / 7,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFFAF8F6),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _Warna.line),
          ),
          child: adaFoto
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    gambar,
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Row(
                        children: [
                          _TombolFoto(
                            ikon: Icons.photo_library_outlined,
                            label: tr('Ganti', 'Change'),
                            onTap: _menyimpan ? null : _pilihFoto,
                          ),
                          const SizedBox(width: 8),
                          _TombolFoto(
                            ikon: Icons.delete_outline_rounded,
                            label: tr('Hapus', 'Delete'),
                            onTap: _menyimpan
                                ? null
                                : () => setState(() {
                                    _fotoBaru = null;
                                    _fotoUrl = null;
                                  }),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 30,
                      color: _Warna.oranye,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        'Pilih foto sampul dari galeri',
                        'Select a cover photo from the gallery',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _Warna.inkSoft,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  InputDecoration _dekorasi(String hint) {
    OutlineInputBorder garis(Color warna, [double lebar = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: warna, width: lebar),
        );

    return InputDecoration(
      hintText: hint.isEmpty ? null : hint,
      hintStyle: const TextStyle(fontSize: 13.5, color: _Warna.muted),
      counterText: '',
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: garis(_Warna.line),
      enabledBorder: garis(_Warna.line),
      focusedBorder: garis(_Warna.oranye, 1.3),
      errorBorder: garis(_Warna.bahaya),
      focusedErrorBorder: garis(_Warna.bahaya, 1.3),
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
          fontWeight: FontWeight.w600,
          color: _Warna.ink,
        ),
      ),
    );
  }
}

class _TombolFoto extends StatelessWidget {
  const _TombolFoto({required this.ikon, required this.label, this.onTap});

  final IconData ikon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ikon, size: 15, color: _Warna.ink),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _Warna.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "1500000" -> "1.500.000" saat mengetik.
class _FormatRibuan extends TextInputFormatter {
  static String format(int n) => NumberFormat.decimalPattern('id_ID').format(n);

  static int nilai(String teks) =>
      int.tryParse(teks.replaceAll(RegExp(r'\D'), '')) ?? 0;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final angka = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (angka.isEmpty) return const TextEditingValue();
    final teks = format(
      int.parse(angka.length > 12 ? angka.substring(0, 12) : angka),
    );
    return TextEditingValue(
      text: teks,
      selection: TextSelection.collapsed(offset: teks.length),
    );
  }
}
