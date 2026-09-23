import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/app_localizations.dart';
import 'kalender_sanggar_screen.dart';
import 'pilih_paket_screen.dart';
import '../widgets/cart_icon_button.dart';
import '../utils/localized_data.dart';
import '../services/whatsapp_helper.dart';

class DetailSanggarScreen extends StatefulWidget {
  final String sanggarId;

  const DetailSanggarScreen({super.key, required this.sanggarId});

  @override
  State<DetailSanggarScreen> createState() => _DetailSanggarScreenState();
}

class _DetailSanggarScreenState extends State<DetailSanggarScreen> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;

  Map<String, dynamic>? sanggar;

  List<Map<String, dynamic>> karya = [];
  List<Map<String, dynamic>> prestasi = [];
  List<Map<String, dynamic>> foto = [];
  List<Map<String, dynamic>> reviews = [];
  double ratingAverage = 0;
  int ratingCount = 0;
  bool showAllReviews = false;
  bool showAllKarya = false;
  bool showAllPrestasi = false;

  final PageController _fotoController = PageController();
  int _fotoIndex = 0;

  static const int _listPreviewCount = 4;

  // Harga paket 1 Tarian -- ditampilkan di tiap kartu tarian
  // unggulan supaya harga langsung kelihatan sebelum pelanggan
  // menekannya.
  double? hargaSatuTarian;

  @override
  void initState() {
    super.initState();
    loadData();
  }

  // ============================================================
  // LOAD DATA
  // ============================================================

  Future<void> loadData() async {
    try {
      // --------------------------------------------------------
      // DATA SANGGAR
      // --------------------------------------------------------

      final sanggarData = await supabase
          .from('sanggar')
          .select()
          .eq('id', widget.sanggarId)
          .single();

      // --------------------------------------------------------
      // TARI / KARYA UNGGULAN
      // --------------------------------------------------------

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

      // --------------------------------------------------------
      // PRESTASI
      // --------------------------------------------------------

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

      // --------------------------------------------------------
      // GALERI
      // --------------------------------------------------------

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

      final ratings = <double>[];
      final reviewData = <Map<String, dynamic>>[];
      for (final table in ['ulasan_booking', 'ulasan_pesanan']) {
        try {
          final reviews = await supabase
              .from(table)
              .select()
              .eq('sanggar_id', widget.sanggarId);
          final rows = List<Map<String, dynamic>>.from(reviews);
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

      // --------------------------------------------------------
      // HARGA PAKET 1 TARIAN (ditampilkan di kartu tarian unggulan)
      // --------------------------------------------------------

      double? hargaSatu;

      try {
        final result = await supabase
            .from('paket_sanggar')
            .select('harga')
            .eq('sanggar_id', widget.sanggarId)
            .eq('jumlah_tarian', 1)
            .eq('is_aktif', true)
            .maybeSingle();

        if (result != null) {
          hargaSatu = (result['harga'] as num).toDouble();
        }
      } catch (e) {
        debugPrint('Harga paket 1 tarian tidak tersedia: $e');
      }

      if (!mounted) return;

      setState(() {
        sanggar = Map<String, dynamic>.from(sanggarData);

        karya = karyaData;
        prestasi = prestasiData;
        foto = fotoData;
        reviews = reviewData;
        ratingAverage = averageRating;
        ratingCount = totalRatings;
        hargaSatuTarian = hargaSatu;

        isLoading = false;
      });
    } catch (e) {
      debugPrint('Gagal mengambil data sanggar: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
      });
    }
  }

  // ============================================================
  // FOTO BERDASARKAN JENIS
  // ============================================================
  @override
  void dispose() {
    _fotoController.dispose();
    super.dispose();
  }

  String? getFoto(String jenis) {
    final data = foto.where((item) => item['jenis_foto']?.toString() == jenis);

    if (data.isEmpty) {
      return null;
    }

    final url = data.first['foto_url']?.toString();

    if (url == null || url.trim().isEmpty) {
      return null;
    }

    return url;
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFFAF7F2),
        body: Center(child: CircularProgressIndicator(color: Colors.orange)),
      );
    }

    if (sanggar == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFFAF7F2),
        appBar: AppBar(
          backgroundColor: const Color(0xFFFAF7F2),
          elevation: 0,
          title: Text(
            l10n.translate('studioDetailTitle'),
            style: TextStyle(fontWeight: FontWeight.bold),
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

    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),

      appBar: AppBar(
        backgroundColor: const Color(0xFFFAF7F2),
        elevation: 0,
        title: Text(
          l10n.translate('studioDetailTitle'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [const CartIconButton(), const SizedBox(width: 4)],
      ),

      body: RefreshIndicator(
        color: Colors.orange,
        onRefresh: loadData,

        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              // ==================================================
              // FOTO UTAMA
              // ==================================================
              _buildFotoUtama(),

              // ==================================================
              // IDENTITAS SANGGAR
              // ==================================================
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if ((sanggar!['logo_url']?.toString().trim() ?? '')
                            .isNotEmpty) ...[
                          GestureDetector(
                            onTap: () => _showFullImage(
                              sanggar!['logo_url'].toString(),
                              'Logo $namaSanggar',
                            ),
                            child: ClipOval(
                              child: SizedBox(
                                width: 58,
                                height: 58,
                                child: Image.network(
                                  sanggar!['logo_url'].toString(),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: const Color(0xFFF4E8DA),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.image_outlined,
                                      size: 24,
                                      color: Colors.orange,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                namaSanggar,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (tagline.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Text(
                                  tagline,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    color: Colors.deepOrange,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        _gradeBadge(sanggar!['grade']),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _ratingSummary(),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: Colors.black54,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Jakarta, Indonesia',
                            style: TextStyle(
                              color: Colors.grey.shade700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ==================================================
              // CEK JADWAL
              // ==================================================
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),

                child: SizedBox(
                  width: double.infinity,

                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => KalenderSanggarScreen(
                            sanggarId: sanggar!['id'].toString(),

                            namaSanggar: namaSanggar,
                          ),
                        ),
                      );
                    },

                    label: Text(l10n.translate('checkScheduleRent')),

                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE87519),
                      foregroundColor: Colors.white,

                      padding: const EdgeInsets.symmetric(vertical: 15),

                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // ==================================================
              // PESAN PAKET TARIAN (1/2/3 tarian, harga tetap)
              // ==================================================
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PilihPaketScreen(
                                sanggarId: sanggar!['id'].toString(),
                                namaSanggar: namaSanggar,
                              ),
                            ),
                          );
                        },
                        label: Text(l10n.translate('orderDancePackage')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFB94B0A),
                          side: const BorderSide(color: Color(0xFFE87519)),
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              _sectionTitle('Ulasan pembeli'),
              _buildReviews(),

              // ==================================================
              // TENTANG
              // ==================================================
              _sectionTitle(l10n.translate('aboutStudioTitle')),

              _textSection(deskripsi),

              // ==================================================
              // ALAMAT
              // ==================================================
              _sectionTitle(l10n.translate('studioAddressTitle')),

              _infoCard(
                Icons.location_on_outlined,

                localizedDataValue(
                  context,
                  sanggar!,
                  idKeys: const ['alamat_sanggar', 'alamat'],
                  enKeys: const [
                    'alamat_sanggar_en',
                    'alamat_sanggar_english',
                    'address_en',
                  ],
                  fallback: '-',
                ),
              ),

              // ==================================================
              // LAYANAN
              // ==================================================
              _sectionTitle(l10n.translate('studioServicesTitle')),

              _buildLayanan(),

              // ==================================================
              // TARI UNGGULAN
              // ==================================================
              _sectionTitle(l10n.translate('featuredDancesTitle')),

              _buildKarya(),

              // ==================================================
              // PRESTASI
              // ==================================================
              _sectionTitle(l10n.translate('achievementsTitle')),

              _buildPrestasi(),

              // ==================================================
              // KONTAK
              // ==================================================
              _sectionTitle(l10n.translate('contactTitle')),

              _buildKontak(),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // DAFTAR FOTO UNTUK CAROUSEL (foto utama + galeri umum)
  // ============================================================
  //
  // Foto tarian (jenis_foto == 'tari') SENGAJA tidak dimasukkan
  // ke sini -- foto tarian hanya tampil di masing-masing kartu
  // Tari Unggulan, supaya tidak dobel dengan galeri umum ini.
  // ============================================================

  List<Map<String, String>> get _galleryPhotos {
    final list = <Map<String, String>>[];
    final seen = <String>{};

    void addPhoto(String? url, String caption) {
      if (url == null || url.trim().isEmpty) return;
      if (seen.contains(url)) return;
      seen.add(url);
      list.add({'url': url, 'caption': caption});
    }

    addPhoto(sanggar!['foto_url']?.toString(), 'Foto Utama Sanggar');

    for (final item in foto) {
      final jenis = item['jenis_foto']?.toString() ?? '';

      // Foto tarian hanya muncul di section Tari Unggulan.
      if (jenis == 'tari') continue;

      final url = item['foto_url']?.toString();
      final keterangan = item['keterangan']?.toString();

      final caption = (keterangan != null && keterangan.trim().isNotEmpty)
          ? keterangan
          : (jenis == 'beranda' ? 'Foto Utama Sanggar' : 'Galeri Sanggar');

      addPhoto(url, caption);
    }

    return list;
  }

  Widget _buildFotoUtama() {
    final photos = _galleryPhotos;
    final aspectRatio = MediaQuery.sizeOf(context).width >= 700 ? 2.3 : 1.35;

    if (photos.isEmpty) {
      return AspectRatio(
        aspectRatio: aspectRatio,
        child: Container(
          width: double.infinity,
          color: const Color(0xFFF0E4D4),
          child: const Icon(
            Icons.image_outlined,
            size: 60,
            color: Colors.orange,
          ),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _fotoController,
            itemCount: photos.length,
            onPageChanged: (index) => setState(() => _fotoIndex = index),
            itemBuilder: (context, index) {
              final url = photos[index]['url']!;
              final caption = photos[index]['caption']!;

              return GestureDetector(
                onTap: () => _showFullImage(url, caption),
                child: Image.network(
                  url,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      width: double.infinity,
                      color: const Color(0xFFF0E4D4),
                      child: const Icon(
                        Icons.broken_image_outlined,
                        size: 60,
                        color: Colors.orange,
                      ),
                    );
                  },
                ),
              );
            },
          ),

          // -- KETERANGAN FOTO --
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black54],
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      photos[_fotoIndex]['caption']!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        shadows: [Shadow(color: Colors.black45, blurRadius: 4)],
                      ),
                    ),
                  ),
                  if (photos.length > 1)
                    Text(
                      '${_fotoIndex + 1}/${photos.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),

          // -- DOT INDICATOR --
          if (photos.length > 1)
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(photos.length, (index) {
                  final active = index == _fotoIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // GRADE
  // ============================================================

  Widget _gradeBadge(dynamic grade) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),

      decoration: BoxDecoration(
        color: Colors.orange.shade100,
        borderRadius: BorderRadius.circular(8),
      ),

      child: Text(
        'Grade ${grade?.toString() ?? '-'}',

        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.orange,
        ),
      ),
    );
  }

  Widget _ratingSummary() {
    if (ratingCount == 0) {
      return const Text(
        'Belum ada rating',
        style: TextStyle(fontSize: 12, color: Colors.black54),
      );
    }

    return Row(
      children: [
        Icon(Icons.star_rounded, color: Colors.amber.shade700, size: 20),
        const SizedBox(width: 4),
        Text(
          ratingAverage.toStringAsFixed(1),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(width: 5),
        Text(
          '($ratingCount ulasan)',
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }

  Widget _buildReviews() {
    if (reviews.isEmpty) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: const Row(
          children: [
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Belum ada ulasan. Jadilah yang pertama membagikan pengalamanmu.',
                style: TextStyle(color: Colors.black54, height: 1.4),
              ),
            ),
          ],
        ),
      );
    }

    final visibleReviews = showAllReviews ? reviews : reviews.take(3).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                Text(
                  ratingAverage.toStringAsFixed(1),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _stars(ratingAverage),
                    const SizedBox(height: 4),
                    Text(
                      '$ratingCount ulasan pembeli',
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ...visibleReviews.map(_reviewCard),
          if (reviews.length > visibleReviews.length)
            TextButton(
              onPressed: () => setState(() => showAllReviews = true),
              child: const Text(
                'Lihat semua ulasan',
                style: TextStyle(
                  color: Color(0xFF00A650),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _reviewCard(Map<String, dynamic> review) {
    final rating = (review['rating'] as num?)?.toDouble() ?? 0;
    final text = review['ulasan']?.toString().trim() ?? '';
    final photoUrl = review['foto_url']?.toString();
    final date = review['created_at']?.toString();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 18,
                backgroundColor: Color(0xFFE8F7EF),
                child: Icon(Icons.person_outline, color: Color(0xFF00A650)),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Pembeli terverifikasi',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (date != null && date.isNotEmpty)
                Text(
                  date.length > 10 ? date.substring(0, 10) : date,
                  style: const TextStyle(fontSize: 11, color: Colors.black45),
                ),
            ],
          ),
          const SizedBox(height: 9),
          _stars(rating),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(text, style: const TextStyle(height: 1.45)),
          ],
          if (photoUrl != null && photoUrl.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                photoUrl,
                height: 80,
                width: 80,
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
          size: 17,
        );
      }),
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, top: 22, right: 20, bottom: 8),

      child: Text(
        title,

        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }

  // ============================================================
  // TEXT SECTION
  // ============================================================

  Widget _readMoreText(String text, {int maxLines = 5, TextStyle? style}) {
    final value = text.trim();
    if (value.isEmpty) return const SizedBox.shrink();
    final textStyle = style ?? const TextStyle(fontSize: 14, height: 1.5);
    return _ReadMoreBody(
      value: value,
      textStyle: textStyle,
      maxLines: maxLines,
    );
  }

  Widget _textSection(dynamic text) {
    final value = text?.toString().trim() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),

      child: Container(
        width: double.infinity,

        padding: const EdgeInsets.all(15),

        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
        ),

        child: _readMoreText(
          value.isEmpty
              ? AppLocalizations.of(context).translate('noDescription')
              : value,
          maxLines: 5,
        ),
      ),
    );
  }

  // ============================================================
  // INFO CARD
  // ============================================================

  Widget _infoCard(IconData icon, dynamic text) {
    final value = text?.toString().trim() ?? '';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),

      padding: const EdgeInsets.all(15),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Icon(icon, color: Colors.orange),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,

              style: const TextStyle(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LAYANAN
  // ============================================================

  Widget _buildLayanan() {
    final layanan = localizedDataList(
      context,
      sanggar!,
      idKeys: const ['layanan'],
      enKeys: const ['layanan_en', 'services_en', 'layanan_english'],
    );

    if (layanan.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),

        child: Wrap(
          spacing: 8,
          runSpacing: 8,

          children: layanan.map<Widget>((item) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),

              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(10),
              ),

              child: Text(
                item.toString(),

                style: const TextStyle(
                  color: Colors.deepOrange,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }).toList(),
        ),
      );
    }

    return _infoCard(
      Icons.theater_comedy_outlined,
      AppLocalizations.of(context).translate('noServices'),
    );
  }

  // ============================================================
  // TARI UNGGULAN
  // ============================================================

  Widget _buildKarya() {
    if (karya.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).translate('noFeaturedDances'),
                  style: const TextStyle(color: Colors.black54),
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
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tampil.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              mainAxisExtent: 430,
            ),
            itemBuilder: (context, index) {
              final item = tampil[index];

              final nama = localizedDataValue(
                context,
                item,
                idKeys: const ['nama_karya', 'nama_tari', 'nama'],
                enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
                fallback: 'Tari',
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
                borderRadius: BorderRadius.circular(14),
                onTap: () => _bukaDetailKarya(
                  item,
                  nama.toString(),
                  deskripsi,
                  fotoUrl,
                  harga,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Background foto tetap putih dan gambar tidak dipaksa
                      // memenuhi seluruh area dengan crop.
                      SizedBox(
                        height: 175,
                        width: double.infinity,
                        child: Container(
                          color: Colors.white,
                          padding: const EdgeInsets.all(5),
                          child: fotoUrl != null && fotoUrl.trim().isNotEmpty
                              ? Image.network(
                                  fotoUrl,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) =>
                                      _karyaPlaceholder(),
                                )
                              : _karyaPlaceholder(),
                        ),
                      ),

                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nama.toString(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Tari / Pertunjukan',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Colors.black54,
                                ),
                              ),
                              if (deskripsi.trim().isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(
                                  deskripsi,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.black54,
                                    height: 1.3,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                              const Spacer(),
                              const Text(
                                'Mulai dari',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: Colors.black45,
                                ),
                              ),
                              const SizedBox(height: 1),
                              if (harga != null)
                                Text(
                                  formatRupiah(harga),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFFE87519),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                )
                              else
                                const Text(
                                  'Harga menyesuaikan paket',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.black54,
                                    fontSize: 9.5,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              const SizedBox(height: 7),
                              Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 34,
                                      child: OutlinedButton(
                                        onPressed: () => _bukaPaketTari(
                                          item,
                                          langsungPesan: false,
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(
                                            0xFFE87519,
                                          ),
                                          side: const BorderSide(
                                            color: Color(0xFFE87519),
                                          ),
                                          padding: EdgeInsets.zero,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                        ),
                                        child: const Text(
                                          '+ Keranjang',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: SizedBox(
                                      height: 34,
                                      child: ElevatedButton(
                                        onPressed: () => _bukaPaketTari(
                                          item,
                                          langsungPesan: true,
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFFE87519,
                                          ),
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          padding: EdgeInsets.zero,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                        ),
                                        child: const Text(
                                          'Pesan Sekarang',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 10),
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
          ),

          if (!showAllKarya && karya.length > _listPreviewCount)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() {
                        showAllKarya = true;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: Text(
                        'Lihat Semua (${karya.length} Tarian)',
                        style: const TextStyle(
                          color: Colors.deepOrange,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // DETAIL TARI (BOTTOM SHEET)
  // ============================================================

  void _bukaDetailKarya(
    Map<String, dynamic> item,
    String nama,
    String deskripsi,
    String? fotoUrl,
    double? harga,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (context, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: double.infinity,
                      height: 200,
                      color: Colors.white,
                      padding: const EdgeInsets.all(6),
                      child: fotoUrl != null && fotoUrl.trim().isNotEmpty
                          ? Image.network(
                              fotoUrl,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => _karyaPlaceholder(),
                            )
                          : _karyaPlaceholder(),
                    ),
                  ),

                  const SizedBox(height: 16),

                  Text(
                    nama,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 4),

                  const Text(
                    'Tari / Pertunjukan',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),

                  const SizedBox(height: 14),

                  if (deskripsi.trim().isNotEmpty) ...[
                    const Text(
                      'Deskripsi',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      deskripsi,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.55,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  if (harga != null)
                    Text(
                      'Mulai dari ${formatRupiah(harga)}',
                      style: const TextStyle(
                        color: Color(0xFFE87519),
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                  const SizedBox(height: 18),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _bukaPaketTari(item, langsungPesan: false);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFE87519),
                            side: const BorderSide(color: Color(0xFFE87519)),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('+ Keranjang'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _bukaPaketTari(item, langsungPesan: true);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFE87519),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('Pesan Sekarang'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // PESAN / KERANJANG TARI
  // ============================================================

  void _bukaPaketTari(Map<String, dynamic> item, {bool langsungPesan = false}) {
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
          preselectedTarianId: item['id'].toString(),
          langsungPesan: langsungPesan,
        ),
      ),
    );
  }

  Widget _karyaPlaceholder() {
    return Container(
      width: double.infinity,
      color: const Color(0xFFF8EBDD),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 7),
          const Text(
            'Foto tari belum tersedia',
            style: TextStyle(color: Colors.black45, fontSize: 12),
          ),
        ],
      ),
    );
  }

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  // ============================================================
  // PRESTASI
  // ============================================================

  Widget _buildPrestasi() {
    if (prestasi.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),

        child: Text(
          AppLocalizations.of(context).translate('noAchievements'),
          style: TextStyle(color: Colors.black54),
        ),
      );
    }

    final tampil = showAllPrestasi
        ? prestasi
        : prestasi.take(_listPreviewCount).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),

      child: Column(
        children: [
          ...tampil.map((item) {
            final nama = localizedDataValue(
              context,
              item,
              idKeys: const ['judul', 'nama_prestasi', 'prestasi', 'nama'],
              enKeys: const [
                'judul_en',
                'nama_prestasi_en',
                'prestasi_en',
                'nama_en',
              ],
              fallback: AppLocalizations.of(context).translate('achievement'),
            );

            final tahun = item['tahun']?.toString() ?? '';

            final deskripsi = localizedDataValue(
              context,
              item,
              idKeys: const ['deskripsi'],
              enKeys: const ['deskripsi_en', 'description_en'],
              fallback: '',
            );

            return Container(
              width: double.infinity,

              margin: const EdgeInsets.only(bottom: 10),

              padding: const EdgeInsets.all(15),

              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.grey.shade200),
              ),

              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Container(
                    width: 42,
                    height: 42,

                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      shape: BoxShape.circle,
                    ),

                    child: const Icon(
                      Icons.emoji_events_outlined,
                      color: Colors.amber,
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [
                        Text(
                          nama.toString(),

                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),

                        if (tahun.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),

                            child: Text(
                              tahun,

                              style: const TextStyle(
                                color: Colors.orange,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),

                        if (deskripsi.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),

                            child: _readMoreText(
                              deskripsi,
                              maxLines: 3,
                              style: const TextStyle(
                                color: Colors.black54,
                                height: 1.4,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),

          if (!showAllPrestasi && prestasi.length > _listPreviewCount)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() {
                        showAllPrestasi = true;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: Text(
                        'Lihat Semua (${prestasi.length} Prestasi)',
                        style: const TextStyle(
                          color: Colors.deepOrange,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // GALERI
  // ============================================================

  Widget _buildGaleri() {
    if (foto.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),

        child: Text(
          'Belum ada foto galeri.',
          style: TextStyle(color: Colors.black54),
        ),
      );
    }

    final validFoto = foto
        .where(
          (item) =>
              item['foto_url'] != null &&
              item['foto_url'].toString().trim().isNotEmpty,
        )
        .toList();

    if (validFoto.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),

        child: Text(
          'Belum ada foto galeri.',
          style: TextStyle(color: Colors.black54),
        ),
      );
    }

    return SizedBox(
      height: 190,

      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),

        scrollDirection: Axis.horizontal,

        itemCount: validFoto.length,

        separatorBuilder: (_, _) => const SizedBox(width: 12),

        itemBuilder: (context, index) {
          final item = validFoto[index];

          final url = item['foto_url'].toString();

          final caption =
              item['caption']?.toString() ?? item['judul']?.toString() ?? '';

          return GestureDetector(
            onTap: () {
              _showFullImage(url, caption);
            },

            child: SizedBox(
              width: 220,

              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),

                child: Stack(
                  fit: StackFit.expand,

                  children: [
                    Image.network(
                      url,
                      fit: BoxFit.cover,

                      errorBuilder: (_, _, _) {
                        return Container(
                          color: Colors.grey.shade200,

                          child: const Icon(
                            Icons.broken_image_outlined,
                            size: 40,
                            color: Colors.grey,
                          ),
                        );
                      },
                    ),

                    if (caption.trim().isNotEmpty)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,

                        child: Container(
                          padding: const EdgeInsets.all(10),

                          color: Colors.black54,

                          child: Text(
                            caption,

                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,

                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // FULL IMAGE
  // ============================================================

  void _showFullImage(String url, String caption) {
    showDialog(
      context: context,

      builder: (_) {
        return Dialog(
          backgroundColor: Colors.transparent,

          child: Column(
            mainAxisSize: MainAxisSize.min,

            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(15),

                child: Image.network(
                  url,

                  fit: BoxFit.contain,

                  errorBuilder: (_, _, _) {
                    return Container(
                      padding: const EdgeInsets.all(30),

                      color: Colors.white,

                      child: const Icon(Icons.broken_image_outlined, size: 50),
                    );
                  },
                ),
              ),

              if (caption.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),

                  child: Text(
                    caption,

                    textAlign: TextAlign.center,

                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // KONTAK
  // ============================================================

  Widget _buildKontak() {
    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: 'Sanggar',
    );
    final namaPic =
        sanggar!['nama_pic']?.toString() ??
        sanggar!['ketua_sanggar']?.toString() ??
        '';

    final nomor =
        WhatsAppHelper.firstAvailable([
          sanggar!['nomor_pic'],
          sanggar!['whatsapp_url'],
        ]) ??
        '';

    final instagram = sanggar!['instagram_url']?.toString() ?? '';

    final facebook = sanggar!['facebook_url']?.toString() ?? '';

    final tiktok = sanggar!['tiktok_url']?.toString() ?? '';

    final youtube = sanggar!['youtube_url']?.toString() ?? '';

    final website = sanggar!['website_url']?.toString() ?? '';

    final maps = sanggar!['maps_url']?.toString() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),

      child: Container(
        width: double.infinity,

        padding: const EdgeInsets.all(16),

        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            if (namaPic.isNotEmpty)
              _contactRow(Icons.person_outline, 'Penanggung Jawab', namaPic),

            if (nomor.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _contactRow(Icons.phone_outlined, 'Nomor WhatsApp', nomor),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final success = await WhatsAppHelper.open(
                          nomor: nomor,
                          pesan:
                              'Halo $namaPic, saya ingin menanyakan pemesanan '
                              'di $namaSanggar.',
                        );
                        if (!success && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Tidak dapat membuka WhatsApp'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text('Hubungi Sanggar via WhatsApp'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.green.shade700,
                        side: BorderSide(color: Colors.green.shade200),
                      ),
                    ),
                  ),
                ],
              ),

            if (instagram.isNotEmpty)
              _contactRow(Icons.camera_alt_outlined, 'Instagram', instagram),

            if (facebook.isNotEmpty)
              _contactRow(Icons.facebook_outlined, 'Facebook', facebook),

            if (tiktok.isNotEmpty)
              _contactRow(Icons.music_note_outlined, 'TikTok', tiktok),

            if (youtube.isNotEmpty)
              _contactRow(Icons.play_circle_outline, 'YouTube', youtube),

            if (website.isNotEmpty)
              _contactRow(Icons.language_outlined, 'Website', website),

            if (maps.isNotEmpty)
              _contactRow(Icons.map_outlined, 'Google Maps', maps),

            if (namaPic.isEmpty &&
                nomor.isEmpty &&
                instagram.isEmpty &&
                facebook.isEmpty &&
                tiktok.isEmpty &&
                youtube.isEmpty &&
                website.isEmpty &&
                maps.isEmpty)
              const Text(
                'Informasi kontak belum tersedia.',
                style: TextStyle(color: Colors.black54),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // CONTACT ROW
  // ============================================================

  Widget _contactRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Icon(icon, size: 20, color: Colors.orange),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  label,

                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),

                const SizedBox(height: 2),

                Text(
                  value,

                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    height: 1.3,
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

// ============================================================
// READ MORE BODY (state persisten, tombol "Selengkapnya"/"Tutup")
// ============================================================

class _ReadMoreBody extends StatefulWidget {
  final String value;
  final TextStyle textStyle;
  final int maxLines;

  const _ReadMoreBody({
    required this.value,
    required this.textStyle,
    required this.maxLines,
  });

  @override
  State<_ReadMoreBody> createState() => _ReadMoreBodyState();
}

class _ReadMoreBodyState extends State<_ReadMoreBody> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.value, style: widget.textStyle),
          textDirection: Directionality.of(context),
          maxLines: widget.maxLines,
        )..layout(maxWidth: constraints.maxWidth);
        final hasMore = painter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.value,
              maxLines: expanded ? null : widget.maxLines,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: widget.textStyle,
            ),
            if (hasMore) ...[
              const SizedBox(height: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => expanded = !expanded),
                child: Text(
                  expanded ? 'Tutup' : 'Selengkapnya',
                  style: const TextStyle(
                    color: Colors.deepOrange,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
