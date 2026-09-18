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
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: orange),
        ),
      );
    }

    // Karya utama tetap ditampilkan terpisah dari jasa berbayar.
    // Jawara Ngotek adalah karya utama, bukan produk jasa.
    Map<String, dynamic>? karyaUtama;
    for (final produk in produkList) {
      final judul = produk['judul_karya']?.toString().trim() ?? '';
      if (judul.toLowerCase() == 'jawara ngotek') {
        karyaUtama = produk;
        break;
      }
    }

    final jasaList = produkList.where((produk) {
      final harga = _toDouble(produk['harga']);
      final judul = produk['judul_karya']?.toString().trim() ?? '';
      return harga > 0 &&
          judul.isNotEmpty &&
          judul.toLowerCase() != 'jawara ngotek';
    }).toList();

    final fallbackInstruments = <String>[];
    for (final value in alat) {
      final text = value.trim();
      if (text.isNotEmpty &&
          !fallbackInstruments.any(
            (e) => e.toLowerCase() == text.toLowerCase(),
          )) {
        fallbackInstruments.add(text);
      }
    }

    if (karyaUtama == null && jasaList.isEmpty && fallbackInstruments.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Belum ada jasa alat musik yang bisa dipesan.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      );
    }

    final jumlah = jasaList.isNotEmpty
        ? jasaList.length
        : fallbackInstruments.length;
    final visibleCount = jumlah > 4 ? 4 : jumlah;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // --------------------------------------------------------
        // KARYA UTAMA
        // --------------------------------------------------------
        if (karyaUtama != null) ...[
          _karyaUtamaSimple(karyaUtama),
          if (jasaList.isNotEmpty || fallbackInstruments.isNotEmpty)
            const SizedBox(height: 28),
        ],

        // --------------------------------------------------------
        // JASA YANG BISA DIPESAN
        // --------------------------------------------------------
        if (jasaList.isNotEmpty || fallbackInstruments.isNotEmpty) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: Text(
                  'Jasa Alat Musik',
                  style: TextStyle(
                    color: textDark,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (jumlah > 4)
                GestureDetector(
                  onTap: () =>
                      setState(() => etalaseExpanded = !etalaseExpanded),
                  child: Text(
                    etalaseExpanded ? 'Tutup' : 'Lihat semua',
                    style: const TextStyle(
                      color: orange,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Pilih jasa alat musik untuk acara kamu',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          const SizedBox(height: 14),
          if (!etalaseExpanded)
            SizedBox(
              // Tinggi sengaja cukup untuk seluruh isi kartu agar tidak
              // terjadi Bottom overflow pada layar kecil.
              height: 318,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.only(right: 12, bottom: 2),
                itemCount: visibleCount,
                separatorBuilder: (_, __) => const SizedBox(width: 20),
                itemBuilder: (context, index) {
                  if (jasaList.isNotEmpty) {
                    return _simpleProdukCard(jasaList[index]);
                  }

                  final alatNama = fallbackInstruments[index];
                  return _simpleProdukCard(
                    _findProdukUntukAlat(alatNama),
                    fallbackNama: alatNama,
                  );
                },
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: jasaList.isNotEmpty
                  ? jasaList.length
                  : fallbackInstruments.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 20,
                mainAxisSpacing: 24,
                // Seluruh isi kartu muat di sini, termasuk tombol.
                mainAxisExtent: 318,
              ),
              itemBuilder: (context, index) {
                if (jasaList.isNotEmpty) {
                  return _simpleProdukCard(jasaList[index]);
                }

                final alatNama = fallbackInstruments[index];
                return _simpleProdukCard(
                  _findProdukUntukAlat(alatNama),
                  fallbackNama: alatNama,
                );
              },
            ),
          if (!etalaseExpanded && jumlah > 4) ...[
            const SizedBox(height: 7),
            Center(
              child: Text(
                'Geser untuk melihat lainnya',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _karyaUtamaSimple(Map<String, dynamic> produk) {
    final judul = produk['judul_karya']?.toString().trim() ?? 'Jawara Ngotek';
    final instrumen = _arrayToString(produk['instrumen']);
    final deskripsi = produk['deskripsi']?.toString().trim() ?? '';
    final foto = produk['foto_url']?.toString().trim() ?? '';

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _lihatDetailProduk(produk),
      child: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (foto.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 2.15,
                  child: Image.network(
                    foto,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            if (foto.isNotEmpty) const SizedBox(height: 12),
            const Text(
              'Karya utama',
              style: TextStyle(
                color: orange,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: .4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              judul,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: textDark,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (instrumen.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                instrumen,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ],
            if (deskripsi.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                deskripsi,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Lihat detail',
              style: TextStyle(
                color: orange,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic>? _findProdukUntukAlat(String alatNama) {
    final target = alatNama.toLowerCase().trim();
    for (final produk in produkList) {
      if (_toDouble(produk['harga']) <= 0) continue;
      final judul = produk['judul_karya']?.toString().toLowerCase() ?? '';
      if (judul == 'jawara ngotek') continue;
      final instrumen = _arrayToList(produk['instrumen']);
      if (instrumen.any((e) => e.toLowerCase().trim() == target)) {
        return produk;
      }
      if (judul.contains(target)) return produk;
    }
    return null;
  }

  Widget _simpleProdukCard(
    Map<String, dynamic>? produk, {
    String? fallbackNama,
  }) {
    final alatNama = fallbackNama ?? _arrayToString(produk?['instrumen']);
    final judul = produk?['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk!['judul_karya'].toString().trim()
        : 'Jasa ${alatNama.isNotEmpty ? alatNama : 'Alat Musik'}';
    final instrumen = _arrayToString(produk?['instrumen']);
    final foto = produk?['foto_url']?.toString().trim() ?? '';
    final harga = _toDouble(produk?['harga']);
    final bisaDipesan = produk != null && harga > 0;

    return SizedBox(
      width: 214,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: bisaDipesan ? () => _bukaBookingProduk(produk) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1.22,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: foto.isNotEmpty
                    ? Image.network(
                        foto,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _simplePlaceholder(alatNama),
                      )
                    : _simplePlaceholder(alatNama),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              judul,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: textDark,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (instrumen.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                instrumen,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 10.5),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              harga > 0 ? _formatRupiah(harga) : 'Harga belum diatur',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: textDark,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (harga > 0)
              Text(
                'per acara',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 9.5),
              ),
            const SizedBox(height: 6),
            SizedBox(
              height: 32,
              width: double.infinity,
              child: TextButton(
                onPressed: bisaDipesan
                    ? () => _bukaBookingProduk(produk)
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: bisaDipesan ? orange : Colors.grey.shade400,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                child: Text(
                  bisaDipesan ? 'Pesan sekarang' : 'Belum tersedia',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _simplePlaceholder(String instrumen) {
    return Container(
      color: const Color(0xFFEFEFEF),
      alignment: Alignment.center,
      child: Text(
        instrumen.isNotEmpty ? instrumen : 'Alat Musik',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.grey.shade500,
          fontSize: 12,
          fontWeight: FontWeight.w600,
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
