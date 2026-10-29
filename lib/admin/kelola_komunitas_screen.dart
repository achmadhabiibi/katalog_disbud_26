import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/komunitas.dart';
import '../services/komunitas_service.dart';
import '../utils/pesan_galat.dart';
import 'form_komunitas_screen.dart';

// ============================================================
// ADMIN: KELOLA KOMUNITAS
// ============================================================
//
// Daftar semua komunitas (tabel komunitas_pemusik) dengan pencarian &
// filter kategori (jenis musik), plus Tambah / Edit / Hapus. Gaya
// tampilan mengikuti layar admin Pemusik.
// ============================================================

class KelolaKomunitasScreen extends StatefulWidget {
  const KelolaKomunitasScreen({super.key});

  @override
  State<KelolaKomunitasScreen> createState() => _KelolaKomunitasScreenState();
}

class _KelolaKomunitasScreenState extends State<KelolaKomunitasScreen> {
  static const Color orange = Color(0xFFFF7A00);
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  final _service = KomunitasService();
  final _cariController = TextEditingController();

  bool _memuat = true;
  String? _galat;
  List<Komunitas> _komunitas = [];
  String _cari = '';

  /// null = semua kategori.
  String? _kategori;

  /// id komunitas yang sedang dihapus (tombolnya dinonaktifkan).
  final Set<String> _menghapus = {};

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _cariController.dispose();
    super.dispose();
  }

  // ============================================================
  // DATA
  // ============================================================

  Future<void> _muat() async {
    if (!mounted) return;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final data = await _service.fetchKomunitas();
      if (!mounted) return;
      setState(() {
        _komunitas = data;
        _memuat = false;
        // Kategori terpilih hilang (mis. komunitasnya dihapus): reset.
        if (_kategori != null && !_daftarKategori.contains(_kategori)) {
          _kategori = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat =
            '${tr('Gagal memuat komunitas', 'Failed to load communities')}: '
            '${pesanGalatUmum(e)}';
      });
    }
  }

  List<String> get _daftarKategori {
    final semua = <String>{for (final k in _komunitas) ...k.kategori}.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return semua;
  }

  List<Komunitas> get _tersaring {
    final q = _cari.trim().toLowerCase();
    return _komunitas.where((k) {
      if (_kategori != null && !k.kategori.contains(_kategori)) return false;
      if (q.isEmpty) return true;
      return [
        k.namaKomunitas,
        k.namaKomunitasEn ?? '',
        k.ketuaKomunitas ?? '',
        k.wilayah ?? '',
        ...k.kategori,
      ].any((teks) => teks.toLowerCase().contains(q));
    }).toList();
  }

  String _nama(Komunitas k) {
    final en = k.namaKomunitasEn ?? '';
    return kodeBahasaAktif == 'en' && en.isNotEmpty ? en : k.namaKomunitas;
  }

  // ============================================================
  // AKSI
  // ============================================================

  Future<void> _bukaForm([Komunitas? komunitas]) async {
    final pesan = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => FormKomunitasScreen(komunitas: komunitas),
      ),
    );
    if (pesan == null || !mounted) return;
    _pesan(pesan);
    await _muat();
  }

  Future<void> _hapus(Komunitas k) async {
    final id = k.id;
    if (id == null || _menghapus.contains(id)) return;

    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Hapus komunitas?', 'Delete community?')),
        content: Text(
          tr(
            '"${_nama(k)}" akan dihapus permanen dari katalog beserta '
                'fotonya. Tindakan ini tidak bisa dibatalkan.',
            '"${_nama(k)}" will be permanently removed from the catalog '
                'along with its photo. This cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;

    setState(() => _menghapus.add(id));
    try {
      await _service.deleteKomunitas(k);
      if (!mounted) return;
      setState(() {
        _menghapus.remove(id);
        _komunitas = [
          for (final x in _komunitas)
            if (x.id != id) x,
        ];
        if (_kategori != null && !_daftarKategori.contains(_kategori)) {
          _kategori = null;
        }
      });
      _pesan(
        tr(
          'Komunitas "${_nama(k)}" dihapus.',
          'Community "${_nama(k)}" was deleted.',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _menghapus.remove(id));
      // Masih dirujuk pesanan / keranjang / ulasan / favorit.
      final dipakai = e is PostgrestException && e.code == '23503';
      _pesan(
        dipakai
            ? tr(
                'Komunitas ini masih dipakai pesanan, keranjang, atau ulasan, '
                    'jadi tidak bisa dihapus.',
                'This community is still used by orders, carts, or reviews, '
                    'so it cannot be deleted.',
              )
            : '${tr('Gagal menghapus komunitas', 'Failed to delete community')}: '
                  '${pesanGalatUmum(e)}',
        galat: true,
      );
    }
  }

  void _pesan(String teks, {bool galat = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(teks),
          backgroundColor: galat ? Colors.red.shade700 : Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final data = _tersaring;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textDark,
        titleSpacing: 4,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Komunitas', 'Communities'),
              style: const TextStyle(
                color: textDark,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              tr('Data komunitas musik', 'Music community data'),
              style: const TextStyle(color: textGrey, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('Muat ulang', 'Reload'),
            onPressed: _memuat ? null : _muat,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _bukaForm(),
        backgroundColor: orange,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          tr('Tambah Komunitas', 'Add Community'),
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              _buildCari(),
              _buildFilterKategori(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                child: Row(
                  children: [
                    Text(
                      tr(
                        '${data.length} komunitas',
                        '${data.length} communities',
                      ),
                      style: const TextStyle(
                        color: textDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (_cari.isNotEmpty || _kategori != null)
                      Text(
                        tr('Hasil penyaringan', 'Filtered results'),
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(child: _buildIsi(data)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCari() {
    OutlineInputBorder tepi(Color warna, [double tebal = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: warna, width: tebal),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
      child: TextField(
        controller: _cariController,
        onChanged: (v) => setState(() => _cari = v),
        decoration: InputDecoration(
          hintText: tr(
            'Cari nama, ketua, atau wilayah...',
            'Search name, leader, or area...',
          ),
          hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
          prefixIcon: const Icon(Icons.search_rounded, color: orange),
          suffixIcon: _cari.isEmpty
              ? null
              : IconButton(
                  tooltip: tr('Hapus pencarian', 'Clear search'),
                  onPressed: () {
                    _cariController.clear();
                    setState(() => _cari = '');
                  },
                  icon: const Icon(Icons.clear_rounded),
                ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          border: tepi(Colors.grey.shade200),
          enabledBorder: tepi(Colors.grey.shade200),
          focusedBorder: tepi(orange, 1.5),
        ),
      ),
    );
  }

  Widget _buildFilterKategori() {
    final daftar = _daftarKategori;
    if (daftar.isEmpty) return const SizedBox.shrink();

    Widget chip(String? nilai) {
      final dipilih = _kategori == nilai;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(nilai ?? tr('Semua Kategori', 'All Categories')),
          selected: dipilih,
          showCheckmark: false,
          selectedColor: orange.withValues(alpha: 0.12),
          backgroundColor: Colors.white,
          side: BorderSide(color: dipilih ? orange : Colors.grey.shade300),
          labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: dipilih ? FontWeight.w700 : FontWeight.w500,
            color: dipilih ? orange : textDark,
          ),
          onSelected: (_) => setState(() => _kategori = nilai),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        children: [chip(null), for (final k in daftar) chip(k)],
      ),
    );
  }

  Widget _buildIsi(List<Komunitas> data) {
    if (_memuat) {
      return const Center(child: CircularProgressIndicator(color: orange));
    }
    if (_galat != null) {
      return _keadaan(
        ikon: Icons.cloud_off_rounded,
        judul: tr('Data belum bisa dimuat', 'Data could not be loaded'),
        keterangan: _galat!,
      );
    }
    if (data.isEmpty) {
      final tersaring = _cari.isNotEmpty || _kategori != null;
      return _keadaan(
        ikon: Icons.groups_2_outlined,
        judul: tersaring
            ? tr('Tidak ada yang cocok', 'No matches')
            : tr('Belum ada komunitas', 'No communities yet'),
        keterangan: tersaring
            ? tr(
                'Coba kata kunci atau kategori lain.',
                'Try another keyword or category.',
              )
            : tr(
                'Tekan "Tambah Komunitas" untuk menambahkan data baru.',
                'Press "Add Community" to add new data.',
              ),
      );
    }
    return RefreshIndicator(
      color: orange,
      onRefresh: _muat,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        itemCount: data.length,
        itemBuilder: (context, i) {
          final k = data[i];
          return _KartuKomunitas(
            komunitas: k,
            menghapus: _menghapus.contains(k.id),
            onEdit: () => _bukaForm(k),
            onHapus: () => _hapus(k),
          );
        },
      ),
    );
  }

  Widget _keadaan({
    required IconData ikon,
    required String judul,
    required String keterangan,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: orange.withValues(alpha: 0.09),
                shape: BoxShape.circle,
              ),
              child: Icon(ikon, size: 38, color: orange),
            ),
            const SizedBox(height: 18),
            Text(
              judul,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: textDark,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              keterangan,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _muat,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(tr('Muat ulang', 'Reload')),
              style: OutlinedButton.styleFrom(foregroundColor: orange),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuKomunitas extends StatelessWidget {
  const _KartuKomunitas({
    required this.komunitas,
    required this.menghapus,
    required this.onEdit,
    required this.onHapus,
  });

  final Komunitas komunitas;
  final bool menghapus;
  final VoidCallback onEdit;
  final VoidCallback onHapus;

  static const Color orange = Color(0xFFFF7A00);
  static const Color textDark = Color(0xFF2D2925);
  static const Color garis = Color(0xFFECE4DC);

  static const _bayangan = [
    BoxShadow(
      color: Color(0x06000000),
      blurRadius: 10,
      offset: Offset(0, 4),
    ),
  ];

  static String _nama(Komunitas k) {
    final en = k.namaKomunitasEn ?? '';
    return kodeBahasaAktif == 'en' && en.isNotEmpty ? en : k.namaKomunitas;
  }

  static ButtonStyle _gayaTombol(Color warna) => OutlinedButton.styleFrom(
    foregroundColor: warna,
    side: BorderSide(color: warna.withValues(alpha: 0.6)),
    minimumSize: const Size.fromHeight(40),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: const TextStyle(fontWeight: FontWeight.w700),
  );

  static Widget _foto(String? url) {
    const placeholder = Center(
      child: Icon(Icons.groups_2_rounded, color: orange, size: 30),
    );
    final cleanUrl = url?.trim() ?? '';
    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: Container(
        width: 82,
        height: 82,
        color: orange.withValues(alpha: 0.08),
        child: cleanUrl.isEmpty
            ? placeholder
            : CachedNetworkImage(
                imageUrl: cleanUrl,
                fit: BoxFit.cover,
                width: 82,
                height: 82,
                memCacheWidth: 300,
                memCacheHeight: 300,
                placeholder: (_, _) => Container(color: orange.withValues(alpha: 0.08)),
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }

  static Widget _tag(String teks, Color warna) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 180),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        teks,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: warna,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = komunitas;
    final rincian = [
      if (k.ketuaKomunitas != null)
        tr('Ketua: ${k.ketuaKomunitas}', 'Leader: ${k.ketuaKomunitas}'),
      if (k.jumlahAnggota != null)
        tr('${k.jumlahAnggota} anggota', '${k.jumlahAnggota} members'),
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(20)),
        border: Border.fromBorderSide(BorderSide(color: garis)),
        boxShadow: _bayangan,
      ),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              onTap: menghapus ? null : onEdit,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _foto(k.fotoUrl),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  _nama(k),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: textDark,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (k.isUnggulan)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: Tooltip(
                                    message: tr('Unggulan', 'Featured'),
                                    child: const Icon(
                                      Icons.star_rounded,
                                      color: orange,
                                      size: 20,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (k.kategori.isNotEmpty || k.wilayah != null) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final kat in k.kategori.take(3))
                                  _tag(kat, orange),
                                if (k.wilayah != null)
                                  _tag(k.wilayah!, Colors.blue),
                              ],
                            ),
                          ],
                          if (rincian.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              rincian,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: garis),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: menghapus ? null : onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(tr('Ubah', 'Edit')),
                    style: _gayaTombol(orange),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: menghapus ? null : onHapus,
                    icon: menghapus
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.red.shade700,
                            ),
                          )
                        : const Icon(Icons.delete_outline, size: 18),
                    label: Text(tr('Hapus', 'Delete')),
                    style: _gayaTombol(Colors.red.shade700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
