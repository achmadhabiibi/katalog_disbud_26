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
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF2D2925);

  late Map<String, dynamic> item;

  bool deleting = false;
  bool loadingProduk = true;
  bool isAdmin = false;

  List<Map<String, dynamic>> produkList = [];

  final PageController produkController = PageController();

  int produkIndex = 0;

  @override
  void initState() {
    super.initState();

    item = widget.pemusik;

    _loadProduk();
    _checkAdmin();
  }

  @override
  void dispose() {
    produkController.dispose();
    super.dispose();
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
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textDark,

        title: Text(
          nama,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),

        actions: [
          // ======================================================
          // ADMIN SAJA
          // ======================================================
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

          const SizedBox(width: 6),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          // ======================================================
          // FOTO + NAMA
          // ======================================================
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 90,
                  height: 90,
                  color: orange.withValues(alpha: 0.08),
                  child: foto.isNotEmpty
                      ? Image.network(
                          foto,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Center(
                              child: Icon(
                                Icons.music_note_rounded,
                                color: orange,
                                size: 30,
                              ),
                            );
                          },
                        )
                      : const Center(
                          child: Icon(
                            Icons.music_note_rounded,
                            color: orange,
                            size: 30,
                          ),
                        ),
                ),
              ),

              const SizedBox(width: 16),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nama,
                      style: const TextStyle(
                        color: textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    if (panggung.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '“$panggung”',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),

                    if (jenis.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _tag(jenis.toUpperCase(), orange),
                    ],
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ======================================================
          // ADMIN ACTION
          // ======================================================
          if (isAdmin) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: deleting ? null : _bukaKelolaProduk,
                    icon: const Icon(Icons.storefront_outlined, size: 18),
                    label: const Text('Kelola Produk'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: orange,
                      side: const BorderSide(color: orange),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: deleting ? null : _bukaEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit Data'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textDark,
                      side: BorderSide(color: Colors.grey.shade400),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),
          ],

          // ======================================================
          // ETALASE PEMUSIK
          // ======================================================
          _buildEtalase(kontak: kontak),

          const SizedBox(height: 10),

          // ======================================================
          // BIOGRAFI
          // ======================================================
          if (bio.isNotEmpty)
            _detailSection(
              icon: Icons.person_outline,
              title: 'Biografi',
              child: Text(
                bio,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: textDark,
                ),
              ),
            ),

          // ======================================================
          // ALAMAT
          // ======================================================
          if (alamat.isNotEmpty)
            _detailSection(
              icon: Icons.location_on_outlined,
              title: 'Alamat',
              child: Text(
                alamat,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),

          // ======================================================
          // KONTAK
          // ======================================================
          if (kontak.isNotEmpty)
            _detailSection(
              icon: Icons.phone_outlined,
              title: 'Kontak WhatsApp',
              child: Text(kontak, style: const TextStyle(fontSize: 13)),
            ),

          // ======================================================
          // EMAIL
          // ======================================================
          if (email.isNotEmpty)
            _detailSection(
              icon: Icons.email_outlined,
              title: 'Email',
              child: Text(email, style: const TextStyle(fontSize: 13)),
            ),

          // ======================================================
          // GENRE
          // ======================================================
          if (genre.isNotEmpty)
            _detailSection(
              icon: Icons.music_note_outlined,
              title: 'Genre Musik',
              child: _chipList(genre),
            ),

          // ======================================================
          // ALAT MUSIK
          // ======================================================
          if (alat.isNotEmpty)
            _detailSection(
              icon: Icons.queue_music_outlined,
              title: 'Alat Musik',
              child: _chipList(alat),
            ),

          // ======================================================
          // LAYANAN
          // ======================================================
          if (layanan.isNotEmpty)
            _detailSection(
              icon: Icons.handshake_outlined,
              title: 'Layanan',
              child: _bulletList(layanan),
            ),

          // ======================================================
          // PRESTASI
          // ======================================================
          if (prestasi.isNotEmpty)
            _detailSection(
              icon: Icons.emoji_events_outlined,
              title: 'Prestasi / Penghargaan',
              child: Text(
                prestasi,
                style: const TextStyle(fontSize: 13, height: 1.6),
              ),
            ),

          // ======================================================
          // MEDIA SOSIAL
          // ======================================================
          if (instagram.isNotEmpty || youtube.isNotEmpty || tiktok.isNotEmpty)
            _detailSection(
              icon: Icons.public,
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

  Widget _buildEtalase({required String kontak}) {
    if (loadingProduk) {
      return Container(
        height: 250,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: const CircularProgressIndicator(color: orange),
      );
    }

    if (produkList.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            const Icon(Icons.storefront_outlined, size: 42, color: orange),
            const SizedBox(height: 10),
            const Text(
              'Etalase Pemusik',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 5),
            Text(
              'Belum ada produk / alat musik yang bisa dipesan.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: orange.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.storefront_rounded, color: orange),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Etalase',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Pilih satu alat musik yang ingin dipesan',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: orange.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '${produkList.length} produk',
                    style: const TextStyle(
                      color: orange,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: orange.withValues(alpha: .07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: orange, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Yang dibeli adalah produk / layanan alat musiknya. Satu pemusik hanya dapat dipesan untuk satu alat musik dalam satu keranjang.',
                    style: TextStyle(fontSize: 11, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 455,
            child: PageView.builder(
              controller: produkController,
              itemCount: produkList.length,
              onPageChanged: (index) {
                if (mounted) setState(() => produkIndex = index);
              },
              itemBuilder: (context, index) =>
                  _produkCard(produkList[index], kontak: kontak),
            ),
          ),
          if (produkList.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 15),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(produkList.length, (index) {
                  final active = index == produkIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 20 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: active ? orange : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  );
                }),
              ),
            ),
        ],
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: double.infinity,
              height: 215,
              color: const Color(0xFFF7F3EE),
              child: foto.isNotEmpty
                  ? Image.network(
                      foto,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Center(
                        child: Icon(
                          Icons.music_note_rounded,
                          size: 52,
                          color: orange,
                        ),
                      ),
                    )
                  : const Center(
                      child: Icon(
                        Icons.music_note_rounded,
                        size: 52,
                        color: orange,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 11),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  judul,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: textDark,
                  ),
                ),
              ),
              if (unggulan)
                Container(
                  margin: const EdgeInsets.only(left: 7),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: orange.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'UNGGULAN',
                    style: TextStyle(
                      color: orange,
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
          if (instrumen.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.music_note_rounded, size: 17, color: orange),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    instrumen,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (durasi.isNotEmpty) ...[
            const SizedBox(height: 6),
            _smallInfo(Icons.timer_outlined, durasi),
          ],
          if (deskripsi.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              deskripsi,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: Colors.grey.shade700,
              ),
            ),
          ],
          const Spacer(),
          Text(
            harga > 0 ? _formatRupiah(harga) : 'Harga belum diatur',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: orange,
            ),
          ),
          const SizedBox(height: 9),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              onPressed: harga > 0 ? () => _bukaBookingProduk(produk) : null,
              icon: const Icon(Icons.shopping_cart_rounded, size: 19),
              label: Text(
                harga > 0
                    ? 'Pesan ${instrumen.isNotEmpty ? instrumen : 'Produk'}'
                    : 'Harga belum tersedia',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: orange,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                disabledForegroundColor: Colors.grey.shade600,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SMALL INFO
  // ============================================================

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0;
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

  Widget _smallInfo(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.grey.shade700),

          const SizedBox(width: 4),

          Text(
            text,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // DETAIL SECTION
  // ============================================================

  Widget _detailSection({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFECE4DC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: orange, size: 19),

              const SizedBox(width: 8),

              Text(
                title,
                style: const TextStyle(
                  color: textDark,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),

          const SizedBox(height: 11),

          child,
        ],
      ),
    );
  }

  // ============================================================
  // TAG
  // ============================================================

  Widget _tag(String text, Color color) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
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

  // ============================================================
  // CHIP LIST
  // ============================================================

  Widget _chipList(List<String> values) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: values.map((value) => _tag(value, orange)).toList(),
    );
  }

  // ============================================================
  // BULLET LIST
  // ============================================================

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

  // ============================================================
  // SOCIAL
  // ============================================================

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
