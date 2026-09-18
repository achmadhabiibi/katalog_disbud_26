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
  bool loadingProduk = true;
  bool isAdmin = false;

  List<Map<String, dynamic>> produkList = [];
  bool etalaseExpanded = false;

  @override
  void initState() {
    super.initState();

    item = widget.pemusik;

    _loadProduk();
    _checkAdmin();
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
        item = updated;
      });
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
              child: Text(
                prestasi,
                style: const TextStyle(fontSize: 13, height: 1.55),
              ),
            ),
          if (instagram.isNotEmpty || youtube.isNotEmpty || tiktok.isNotEmpty)
            _detailSection(
              title: 'Media Sosial',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (instagram.isNotEmpty) _socialRow('Instagram', instagram),
                  if (youtube.isNotEmpty) _socialRow('YouTube', youtube),
                  if (tiktok.isNotEmpty) _socialRow('TikTok', tiktok),
                ],
              ),
            ),
        ],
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

    // Karya utama tetap berasal dari pemusik_karya, tetapi ditampilkan
    // sebagai produk yang bisa dipesan sendiri. Produk lain tetap tampil
    // sebagai layanan per alat musik.
    final karyaUtama = produkList.isNotEmpty
        ? produkList.firstWhere(
            (produk) => produk['is_unggulan'] == true,
            orElse: () => produkList.first,
          )
        : null;

    final instruments = <String>[];
    for (final value in alat) {
      final text = value.trim();
      if (text.isNotEmpty &&
          !instruments.any((e) => e.toLowerCase() == text.toLowerCase())) {
        instruments.add(text);
      }
    }

    // Jika kolom alat_musik kosong, tetap tampilkan produk yang sudah
    // dibuat admin sebagai fallback.
    if (instruments.isEmpty) {
      for (final produk in produkList) {
        final instrumen = _arrayToString(produk['instrumen']).trim();
        if (instrumen.isNotEmpty &&
            !instruments.any(
              (e) => e.toLowerCase() == instrumen.toLowerCase(),
            )) {
          instruments.add(instrumen);
        }
      }
    }

    if (instruments.isEmpty && karyaUtama == null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 18),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade200),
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
        if (karyaUtama != null) ...[
          _karyaUtamaCard(karyaUtama, kontak: kontak),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7F0),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFFE2CC)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Etalase Alat Musik',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${instruments.length} pilihan alat untuk dipesan',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (instruments.length > 3)
                TextButton(
                  onPressed: () {
                    setState(() => etalaseExpanded = !etalaseExpanded);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: orange,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    etalaseExpanded ? 'Tutup' : 'Lihat semua',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (!etalaseExpanded)
          SizedBox(
            height: 314,
            child: ListView.separated(
              padding: const EdgeInsets.only(right: 4),
              scrollDirection: Axis.horizontal,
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
              mainAxisExtent: 300,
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
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Geser untuk melihat pilihan lainnya',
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
              child: const Text(
                'Tutup etalase',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _karyaUtamaCard(
    Map<String, dynamic> produk, {
    required String kontak,
  }) {
    final judul = produk['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk['judul_karya'].toString()
        : 'Karya Utama';
    final instrumen = _arrayToString(produk['instrumen']);
    final deskripsi = produk['deskripsi']?.toString().trim() ?? '';
    final durasi = produk['durasi']?.toString().trim() ?? '';
    final foto = produk['foto_url']?.toString().trim() ?? '';
    final harga = _toDouble(produk['harga']);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFFFD9BF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Karya Utama',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: textDark,
            ),
          ),
          const SizedBox(height: 8),
          if (foto.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: SizedBox(
                width: double.infinity,
                height: 170,
                child: Image.network(
                  foto,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _placeholderProduk(instrumen),
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 120,
              child: _placeholderProduk(instrumen),
            ),
          const SizedBox(height: 10),
          Text(
            judul,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: textDark,
            ),
          ),
          if (instrumen.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              instrumen,
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
          ],
          if (durasi.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              'Durasi $durasi',
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500),
            ),
          ],
          if (deskripsi.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              deskripsi,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: Text(
                  harga > 0 ? _formatRupiah(harga) : 'Harga belum diatur',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: orange,
                  ),
                ),
              ),
              SizedBox(
                height: 36,
                child: OutlinedButton(
                  onPressed: harga > 0
                      ? () => _bukaBookingProduk(produk)
                      : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: orange,
                    side: BorderSide(
                      color: harga > 0 ? orange : Colors.grey.shade300,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  child: Text(
                    harga > 0 ? 'Pesan Karya' : 'Belum tersedia',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Map<String, dynamic>? _findProdukUntukAlat(String alatNama) {
    final target = alatNama.toLowerCase().trim();

    // Jangan memakai karya utama sebagai kartu layanan alat musik.
    // Cari dulu produk layanan biasa (mis. Sewa Gambang / Sewa Kromong),
    // baru fallback ke produk lain bila memang tidak ada.
    for (final produk in produkList) {
      if (produk['is_unggulan'] == true) continue;
      final instrumen = _arrayToList(produk['instrumen']);
      if (instrumen.any((e) => e.toLowerCase().trim() == target)) {
        return produk;
      }
      final judul = produk['judul_karya']?.toString().toLowerCase() ?? '';
      if (judul.contains(target)) return produk;
    }

    for (final produk in produkList) {
      final instrumen = _arrayToList(produk['instrumen']);
      if (instrumen.any((e) => e.toLowerCase().trim() == target)) {
        return produk;
      }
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
    final judul = produk?['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk!['judul_karya'].toString()
        : 'Jasa Main $alatNama';
    final deskripsi = produk?['deskripsi']?.toString().trim() ?? '';
    final durasi = produk?['durasi']?.toString().trim() ?? '';
    final foto = produk?['foto_url']?.toString().trim() ?? '';
    final harga = _toDouble(produk?['harga']);
    final unggulan = produk?['is_unggulan'] == true;

    return SizedBox(
      width: cardWidth ?? 208,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: produk == null ? null : () => _lihatDetailProduk(produk),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade200),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 142,
                  child: foto.isNotEmpty
                      ? Image.network(
                          foto,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _placeholderProduk(alatNama),
                        )
                      : _placeholderProduk(alatNama),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                judul,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: textDark,
                                ),
                              ),
                            ),
                            if (unggulan) ...[
                              const SizedBox(width: 5),
                              _tag('PILIHAN', orange),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          alatNama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: orange,
                          ),
                        ),
                        if (durasi.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Durasi $durasi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                        if (deskripsi.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            deskripsi,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.2,
                              height: 1.2,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                        const Spacer(),
                        Text(
                          harga > 0
                              ? _formatRupiah(harga)
                              : 'Harga belum diatur',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: orange,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          height: 32,
                          child: OutlinedButton(
                            onPressed: produk != null && harga > 0
                                ? () => _bukaBookingProduk(produk)
                                : null,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: orange,
                              side: BorderSide(
                                color: produk != null && harga > 0
                                    ? orange
                                    : Colors.grey.shade300,
                              ),
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              produk == null
                                  ? 'Belum ada harga'
                                  : harga > 0
                                  ? 'Pesan $alatNama'
                                  : 'Belum tersedia',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _produkCard(Map<String, dynamic> produk, {required String kontak}) {
    final judul = produk['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk['judul_karya'].toString()
        : 'Produk Musik';
    final instrumen = _arrayToString(produk['instrumen']);
    final deskripsi = produk['deskripsi']?.toString().trim() ?? '';
    final durasi = produk['durasi']?.toString().trim() ?? '';
    final foto = produk['foto_url']?.toString().trim() ?? '';
    final harga = _toDouble(produk['harga']);
    final unggulan = produk['is_unggulan'] == true;

    return SizedBox(
      width: 205,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _lihatDetailProduk(produk),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade200),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 145,
                  child: foto.isNotEmpty
                      ? Image.network(
                          foto,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _placeholderProduk(instrumen),
                        )
                      : _placeholderProduk(instrumen),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                judul,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: textDark,
                                ),
                              ),
                            ),
                            if (unggulan)
                              Container(
                                margin: const EdgeInsets.only(left: 5),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: orange.withValues(alpha: .10),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: const Text(
                                  'PILIHAN',
                                  style: TextStyle(
                                    color: orange,
                                    fontSize: 7,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                          ],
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
                        if (durasi.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            durasi,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                        if (deskripsi.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            deskripsi,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.2,
                              height: 1.2,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                        const Spacer(),
                        Text(
                          harga > 0
                              ? _formatRupiah(harga)
                              : 'Harga belum tersedia',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: orange,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          height: 32,
                          child: OutlinedButton(
                            onPressed: harga > 0
                                ? () => _bukaBookingProduk(produk)
                                : null,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: orange,
                              side: BorderSide(
                                color: harga > 0
                                    ? orange
                                    : Colors.grey.shade300,
                              ),
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              harga > 0 ? 'Pesan' : 'Belum tersedia',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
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
