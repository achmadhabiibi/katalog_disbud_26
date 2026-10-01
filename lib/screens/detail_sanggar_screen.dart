import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import '../chat/chat_room_screen.dart';
import '../services/chat_service.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/app_localizations.dart';
import '../models/kursus_sanggar.dart';
import 'pilih_paket_screen.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/expandable_read_more_text.dart';
import '../utils/localized_data.dart';
import '../l10n/localized_text.dart';
import '../services/whatsapp_helper.dart';
import '../services/maps_launcher_helper.dart';

class DetailSanggarScreen extends StatefulWidget {
  final String sanggarId;

  const DetailSanggarScreen({super.key, required this.sanggarId});

  @override
  State<DetailSanggarScreen> createState() => _DetailSanggarScreenState();
}

class _DetailSanggarScreenState extends State<DetailSanggarScreen> {
  final supabase = Supabase.instance.client;

  // ── Palette (Tokopedia Luxury Edition) ──
  static const Color _primary = Color(0xFFFF7A00); // Toko / DisBud Warm Amber
  static const Color _primaryDark = Color(0xFFE06500);
  static const Color _bgGrey = Color(0xFFF3F4F6); // Tokopedia Section Spacer
  static const Color _textDark = Color(0xFF212121);
  static const Color _textMuted = Color(0xFF6D7588);
  static const Color _borderColor = Color(0xFFE5E7EB);

  bool isLoading = true;

  Map<String, dynamic>? sanggar;
  List<Map<String, dynamic>> karya = [];
  List<Map<String, dynamic>> prestasi = [];
  List<Map<String, dynamic>> foto = [];
  Map<String, List<String>> fotoTarian = {};
  List<Map<String, dynamic>> reviews = [];
  List<Map<String, dynamic>> paketSanggar = [];
  List<Map<String, dynamic>> paketKursus = [];

  // Dipakai bila sanggar belum mengisi tabel paket_kursus.
  static const List<Map<String, dynamic>> _defaultPaketKursus = [
    {'durasi_bulan': 1, 'jumlah_pertemuan': 8, 'harga': 300000},
    {'durasi_bulan': 2, 'jumlah_pertemuan': 16, 'harga': 550000},
    {'durasi_bulan': 3, 'jumlah_pertemuan': 24, 'harga': 750000},
  ];

  final GlobalKey _kursusSectionKey = GlobalKey();

  double ratingAverage = 0;
  int ratingCount = 0;
  bool showAllReviews = false;
  bool showAllKarya = false;
  bool showAllPrestasi = false;

  final PageController _heroCarouselController = PageController();
  int _currentCarouselIndex = 0;
  int _selectedCategoryIndex = 0;

  static const int _listPreviewCount = 4;

  double? hargaSatuTarian;
  double? minHargaPaket;
  double? maxHargaPaket;

  @override
  void initState() {
    super.initState();
    loadData();
  }

  @override
  void dispose() {
    _heroCarouselController.dispose();
    super.dispose();
  }

  // ============================================================
  // LOAD DATA
  // ============================================================

