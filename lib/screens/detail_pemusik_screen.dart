import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'edit_pemusik_screen.dart';
import 'booking_pemusik_screen.dart';
import '../admin/kelola_produk_pemusik_screen.dart';

class DetailPemusikScreen extends StatefulWidget {
  final Map<String, dynamic> pemusik;

  DetailPemusikScreen({
    super.key,
    Map<String, dynamic>? pemusik,
    Map<String, dynamic>? data,
  }) : assert(pemusik != null || data != null),
       pemusik = pemusik ?? data!;

  @override
  State<DetailPemusikScreen> createState() => _DetailPemusikScreenState();
}

class _DetailPemusikScreenState extends State<DetailPemusikScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  static const Color orange = Color(0xFFFF7A00);
  static const Color textDark = Color(0xFF2D2925);

  late Map<String, dynamic> item;

  bool deleting = false;
  bool loadingProfil = true;
  bool loadingProduk = true;
  bool isAdmin = false;

  List<Map<String, dynamic>> produkList = [];
  bool etalaseExpanded = false;

  @override
  void initState() {
    super.initState();

    item = Map<String, dynamic>.from(widget.pemusik);

    _loadDataTerbaru();
    _checkAdmin();
  }

  // ============================================================
  // LOAD PROFIL TERBARU DARI SUPABASE
  // ============================================================

  Future<void> _loadDataTerbaru() async {
    final pemusikId = item['id']?.toString();

    if (pemusikId == null || pemusikId.isEmpty) {
      if (!mounted) return;

      setState(() {
        loadingProfil = false;
      });

      await _loadProduk();
      return;
    }

    try {
      final data = await supabase
          .from('pemusik')
          .select()
          .eq('id', pemusikId)
          .maybeSingle();

      if (!mounted) return;

      if (data != null) {
        setState(() {
          item = Map<String, dynamic>.from(data);
          loadingProfil = false;
        });
      } else {
        setState(() {
          loadingProfil = false;
        });
      }

      await _loadProduk();
    } catch (e) {
      debugPrint('LOAD PROFIL PEMUSIK ERROR: $e');

      if (!mounted) return;

      setState(() {
        loadingProfil = false;
      });

      await _loadProduk();
    }
  }

  // ============================================================
  // CEK ADMIN
  // ============================================================

  Future<void> _checkAdmin() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        if (!mounted) return;

        setState(() {
          isAdmin = false;
        });

        return;
      }

      final result = await supabase
          .from('user_roles')
          .select('role')
          .eq('user_id', user.id)
          .maybeSingle();

      final role = result?['role']?.toString().toLowerCase() ?? '';

      if (!mounted) return;

      setState(() {
        isAdmin = role == 'admin';
      });
    } catch (e) {
      debugPrint('CEK ADMIN ERROR: $e');

      if (!mounted) return;

      setState(() {
        isAdmin = false;
      });
    }
  }

  // ============================================================
  // LOAD PRODUK PEMUSIK
  // ============================================================

  Future<void> _loadProduk() async {
    try {
      final data = await supabase
          .from('pemusik_karya')
          .select()
          .eq('pemusik_id', item['id'])
          .order('urutan', ascending: true);

      if (!mounted) return;

      setState(() {
        produkList = List<Map<String, dynamic>>.from(data);
        loadingProduk = false;
      });
    } catch (e) {
      debugPrint('LOAD PRODUK PEMUSIK ERROR: $e');

      if (!mounted) return;

      setState(() {
        produkList = [];
        loadingProduk = false;
      });
    }
  }

  // ============================================================
  // EDIT PEMUSIK
  // ============================================================

  Future<void> _bukaEdit() async {
    final updated = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => EditPemusikScreen(pemusik: item)),
    );

    if (updated != null && mounted) {
      setState(() {
        item = Map<String, dynamic>.from(updated);
      });

      await _loadDataTerbaru();
    }
  }

  // ============================================================
  // HAPUS PEMUSIK
  // ============================================================

  Future<void> _hapus() async {
    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : 'pemusik ini';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus pemusik?'),
        content: Text(
          'Data "$nama" akan dihapus permanen, termasuk semua produk '
          'etalasenya.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext, false);
            },
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(dialogContext, true);
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    if (!mounted) return;

    setState(() {
      deleting = true;
    });

    try {
      await supabase
          .from('pemusik_karya')
          .delete()
          .eq('pemusik_id', item['id']);

      await supabase.from('pemusik').delete().eq('id', item['id']);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data pemusik berhasil dihapus')),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        deleting = false;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menghapus: $e')));
    }
  }

  // ============================================================
  // KELOLA PRODUK ADMIN
  // ============================================================

  Future<void> _bukaKelolaProduk() async {
    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : 'Pemusik';

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KelolaProdukPemusikScreen(
          pemusikId: item['id'].toString(),
          namaPemusik: nama,
        ),
      ),
    );

    if (!mounted) return;

    await _loadProduk();
  }

  // ============================================================
  // BUKA BOOKING PRODUK
  // ============================================================

  Future<void> _bukaBookingProduk(Map<String, dynamic> produk) async {
    final judul = produk['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk['judul_karya'].toString()
        : 'Produk Musik';

    final instrumen = _arrayToString(produk['instrumen']);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BookingPemusikScreen(
          providerId: item['id'].toString(),
          nama: item['nama_musisi']?.toString() ?? 'Pemusik',
          produkNama: judul,
          produkInstrumen: instrumen.isEmpty ? null : instrumen,
          produkId: produk['id']?.toString(),
          produkHarga: _toDouble(produk['harga']),
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (loadingProfil) {
      return const Scaffold(
        backgroundColor: Color(0xFFF5F5F5),
        body: Center(child: CircularProgressIndicator(color: orange)),
      );
    }

    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : 'Pemusik';
    final panggung = item['nama_panggung']?.toString().trim() ?? '';
    final jenis = item['jenis_pemusik']?.toString().trim() ?? '';
    final alamat = item['alamat_lengkap']?.toString().trim() ?? '';
    final bio = item['deskripsi_biografi']?.toString().trim() ?? '';
    final email = item['email']?.toString().trim() ?? '';
    final genre = _arrayToList(item['genre_musik']);
    final alat = _arrayToList(item['alat_musik']);
    final layanan = _arrayToList(item['layanan']);
    final prestasi = item['prestasi_penghargaan']?.toString().trim() ?? '';
    final instagram = item['link_instagram']?.toString().trim() ?? '';
    final youtube = item['link_youtube']?.toString().trim() ?? '';
    final tiktok = item['link_tiktok']?.toString().trim() ?? '';
    final kontak = item['kontak_wa']?.toString().trim() ?? '';
    final foto = item['foto_url']?.toString().trim() ?? '';
    final portfolio = item['link_portofolio']?.toString().trim() ?? '';
    final pengalamanTahun = _toInt(item['pengalaman_tahun']);
    final pengalaman = _pengalamanBerkesenian;
    final komunitas = _keanggotaanKomunitas;
    final karyaMusik = _arrayToList(item['karya_musik']);
    final deskripsiKarya = item['deskripsi_karya']?.toString().trim() ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textDark,
        title: Text(
          nama,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: 'Edit',
              onPressed: deleting ? null : _bukaEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
          if (isAdmin)
            IconButton(
              tooltip: 'Hapus',
              onPressed: deleting ? null : _hapus,
              icon: deleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline, color: Colors.red),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 92,
                    height: 92,
                    color: const Color(0xFFF1F1F1),
                    child: foto.isNotEmpty
                        ? Image.network(
                            foto,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Icon(Icons.person_outline, size: 34),
                            ),
                          )
                        : const Center(
                            child: Icon(Icons.person_outline, size: 34),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: textDark,
                        ),
                      ),
                      if (panggung.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          panggung,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (jenis.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          jenis,
                          style: const TextStyle(
                            color: orange,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (alamat.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          alamat,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isAdmin)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: deleting ? null : _bukaKelolaProduk,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: orange,
                        side: const BorderSide(color: orange),
                        minimumSize: const Size.fromHeight(42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Kelola Etalase',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: deleting ? null : _bukaEdit,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textDark,
                        side: BorderSide(color: Colors.grey.shade300),
                        minimumSize: const Size.fromHeight(42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Edit Profil',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (bio.isNotEmpty)
            _detailSection(
              title: 'Biografi',
              child: Text(
                bio,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: textDark,
                ),
              ),
            ),
          if (alamat.isNotEmpty)
            _detailSection(
              title: 'Alamat',
              child: Text(
                alamat,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
          if (kontak.isNotEmpty)
            _detailSection(
              title: 'Kontak WhatsApp',
              child: Text(kontak, style: const TextStyle(fontSize: 13)),
            ),
          if (email.isNotEmpty)
            _detailSection(
              title: 'Email',
              child: Text(email, style: const TextStyle(fontSize: 13)),
            ),
          if (genre.isNotEmpty)
            _detailSection(title: 'Genre Musik', child: _chipList(genre)),
          if (_karyaUtamaList.isNotEmpty)
            _detailSection(title: 'Karya Utama', child: _buildKaryaUtama()),
          if (alat.isNotEmpty || produkList.isNotEmpty) ...[
            _detailSection(
              title: 'Alat Musik',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pilih alat musik yang ingin dimainkan oleh pemusik ini.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 12),
                  _buildEtalase(alat: alat, kontak: kontak),
                ],
              ),
            ),
          ],
          if (layanan.isNotEmpty)
            _detailSection(title: 'Layanan', child: _bulletList(layanan)),
          if (prestasi.isNotEmpty)
            _detailSection(
              title: 'Prestasi / Penghargaan',
              child: _numberedTextList(prestasi),
            ),
          if (pengalaman.isNotEmpty || pengalamanTahun > 0)
            _detailSection(
              title: 'Pengalaman Berkesenian',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (pengalamanTahun > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        '$pengalamanTahun tahun pengalaman berkesenian',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: orange,
                        ),
                      ),
                    ),
                  _bulletList(pengalaman),
                ],
              ),
            ),
          if (komunitas.isNotEmpty)
            _detailSection(
              title: 'Keanggotaan Komunitas / Organisasi',
              child: Text(
                komunitas,
                style: const TextStyle(fontSize: 13, height: 1.55),
              ),
            ),
          if (karyaMusik.isNotEmpty || deskripsiKarya.isNotEmpty)
            _detailSection(
              title: 'Data Karya Musik',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (karyaMusik.isNotEmpty) _bulletList(karyaMusik),
                  if (deskripsiKarya.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Deskripsi Karya',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      deskripsiKarya,
                      style: const TextStyle(fontSize: 13, height: 1.55),
                    ),
                  ],
                ],
              ),
            ),
          if (portfolio.isNotEmpty)
            _detailSection(
              title: 'Portofolio',
              child: _portfolioButton(portfolio),
            ),
          if (instagram.isNotEmpty ||
              youtube.isNotEmpty ||
              tiktok.isNotEmpty ||
              _mediaSosial.isNotEmpty)
            _detailSection(
              title: 'Media Sosial',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (instagram.isNotEmpty) _socialRow('Instagram', instagram),
                  if (youtube.isNotEmpty) _socialRow('YouTube', youtube),
                  if (tiktok.isNotEmpty) _socialRow('TikTok', tiktok),
                  if (_mediaSosial['Facebook']?.toString().trim().isNotEmpty ==
                      true)
                    _socialRow(
                      'Facebook',
                      _mediaSosial['Facebook'].toString().trim(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Map<String, dynamic> get _mediaSosial {
    final raw = item['media_sosial'];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return <String, dynamic>{};
  }

  List<String> get _pengalamanBerkesenian {
    final raw = item['deskripsi']?.toString() ?? '';
    if (raw.isEmpty) return [];

    final marker = 'Keanggotaan Komunitas/Organisasi:';
    final beforeCommunity = raw.split(marker).first;
    final lines = beforeCommunity.split(RegExp(r'\r?\n'));

    return lines
        .map((line) => line.trim())
        .where(
          (line) =>
              line.isNotEmpty &&
              !line.toLowerCase().startsWith('pengalaman berkesenian'),
        )
        .map((line) => line.replaceFirst(RegExp(r'^\d+\.\s*'), ''))
        .where((line) => line.isNotEmpty)
        .toList();
  }

  String get _keanggotaanKomunitas {
    final raw = item['deskripsi']?.toString() ?? '';
    if (raw.isEmpty) return '';

    final marker = 'Keanggotaan Komunitas/Organisasi:';
    final index = raw.indexOf(marker);
    if (index == -1) return '';

    return raw.substring(index + marker.length).trim();
  }

  Widget _numberedTextList(String text) {
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .map((line) => line.replaceFirst(RegExp(r'^\d+\.\s*'), ''))
        .toList();

    if (lines.isEmpty) {
      return Text(text, style: const TextStyle(fontSize: 13, height: 1.55));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < lines.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == lines.length - 1 ? 0 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '${i + 1}.',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    lines[i],
                    style: const TextStyle(fontSize: 13, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _portfolioButton(String url) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border.all(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.folder_open_outlined, color: orange),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              url,
              style: const TextStyle(fontSize: 12.5, color: textDark),
            ),
          ),
        ],
      ),
    );
  }

  int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    return int.tryParse(value.toString()) ?? 0;
  }

  List<Map<String, dynamic>> get _karyaUtamaList {
    final result = produkList.where((produk) {
      final harga = _toDouble(produk['harga']);
      return harga <= 0;
    }).toList();

    return result;
  }

  Widget _buildKaryaUtama() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final produk in _karyaUtamaList) ...[
          _karyaUtamaCard(produk),
          if (produk != _karyaUtamaList.last) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _karyaUtamaCard(Map<String, dynamic> produk) {
    final judul = produk['judul_karya']?.toString().trim();
    final instrumen = _arrayToString(produk['instrumen']).trim();
    final deskripsi = produk['deskripsi']?.toString().trim() ?? '';
    final foto = produk['foto_url']?.toString().trim() ?? '';

    return InkWell(
      onTap: () => _lihatDetailProduk(produk),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.grey.shade200),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 88,
              height: 70,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: foto.isNotEmpty
                    ? Image.network(
                        foto,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _placeholderProduk(
                          instrumen.isEmpty ? 'Karya' : instrumen,
                        ),
                      )
                    : _placeholderProduk(
                        instrumen.isEmpty ? 'Karya' : instrumen,
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (judul == null || judul.isEmpty) ? 'Karya Utama' : judul,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                  if (instrumen.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      instrumen,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                  if (deskripsi.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      deskripsi,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  const Text(
                    'Karya utama',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: orange,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ETALASE PEMUSIK
  // ============================================================

  Widget _buildEtalase({required List<String> alat, required String kontak}) {
    if (loadingProduk) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: orange),
        ),
      );
    }

    // Data etalase berasal langsung dari kolom alat_musik di Supabase.
    // Karya pada tabel pemusik_karya hanya ditampilkan jika memang ada
    // karya yang terkait dengan instrumen tersebut. Tidak ada data dummy.
    final instruments = <String>[];
    for (final value in alat) {
      final name = value.trim();
      if (name.isNotEmpty &&
          !instruments.any((e) => e.toLowerCase() == name.toLowerCase())) {
        instruments.add(name);
      }
    }

    if (instruments.isEmpty) {
      for (final produk in produkList) {
        for (final value in _arrayToList(produk['instrumen'])) {
          if (!instruments.any((e) => e.toLowerCase() == value.toLowerCase())) {
            instruments.add(value);
          }
        }
      }
    }

    if (instruments.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          border: Border.all(color: Colors.grey.shade200),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Belum ada alat musik yang didaftarkan oleh pemusik ini.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      );
    }

    final visibleCount = instruments.length > 3 ? 3 : instruments.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Etalase Alat Musik',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: textDark,
                ),
              ),
            ),
            if (instruments.length > 3)
              TextButton(
                onPressed: () =>
                    setState(() => etalaseExpanded = !etalaseExpanded),
                style: TextButton.styleFrom(
                  foregroundColor: orange,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(etalaseExpanded ? 'Tutup' : 'Lihat semua'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (!etalaseExpanded)
          SizedBox(
            height: 292,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 4),
              itemCount: visibleCount,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final alatNama = instruments[index];
                final produk = _findProdukUntukAlat(alatNama);
                return _alatEtalaseCard(
                  alatNama: alatNama,
                  produk: produk,
                  kontak: kontak,
                );
              },
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: instruments.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              mainAxisExtent: 292,
            ),
            itemBuilder: (context, index) {
              final alatNama = instruments[index];
              final produk = _findProdukUntukAlat(alatNama);
              return _alatEtalaseCard(
                alatNama: alatNama,
                produk: produk,
                kontak: kontak,
                cardWidth: double.infinity,
              );
            },
          ),
        if (!etalaseExpanded && instruments.length > 3) ...[
          const SizedBox(height: 7),
          Center(
            child: Text(
              'Geser untuk melihat alat musik lainnya',
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500),
            ),
          ),
        ],
        if (etalaseExpanded && instruments.length > 3) ...[
          const SizedBox(height: 10),
          Center(
            child: OutlinedButton(
              onPressed: () => setState(() => etalaseExpanded = false),
              style: OutlinedButton.styleFrom(
                foregroundColor: textDark,
                side: BorderSide(color: Colors.grey.shade300),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Tutup etalase'),
            ),
          ),
        ],
      ],
    );
  }

  Map<String, dynamic>? _findKaryaUntukAlat(String alatNama) {
    final target = alatNama.toLowerCase().trim();
    for (final produk in produkList) {
      final instrumen = _arrayToList(produk['instrumen']);
      if (instrumen.any((e) => e.toLowerCase().trim() == target)) {
        return produk;
      }
    }
    return null;
  }

  Map<String, dynamic>? _findProdukUntukAlat(String alatNama) {
    final target = alatNama.toLowerCase().trim();

    // Cari produk yang instrumennya tepat cocok dengan alat.
    for (final produk in produkList) {
      final harga = _toDouble(produk['harga']);
      if (harga <= 0) continue;

      final instrumen = _arrayToList(produk['instrumen']);
      if (instrumen.any((e) => e.toLowerCase().trim() == target)) {
        return produk;
      }
    }

    // Fallback: cocokkan nama alat dengan judul produk.
    for (final produk in produkList) {
      final harga = _toDouble(produk['harga']);
      if (harga <= 0) continue;

      final judul = produk['judul_karya']?.toString().toLowerCase() ?? '';
      if (judul.contains(target)) return produk;
    }

    return null;
  }

  Widget _alatEtalaseCard({
    required String alatNama,
    required Map<String, dynamic>? produk,
    required String kontak,
    double? cardWidth,
  }) {
    final hasKarya = produk != null;
    final bisaDipesan = produk != null && _toDouble(produk!['harga']) > 0;
    final foto = hasKarya ? produk!['foto_url']?.toString().trim() ?? '' : '';
    final karya = hasKarya
        ? produk!['judul_karya']?.toString().trim() ?? ''
        : '';
    final instrumen = hasKarya
        ? _arrayToString(produk!['instrumen']).trim()
        : alatNama;

    return SizedBox(
      width: cardWidth ?? 208,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.grey.shade200),
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              height: 105,
              child: foto.isNotEmpty
                  ? Image.network(
                      foto,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          _placeholderProduk(alatNama),
                    )
                  : _placeholderProduk(alatNama),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Alat musik dikuasai',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: orange,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    alatNama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (hasKarya) ...[
                    Text(
                      bisaDipesan
                          ? 'Jasa pemusik: $karya'
                          : 'Karya terkait: $karya',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    if (instrumen.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        instrumen,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ] else
                    Text(
                      'Belum ada karya etalase khusus untuk alat ini.',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.35,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (bisaDipesan)
                    Text(
                      _formatRupiah(_toDouble(produk!['harga'])) + ' / layanan',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: orange,
                      ),
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: ElevatedButton(
                      onPressed: bisaDipesan
                          ? () => _bukaBookingProduk(produk!)
                          : (hasKarya
                                ? () => _lihatDetailProduk(produk!)
                                : null),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: bisaDipesan ? orange : Colors.white,
                        foregroundColor: bisaDipesan ? Colors.white : orange,
                        disabledForegroundColor: Colors.grey.shade500,
                        side: BorderSide(
                          color: bisaDipesan ? orange : Colors.grey.shade300,
                        ),
                        padding: EdgeInsets.zero,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: Text(
                        bisaDipesan
                            ? 'Pesan jasa ini'
                            : (hasKarya ? 'Lihat Karya' : 'Belum Tersedia'),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _lihatDetailProduk(Map<String, dynamic> produk) {
    final judul = produk['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk['judul_karya'].toString()
        : 'Produk Musik';
    final instrumen = _arrayToString(produk['instrumen']);
    final deskripsi = produk['deskripsi']?.toString().trim() ?? '';
    final durasi = produk['durasi']?.toString().trim() ?? '';
    final foto = produk['foto_url']?.toString().trim() ?? '';
    final harga = _toDouble(produk['harga']);
    final unggulan = produk['is_unggulan'] == true;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          child: Container(
            constraints: const BoxConstraints(maxHeight: 620),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: double.infinity,
                      height: 190,
                      child: foto.isNotEmpty
                          ? Image.network(
                              foto,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  _placeholderProduk(instrumen),
                            )
                          : _placeholderProduk(instrumen),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          judul,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                      ),
                      if (unggulan) _tag('PILIHAN', orange),
                    ],
                  ),
                  if (instrumen.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      instrumen,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (harga > 0)
                    Text(
                      _formatRupiah(harga),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: orange,
                      ),
                    ),
                  if (durasi.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Durasi: $durasi',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                  if (deskripsi.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Deskripsi',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      deskripsi,
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: harga > 0
                          ? () {
                              Navigator.pop(context);
                              _bukaBookingProduk(produk);
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: orange,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey.shade200,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        harga > 0
                            ? 'Pesan alat musik ini'
                            : 'Harga belum tersedia',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholderProduk(String instrumen) {
    return Container(
      color: const Color(0xFFF5F5F5),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(12),
      child: Text(
        instrumen.isNotEmpty ? instrumen : 'Foto produk',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
      ),
    );
  }

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '.')) ?? 0;
  }

  String _formatRupiah(num value) {
    final chars = value.round().toString().split('').reversed.toList();
    final out = <String>[];
    for (var i = 0; i < chars.length; i++) {
      if (i > 0 && i % 3 == 0) out.add('.');
      out.add(chars[i]);
    }
    return 'Rp ${out.reversed.join()}';
  }

  Widget _tag(String text, Color color) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _chipList(List<String> values) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: values.map((value) => _tag(value, orange)).toList(),
    );
  }

  Widget _bulletList(List<String> values) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: values
          .map(
            (value) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '• ',
                    style: TextStyle(
                      color: orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      value,
                      style: const TextStyle(fontSize: 13, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _socialRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // DETAIL SECTION
  // ============================================================

  Widget _detailSection({required String title, required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  // ============================================================
  // ARRAY HELPER
  // ============================================================

  List<String> _arrayToList(dynamic value) {
    if (value == null) return [];

    if (value is List) {
      return value
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final text = value.toString().trim();

    return text.isEmpty ? [] : [text];
  }

  // ============================================================
  // ARRAY TO STRING
  // ============================================================

  String _arrayToString(dynamic value) {
    return _arrayToList(value).join(', ');
  }
}
