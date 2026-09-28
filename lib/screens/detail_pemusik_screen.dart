import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'edit_pemusik_screen.dart';
import 'booking_pemusik_screen.dart';
import '../widgets/expandable_read_more_text.dart';
import '../admin/kelola_produk_pemusik_screen.dart';
import '../admin/admin_upload_gambar_pemusik_screen.dart';
import '../utils/localized_data.dart';
import '../services/whatsapp_helper.dart';
import '../services/maps_launcher_helper.dart';
import '../widgets/luxury_location_card.dart';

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

  // ── Palette (Tokopedia Luxury Edition - Identik dengan Sanggar) ──
  static const Color orange = Color(0xFFFF7A00); // DisBud Warm Amber
  static const Color _primaryDark = Color(0xFFE06500);
  static const Color _bgGrey = Color(0xFFF3F4F6); // Tokopedia Section Spacer
  static const Color textDark = Color(0xFF212121);
  static const Color _textMuted = Color(0xFF6D7588);
  static const Color _borderColor = Color(0xFFE5E7EB);

  late Map<String, dynamic> item;

  bool deleting = false;
  bool loadingProduk = true;
  bool isAdmin = false;

  List<Map<String, dynamic>> produkList = [];
  List<Map<String, dynamic>> fotoAlatMusikList = [];
  List<Map<String, dynamic>> fotoPenampilanList = [];
  bool showAllKarya = false;

  final PageController _heroCarouselController = PageController();
  int _currentCarouselIndex = 0;
  int _selectedCategoryIndex = 0;

  double? minHargaProduk;
  double? maxHargaProduk;

  @override
  void initState() {
    super.initState();
    item = widget.pemusik;
    _loadProduk();
    _loadFotoPemusik();
    _checkAdmin();
  }

  @override
  void dispose() {
    _heroCarouselController.dispose();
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
        setState(() => isAdmin = false);
        return;
      }

      final result = await supabase
          .from('user_roles')
          .select('role')
          .eq('user_id', user.id)
          .maybeSingle();

      final role = result?['role']?.toString().toLowerCase() ?? '';
      if (!mounted) return;
      setState(() => isAdmin = role == 'admin');
    } catch (e) {
      debugPrint('CEK ADMIN ERROR: $e');
      if (!mounted) return;
      setState(() => isAdmin = false);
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

      final list = List<Map<String, dynamic>>.from(data);
      double? minP;
      double? maxP;
      for (final p in list) {
        final h = _toDouble(p['harga']);
        if (h > 0) {
          if (minP == null || h < minP) minP = h;
          if (maxP == null || h > maxP) maxP = h;
        }
      }

      if (!mounted) return;
      setState(() {
        produkList = list;
        minHargaProduk = minP;
        maxHargaProduk = maxP;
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
  // LOAD FOTO PEMUSIK (ALAT MUSIK & PENAMPILAN)
  // ============================================================

  Future<void> _loadFotoPemusik() async {
    try {
      final results = await Future.wait([
        supabase
            .from('pemusik_foto')
            .select('id, foto_url, keterangan, urutan')
            .eq('pemusik_id', item['id'])
            .eq('jenis_foto', 'alat_musik')
            .order('urutan', ascending: true),
        supabase
            .from('pemusik_foto')
            .select('id, foto_url, keterangan, urutan')
            .eq('pemusik_id', item['id'])
            .eq('jenis_foto', 'penampilan')
            .order('urutan', ascending: true),
      ]);

      if (!mounted) return;
      setState(() {
        fotoAlatMusikList = List<Map<String, dynamic>>.from(results[0] as List);
        fotoPenampilanList = List<Map<String, dynamic>>.from(
          results[1] as List,
        );
      });
    } catch (e) {
      debugPrint('LOAD FOTO PEMUSIK ERROR: $e');
      if (!mounted) return;
      setState(() {
        fotoAlatMusikList = [];
        fotoPenampilanList = [];
      });
    }
  }

  // ============================================================
  // EDIT & HAPUS PEMUSIK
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
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (!mounted) return;

    setState(() => deleting = true);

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
      setState(() => deleting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menghapus: $e')));
    }
  }

  // ============================================================
  // KELOLA PRODUK ADMIN & BOOKING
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

  Future<void> _bukaKelolaFoto() async {
    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : 'Pemusik';

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminUploadGambarPemusikScreen(
          pemusikId: item['id'].toString(),
          namaPemusik: nama,
        ),
      ),
    );

    if (!mounted) return;

    // Refresh data pemusik untuk memastikan foto_url terbaru termuat
    try {
      final updatedPemusik = await supabase
          .from('pemusik')
          .select()
          .eq('id', item['id'])
          .single();
      if (mounted) {
        setState(() {
          item = Map<String, dynamic>.from(updatedPemusik);
        });
      }
    } catch (_) {}

    await _loadFotoPemusik();
  }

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
  // GALLERY COLLECTIONS
  // ============================================================

  List<Map<String, dynamic>> get _fotoCollections {
    final collections = <Map<String, dynamic>>[];
    final globalSeen = <String>{};

    List<String> cleanUrls(Iterable<dynamic> values) {
      final result = <String>[];
      for (final value in values) {
        final url = value?.toString().trim() ?? '';
        if (url.isEmpty || !globalSeen.add(url)) continue;
        result.add(url);
      }
      return result;
    }

    void addCollection(String title, Iterable<dynamic> values) {
      final urls = cleanUrls(values);
      if (urls.isEmpty) return;
      collections.add({'title': title, 'urls': urls});
    }

    // 1. Foto Profil Utama
    addCollection('Utama', [item['foto_url']]);

    // 2. Foto Alat Musik (dikelompokkan per instrumen)
    final Map<String, List<String>> alatMap = {};
    for (final f in fotoAlatMusikList) {
      final alat = f['keterangan']?.toString().split(' | ').first.trim() ?? '';
      final url = f['foto_url']?.toString().trim() ?? '';
      if (url.isNotEmpty) {
        final key = alat.isNotEmpty ? alat : 'Alat Musik';
        alatMap.putIfAbsent(key, () => []).add(url);
      }
    }
    for (final entry in alatMap.entries) {
      addCollection(entry.key, entry.value);
    }

    // 3. Foto Penampilan / Pertunjukan
    final penampilanUrls = <String>[];
    for (final f in fotoPenampilanList) {
      final url = f['foto_url']?.toString().trim() ?? '';
      if (url.isNotEmpty) penampilanUrls.add(url);
    }
    addCollection('Penampilan', penampilanUrls);

    // 4. Foto Karya / Portofolio
    final karyaUrls = <String>[];
    for (final p in produkList) {
      final url = p['foto_url']?.toString().trim() ?? '';
      if (url.isNotEmpty) karyaUrls.add(url);
    }
    addCollection('Portofolio', karyaUrls);

    return collections;
  }

  List<String> get _allFlattenedPhotos {
    final list = <String>[];
    final seen = <String>{};
    for (final col in _fotoCollections) {
      final urls = List<String>.from(col['urls'] as List);
      for (final u in urls) {
        if (seen.add(u)) list.add(u);
      }
    }
    return list;
  }

  void _showFullGallery(List<String> urls, String title, int initialIndex) {
    final validUrls = urls
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toList();

    if (validUrls.isEmpty) return;

    final safeInitialIndex = initialIndex < 0
        ? 0
        : (initialIndex >= validUrls.length
              ? validUrls.length - 1
              : initialIndex);

    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (dialogContext) {
        final controller = PageController(initialPage: safeInitialIndex);
        var currentIndex = safeInitialIndex;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Material(
              color: Colors.black,
              child: SafeArea(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: controller,
                      itemCount: validUrls.length,
                      onPageChanged: (index) {
                        setDialogState(() => currentIndex = index);
                      },
                      itemBuilder: (context, index) {
                        return InteractiveViewer(
                          minScale: 1,
                          maxScale: 4,
                          child: Center(
                            child: Image.network(
                              validUrls[index],
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.broken_image_outlined,
                                color: Colors.white54,
                                size: 55,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    Positioned(
                      top: 10,
                      left: 14,
                      right: 14,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${currentIndex + 1}/${validUrls.length}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Tutup',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  String _formatPriceDisplay() {
    if (minHargaProduk != null && maxHargaProduk != null) {
      if (minHargaProduk == maxHargaProduk) {
        return _formatRupiah(minHargaProduk!);
      }
      return '${_formatRupiah(minHargaProduk!)} - ${_formatRupiah(maxHargaProduk!)}';
    }
    return 'Harga Menyesuaikan Layanan';
  }

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '.')) ?? 0;
  }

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

  String _arrayToString(dynamic value) {
    return _arrayToList(value).join(', ');
  }

  Widget _dividerSpacer() {
    return Container(height: 8, color: _bgGrey);
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final nama = localizedDataValue(
      context,
      item,
      idKeys: const ['nama_musisi', 'nama_panggung'],
      enKeys: const ['nama_musisi_en', 'nama_panggung_en', 'english_name'],
      fallback: 'Pemusik',
    );
    final panggung = localizedDataValue(
      context,
      item,
      idKeys: const ['nama_panggung'],
      enKeys: const ['nama_panggung_en'],
      fallback: '',
    ).trim();
    final jenis = item['jenis_pemusik']?.toString().trim() ?? '';
    final alamat = localizedDataValue(
      context,
      item,
      idKeys: const ['alamat_lengkap'],
      enKeys: const ['alamat_lengkap_en', 'address_en'],
      fallback: '',
    ).trim();
    final bio = localizedDataValue(
      context,
      item,
      idKeys: const ['deskripsi_biografi'],
      enKeys: const [
        'deskripsi_biografi_en',
        'deskripsi_biografi_english',
        'description_en',
      ],
      fallback: '',
    ).trim();
    final email = item['email']?.toString().trim() ?? '';
    final genre = localizedDataList(
      context,
      item,
      idKeys: const ['genre_musik'],
      enKeys: const ['genre_musik_en', 'genre_en'],
    );
    final alat = localizedDataList(
      context,
      item,
      idKeys: const ['alat_musik'],
      enKeys: const ['alat_musik_en', 'instruments_en'],
    );
    final layanan = localizedDataList(
      context,
      item,
      idKeys: const ['layanan'],
      enKeys: const ['layanan_en', 'services_en'],
    );
    final prestasi = localizedDataValue(
      context,
      item,
      idKeys: const ['prestasi_penghargaan'],
      enKeys: const [
        'prestasi_penghargaan_en',
        'prestasi_penghargaan_english',
        'achievements_en',
      ],
      fallback: '',
    ).trim();
    final instagram = item['link_instagram']?.toString().trim() ?? '';
    final youtube = item['link_youtube']?.toString().trim() ?? '';
    final tiktok = item['link_tiktok']?.toString().trim() ?? '';
    final kontak = item['kontak_wa']?.toString().trim() ?? '';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textDark,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: textDark),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          nama,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: textDark,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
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
      body: RefreshIndicator(
        color: orange,
        onRefresh: () async {
          await _loadProduk();
          await _loadFotoPemusik();
          await _checkAdmin();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Hero Image Carousel (Tokopedia Edge-to-Edge) ──
              _buildTokopediaHeroCarousel(),

              // ── 2. PDP Main Pricing & Musician Title (Tokopedia Style) ──
              _buildMainPriceAndTitle(nama, panggung, jenis, alamat),

              // Spacer
              _dividerSpacer(),

              // ── 3. Official Store Merchant Card ──
              _buildMerchantCard(nama, panggung, jenis, kontak),

              // ── Admin Action Buttons (If Admin) ──
              if (isAdmin) ...[_buildAdminBar(), _dividerSpacer()],

              // ── 4. Pilihan Paket Musik (Tokopedia Variant Pills) ──
              if (produkList.isNotEmpty) ...[
                _dividerSpacer(),
                _buildPaketMusikVariants(nama),
              ],

              // ── 5. Katalog Karya & Layanan Musik (Tokopedia 2-Column Grid) ──
              _dividerSpacer(),
              _buildKatalogMusik(nama),

              // ── 6. Tentang Pemusik (Biografi) ──
              if (bio.isNotEmpty) ...[
                _dividerSpacer(),
                _buildTentangPemusik(bio),
              ],

              // ── 7. Genre Musik ──
              if (genre.isNotEmpty) ...[
                _dividerSpacer(),
                _buildGenreSection(genre),
              ],

              // ── 8. Alat Musik ──
              if (alat.isNotEmpty) ...[
                _dividerSpacer(),
                _buildAlatMusikSection(alat),
              ],

              // ── 9. Layanan Tambahan ──
              if (layanan.isNotEmpty) ...[
                _dividerSpacer(),
                _buildLayananSection(layanan),
              ],

              // ── 10. Prestasi / Penghargaan ──
              if (prestasi.isNotEmpty) ...[
                _dividerSpacer(),
                _buildPrestasiSection(prestasi),
              ],

              // ── Lokasi Musisi & Petunjuk Arah Google Maps (Luxury Edition) ──
              _dividerSpacer(),
              LuxuryLocationCard(
                title: nama,
                address: alamat,
                latitude: (item['latitude'] as num?)?.toDouble(),
                longitude: (item['longitude'] as num?)?.toDouble(),
                primaryColor: orange,
                isSanggar: false,
              ),

              // ── 11. Kontak & Media Sosial ──
              _dividerSpacer(),
              _buildKontakSection(
                nama: nama,
                alamat: alamat,
                kontak: kontak,
                email: email,
                instagram: instagram,
                youtube: youtube,
                tiktok: tiktok,
              ),

              // Bottom padding so content is not obscured by bottom bar
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),

      // ── Sticky Bottom Action Bar ──
      bottomNavigationBar: _buildStickyBottomBar(nama, kontak),
    );
  }

  // ============================================================
  // 1. HERO CAROUSEL (Tokopedia Style with Swipe & 1/N Counter)
  // ============================================================

  Widget _buildTokopediaHeroCarousel() {
    final photos = _allFlattenedPhotos;
    final collections = _fotoCollections;
    final aspectRatio = MediaQuery.sizeOf(context).width >= 700 ? 2.2 : 1.25;

    if (photos.isEmpty) {
      return AspectRatio(
        aspectRatio: aspectRatio,
        child: Container(
          color: const Color(0xFFF9FAFB),
          child: const Center(
            child: Icon(
              Icons.music_note_outlined,
              size: 64,
              color: Color(0xFFD1D5DB),
            ),
          ),
        ),
      );
    }

    final currentDisplayIndex = _currentCarouselIndex < photos.length
        ? _currentCarouselIndex
        : 0;

    return Column(
      children: [
        Stack(
          children: [
            AspectRatio(
              aspectRatio: aspectRatio,
              child: PageView.builder(
                controller: _heroCarouselController,
                itemCount: photos.length,
                onPageChanged: (idx) {
                  setState(() => _currentCarouselIndex = idx);
                },
                itemBuilder: (context, index) {
                  final url = photos[index];
                  return GestureDetector(
                    onTap: () =>
                        _showFullGallery(photos, 'Portofolio Pemusik', index),
                    child: Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: const Color(0xFFF3F4F6),
                        child: const Icon(
                          Icons.broken_image_outlined,
                          size: 48,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Tokopedia Floating Page Indicator Pill: "1/N"
            Positioned(
              bottom: 12,
              right: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${currentDisplayIndex + 1}/${photos.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),

            // Fullscreen expand button
            Positioned(
              top: 12,
              right: 14,
              child: InkWell(
                onTap: () => _showFullGallery(
                  photos,
                  'Portofolio Pemusik',
                  currentDisplayIndex,
                ),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.fullscreen_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),

        // Collection categories chips (Tokopedia Media Filter)
        if (collections.length > 1) ...[
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: collections.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final col = collections[index];
                final isSelected = index == _selectedCategoryIndex;
                final title = col['title']?.toString() ?? 'Foto';
                final urls = List<String>.from(col['urls'] as List);

                return InkWell(
                  onTap: () {
                    setState(() => _selectedCategoryIndex = index);
                    if (urls.isNotEmpty) {
                      final targetIdx = photos.indexOf(urls.first);
                      if (targetIdx != -1) {
                        _heroCarouselController.animateToPage(
                          targetIdx,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      }
                    }
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? orange.withValues(alpha: 0.12)
                          : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? orange : Colors.transparent,
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$title (${urls.length})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected ? _primaryDark : _textMuted,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  // ============================================================
  // 2. MAIN PRICE & TITLE BLOCK (Tokopedia Style)
  // ============================================================

  Widget _buildMainPriceAndTitle(
    String nama,
    String panggung,
    String jenis,
    String alamat,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Price Highlight (Tokopedia Style Bold Pricing)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _formatPriceDisplay(),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _primaryDark,
                  letterSpacing: -0.3,
                ),
              ),
              if (minHargaProduk != null) ...[
                const SizedBox(width: 6),
                const Text(
                  '/ paket',
                  style: TextStyle(
                    fontSize: 12,
                    color: _textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),

          // Musician Name
          Text(
            nama,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: textDark,
              height: 1.3,
            ),
          ),

          // Stage Name / Tagline
          if (panggung.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              panggung,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFFD9530F),
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Social Proof Row (Tokopedia Social Proof)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              // Rating
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.star_rounded, color: Color(0xFFFFB800), size: 18),
                  SizedBox(width: 3),
                  Text(
                    '5.0',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: textDark,
                    ),
                  ),
                  SizedBox(width: 3),
                  Text(
                    '(0 ulasan)',
                    style: TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ),

              const Text('•', style: TextStyle(color: Color(0xFFD1D5DB))),

              // Tokopedia Official Partner Badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified, size: 13, color: orange),
                    SizedBox(width: 3),
                    Text(
                      'Mitra Resmi DisBud',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: orange,
                      ),
                    ),
                  ],
                ),
              ),

              if (jenis.isNotEmpty) ...[
                const Text('•', style: TextStyle(color: Color(0xFFD1D5DB))),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    jenis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ],
          ),

          // Location Row (Clickable to Direct Maps)
          if (alamat.isNotEmpty) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => MapsLauncherHelper.openMapByQuery(
                context: context,
                query: alamat,
                label: nama,
                latitude: (item['latitude'] as num?)?.toDouble(),
                longitude: (item['longitude'] as num?)?.toDouble(),
              ),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 15,
                      color: orange,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        alamat,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: textDark,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'Peta',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: orange,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: orange,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // 3. OFFICIAL MERCHANT CARD (Tokopedia Store Badge)
  // ============================================================

  Widget _buildMerchantCard(
    String nama,
    String panggung,
    String jenis,
    String kontak,
  ) {
    final foto = item['foto_url']?.toString().trim() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _borderColor, width: 0.8),
        ),
        child: Row(
          children: [
            // Logo / Avatar with Verified Tick
            Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: 48,
                    height: 48,
                    color: const Color(0xFFF3F4F6),
                    child: foto.isNotEmpty
                        ? Image.network(
                            foto,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.person, color: orange),
                          )
                        : const Icon(Icons.person, color: orange),
                  ),
                ),
                const Positioned(
                  bottom: -2,
                  right: -2,
                  child: Icon(Icons.check_circle, size: 16, color: orange),
                ),
              ],
            ),
            const SizedBox(width: 12),

            // Store Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    panggung.isNotEmpty
                        ? 'Panggung: $panggung'
                        : (jenis.isNotEmpty ? jenis : 'Kota Depok'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                  const SizedBox(height: 2),
                  const Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 12, color: orange),
                      SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          'Terverifikasi & Aktif',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: orange,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // Chat WhatsApp Button (Tokopedia Store Chat)
            OutlinedButton.icon(
              onPressed: () => _hubungiWhatsApp(kontak),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 14),
              label: const Text('Chat'),
              style: OutlinedButton.styleFrom(
                foregroundColor: orange,
                side: const BorderSide(color: orange, width: 1),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ADMIN BAR
  // ============================================================

  Widget _buildAdminBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: deleting ? null : _bukaKelolaFoto,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: orange,
                    side: const BorderSide(color: orange),
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Kelola Foto',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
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
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: deleting ? null : _bukaEdit,
            style: OutlinedButton.styleFrom(
              foregroundColor: textDark,
              side: const BorderSide(color: _borderColor),
              minimumSize: const Size.fromHeight(42),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Center(
              child: Text(
                'Edit Profil',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 4. PILIHAN PAKET MUSIK (Tokopedia Variant Pills)
  // ============================================================

  Widget _buildPaketMusikVariants(String namaPemusik) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pilihan Paket Musik',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Pilih paket pertunjukan musik sesuai kebutuhan acara',
                    style: TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ),
              if (produkList.length > 2)
                InkWell(
                  onTap: () {
                    if (produkList.isNotEmpty) {
                      _bukaBookingProduk(produkList.first);
                    }
                  },
                  child: const Text(
                    'Lihat Semua',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _primaryDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Horizontal Variant Cards
          SizedBox(
            height: 118,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: produkList.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final p = produkList[index];
                final judul = p['judul_karya']?.toString() ?? 'Paket Musik';
                final instrumen = _arrayToString(p['instrumen']);
                final harga = _toDouble(p['harga']);

                return InkWell(
                  onTap: () => _lihatDetailProduk(p),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 160,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: index == 0 ? orange : _borderColor,
                        width: index == 0 ? 1.5 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: index == 0
                                      ? orange.withValues(alpha: 0.12)
                                      : const Color(0xFFF3F4F6),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  instrumen.isNotEmpty
                                      ? instrumen
                                      : 'Paket Musik',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: index == 0
                                        ? _primaryDark
                                        : _textMuted,
                                  ),
                                ),
                              ),
                            ),
                            if (index == 0) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.check_circle,
                                size: 14,
                                color: orange,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          judul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          harga > 0 ? _formatRupiah(harga) : 'Sesuai Acara',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: _primaryDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 5. KATALOG KARYA & LAYANAN MUSIK (Tokopedia Product Cards)
  // ============================================================

  Widget _buildKatalogMusik(String namaPemusik) {
    if (produkList.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: const Row(
            children: [
              Icon(Icons.music_note_outlined, color: _textMuted),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Belum ada karya atau layanan musik yang ditambahkan.',
                  style: TextStyle(color: _textMuted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tampil = showAllKarya ? produkList : produkList.take(4).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Karya & Layanan Musik',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${produkList.length} karya & layanan siap dipesan',
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ),
              if (produkList.length > 4)
                InkWell(
                  onTap: () => setState(() => showAllKarya = !showAllKarya),
                  child: Text(
                    showAllKarya
                        ? 'Sembunyikan'
                        : 'Lihat Semua (${produkList.length})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _primaryDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Tokopedia 2-Column Product Grid (Responsive for all screens)
          Builder(
            builder: (context) {
              final screenWidth = MediaQuery.sizeOf(context).width;
              final childAspectRatio = screenWidth >= 600
                  ? 0.70
                  : (screenWidth <= 360 ? 0.52 : 0.56);

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tampil.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: screenWidth >= 600 ? 3 : 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: childAspectRatio,
                ),
                itemBuilder: (context, index) {
                  final item = tampil[index];
                  final judul =
                      item['judul_karya']?.toString() ?? 'Layanan Musik';
                  final instrumen = _arrayToString(item['instrumen']);
                  final durasi = item['durasi']?.toString().trim() ?? '';
                  final deskripsi = item['deskripsi']?.toString().trim() ?? '';
                  final fotoUrl = item['foto_url']?.toString();
                  final harga = _toDouble(item['harga']);

                  final subtitle = durasi.isNotEmpty
                      ? 'Durasi $durasi'
                      : (instrumen.isNotEmpty ? instrumen : deskripsi);

                  return InkWell(
                    onTap: () => _lihatDetailProduk(item),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _borderColor, width: 0.8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Product Image
                          AspectRatio(
                            aspectRatio: 1.25,
                            child: Container(
                              color: const Color(0xFFF3F4F6),
                              child:
                                  fotoUrl != null && fotoUrl.trim().isNotEmpty
                                  ? Image.network(
                                      fotoUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          _karyaPlaceholder(),
                                    )
                                  : _karyaPlaceholder(),
                            ),
                          ),

                          // Product Details
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Product Title
                                  Text(
                                    judul,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: textDark,
                                      height: 1.25,
                                    ),
                                  ),

                                  // Subtitle snippet
                                  if (subtitle.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _textMuted,
                                        height: 1.2,
                                      ),
                                    ),
                                  ],
                                  const Spacer(),

                                  // Price
                                  Text(
                                    harga > 0
                                        ? _formatRupiah(harga)
                                        : 'Sesuai Layanan',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: _primaryDark,
                                    ),
                                  ),
                                  const SizedBox(height: 6),

                                  // Order Buttons (+ Keranjang & Pesan)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: SizedBox(
                                          height: 30,
                                          child: OutlinedButton(
                                            onPressed: () =>
                                                _lihatDetailProduk(item),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: orange,
                                              side: const BorderSide(
                                                color: orange,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 2,
                                                  ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                            ),
                                            child: const FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'Detail',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: SizedBox(
                                          height: 30,
                                          child: ElevatedButton(
                                            onPressed: () =>
                                                _bukaBookingProduk(item),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: orange,
                                              foregroundColor: Colors.white,
                                              elevation: 0,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 2,
                                                  ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                            ),
                                            child: const FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'Pesan',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _karyaPlaceholder() {
    return const Center(
      child: Icon(
        Icons.music_note_outlined,
        color: Color(0xFFD1D5DB),
        size: 36,
      ),
    );
  }

  // ============================================================
  // 6. TENTANG PEMUSIK (BIOGRAFI)
  // ============================================================

  Widget _buildTentangPemusik(String deskripsi) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tentang Pemusik',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 8),
          ExpandableReadMoreText(
            text: deskripsi,
            trimLines: 4,
            linkColor: _primaryDark,
          ),
        ],
      ),
    );
  }

  Widget _readMoreText(String text, {int maxLines = 4}) {
    return ExpandableReadMoreText(
      text: text,
      trimLines: maxLines,
      linkColor: _primaryDark,
    );
  }

  // ============================================================
  // 7. GENRE MUSIK & 8. ALAT MUSIK
  // ============================================================

  Widget _buildGenreSection(List<String> genre) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Genre Musik',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          _chipList(genre),
        ],
      ),
    );
  }

  Widget _buildAlatMusikSection(List<String> alat) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Alat Musik',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          _chipList(alat),
        ],
      ),
    );
  }

  Widget _chipList(List<String> values) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values.map((value) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: orange.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: orange.withValues(alpha: 0.25),
              width: 0.8,
            ),
          ),
          child: Text(
            value,
            style: const TextStyle(
              color: textDark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }).toList(),
    );
  }

  // ============================================================
  // 9. LAYANAN SECTION
  // ============================================================

  Widget _buildLayananSection(List<String> layanan) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Layanan & Fasilitas Musik',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: layanan.map<Widget>((item) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: orange.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check, size: 14, color: orange),
                    const SizedBox(width: 6),
                    Text(
                      item,
                      style: const TextStyle(
                        color: textDark,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 10. PRESTASI SECTION
  // ============================================================

  Widget _buildPrestasiSection(String prestasi) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Prestasi & Penghargaan',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _borderColor, width: 0.8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.emoji_events_outlined,
                  color: Color(0xFFD97706),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    prestasi,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: textDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 11. KONTAK & MEDIA SOSIAL SECTION
  // ============================================================

  Widget _buildKontakSection({
    required String nama,
    required String alamat,
    required String kontak,
    required String email,
    required String instagram,
    required String youtube,
    required String tiktok,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Kontak & Media Sosial',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor, width: 0.8),
            ),
            child: Column(
              children: [
                if (kontak.isNotEmpty)
                  _contactTile(
                    Icons.chat_bubble_outline_rounded,
                    'WhatsApp',
                    'Chat langsung dengan pemusik',
                    onTap: () => _hubungiWhatsApp(kontak),
                    isAction: true,
                  ),
                if (kontak.isNotEmpty) const Divider(height: 16),
                _contactTile(
                  Icons.location_on_outlined,
                  'Google Maps',
                  'Buka peta & petunjuk arah langsung',
                  onTap: () => MapsLauncherHelper.openMapByQuery(
                    context: context,
                    query: alamat.isNotEmpty
                        ? alamat
                        : 'Kota Depok, Jawa Barat',
                    label: nama,
                    latitude: (item['latitude'] as num?)?.toDouble(),
                    longitude: (item['longitude'] as num?)?.toDouble(),
                  ),
                  isAction: true,
                ),
                if (email.isNotEmpty) ...[
                  const Divider(height: 16),
                  _contactTile(Icons.email_outlined, 'Email', email),
                ],
                if ((kontak.isNotEmpty || email.isNotEmpty) &&
                    (instagram.isNotEmpty ||
                        youtube.isNotEmpty ||
                        tiktok.isNotEmpty))
                  const Divider(height: 16),
                if (instagram.isNotEmpty)
                  _contactTile(
                    Icons.camera_alt_outlined,
                    'Instagram',
                    instagram,
                  ),
                if (instagram.isNotEmpty &&
                    (youtube.isNotEmpty || tiktok.isNotEmpty))
                  const Divider(height: 16),
                if (youtube.isNotEmpty)
                  _contactTile(Icons.play_circle_outline, 'YouTube', youtube),
                if (youtube.isNotEmpty && tiktok.isNotEmpty)
                  const Divider(height: 16),
                if (tiktok.isNotEmpty)
                  _contactTile(Icons.music_note_outlined, 'TikTok', tiktok),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactTile(
    IconData icon,
    String title,
    String subtitle, {
    VoidCallback? onTap,
    bool isAction = false,
  }) {
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 20, color: isAction ? orange : orange),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isAction ? orange : _textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (isAction)
            const Icon(Icons.arrow_forward_ios, size: 12, color: orange),
        ],
      ),
    );
  }

  // ============================================================
  // DETAIL PRODUK BOTTOM SHEET
  // ============================================================

  void _lihatDetailProduk(Map<String, dynamic> produk) {
    final judul = produk['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk['judul_karya'].toString()
        : 'Produk Musik';
    final instrumen = _arrayToString(produk['instrumen']);
    final deskripsi = produk['deskripsi']?.toString().trim() ?? '';
    final durasi = produk['durasi']?.toString().trim() ?? '';
    final foto = produk['foto_url']?.toString().trim() ?? '';
    final harga = _toDouble(produk['harga']);
    final namaMusisi = item['nama_musisi']?.toString() ?? 'Pemusik';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                // Sheet grabber
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Foto Layanan Musik (tap untuk fullscreen)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: GestureDetector(
                            onTap: foto.isNotEmpty
                                ? () => _showFullGallery([foto], judul, 0)
                                : null,
                            child: SizedBox(
                              width: double.infinity,
                              height: 210,
                              child: foto.isNotEmpty
                                  ? Image.network(
                                      foto,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          _karyaPlaceholder(),
                                    )
                                  : _karyaPlaceholder(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Badges (Nama Musisi & Instrumen)
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: orange.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                namaMusisi,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _primaryDark,
                                ),
                              ),
                            ),
                            if (instrumen.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3F4F6),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    instrumen,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: _textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Judul Karya / Paket Musik
                        Text(
                          judul,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Harga
                        Text(
                          harga > 0 ? _formatRupiah(harga) : 'Sesuai Layanan',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: orange,
                          ),
                        ),

                        // Durasi
                        if (durasi.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 15,
                                color: _textMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Durasi: $durasi',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _textMuted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),

                        // Deskripsi / Detail Produk dengan ExpandableReadMoreText
                        if (deskripsi.isNotEmpty) ...[
                          const Text(
                            'Deskripsi Layanan',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ExpandableReadMoreText(
                            text: deskripsi,
                            trimLines: 4,
                            linkColor: _primaryDark,
                            style: const TextStyle(
                              fontSize: 13,
                              color: textDark,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Verified Musician Partner Info Box
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _borderColor, width: 0.8),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.verified_rounded,
                                size: 20,
                                color: orange,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Pemusik Terverifikasi DisBud Depok',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'Pemesanan resmi langsung terhubung dengan pemusik',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: _textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Action Button: Pesan
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context);
                              _bukaBookingProduk(produk);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: orange,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'Pesan Layanan Musik Ini',
                              style: TextStyle(
                                fontSize: 13.5,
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
        );
      },
    );
  }

  // ============================================================
  // WHATSAPP HELPER
  // ============================================================

  void _hubungiWhatsApp(String kontak) async {
    final nama = item['nama_musisi']?.toString() ?? 'Pemusik';

    if (kontak.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor WhatsApp pemusik belum tersedia.')),
      );
      return;
    }

    final success = await WhatsAppHelper.open(
      nomor: kontak,
      pesan:
          'Halo $nama, saya melihat profil Anda di Katalog Kebudayaan DisBud. '
          'Saya tertarik untuk berkonsultasi mengenai jasa & pertunjukan musik.',
    );

    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka aplikasi WhatsApp.')),
      );
    }
  }

  // ============================================================
  // STICKY BOTTOM ACTION BAR (Tokopedia Style - Identik Sanggar)
  // ============================================================

  Widget _buildStickyBottomBar(String nama, String kontak) {
    Map<String, dynamic>? firstBookable;
    for (final p in produkList) {
      final harga = _toDouble(p['harga']);
      if (harga > 0) {
        firstBookable = p;
        break;
      }
    }
    if (firstBookable == null && produkList.isNotEmpty) {
      firstBookable = produkList.first;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: _borderColor, width: 0.8)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              // WhatsApp Quick Button
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _borderColor),
                ),
                child: IconButton(
                  tooltip: 'Chat WhatsApp',
                  onPressed: () => _hubungiWhatsApp(kontak),
                  icon: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    color: orange,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Primary CTA: Pesan Pemusik
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () {
                      if (firstBookable != null) {
                        _bukaBookingProduk(firstBookable);
                      } else {
                        // Fallback booking without preselected product
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => BookingPemusikScreen(
                              providerId: item['id'].toString(),
                              nama:
                                  item['nama_musisi']?.toString() ?? 'Pemusik',
                            ),
                          ),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Pesan Pemusik',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