  Future<void> loadData() async {
    try {
      // 1. DATA SANGGAR
      final sanggarData = await supabase
          .from('sanggar')
          .select()
          .eq('id', widget.sanggarId)
          .single();

      // 2. KARYA / TARIAN UNGGULAN
      List<Map<String, dynamic>> karyaData = [];
      try {
        final result = await supabase
            .from('sanggar_karya')
            .select()
            .eq('sanggar_id', widget.sanggarId)
            .order('urutan');
        karyaData = List<Map<String, dynamic>>.from(result);
      } catch (e) {
        debugPrint('Data karya tidak tersedia: $e');
      }

      // 3. PRESTASI
      List<Map<String, dynamic>> prestasiData = [];
      try {
        final result = await supabase
            .from('sanggar_prestasi')
            .select()
            .eq('sanggar_id', widget.sanggarId)
            .order('urutan');
        prestasiData = List<Map<String, dynamic>>.from(result);
      } catch (e) {
        debugPrint('Data prestasi tidak tersedia: $e');
      }

      // 4. GALERI SANGGAR
      List<Map<String, dynamic>> fotoData = [];
      try {
        final result = await supabase
            .from('sanggar_foto')
            .select()
            .eq('sanggar_id', widget.sanggarId);
        fotoData = List<Map<String, dynamic>>.from(result);
      } catch (e) {
        debugPrint('Data galeri tidak tersedia: $e');
      }

      // 5. FOTO SETIAP TARIAN
      final fotoTarianData = <String, List<String>>{};
      try {
        final karyaIds = karyaData
            .map((item) => item['id']?.toString())
            .whereType<String>()
            .where((id) => id.trim().isNotEmpty)
            .toList();

        if (karyaIds.isNotEmpty) {
          final result = await supabase
              .from('sanggar_karya_foto')
              .select('sanggar_karya_id, foto_url, urutan')
              .inFilter('sanggar_karya_id', karyaIds)
              .order('urutan');

          final seenByKarya = <String, Set<String>>{};
          for (final row in List<Map<String, dynamic>>.from(result)) {
            final karyaId = row['sanggar_karya_id']?.toString().trim() ?? '';
            final url = row['foto_url']?.toString().trim() ?? '';
            if (karyaId.isEmpty || url.isEmpty) continue;

            final seen = seenByKarya.putIfAbsent(karyaId, () => <String>{});
            if (!seen.add(url)) continue;

            fotoTarianData.putIfAbsent(karyaId, () => <String>[]).add(url);
          }
        }
      } catch (e) {
        debugPrint('Foto tarian tidak tersedia: $e');
      }

      // 6. ULASAN & RATING
      final ratings = <double>[];
      final reviewData = <Map<String, dynamic>>[];
      for (final table in ['ulasan_booking', 'ulasan_pesanan']) {
        try {
          final revs = await supabase
              .from(table)
              .select()
              .eq('sanggar_id', widget.sanggarId);
          final rows = List<Map<String, dynamic>>.from(revs);
          reviewData.addAll(rows);
          ratings.addAll(
            rows
                .map((item) => (item['rating'] as num?)?.toDouble())
                .whereType<double>()
                .where((value) => value >= 1 && value <= 5),
          );
        } catch (e) {
          debugPrint('Rating dari $table tidak tersedia: $e');
        }
      }
      final averageRating = ratings.isEmpty
          ? 0.0
          : ratings.reduce((a, b) => a + b) / ratings.length;
      final totalRatings = ratings.length;

      // 7. PAKET SANGGAR
      List<Map<String, dynamic>> paketData = [];
      double? minP;
      double? maxP;
      double? hargaSatu;
      try {
        final result = await supabase
            .from('paket_sanggar')
            .select()
            .eq('sanggar_id', widget.sanggarId)
            .eq('is_aktif', true)
            .order('jumlah_tarian');
        paketData = List<Map<String, dynamic>>.from(result);

        for (final p in paketData) {
          final harga = (p['harga'] as num?)?.toDouble();
          if (harga != null) {
            if (minP == null || harga < minP) minP = harga;
            if (maxP == null || harga > maxP) maxP = harga;
            if (p['jumlah_tarian'] == 1 && hargaSatu == null) {
              hargaSatu = harga;
            }
          }
        }
      } catch (e) {
        debugPrint('Data paket tidak tersedia: $e');
      }

      // 8. PAKET KURSUS / LATIHAN TARI
      List<Map<String, dynamic>> kursusData = [];
      try {
        final result = await supabase
            .from('paket_kursus')
            .select()
            .eq('sanggar_id', widget.sanggarId)
            .eq('is_aktif', true)
            .order('durasi_bulan');
        kursusData = List<Map<String, dynamic>>.from(result);
      } catch (e) {
        debugPrint('Data paket kursus tidak tersedia: $e');
      }

      if (!mounted) return;

      setState(() {
        sanggar = Map<String, dynamic>.from(sanggarData);
        karya = karyaData;
        prestasi = prestasiData;
        foto = fotoData;
        fotoTarian = fotoTarianData;
        reviews = reviewData;
        paketSanggar = paketData;
        paketKursus = kursusData.isNotEmpty ? kursusData : _defaultPaketKursus;
        ratingAverage = averageRating;
        ratingCount = totalRatings;
        hargaSatuTarian = hargaSatu ?? minP;
        minHargaPaket = minP;
        maxHargaPaket = maxP;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Gagal mengambil data sanggar: $e');
      if (!mounted) return;
      setState(() => isLoading = false);
    }
  }

  // ============================================================
  // GALLERY COLLECTIONS
  // ============================================================

  List<Map<String, dynamic>> get _fotoCollections {
    if (sanggar == null) return [];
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

    // 1. Foto Utama Sanggar
    addCollection('Utama', [sanggar!['foto_url']]);

    // 2. Foto Grup Tari
    addCollection('Grup Tari', [sanggar!['foto_grup_url']]);

    // 3. Foto Ketua Sanggar
    addCollection('Ketua Sanggar', [sanggar!['foto_ketua_url']]);

    // 4. Foto Galeri Beranda
    final berandaUrls = <String>[];
    for (final item in foto) {
      final jenis = item['jenis_foto']?.toString().trim().toLowerCase() ?? '';
      if (jenis == 'beranda' || jenis.isEmpty) {
        berandaUrls.add(item['foto_url']);
      }
    }
    addCollection('Aktivitas', berandaUrls);

    // 5. Foto Tarian
    for (final item in karya) {
      final karyaId = item['id']?.toString().trim() ?? '';
      if (karyaId.isEmpty) continue;
      final nama = localizedDataValue(
        context,
        item,
        idKeys: const ['nama_karya', 'nama_tari', 'nama'],
        enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
        fallback: 'Tari',
      ).toString().trim();

      final urls = <String>[];
      urls.addAll(fotoTarian[karyaId] ?? const <String>[]);
      final cover = item['foto_url']?.toString().trim() ?? '';
      if (cover.isNotEmpty && urls.isEmpty) {
        urls.add(cover);
      }
      addCollection(nama.isEmpty ? 'Tari' : nama, urls);
    }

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

  // ============================================================
  // HELPERS
  // ============================================================

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  String _formatPriceDisplay() {
    if (minHargaPaket != null && maxHargaPaket != null) {
      if (minHargaPaket == maxHargaPaket) {
        return formatRupiah(minHargaPaket!);
      }
      return '${formatRupiah(minHargaPaket!)} - ${formatRupiah(maxHargaPaket!)}';
    }
    if (hargaSatuTarian != null) {
      return 'Mulai dari ${formatRupiah(hargaSatuTarian!)}';
    }
    return 'Harga Menyesuaikan Paket';
  }

  Future<void> _bukaPaketTari(
    Map<String, dynamic>? item, {
    bool langsungPesan = false,
  }) async {
    if (!await pastikanLogin(
      context,
      alasan: 'Masuk dulu untuk memesan paket tarian.',
    )) {
      return;
    }
    if (!mounted) return;
    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: 'Sanggar',
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PilihPaketScreen(
          sanggarId: sanggar!['id'].toString(),
          namaSanggar: namaSanggar,
          preselectedTarianId: item?['id']?.toString(),
          langsungPesan: langsungPesan,
        ),
      ),
    );
  }

  bool _membukaChat = false;

  /// Buka ruang chat dengan pengelola sanggar ini (login diperlukan).
  Future<void> _bukaChat() async {
    if (_membukaChat || sanggar == null) return;
    if (!await pastikanLogin(
      context,
      alasan: 'Masuk dulu untuk chat dengan sanggar.',
    )) {
      return;
    }
    if (!mounted) return;

    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: 'Sanggar',
    );

    setState(() => _membukaChat = true);
    try {
      final mulai = await ChatService.mulaiChatSanggar(
        sanggar!['id'].toString(),
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            percakapanId: mulai.percakapanId,
            peran: PeranChat.pelanggan,
            judul: namaSanggar,
            fotoUrl: sanggar!['foto_url']?.toString(),
            adaPengelola: mulai.adaPengelola,
          ),
        ),
      );
    } on PostgrestException catch (e) {
      debugPrint('[Chat] mulai_chat_sanggar gagal: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Chat belum dapat dibuka: ${e.message}')),
        );
      }
    } catch (e) {
      debugPrint('[Chat] mulai_chat_sanggar gagal: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chat belum dapat dibuka. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _membukaChat = false);
    }
  }

  void _hubungiWhatsApp({String? topik}) async {
    if (!await pastikanLogin(
      context,
      alasan: 'Masuk dulu untuk menghubungi sanggar.',
    )) {
      return;
    }
    if (!mounted) return;
    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: 'Sanggar',
    );

    final namaPic =
        sanggar!['nama_pic']?.toString() ??
        localizedDataValue(
          context,
          sanggar!,
          idKeys: const ['ketua_sanggar'],
          enKeys: const ['ketua_sanggar_en'],
          fallback: '',
        );

    final nomor = WhatsAppHelper.firstAvailable([
      sanggar!['nomor_pic'],
      sanggar!['whatsapp_url'],
      sanggar!['whatsapp'],
      sanggar!['no_telepon'],
      sanggar!['telepon'],
    ]);

    if (nomor == null || nomor.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Nomor WhatsApp sanggar belum tersedia.',
              'Studio WhatsApp number is not available yet.',
            ),
          ),
        ),
      );
      return;
    }

    final greeting = namaPic.isNotEmpty ? 'Halo $namaPic' : 'Halo Admin';
    final success = await WhatsAppHelper.open(
      nomor: nomor,
      pesan:
          '$greeting, saya melihat sanggar $namaSanggar di Katalog Kebudayaan DisBud. ${topik ?? 'Saya tertarik untuk berkonsultasi mengenai pertunjukan tari & layanan sanggar.'}',
    );

    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Tidak dapat membuka aplikasi WhatsApp.',
              'Unable to open WhatsApp.',
            ),
          ),
        ),
      );
    }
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
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator(color: _primary)),
      );
    }

    if (sanggar == null) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          title: Text(
            l10n.translate('studioDetailTitle'),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
        ),
        body: const Center(child: Text('Data sanggar tidak ditemukan')),
      );
    }

    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'nama_sanggar_english', 'english_name'],
      fallback: 'Sanggar',
    );

    final tagline = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['tagline'],
      enKeys: const ['tagline_en', 'tagline_english', 'tagline_inggris'],
      fallback: '',
    );

    final deskripsi = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['deskripsi'],
      enKeys: const [
        'deskripsi_en',
        'deskripsi_english',
        'description_en',
        'deskripsi_inggris',
      ],
      fallback: '',
    );

    String alamatSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['alamat_sanggar', 'alamat'],
      enKeys: const [
        'alamat_sanggar_en',
        'alamat_sanggar_english',
        'address_en',
      ],
      fallback: '',
    );

    if (alamatSanggar.trim().isEmpty) {
      alamatSanggar = localizedDataValue(
        context,
        sanggar!,
        idKeys: const ['alamat_sanggar', 'alamat'],
        enKeys: const ['alamat_sanggar', 'alamat'],
        fallback: 'Kota Depok, Jawa Barat',
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _textDark),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          namaSanggar,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _textDark,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: const [CartIconButton(), SizedBox(width: 4)],
      ),
      body: RefreshIndicator(
        color: _primary,
        onRefresh: loadData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Hero Image Carousel (Tokopedia Edge-to-Edge with 1/N badge) ──
              _buildTokopediaHeroCarousel(),

              // ── 2. PDP Main Pricing & Product Title (Tokopedia Style) ──
              _buildMainPriceAndTitle(namaSanggar, tagline, alamatSanggar),

              // Spacer
              _dividerSpacer(),

              // ── 3. Official Store Merchant Card ──
              _buildMerchantCard(namaSanggar, alamatSanggar),

              // Spacer
              _dividerSpacer(),

              // ── 5. Katalog Tarian Unggulan (Tokopedia Catalog Cards) ──
              _buildKatalogTarian(namaSanggar),

              // Spacer
              _dividerSpacer(),

              // ── 6. Kursus & Latihan Tari (Grid Etalase Paket Kursus) ──
              _buildKursusTariSection(),

              // Spacer
              _dividerSpacer(),

              // ── 7. Fasilitas & Layanan ──
              _buildLayananSection(),

              // Spacer
              _dividerSpacer(),

              // ── 8. Ulasan Pembeli (Tokopedia Review Breakdown) ──
              _buildReviewsSection(),

              // Spacer
              _dividerSpacer(),

              // ── 9. Tentang Sanggar & Prestasi ──
              _buildTentangSanggarSection(deskripsi),

              if (prestasi.isNotEmpty) ...[
                _dividerSpacer(),
                _buildPrestasiSection(),
              ],

              // Spacer
              _dividerSpacer(),

              // ── Lokasi Sanggar & Petunjuk Arah Google Maps ──
              _buildLokasiSection(namaSanggar, alamatSanggar),

              // Spacer
              _dividerSpacer(),

              // ── 10. Kontak & Media Sosial ──
              _buildKontakSection(namaSanggar, alamatSanggar),

              // Bottom padding so content is not obscured by sticky bottom bar
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),

      // ── 11. Tokopedia Sticky Bottom Action Bar ──
      bottomNavigationBar: _buildTokopediaBottomBar(namaSanggar),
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
              Icons.theater_comedy_outlined,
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
                        _showFullGallery(photos, 'Galeri Sanggar', index),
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

            // Tokopedia Floating Page Indicator Pill: "1/6"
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
                  'Galeri Sanggar',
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
                    // Find first photo index in photos list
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
                          ? _primary.withValues(alpha: 0.12)
                          : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? _primary : Colors.transparent,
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

  Widget _buildMainPriceAndTitle(String nama, String tagline, String alamat) {
    final grade = sanggar!['grade']?.toString();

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
          ),
          const SizedBox(height: 8),

          // Studio Name
          Text(
            nama,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: _textDark,
              height: 1.3,
            ),
          ),

          // Tagline
          if (tagline.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              tagline,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFFD9530F),
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Rating, Review, Grade & Location Badge Row (Tokopedia Social Proof)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              // Rating
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    color: Color(0xFFFFB800),
                    size: 18,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    ratingCount > 0 ? ratingAverage.toStringAsFixed(1) : '5.0',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: _textDark,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '($ratingCount ulasan)',
                    style: const TextStyle(fontSize: 12, color: _textMuted),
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
                  color: _primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified, size: 13, color: _primary),
                    SizedBox(width: 3),
                    Text(
                      'Mitra Resmi DisBud',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _primary,
                      ),
                    ),
                  ],
                ),
              ),

              if (grade != null && grade.isNotEmpty && grade != '-') ...[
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
                    'Grade $grade',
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
          const SizedBox(height: 10),

          // Location Row (Clickable to Direct Maps)
          InkWell(
            onTap: () => MapsLauncherHelper.openMapByQuery(
              context: context,
              query: alamat,
              label: nama,
              latitude: (sanggar!['latitude'] as num?)?.toDouble(),
              longitude: (sanggar!['longitude'] as num?)?.toDouble(),
            ),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: _primary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      alamat,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _textDark,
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
                      color: _primary,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: _primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 3. OFFICIAL MERCHANT CARD (Tokopedia Store Badge)
  // ============================================================

  Widget _buildMerchantCard(String nama, String alamat) {
    final logoUrl = sanggar!['logo_url']?.toString().trim() ?? '';
    final namaPic =
        sanggar!['nama_pic']?.toString() ??
        localizedDataValue(
          context,
          sanggar!,
          idKeys: const ['ketua_sanggar'],
          enKeys: const ['ketua_sanggar_en'],
          fallback: '',
        );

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
                    child: logoUrl.isNotEmpty
                        ? Image.network(
                            logoUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.theater_comedy,
                              color: _primary,
                            ),
                          )
                        : const Icon(Icons.theater_comedy, color: _primary),
                  ),
                ),
                const Positioned(
                  bottom: -2,
                  right: -2,
                  child: Icon(Icons.check_circle, size: 16, color: _primary),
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
                      color: _textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    namaPic.isNotEmpty ? 'Ketua: $namaPic' : 'Kota Depok',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                  const SizedBox(height: 2),
                  const Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 12, color: _primary),
                      SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          'Terverifikasi & Aktif',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // Chat langsung dengan pengelola sanggar (in-app)
            OutlinedButton.icon(
              onPressed: _bukaChat,
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 14),
              label: const Text('Chat'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _primary,
                side: const BorderSide(color: _primary, width: 1),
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
  // 5. KATALOG TARIAN UNGGULAN (Tokopedia Product Cards)
  // ============================================================

  Widget _buildKatalogTarian(String namaSanggar) {
    if (karya.isEmpty) {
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
                  'Belum ada tarian unggulan yang ditambahkan.',
                  style: TextStyle(color: _textMuted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tampil = showAllKarya
        ? karya
        : karya.take(_listPreviewCount).toList();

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
                    'Karya & Tarian Unggulan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${karya.length} karya tari siap dipesan',
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ),
              if (karya.length > _listPreviewCount)
                InkWell(
                  onTap: () => setState(() => showAllKarya = !showAllKarya),
                  child: Text(
                    showAllKarya
                        ? 'Sembunyikan'
                        : 'Lihat Semua (${karya.length})',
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

          // Tokopedia 2-Column Product Grid (Responsive for all screen sizes)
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
                  final nama = localizedDataValue(
                    context,
                    item,
                    idKeys: const ['nama_karya', 'nama_tari', 'nama'],
                    enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
                    fallback: 'Tari Tradisional',
                  );

                  final deskripsi = localizedDataValue(
                    context,
                    item,
                    idKeys: const ['deskripsi'],
                    enKeys: const ['deskripsi_en', 'description_en'],
                    fallback: '',
                  );

                  final fotoUrl = item['foto_url']?.toString();
                  final harga = hargaSatuTarian;

                  return InkWell(
                    onTap: () => _lihatDetailTarian(item),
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
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Dance Title
                                  Text(
                                    nama.toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _textDark,
                                      height: 1.25,
                                    ),
                                  ),

                                  // Description snippet
                                  if (deskripsi.trim().isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      deskripsi,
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
                                    harga != null
                                        ? formatRupiah(harga)
                                        : 'Sesuai Paket',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: _primaryDark,
                                    ),
                                  ),
                                  const SizedBox(height: 6),

                                  // Order Buttons (Tokopedia "Detail" & "Pesan")
                                  Row(
                                    children: [
                                      Expanded(
                                        child: SizedBox(
                                          height: 30,
                                          child: OutlinedButton(
                                            onPressed: () =>
                                                _lihatDetailTarian(item),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: _primary,
                                              side: const BorderSide(
                                                color: _primary,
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
                                            onPressed: () => _bukaPaketTari(
                                              item,
                                              langsungPesan: true,
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: _primary,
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
      child: Icon(Icons.theater_comedy, color: Color(0xFFD1D5DB), size: 36),
    );
  }

  // ============================================================
  // 6. KURSUS & LATIHAN TARI (Grid Etalase Paket Kursus)
  // ============================================================

  Widget _buildKursusTariSection() {
    return Container(
      key: _kursusSectionKey,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kursus & Latihan Tari',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _textDark,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Paket belajar tari rutin bersama pelatih profesional',
                      style: TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Kelas Rutin',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tokopedia 2-Column Product Grid (sama dengan Karya & Tarian Unggulan)
          Builder(
            builder: (context) {
              final screenWidth = MediaQuery.sizeOf(context).width;
              final childAspectRatio = screenWidth >= 600
                  ? 0.70
                  : (screenWidth <= 360 ? 0.52 : 0.56);

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: paketKursus.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: screenWidth >= 600 ? 3 : 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: childAspectRatio,
                ),
                itemBuilder: (context, index) =>
                    _buildKursusCard(paketKursus[index]),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildKursusCard(Map<String, dynamic> p) {
    final durasi = p['durasi_bulan'] ?? 1;
    final pertemuan = p['jumlah_pertemuan'] ?? (durasi * 8);
    final harga = (p['harga'] as num?)?.toDouble() ?? 0;
    final namaPaket = p['nama_paket']?.toString() ?? 'Paket $durasi Bulan';
    final deskripsi =
        (p['deskripsi'] ?? p['keterangan'])?.toString().trim() ?? '';
    final jadwal = KursusSanggar.fromMap(p).jadwal;
    final fotoUrl = p['foto_url']?.toString();

    return InkWell(
      onTap: () => _lihatDetailKursus(p),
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
            // Course Image / Placeholder with duration badge
            AspectRatio(
              aspectRatio: 1.25,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  fotoUrl != null && fotoUrl.trim().isNotEmpty
                      ? Image.network(
                          fotoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _kursusPlaceholder(),
                        )
                      : _kursusPlaceholder(),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '$durasi Bulan',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _primaryDark,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Course Details
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      namaPaket,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _textDark,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      jadwal ??
                          (deskripsi.isNotEmpty
                              ? deskripsi
                              : '$pertemuan Pertemuan • Bimbingan Intensif'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: _textMuted,
                        height: 1.2,
                      ),
                    ),
                    const Spacer(),

                    // Price
                    Text(
                      formatRupiah(harga),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _primaryDark,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Action Buttons ("Detail" & "Daftar")
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 30,
                            child: OutlinedButton(
                              onPressed: () => _lihatDetailKursus(p),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _primary,
                                side: const BorderSide(color: _primary),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                visualDensity: VisualDensity.compact,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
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
                                  _daftarKursus(namaPaket, pertemuan),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                visualDensity: VisualDensity.compact,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Daftar',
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
  }

  Widget _kursusPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _primary.withValues(alpha: 0.18),
            _primary.withValues(alpha: 0.06),
          ],
        ),
      ),
      child: const Center(
        child: Icon(Icons.school_outlined, color: _primary, size: 36),
      ),
    );
  }

  void _daftarKursus(String namaPaket, Object pertemuan) {
    _hubungiWhatsApp(
      topik:
          'Saya tertarik mendaftar Kursus Tari $namaPaket ($pertemuan Pertemuan). Mohon informasi jadwal dan pendaftarannya.',
    );
  }

  // ============================================================
  // 7. FASILITAS & LAYANAN
  // ============================================================

  Widget _buildLayananSection() {
    final layanan = localizedDataList(
      context,
      sanggar!,
      idKeys: const ['layanan'],
      enKeys: const ['layanan_en', 'services_en', 'layanan_english'],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Layanan & Fasilitas Sanggar',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 10),
          if (layanan.isNotEmpty)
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
                    color: _primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _primary.withValues(alpha: 0.25),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check, size: 14, color: _primary),
                      const SizedBox(width: 6),
                      Text(
                        item.toString(),
                        style: const TextStyle(
                          color: _textDark,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            )
          else
            const Text(
              'Layanan belum dicantumkan.',
              style: TextStyle(fontSize: 12, color: _textMuted),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // 8. ULASAN PEMBELI (Tokopedia Review Breakdown)
  // ============================================================

  Widget _buildReviewsSection() {
    final visibleReviews = showAllReviews ? reviews : reviews.take(3).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Ulasan Pembeli',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
              if (reviews.isNotEmpty)
                Text(
                  '${reviews.length} ulasan',
                  style: const TextStyle(fontSize: 12.5, color: _textMuted),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Rating summary box (Tokopedia Score Card)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor, width: 0.8),
            ),
            child: Row(
              children: [
                Text(
                  ratingAverage > 0 ? ratingAverage.toStringAsFixed(1) : '5.0',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: _textDark,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _stars(ratingAverage > 0 ? ratingAverage : 5.0),
                    const SizedBox(height: 3),
                    Text(
                      ratingCount > 0
                          ? '$ratingCount pembeli puas dengan layanan'
                          : 'Sanggar resmi siap melayani pemesanan Anda',
                      style: const TextStyle(fontSize: 11.5, color: _textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Review Cards
          if (reviews.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: const Text(
                'Belum ada ulasan pembeli untuk sanggar ini. Jadilah yang pertama memesan!',
                style: TextStyle(color: _textMuted, fontSize: 12.5),
              ),
            )
          else ...[
            ...visibleReviews.map(_reviewCard),
            if (reviews.length > visibleReviews.length)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => showAllReviews = true),
                  child: const Text(
                    'Lihat Semua Ulasan',
                    style: TextStyle(
                      color: _primaryDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _reviewCard(Map<String, dynamic> review) {
    final rating = (review['rating'] as num?)?.toDouble() ?? 5.0;
    final text = review['ulasan']?.toString().trim() ?? '';
    final photoUrl = review['foto_url']?.toString();
    final date = review['created_at']?.toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _borderColor, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: _primary.withValues(alpha: 0.12),
                child: const Icon(Icons.person, size: 16, color: _primary),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pembeli Terverifikasi',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _textDark,
                      ),
                    ),
                  ],
                ),
              ),
              if (date != null && date.isNotEmpty)
                Text(
                  date.length > 10 ? date.substring(0, 10) : date,
                  style: const TextStyle(fontSize: 11, color: _textMuted),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _stars(rating),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: _textDark,
              ),
            ),
          ],
          if (photoUrl != null && photoUrl.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                photoUrl,
                height: 60,
                width: 60,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stars(double rating) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        return Icon(
          index < rating.round()
              ? Icons.star_rounded
              : Icons.star_border_rounded,
          color: const Color(0xFFFFB800),
          size: 15,
        );
      }),
    );
  }

  // ============================================================
  // 9. TENTANG SANGGAR & PRESTASI
  // ============================================================

  Widget _buildTentangSanggarSection(String deskripsi) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tentang Sanggar',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 8),
          ExpandableReadMoreText(
            text: deskripsi.isEmpty
                ? 'Sanggar seni dan tari tradisional terverifikasi resmi oleh Dinas Kebudayaan Kota Depok.'
                : deskripsi,
            trimLines: 4,
            linkColor: _primaryDark,
          ),
        ],
      ),
    );
  }

  Widget _buildPrestasiSection() {
    final tampil = showAllPrestasi
        ? prestasi
        : prestasi.take(_listPreviewCount).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Prestasi & Penghargaan',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
              if (prestasi.length > _listPreviewCount)
                InkWell(
                  onTap: () =>
                      setState(() => showAllPrestasi = !showAllPrestasi),
                  child: Text(
                    showAllPrestasi
                        ? 'Tutup'
                        : 'Lihat Semua (${prestasi.length})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _primaryDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Satu kartu tipis berisi daftar bertitik aksen, dipisah garis
          // rambut, alih-alih kartu bertrofi per baris.
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor, width: 0.6),
            ),
            child: Column(
              children: [
                for (final (i, p) in tampil.indexed) ...[
                  if (i > 0)
                    const Divider(
                      height: 0.6,
                      thickness: 0.6,
                      indent: 30,
                      color: _borderColor,
                    ),
                  _prestasiRow(p),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _prestasiRow(Map<String, dynamic> p) {
    final nama = localizedDataValue(
      context,
      p,
      idKeys: const ['judul', 'nama_prestasi', 'prestasi', 'nama'],
      enKeys: const ['judul_en', 'nama_prestasi_en', 'prestasi_en', 'nama_en'],
      fallback: 'Penghargaan Sanggar',
    );
    final tahun = p['tahun']?.toString().trim() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 6, right: 12),
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.8),
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              nama,
              style: const TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: _textDark,
              ),
            ),
          ),
          if (tahun.isNotEmpty) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: _bgGrey,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                tahun,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _textMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // LOKASI SANGGAR
  // ============================================================
  //
  // Tanpa kartu: judul, alamat dengan ikon pin, lalu tautan teks ke
  // Google Maps (dan salin alamat).

  Widget _buildLokasiSection(String namaSanggar, String alamatSanggar) {
    final alamat = alamatSanggar.trim().isEmpty
        ? 'Kota Depok, Jawa Barat'
        : alamatSanggar.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Lokasi Sanggar', 'Studio Location'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: _primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      namaSanggar,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alamat,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: _textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Padding(
            // Sejajar dengan teks alamat (lebar ikon pin + jarak).
            padding: const EdgeInsets.only(left: 26),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => MapsLauncherHelper.openMapByQuery(
                    context: context,
                    query: alamat,
                    label: namaSanggar,
                    latitude: (sanggar!['latitude'] as num?)?.toDouble(),
                    longitude: (sanggar!['longitude'] as num?)?.toDouble(),
                  ),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                  label: Text(
                    t(context, 'Lihat di Google Maps', 'View on Google Maps'),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: _primaryDark,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                TextButton(
                  onPressed: () => MapsLauncherHelper.copyAddress(
                    context: context,
                    address: alamat,
                    title: namaSanggar,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: _textMuted,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(t(context, 'Salin alamat', 'Copy address')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 10. KONTAK SECTION
  // ============================================================

  Widget _buildKontakSection(String namaSanggar, String alamatSanggar) {
    final instagram = sanggar!['instagram_url']?.toString() ?? '';
    final youtube = sanggar!['youtube_url']?.toString() ?? '';
    final website = sanggar!['website_url']?.toString() ?? '';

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
              color: _textDark,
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
                _contactTile(
                  Icons.chat_bubble_outline_rounded,
                  'WhatsApp',
                  'Chat langsung dengan pengurus sanggar',
                  onTap: _hubungiWhatsApp,
                  isAction: true,
                ),
                const Divider(height: 16),
                _contactTile(
                  Icons.location_on_outlined,
                  'Google Maps',
                  'Buka peta & petunjuk arah langsung',
                  onTap: () => MapsLauncherHelper.openMapByQuery(
                    context: context,
                    query: alamatSanggar,
                    label: namaSanggar,
                    latitude: (sanggar!['latitude'] as num?)?.toDouble(),
                    longitude: (sanggar!['longitude'] as num?)?.toDouble(),
                  ),
                  isAction: true,
                ),
                if (instagram.isNotEmpty) ...[
                  const Divider(height: 16),
                  _contactTile(
                    Icons.camera_alt_outlined,
                    'Instagram',
                    instagram,
                  ),
                ],
                if (youtube.isNotEmpty) ...[
                  const Divider(height: 16),
                  _contactTile(Icons.play_circle_outline, 'YouTube', youtube),
                ],
                if (website.isNotEmpty) ...[
                  const Divider(height: 16),
                  _contactTile(
                    Icons.language_outlined,
                    'Website Resmi',
                    website,
                  ),
                ],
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
          Icon(icon, size: 20, color: _primary),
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
                    color: _textDark,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isAction ? _primary : _textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (isAction)
            const Icon(Icons.arrow_forward_ios, size: 12, color: _primary),
        ],
      ),
    );
  }

  // ============================================================
  // 11. TOKOPEDIA STICKY BOTTOM ACTION BAR
  // ============================================================

  void _gulirKeKursus() {
    final sectionContext = _kursusSectionKey.currentContext;
    if (sectionContext == null) return;

    Scrollable.ensureVisible(
      sectionContext,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
      alignment: 0.02,
    );
  }

  Widget _buildTokopediaBottomBar(String namaSanggar) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: Color(0xFFE5E7EB), width: 0.8),
        ),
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
              // 1. Chat dengan sanggar (in-app): ikon polos beraksen
              // oranye, tanpa bingkai.
              IconButton(
                tooltip: 'Chat dengan sanggar',
                onPressed: _bukaChat,
                style: IconButton.styleFrom(
                  foregroundColor: _primary,
                  highlightColor: _primary.withValues(alpha: 0.1),
                  minimumSize: const Size(44, 44),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 24),
              ),
              const SizedBox(width: 4),

              // 2. Daftar Kursus Button (Secondary) -> gulir ke section kursus
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: _gulirKeKursus,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primaryDark,
                      side: const BorderSide(color: _primary, width: 1.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Daftar Kursus',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // 3. Pesan Tarian Button (Primary Tokopedia Luxury CTA)
              Expanded(
                flex: 6,
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () => _bukaPaketTari(null),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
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
                        'Pesan Tarian',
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

  // ============================================================
  // DETAIL ETALASE TARIAN (Bottom Sheet)
  // ============================================================

  void _lihatDetailTarian(Map<String, dynamic> item) {
    final nama = localizedDataValue(
      context,
      item,
      idKeys: const ['nama_karya', 'nama_tari', 'nama'],
      enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
      fallback: 'Tari Tradisional',
    ).toString();

    final deskripsi = localizedDataValue(
      context,
      item,
      idKeys: const ['deskripsi'],
      enKeys: const ['deskripsi_en', 'description_en'],
      fallback: '',
    ).toString().trim();

    final karyaId = item['id']?.toString().trim() ?? '';
    final List<String> tarianPhotos = [];

    // Kumpulkan foto-foto tarian
    if (karyaId.isNotEmpty && fotoTarian[karyaId] != null) {
      tarianPhotos.addAll(fotoTarian[karyaId]!);
    }
    final cover = item['foto_url']?.toString().trim() ?? '';
    if (cover.isNotEmpty && !tarianPhotos.contains(cover)) {
      tarianPhotos.insert(0, cover);
    }

    final isUnggulan = item['is_unggulan'] == true;
    final harga = hargaSatuTarian;
    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'nama_sanggar_english', 'english_name'],
      fallback: 'Sanggar',
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final pageController = PageController();
        int currentPhotoIdx = 0;

        return StatefulBuilder(
          builder: (context, setSheetState) {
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
                            // Galeri Foto Tarian Slider
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Stack(
                                children: [
                                  SizedBox(
                                    width: double.infinity,
                                    height: 220,
                                    child: tarianPhotos.isNotEmpty
                                        ? PageView.builder(
                                            controller: pageController,
                                            itemCount: tarianPhotos.length,
                                            onPageChanged: (idx) {
                                              setSheetState(
                                                () => currentPhotoIdx = idx,
                                              );
                                            },
                                            itemBuilder: (context, idx) {
                                              final url = tarianPhotos[idx];
                                              return GestureDetector(
                                                onTap: () => _showFullGallery(
                                                  tarianPhotos,
                                                  nama,
                                                  idx,
                                                ),
                                                child: Image.network(
                                                  url,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) =>
                                                      _karyaPlaceholder(),
                                                ),
                                              );
                                            },
                                          )
                                        : _karyaPlaceholder(),
                                  ),
                                  if (tarianPhotos.length > 1)
                                    Positioned(
                                      bottom: 10,
                                      right: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.65,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          '${currentPhotoIdx + 1}/${tarianPhotos.length}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Badges (Nama Sanggar & Tarian Unggulan)
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    namaSanggar,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: _primaryDark,
                                    ),
                                  ),
                                ),
                                if (isUnggulan) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.star_rounded,
                                          size: 13,
                                          color: Color(0xFFD97706),
                                        ),
                                        SizedBox(width: 3),
                                        Text(
                                          'Tarian Unggulan',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFFB45309),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Judul Tarian
                            Text(
                              nama,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: _textDark,
                              ),
                            ),
                            const SizedBox(height: 8),

                            // Harga Patokan / Sesuai Paket
                            Text(
                              harga != null
                                  ? formatRupiah(harga)
                                  : 'Sesuai Paket Sanggar',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: _primaryDark,
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Deskripsi / Sinopsis Tarian dengan ExpandableReadMoreText
                            const Text(
                              'Sinopsis & Deskripsi Tarian',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _textDark,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ExpandableReadMoreText(
                              text: deskripsi.isNotEmpty
                                  ? deskripsi
                                  : 'Tarian tradisional khas dipersembahkan oleh $namaSanggar dengan koreografi autentik dan busana adat lengkap.',
                              trimLines: 4,
                              linkColor: _primaryDark,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _textDark,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Sanggar Info Card
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF9FAFB),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _borderColor,
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.verified_rounded,
                                    size: 20,
                                    color: _primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Dikelola langsung oleh $namaSanggar',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: _textDark,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        const Text(
                                          'Harga terkunci & dijamin resmi oleh DisBud Depok',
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

                            // Action Buttons
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () {
                                      Navigator.pop(context);
                                      _bukaPaketTari(
                                        item,
                                        langsungPesan: false,
                                      );
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _primaryDark,
                                      side: const BorderSide(
                                        color: _primary,
                                        width: 1.2,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                    ),
                                    child: const Text(
                                      '+ Keranjang',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 2,
                                  child: ElevatedButton(
                                    onPressed: () {
                                      Navigator.pop(context);
                                      _bukaPaketTari(item, langsungPesan: true);
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _primary,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                    ),
                                    child: const Text(
                                      'Beli Langsung',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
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
    );
  }

  // ============================================================
  // DETAIL PAKET KURSUS (Bottom Sheet)
  // ============================================================

  void _lihatDetailKursus(Map<String, dynamic> paket) {
    final durasi = paket['durasi_bulan'] ?? 1;
    final pertemuan = paket['jumlah_pertemuan'] ?? (durasi * 8);
    final harga = (paket['harga'] as num?)?.toDouble() ?? 0;
    final namaPaket = paket['nama_paket']?.toString() ?? 'Paket $durasi Bulan';
    final keterangan =
        (paket['deskripsi'] ?? paket['keterangan'])?.toString().trim() ?? '';
    final kelas = KursusSanggar.fromMap(paket);
    final jadwal = kelas.jadwal;
    final pelatih = kelas.pelatih;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '$durasi Bulan',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _primaryDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$pertemuan Pertemuan',
                      style: const TextStyle(
                        fontSize: 12,
                        color: _textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  namaPaket,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  formatRupiah(harga),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: _primaryDark,
                  ),
                ),
                const SizedBox(height: 12),
                if (keterangan.isNotEmpty) ...[
                  ExpandableReadMoreText(
                    text: keterangan,
                    trimLines: 3,
                    linkColor: _primaryDark,
                  ),
                  const SizedBox(height: 12),
                ],
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _borderColor, width: 0.8),
                  ),
                  child: Column(
                    children: [
                      _detailPaketRow(
                        Icons.event_repeat_outlined,
                        '$pertemuan kali pertemuan selama $durasi bulan',
                      ),
                      const SizedBox(height: 6),
                      _detailPaketRow(
                        Icons.person_outline,
                        pelatih != null
                            ? 'Pelatih: $pelatih'
                            : 'Bimbingan intensif bersama pelatih tari profesional',
                      ),
                      const SizedBox(height: 6),
                      _detailPaketRow(
                        Icons.calendar_month_outlined,
                        jadwal != null
                            ? 'Latihan $jadwal'
                            : 'Jadwal latihan dikonfirmasi langsung dengan sanggar',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _daftarKursus(namaPaket, pertemuan);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Daftar Kursus Ini',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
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

  Widget _detailPaketRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: _primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              color: _textDark,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // UTILITIES & READ MORE
  // ============================================================

  Widget _dividerSpacer() {
    return Container(height: 8, color: _bgGrey);
  }
}
