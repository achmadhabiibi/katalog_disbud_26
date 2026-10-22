import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import '../chat/chat_room_screen.dart';
import '../services/chat_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/app_localizations.dart';
import '../utils/harga.dart';
import '../widgets/pemilik_controller.dart';
import '../widgets/daftar_fasilitas.dart';
import '../widgets/harga_teks.dart';
import '../models/kursus_sanggar.dart';
import 'pilih_paket_screen.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/bagian_lazy.dart';
import '../widgets/expandable_read_more_text.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/in_app_youtube_player.dart';
import '../widgets/pratinjau_gambar.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/ulasan_publik_section.dart';
import '../widgets/terjual_teks.dart';
import '../services/ulasan_publik_service.dart';
import '../services/sanggar_service.dart';
import '../services/auth_service.dart';
import '../services/take_down_service.dart';
import '../widgets/take_down.dart';
import '../utils/localized_data.dart';
import '../l10n/localized_text.dart';
import '../services/whatsapp_helper.dart';
import '../services/maps_launcher_helper.dart';
import '../widgets/kartu_kontak.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/rute_ringan.dart';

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
  // Baris sanggar_karya_foto (dengan id) sumber [fotoTarian]: dipakai
  // take down foto tarian oleh Admin Pusat.
  List<Map<String, dynamic>> fotoTarianBaris = [];
  List<Map<String, dynamic>> paketSanggar = [];

  /// Admin Pusat: tombol take down konten tampil di galeri & karya.
  bool _isAdmin = false;
  List<Map<String, dynamic>> paketKursus = [];

  // Ulasan semua pembeli (bukan hanya akun yang login); lihat
  // UlasanPublikService.
  RingkasanUlasan ulasan = RingkasanUlasan.kosong;
  double get ratingAverage => ulasan.rataRata;
  int get ratingCount => ulasan.jumlahRating;

  // "Terjual X": pesanan selesai dari semua pembeli, diperbarui
  // real-time (SanggarService.dengarTerjual). null = belum dimuat.
  int? _terjual;
  RealtimeChannel? _terjualChannel;

  bool showAllKarya = false;
  bool showAllPrestasi = false;

  final PageController _heroCarouselController = PageController();
  // Indeks foto hero: hanya pil "1/N" yang mendengarkan, jadi geser
  // carousel tidak membangun ulang seluruh halaman.
  final ValueNotifier<int> _indeksCarousel = ValueNotifier<int>(0);
  int _selectedCategoryIndex = 0;

  static const int _listPreviewCount = 4;

  double? hargaSatuTarian;
  double? minHargaPaket;
  double? maxHargaPaket;

  @override
  void initState() {
    super.initState();
    loadData();
    _cekAdmin();
    _muatTerjual();
    _terjualChannel = SanggarService.dengarTerjual(
      sanggarId: widget.sanggarId,
      onBerubah: _muatTerjual,
    );
  }

  @override
  void dispose() {
    _heroCarouselController.dispose();
    _indeksCarousel.dispose();
    if (_terjualChannel != null) {
      supabase.removeChannel(_terjualChannel!);
    }
    super.dispose();
  }

  Future<void> _muatTerjual() async {
    try {
      final jumlah = await SanggarService.getSoldQuantityCount(
        widget.sanggarId,
      );
      if (mounted) setState(() => _terjual = jumlah);
    } catch (e) {
      // Gagal dimuat (jaringan / migrasi belum dijalankan): disembunyikan.
      debugPrint('[Terjual] sanggar ${widget.sanggarId}: $e');
    }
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
      var fotoTarianBarisData = <Map<String, dynamic>>[];
      try {
        final karyaIds = karyaData
            .map((item) => item['id']?.toString())
            .whereType<String>()
            .where((id) => id.trim().isNotEmpty)
            .toList();

        if (karyaIds.isNotEmpty) {
          final result = await supabase
              .from('sanggar_karya_foto')
              .select('id, sanggar_karya_id, foto_url, urutan')
              .inFilter('sanggar_karya_id', karyaIds)
              .order('urutan');
          fotoTarianBarisData = List<Map<String, dynamic>>.from(result);
        }
      } catch (e) {
        debugPrint('Foto tarian tidak tersedia: $e');
      }

      // 6. ULASAN & RATING (semua pembeli, sama untuk setiap pengunjung)
      final ulasanData = await UlasanPublikService.sanggar(widget.sanggarId);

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
          // Harga 0/kosong dianggap belum ada harga (badge harga bawaan).
          final harga = hargaValid(p['harga']);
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
        fotoTarianBaris = fotoTarianBarisData;
        fotoTarian = _kelompokkanFotoTarian(fotoTarianBarisData);
        paketSanggar = paketData;
        // Kelas sungguhan dari paket_kursus (yang aktif). Tanpa kelas,
        // bagian kursus menampilkan kelas umum + tanya lewat WhatsApp.
        paketKursus = kursusData;
        ulasan = ulasanData;
        hargaSatuTarian = hargaSatu ?? minP;
        minHargaPaket = minP;
        maxHargaPaket = maxP;
        isLoading = false;
        _cacheGaleri = null;
      });
    } catch (e) {
      debugPrint('Gagal mengambil data sanggar: $e');
      if (!mounted) return;
      setState(() => isLoading = false);
    }
  }

  /// URL foto per tarian (tanpa duplikat), urut sesuai baris.
  static Map<String, List<String>> _kelompokkanFotoTarian(
    List<Map<String, dynamic>> baris,
  ) {
    final hasil = <String, List<String>>{};
    final seenByKarya = <String, Set<String>>{};
    for (final row in baris) {
      final karyaId = row['sanggar_karya_id']?.toString().trim() ?? '';
      final url = row['foto_url']?.toString().trim() ?? '';
      if (karyaId.isEmpty || url.isEmpty) continue;

      final seen = seenByKarya.putIfAbsent(karyaId, () => <String>{});
      if (!seen.add(url)) continue;

      hasil.putIfAbsent(karyaId, () => <String>[]).add(url);
    }
    return hasil;
  }

  // ============================================================
  // TAKE DOWN KONTEN (ADMIN PUSAT)
  // ============================================================

  Future<void> _cekAdmin() async {
    final admin = await AuthService().isAdmin();
    if (mounted && admin != _isAdmin) setState(() => _isAdmin = admin);
  }

  static const _kolomFotoSanggar = [
    'foto_url',
    'foto_grup_url',
    'foto_ketua_url',
  ];

  /// Take down satu foto galeri. URL yang sama bisa dipakai beberapa
  /// sumber (kolom foto sanggar, galeri beranda, foto / sampul tarian):
  /// semuanya dibersihkan agar foto benar-benar hilang dari halaman,
  /// lalu berkasnya dihapus dari Storage.
  Future<void> _takeDownFoto(String url) async {
    final s = sanggar;
    if (s == null) return;
    bool sama(Object? nilai) => nilai?.toString().trim() == url;

    final kolomSanggar = _kolomFotoSanggar.where((k) => sama(s[k])).toList();
    final barisBeranda = foto.where((f) => sama(f['foto_url'])).toList();
    final barisTarian = fotoTarianBaris
        .where((f) => sama(f['foto_url']))
        .toList();
    final sisaTarian = fotoTarianBaris
        .where((f) => !sama(f['foto_url']))
        .toList();

    // Sampul tarian yang terdampak diganti foto tarian pertama yang
    // tersisa (seperti admin_upload_gambar_sanggar_screen), atau null.
    final karyaTerdampak = {
      for (final f in barisTarian) f['sanggar_karya_id']?.toString(),
    };
    final sampulBaru = <String, String?>{
      for (final k in karya)
        if (sama(k['foto_url']) || karyaTerdampak.contains(k['id']?.toString()))
          k['id'].toString(): sisaTarian
              .where(
                (f) => f['sanggar_karya_id']?.toString() == k['id'].toString(),
              )
              .map((f) => f['foto_url']?.toString())
              .firstOrNull,
    };

    final hasil = await jalankanTakeDown(context, () async {
      if (kolomSanggar.isNotEmpty) {
        await TakeDownService.ubahBaris('sanggar', s['id'], {
          for (final k in kolomSanggar) k: null,
        });
      }
      for (final f in barisBeranda) {
        await TakeDownService.hapusBaris('sanggar_foto', f['id']);
      }
      for (final f in barisTarian) {
        await TakeDownService.hapusBaris('sanggar_karya_foto', f['id']);
      }
      for (final MapEntry(key: id, value: sampul) in sampulBaru.entries) {
        await TakeDownService.ubahBaris('sanggar_karya', id, {
          'foto_url': sampul,
        });
      }
      await TakeDownService.hapusBerkas([url]);
    });

    if (!mounted || hasil == null) return;
    // Gagal di tengah jalan: sebagian sumber mungkin sudah berubah.
    if (hasil == false) return loadData();

    setState(() {
      sanggar = {...s, for (final k in kolomSanggar) k: null};
      foto = foto.where((f) => !sama(f['foto_url'])).toList();
      fotoTarianBaris = sisaTarian;
      fotoTarian = _kelompokkanFotoTarian(sisaTarian);
      karya = [
        for (final k in karya)
          if (sampulBaru.containsKey(k['id']?.toString()))
            {...k, 'foto_url': sampulBaru[k['id'].toString()]}
          else
            k,
      ];
      _cacheGaleri = null;
    });
    _rapikanIndeksCarousel();
  }

  /// Take down satu karya tari beserta foto-fotonya.
  Future<void> _takeDownKarya(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;

    final hasil = await jalankanTakeDown(context, () async {
      await TakeDownService.hapusBaris('sanggar_karya', id);
      await TakeDownService.hapusBerkas([
        item['foto_url']?.toString(),
        ...?fotoTarian[id],
      ]);
    });
    if (!mounted || hasil != true) return;

    setState(() {
      karya = karya.where((k) => k['id']?.toString() != id).toList();
      fotoTarianBaris = fotoTarianBaris
          .where((f) => f['sanggar_karya_id']?.toString() != id)
          .toList();
      fotoTarian = _kelompokkanFotoTarian(fotoTarianBaris);
      _cacheGaleri = null;
    });
    _rapikanIndeksCarousel();
  }

  /// Galeri menyusut: pil "1/N" tidak boleh menunjuk foto yang sudah
  /// tidak ada (PageView sendiri menjepit posisinya ke halaman terakhir).
  void _rapikanIndeksCarousel() {
    final jumlah = _allFlattenedPhotos.length;
    if (_indeksCarousel.value >= jumlah) {
      _indeksCarousel.value = jumlah == 0 ? 0 : jumlah - 1;
    }
  }

  // ============================================================
  // GALLERY COLLECTIONS
  // ============================================================
  //
  // Dihitung sekali per data (dan per bahasa, karena nama tarian
  // dilokalkan), bukan di setiap build. Cache dikosongkan di loadData.

  ({String bahasa, List<Map<String, dynamic>> koleksi, List<String> semua})?
  _cacheGaleri;

  ({List<Map<String, dynamic>> koleksi, List<String> semua}) get _galeri {
    final bahasa = Localizations.localeOf(context).languageCode;
    final cache = _cacheGaleri;
    if (cache != null && cache.bahasa == bahasa) {
      return (koleksi: cache.koleksi, semua: cache.semua);
    }

    final koleksi = _hitungFotoCollections();
    final semua = <String>[];
    final seen = <String>{};
    for (final col in koleksi) {
      for (final u in col['urls'] as List<String>) {
        if (seen.add(u)) semua.add(u);
      }
    }
    _cacheGaleri = (bahasa: bahasa, koleksi: koleksi, semua: semua);
    return (koleksi: koleksi, semua: semua);
  }

  List<Map<String, dynamic>> get _fotoCollections => _galeri.koleksi;

  List<String> get _allFlattenedPhotos => _galeri.semua;

  List<Map<String, dynamic>> _hitungFotoCollections() {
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
    addCollection(tr('Utama', 'Main'), [sanggar!['foto_url']]);

    // 2. Foto Grup Tari
    addCollection(tr('Grup Tari', 'Dance Group'), [sanggar!['foto_grup_url']]);

    // 3. Foto Ketua Sanggar
    addCollection(tr('Ketua Sanggar', 'Studio Leader'), [
      sanggar!['foto_ketua_url'],
    ]);

    // 4. Foto Galeri Beranda
    final berandaUrls = <String>[];
    for (final item in foto) {
      final jenis = item['jenis_foto']?.toString().trim().toLowerCase() ?? '';
      if (jenis == 'beranda' || jenis.isEmpty) {
        berandaUrls.add(item['foto_url']);
      }
    }
    addCollection(tr('Aktivitas', 'Activities'), berandaUrls);

    // 5. Foto Tarian
    for (final item in karya) {
      final karyaId = item['id']?.toString().trim() ?? '';
      if (karyaId.isEmpty) continue;
      final nama = localizedDataValue(
        context,
        item,
        idKeys: const ['nama_karya', 'nama_tari', 'nama'],
        enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
        fallback: tr('Tari', 'Dance'),
      ).toString().trim();

      final urls = <String>[];
      urls.addAll(fotoTarian[karyaId] ?? const <String>[]);
      final cover = item['foto_url']?.toString().trim() ?? '';
      if (cover.isNotEmpty && urls.isEmpty) {
        urls.add(cover);
      }
      addCollection(nama.isEmpty ? tr('Tari', 'Dance') : nama, urls);
    }

    return collections;
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String formatRupiah(num value) => IndonesianCurrencyFormatter.format(value);

  /// Rentang harga paket asli; tanpa paket berharga -> harga_label
  /// sanggar -> teks harga bawaan.
  String _teksHargaSanggar() => teksHarga(
    min: minHargaPaket,
    max: maxHargaPaket,
    label: [sanggar?['harga_label']],
  );

  /// Harga satu tarian: paket 1 tarian (asli); tanpa itu harga_label
  /// tarian, lalu harga_label sanggar, lalu teks bawaan.
  String _teksHargaTarian(Map<String, dynamic> tarian) => teksHarga(
    min: hargaSatuTarian,
    max: hargaSatuTarian,
    label: [tarian['harga_label'], sanggar?['harga_label']],
  );

  Future<void> _bukaPaketTari(
    Map<String, dynamic>? item, {
    bool langsungPesan = false,
  }) async {
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk memesan paket tarian.',
        'Sign in first to order a dance package.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: tr('Sanggar', 'Studio'),
    );

    // Tanpa setState di layar ini; rute ringan (geser tanpa fade halaman
    // penuh) supaya halaman detail yang berat tidak ikut dipudarkan.
    Navigator.push(
      context,
      ruteRingan(
        (_) => PilihPaketScreen(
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
      alasan: tr(
        'Masuk dulu untuk chat dengan sanggar.',
        'Sign in first to chat with the studio.',
      ),
    )) {
      return;
    }
    if (!mounted) return;

    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: tr('Sanggar', 'Studio'),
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
            lawanId: sanggar!['id'].toString(),
          ),
        ),
      );
    } on PostgrestException catch (e) {
      debugPrint('[Chat] mulai_chat_sanggar gagal: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Chat belum dapat dibuka: ${e.message}',
                'Chat could not be opened: ${e.message}',
              ),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('[Chat] mulai_chat_sanggar gagal: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Chat belum dapat dibuka. Coba lagi.',
                'Chat could not be opened. Please try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _membukaChat = false);
    }
  }

  void _hubungiWhatsApp({String? topik}) async {
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk menghubungi sanggar.',
        'Sign in first to contact the studio.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: tr('Sanggar', 'Studio'),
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

    // Dibuat di luar builder (tidak dibuat ulang bila dialog dibangun
    // ulang) dan dibuang PemilikController saat dialog ditutup.
    final controller = PageController(initialPage: safeInitialIndex);
    var currentIndex = safeInitialIndex;

    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (dialogContext) {
        return PemilikController(
          controllers: [controller],
          child: StatefulBuilder(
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
                              // Decode 2x lebar layar: tetap tajam saat
                              // dicubit-perbesar, tanpa resolusi asli.
                              child: GambarJaringan(
                                validUrls[index],
                                fit: BoxFit.contain,
                                latar: Colors.black,
                                skalaDecode: 2,
                                saatGagal: const Icon(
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
                              tooltip: tr('Tutup', 'Close'),
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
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
          ),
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
        // Gagal muat (sering karena koneksi lemah): beri jalan coba lagi,
        // bukan layar buntu.
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 48,
                  color: Color(0xFFD1D5DB),
                ),
                const SizedBox(height: 14),
                Text(
                  t(
                    context,
                    'Data sanggar belum bisa dimuat',
                    'Studio details could not be loaded',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t(
                    context,
                    'Periksa koneksi internet, lalu coba lagi.',
                    'Check your internet connection, then try again.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: _textMuted),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() => isLoading = true);
                    loadData();
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(t(context, 'Coba Lagi', 'Try Again')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primary,
                    side: const BorderSide(color: _primary),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'nama_sanggar_english', 'english_name'],
      fallback: tr('Sanggar', 'Studio'),
    );

    final tagline = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['tagline'],
      enKeys: const ['tagline_en', 'tagline_english', 'tagline_inggris'],
      fallback: '',
      terjemahkanBawaan: true,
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
        fallback: tr('Kota Depok, Jawa Barat', 'Depok City, West Java'),
      ).terjemahan;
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
      body: KembaliKeAtas(
        child: RefreshIndicator(
          color: _primary,
          onRefresh: loadData,
          // Bagian dibangun lazily (lihat widgets/bagian_lazy.dart).
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverBagianLazy([
                // ── 1. Hero Image Carousel (Tokopedia Edge-to-Edge with 1/N badge) ──
                (_) => _buildTokopediaHeroCarousel(),

                // ── 2. PDP Main Pricing & Product Title (Tokopedia Style) ──
                (_) => _buildMainPriceAndTitle(
                  namaSanggar,
                  tagline,
                  alamatSanggar,
                ),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 3. Official Store Merchant Card ──
                (_) => _buildMerchantCard(namaSanggar, alamatSanggar),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 5. Katalog Tarian Unggulan (Tokopedia Catalog Cards) ──
                (_) => _buildKatalogTarian(namaSanggar),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 6. Kursus & Latihan Tari (Grid Etalase Paket Kursus) ──
                //    Tanpa kelas di paket_kursus: paket umum + tanya ke sanggar.
                (_) => _buildKursusTariSection(),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 7. Fasilitas & Layanan ──
                (_) => _buildLayananSection(),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 8. Ulasan Pembeli (Tokopedia Review Breakdown) ──
                (context) => UlasanPublikSection(
                  ringkasan: ulasan,
                  sanggarId: widget.sanggarId,
                  namaItem: namaSanggar,
                  onUlasanBerubah: () async {
                    final dataBaru = await UlasanPublikService.sanggar(
                      widget.sanggarId,
                    );
                    if (mounted) {
                      setState(() => ulasan = dataBaru);
                    }
                  },
                  teksKosong: t(
                    context,
                    "Belum ada ulasan pembeli untuk sanggar ini. Jadilah yang pertama memesan!",
                    "No customer reviews for this studio yet. Be the first to book!",
                  ),
                ),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 9. Tentang Sanggar & Prestasi ──
                (_) => _buildTentangSanggarSection(deskripsi),

                if (prestasi.isNotEmpty) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildPrestasiSection(),
                ],

                // Spacer
                (_) => _dividerSpacer(),

                // ── Lokasi Sanggar & Petunjuk Arah Google Maps ──
                (_) => _buildLokasiSection(namaSanggar, alamatSanggar),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 10. Kontak & Media Sosial ──
                (_) => _buildKontakSection(namaSanggar, alamatSanggar),

                // Bottom padding so content is not obscured by sticky bottom bar
                (_) => const SizedBox(height: 100),
              ]),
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
        child: const LogoCadangan(
          latar: Color(0xFFF9FAFB),
          skala: 0.45,
          opasitas: 0.6,
        ),
      );
    }

    int indeksTampil() {
      final i = _indeksCarousel.value;
      return i < photos.length ? i : 0;
    }

    return Column(
      children: [
        Stack(
          children: [
            AspectRatio(
              aspectRatio: aspectRatio,
              child: PageView.builder(
                controller: _heroCarouselController,
                itemCount: photos.length,
                onPageChanged: (idx) => _indeksCarousel.value = idx,
                itemBuilder: (context, index) {
                  final url = photos[index];
                  return GestureDetector(
                    onTap: () => _showFullGallery(
                      photos,
                      tr('Galeri Sanggar', 'Studio Gallery'),
                      index,
                    ),
                    child: GambarJaringan(
                      url,
                      saatGagal: const LogoCadangan(skala: 0.45, opasitas: 0.6),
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
                child: ValueListenableBuilder<int>(
                  valueListenable: _indeksCarousel,
                  builder: (_, _, _) => Text(
                    '${indeksTampil() + 1}/${photos.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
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
                  tr('Galeri Sanggar', 'Studio Gallery'),
                  indeksTampil(),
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

            // Admin Pusat: take down foto yang sedang tampil
            if (_isAdmin)
              Positioned(
                top: 12,
                left: 14,
                child: TombolTakeDown(
                  onPressed: () => _takeDownFoto(photos[indeksTampil()]),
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
                final title = col['title']?.toString() ?? tr('Foto', 'Photo');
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
          HargaTeks(_teksHargaSanggar(), ukuran: 20),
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
                  if (ratingCount > 0) ...[
                    Text(
                      ratingAverage.toStringAsFixed(1),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: _textDark,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '($ratingCount ${t(context, 'ulasan', 'reviews')})',
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ] else
                    Text(
                      t(context, 'Belum ada ulasan', 'No reviews yet'),
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                ],
              ),

              // Terjual (seperti Tokopedia: disembunyikan bila belum ada).
              if (_terjual case final jumlah? when jumlah > 0) ...[
                const Text('•', style: TextStyle(color: Color(0xFFD1D5DB))),
                TerjualTeks(jumlah),
              ],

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
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified, size: 13, color: _primary),
                    const SizedBox(width: 3),
                    Text(
                      tr('Mitra Resmi DisBud', 'Official DisBud Partner'),
                      style: const TextStyle(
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
                  Text(
                    tr('Peta', 'Map'),
                    style: const TextStyle(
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
                GestureDetector(
                  onTap: logoUrl.isNotEmpty
                      ? () => showImagePreview(context, logoUrl, title: nama)
                      : null,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      width: 48,
                      height: 48,
                      color: const Color(0xFFF3F4F6),
                      child: logoUrl.isNotEmpty
                          ? GambarJaringan(
                              logoUrl,
                              saatGagal: const LogoCadangan(
                                latar: Colors.white,
                              ),
                            )
                          : const LogoCadangan(latar: Colors.white),
                    ),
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
                    namaPic.isNotEmpty
                        ? tr('Ketua: $namaPic', 'Leader: $namaPic')
                        : tr('Kota Depok', 'Depok City'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 12,
                        color: _primary,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          tr('Terverifikasi & Aktif', 'Verified & Active'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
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
          child: Row(
            children: [
              const Icon(Icons.music_note_outlined, color: _textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr(
                    'Belum ada tarian unggulan yang ditambahkan.',
                    'No featured dances have been added yet.',
                  ),
                  style: const TextStyle(color: _textMuted, fontSize: 13),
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
          // Judul mengisi sisa lebar (seperti header Kursus): dengan huruf
          // besar di layar sempit, judul turun baris alih-alih overflow.
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Karya & Tarian Unggulan', 'Featured Works & Dances'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(
                        '${karya.length} karya tari siap dipesan',
                        '${karya.length} dance works ready to book',
                      ),
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
              if (karya.length > _listPreviewCount) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => setState(() => showAllKarya = !showAllKarya),
                  child: Text(
                    showAllKarya
                        ? tr('Sembunyikan', 'Hide')
                        : tr(
                            'Lihat Semua (${karya.length})',
                            'See All (${karya.length})',
                          ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _primaryDark,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // Ponsel: carousel ±1,3 kartu; tablet/web: grid 2-3 kolom.
          _daftarKartuResponsif(
            jumlah: tampil.length,
            kartu: (index, lebarKartu, tinggiGambar) {
              final item = tampil[index];
              final nama = localizedDataValue(
                context,
                item,
                idKeys: const ['nama_karya', 'nama_tari', 'nama'],
                enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
                fallback: tr('Tari Tradisional', 'Traditional Dance'),
              );

              final deskripsi = localizedDataValue(
                context,
                item,
                idKeys: const ['deskripsi'],
                enKeys: const ['deskripsi_en', 'description_en'],
                fallback: '',
              );

              final fotoUrl = item['foto_url']?.toString();
              final youtubeUrl = item['youtube_url']?.toString().trim() ?? '';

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
                      // Product Image (+ tombol putar bila ada video)
                      SizedBox(
                        height: tinggiGambar,
                        width: double.infinity,
                        child: GestureDetector(
                          onTap: youtubeUrl.isEmpty
                              ? null
                              : () => bukaVideoYoutube(
                                  context,
                                  youtubeUrl,
                                  title: nama.toString(),
                                ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Container(
                                color: const Color(0xFFF3F4F6),
                                child:
                                    fotoUrl != null && fotoUrl.trim().isNotEmpty
                                    ? GambarJaringan(
                                        fotoUrl,
                                        saatGagal: _karyaPlaceholder(),
                                        lebarTampil: lebarKartu,
                                        tinggiTampil: tinggiGambar,
                                      )
                                    : youtubeUrl.isNotEmpty
                                    ? null
                                    : _karyaPlaceholder(),
                              ),
                              if (youtubeUrl.isNotEmpty)
                                Center(child: _tombolPutarVideo()),
                              if (_isAdmin)
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: TombolTakeDown(
                                    onPressed: () => _takeDownKarya(item),
                                  ),
                                ),
                            ],
                          ),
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

                              // Deskripsi mengisi sisa tinggi kartu (maks 3
                              // baris); harga & tombol tetap di dasar.
                              const SizedBox(height: 3),
                              Expanded(
                                child: _TeksPengisi(
                                  deskripsi.trim(),
                                  gaya: _gayaDeskripsiKartu,
                                ),
                              ),

                              // Price
                              HargaTeks(_teksHargaTarian(item), ukuran: 13),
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
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            tr('Detail', 'Details'),
                                            style: const TextStyle(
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
                                    child: TombolGradien(
                                      onPressed: () => _bukaPaketTari(
                                        item,
                                        langsungPesan: true,
                                      ),
                                      height: 30,
                                      radius: 6,
                                      ringkas: true,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          tr('Pesan', 'Order'),
                                          style: const TextStyle(fontSize: 10),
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
        ],
      ),
    );
  }

  static const _gayaDeskripsiKartu = TextStyle(
    fontSize: 11,
    color: _textMuted,
    height: 1.2,
  );

  /// Etalase paket tarian & kursus: grid yang tidak menggulir sendiri
  /// (ikut menggulir bersama halaman).
  ///   - ponsel (< 600 px): 2 kolom, childAspectRatio 0,72;
  ///   - tablet (600-1023 px): 3 kolom, web (>= 1024 px): 4 kolom,
  ///     childAspectRatio 0,85.
  /// Rasio dilonggarkan bila ukuran huruf perangkat diperbesar, supaya
  /// teks tidak terpotong.
  ///
  /// Tinggi foto dihitung dari ukuran sel: sisa setelah judul, harga &
  /// tombol (maks rasio 1,4), sama untuk semua kartu dalam grid. Ruang
  /// yang tersisa diisi deskripsi ([_TeksPengisi]), jadi tidak ada celah
  /// kosong dan harga & tombol selalu di dasar kartu.
  ///
  /// [barisTambahan]: baris teks tetap di luar judul (mis. jadwal kursus).
  Widget _daftarKartuResponsif({
    required int jumlah,
    required Widget Function(int index, double lebar, double tinggiGambar)
    kartu,
    int barisTambahan = 0,
  }) {
    const jarak = 10.0;
    final layar = MediaQuery.sizeOf(context).width;
    final ponsel = layar < 600;
    final kolom = ponsel ? 2 : (layar >= 1024 ? 4 : 3);
    final skala = MediaQuery.textScalerOf(context).scale(12.5) / 12.5;
    final rasio = (ponsel ? 0.72 : 0.85) / (1 + (skala - 1).clamp(0, 2) * 0.6);

    // Tinggi minimum bagian teks: padding & jarak + tombol (tetap) +
    // judul 2 baris, harga, dan baris tambahan (ikut skala huruf).
    final tinggiTeks =
        8 + 8 + 3 + 6 + 30 + 4 + (31.25 + 17 + barisTambahan * 16.2) * skala;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: jumlah,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: kolom,
        crossAxisSpacing: jarak,
        mainAxisSpacing: jarak,
        childAspectRatio: rasio,
      ),
      itemBuilder: (context, index) => LayoutBuilder(
        builder: (context, sel) {
          final lebar = sel.maxWidth;
          final tinggiGambar = (sel.maxHeight - tinggiTeks)
              .clamp(0.0, lebar / 1.4)
              .toDouble();
          return kartu(index, lebar, tinggiGambar);
        },
      ),
    );
  }

  Widget _karyaPlaceholder() {
    return const Center(
      child: Icon(Icons.theater_comedy, color: Color(0xFFD1D5DB), size: 36),
    );
  }

  Widget _tombolPutarVideo() {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black54,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.play_arrow_rounded,
        color: Colors.white,
        size: 36,
      ),
    );
  }

  // ============================================================
  // 6. KURSUS & LATIHAN TARI (Grid Etalase Paket Kursus)
  // ============================================================

  /// Paket umum yang ditampilkan saat sanggar belum mengisi paket_kursus,
  /// memakai kartu yang sama dengan paket sungguhan. Harga & jadwalnya
  /// belum terdaftar, jadi ditanyakan langsung ke sanggar lewat WhatsApp.
  static List<Map<String, dynamic>> get _paketKursusUmum => [
    for (final durasi in const [1, 2, 3])
      {
        '_umum': true,
        'durasi_bulan': durasi,
        'nama_paket': tr(
          'Paket Latihan $durasi Bulan',
          '$durasi-Month Practice Package',
        ),
        'deskripsi': tr(
          'Gerak dasar & tarian tradisional Betawi untuk anak dan dewasa.',
          'Basic movements & traditional Betawi dances for children and adults.',
        ),
      },
  ];

  Widget _buildKursusTariSection() {
    final terdaftar = paketKursus.isNotEmpty;
    final daftarPaket = terdaftar ? paketKursus : _paketKursusUmum;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Kursus & Latihan Tari', 'Dance Courses & Training'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      terdaftar
                          ? tr(
                              'Paket belajar tari rutin bersama pelatih profesional',
                              'Regular dance learning packages with professional instructors',
                            )
                          : tr(
                              'Tanyakan jadwal & biaya paket berikut langsung '
                                  'ke sanggar.',
                              'Ask the studio directly about the schedule & fees for these packages.',
                            ),
                      style: const TextStyle(fontSize: 12, color: _textMuted),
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
                child: Text(
                  tr('Kelas Rutin', 'Regular Class'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tata letak sama dengan Karya & Tarian Unggulan.
          _daftarKartuResponsif(
            jumlah: daftarPaket.length,
            // Ruang untuk baris jadwal, agar foto semua kartu sama tinggi.
            barisTambahan: 1,
            kartu: (index, lebar, tinggiGambar) => _buildKursusCard(
              daftarPaket[index],
              lebar: lebar,
              tinggiGambar: tinggiGambar,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKursusCard(
    Map<String, dynamic> p, {
    required double lebar,
    required double tinggiGambar,
  }) {
    final durasi = p['durasi_bulan'] ?? 1;
    final pertemuan = p['jumlah_pertemuan'] ?? (durasi * 8);
    final harga = (p['harga'] as num?)?.toDouble() ?? 0;
    final namaPaket =
        p['nama_paket']?.toString() ??
        tr('Paket $durasi Bulan', '$durasi-Month Package');
    final deskripsi =
        (p['deskripsi'] ?? p['keterangan'])?.toString().trim() ?? '';
    final jadwal =
        KursusSanggar.fromMap(p).jadwal ??
        tr('Jadwal via sanggar', 'Schedule via studio');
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
            SizedBox(
              height: tinggiGambar,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  fotoUrl != null && fotoUrl.trim().isNotEmpty
                      ? GambarJaringan(
                          fotoUrl,
                          saatGagal: _kursusPlaceholder(),
                          lebarTampil: lebar,
                          tinggiTampil: tinggiGambar,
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
                        tr('$durasi Bulan', '$durasi Months'),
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
                      jadwal,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _primaryDark,
                        height: 1.2,
                      ),
                    ),
                    // Deskripsi mengisi sisa tinggi kartu (maks 3 baris);
                    // harga & tombol tetap di dasar.
                    const SizedBox(height: 3),
                    Expanded(
                      child: _TeksPengisi(
                        deskripsi.isNotEmpty
                            ? deskripsi
                            : tr(
                                '$pertemuan Pertemuan • Bimbingan Intensif',
                                '$pertemuan Sessions • Intensive Coaching',
                              ),
                        gaya: _gayaDeskripsiKartu,
                      ),
                    ),

                    // Price
                    Text(
                      harga > 0
                          ? formatRupiah(harga)
                          : tr('Tanya Harga', 'Ask for Price'),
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
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  tr('Detail', 'Details'),
                                  style: const TextStyle(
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
                          child: TombolGradien(
                            onPressed: () =>
                                _daftarKursus(namaPaket, pertemuan),
                            height: 30,
                            radius: 6,
                            ringkas: true,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                tr('Daftar', 'Register'),
                                style: const TextStyle(fontSize: 10),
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
          Text(
            tr('Layanan & Fasilitas Sanggar', 'Studio Services & Facilities'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 10),
          if (layanan.isNotEmpty)
            DaftarFasilitas(
              items: [for (final item in layanan) item.toString()],
              warna: _primary,
              warnaTeks: _textDark,
            )
          else
            Text(
              tr('Layanan belum dicantumkan.', 'No services listed yet.'),
              style: const TextStyle(fontSize: 12, color: _textMuted),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // 8. ULASAN PEMBELI (Tokopedia Review Breakdown)
  // ============================================================

  // ============================================================
  // 9. TENTANG SANGGAR & PRESTASI
  // ============================================================

  Widget _buildTentangSanggarSection(String deskripsi) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Tentang Sanggar', 'About the Studio'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 8),
          ExpandableReadMoreText(
            text: deskripsi.isEmpty
                ? tr(
                    'Sanggar seni dan tari tradisional terverifikasi resmi oleh Dinas Kebudayaan Kota Depok.',
                    'An arts and traditional dance studio officially verified by the Depok City Culture Office.',
                  )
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
              Text(
                tr('Prestasi & Penghargaan', 'Achievements & Awards'),
                style: const TextStyle(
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
                        ? tr('Tutup', 'Close')
                        : tr(
                            'Lihat Semua (${prestasi.length})',
                            'See All (${prestasi.length})',
                          ),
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
      fallback: tr('Penghargaan Sanggar', 'Studio Award'),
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
        ? tr('Kota Depok, Jawa Barat', 'Depok City, West Java')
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
    String? isian(List<String> kolom) =>
        WhatsAppHelper.firstAvailable([for (final k in kolom) sanggar![k]]);

    final nomorWa = isian([
      'nomor_pic',
      'whatsapp_url',
      'whatsapp',
      'no_telepon',
      'telepon',
    ]);
    final alamat = alamatSanggar.trim();
    final lintang = (sanggar!['latitude'] as num?)?.toDouble();
    final bujur = (sanggar!['longitude'] as num?)?.toDouble();
    final adaLokasi = alamat.isNotEmpty || (lintang != null && bujur != null);

    final items = <ItemKontak>[
      if (nomorWa != null)
        ItemKontak(
          ikon: Icons.chat_bubble_outline_rounded,
          judul: 'WhatsApp',
          subjudul: t(
            context,
            'Chat langsung dengan pengurus sanggar',
            'Chat directly with the studio management',
          ),
          sorot: true,
          onTap: _hubungiWhatsApp,
        ),
      if (adaLokasi)
        ItemKontak(
          ikon: Icons.location_on_outlined,
          judul: 'Google Maps',
          subjudul: t(
            context,
            'Buka peta & petunjuk arah langsung',
            'Open the map & get directions',
          ),
          sorot: true,
          onTap: () => MapsLauncherHelper.openMapByQuery(
            context: context,
            query: alamat.isNotEmpty ? alamat : namaSanggar,
            label: namaSanggar,
            latitude: lintang,
            longitude: bujur,
          ),
        ),
      for (final (ikon, judul, tautan) in [
        (
          Icons.email_outlined,
          'Email',
          TautanSosial.email(isian(['email', 'email_sanggar'])),
        ),
        (
          Icons.camera_alt_outlined,
          'Instagram',
          TautanSosial.instagram(isian(['instagram_url', 'instagram'])),
        ),
        (
          Icons.facebook_outlined,
          'Facebook',
          TautanSosial.facebook(isian(['facebook_url', 'facebook'])),
        ),
        (
          Icons.play_circle_outline,
          'YouTube',
          TautanSosial.youtube(isian(['youtube_url', 'youtube'])),
        ),
        (
          Icons.music_note_outlined,
          'TikTok',
          TautanSosial.tiktok(isian(['tiktok_url', 'tiktok'])),
        ),
        (
          Icons.language_outlined,
          t(context, 'Website Resmi', 'Official Website'),
          TautanSosial.website(isian(['website_url', 'website'])),
        ),
      ])
        if (tautan != null)
          ItemKontak(
            ikon: ikon,
            judul: judul,
            subjudul: tautan.pratinjau,
            onTap: () => TautanSosial.buka(context, tautan.uri),
          ),
    ];

    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Kontak & Media Sosial', 'Contact & Social Media'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 10),
          KartuKontak(
            items: items,
            warnaUtama: _primary,
            warnaTeks: _textDark,
            warnaMuted: _textMuted,
            warnaGaris: _borderColor,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 11. TOKOPEDIA STICKY BOTTOM ACTION BAR
  // ============================================================
  //
  // Kiri  : ikon Chat polos (tanpa bingkai), lebar tetap 44.
  // Tengah: + Keranjang -> pilih paket & tarian, simpan ke keranjang.
  // Kanan : Pesan Tarian -> pilih paket & tarian, lalu langsung ke
  //         checkout untuk pesanan itu saja.
  // Dua tombol aksi berbagi sisa lebar (5 : 6) dengan FittedBox,
  // jadi teks mengecil (bukan overflow) di layar sempit.
  // Pendaftaran kursus lewat tombol "Daftar" di tiap kartu kursus.
  // ============================================================

  static const Color _jingga = Color(0xFFE0530A);
  static const Color _slate = Color(0xFF1F2937);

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
          padding: const EdgeInsets.fromLTRB(6, 8, 12, 8),
          child: Row(
            children: [
              // 1. Chat: ikon polos slate, tanpa bingkai; spinner saat
              //    ruang chat sedang dibuka.
              IconButton(
                tooltip: tr('Chat dengan sanggar', 'Chat with the studio'),
                onPressed: _membukaChat ? null : _bukaChat,
                style: IconButton.styleFrom(
                  foregroundColor: _slate,
                  highlightColor: _slate.withValues(alpha: 0.08),
                  fixedSize: const Size(44, 44),
                  minimumSize: const Size(44, 44),
                  padding: EdgeInsets.zero,
                ),
                icon: _membukaChat
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _slate,
                        ),
                      )
                    : const Icon(Icons.chat_bubble_outline_rounded, size: 24),
              ),
              const SizedBox(width: 6),

              // 2. + Keranjang: garis & teks jingga.
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () => _bukaPaketTari(null),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _jingga,
                      side: const BorderSide(color: _jingga, width: 1.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        tr('+ Keranjang', '+ Cart'),
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // 3. Pesan Tarian (utama): pilih tarian -> checkout.
              Expanded(
                flex: 6,
                child: TombolGradien(
                  onPressed: () => _bukaPaketTari(null, langsungPesan: true),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tr('Pesan Tarian', 'Order Dance'),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 13.5,
                        letterSpacing: 0.2,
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
      fallback: tr('Tari Tradisional', 'Traditional Dance'),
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

    final youtubeUrl = item['youtube_url']?.toString().trim() ?? '';
    final isUnggulan = item['is_unggulan'] == true;
    final harga = hargaSatuTarian;
    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'nama_sanggar_english', 'english_name'],
      fallback: tr('Sanggar', 'Studio'),
    );

    final pageController = PageController();
    int currentPhotoIdx = 0;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return PemilikController(
          controllers: [pageController],
          child: StatefulBuilder(
            builder: (context, setSheetState) {
              return SafeArea(
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.85,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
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
                                                // Foto pertama memutar video
                                                // bila tarian punya tautan.
                                                final putarVideo =
                                                    idx == 0 &&
                                                    youtubeUrl.isNotEmpty;
                                                return GestureDetector(
                                                  onTap: putarVideo
                                                      ? () => bukaVideoYoutube(
                                                          context,
                                                          youtubeUrl,
                                                          title: nama,
                                                        )
                                                      : () => _showFullGallery(
                                                          tarianPhotos,
                                                          nama,
                                                          idx,
                                                        ),
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      GambarJaringan(
                                                        url,
                                                        saatGagal:
                                                            _karyaPlaceholder(),
                                                      ),
                                                      if (putarVideo)
                                                        Center(
                                                          child:
                                                              _tombolPutarVideo(),
                                                        ),
                                                    ],
                                                  ),
                                                );
                                              },
                                            )
                                          : youtubeUrl.isNotEmpty
                                          ? GestureDetector(
                                              onTap: () => bukaVideoYoutube(
                                                context,
                                                youtubeUrl,
                                                title: nama,
                                              ),
                                              child: Stack(
                                                fit: StackFit.expand,
                                                children: [
                                                  const ColoredBox(
                                                    color: Color(0xFFF3F4F6),
                                                  ),
                                                  Center(
                                                    child: _tombolPutarVideo(),
                                                  ),
                                                ],
                                              ),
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
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            size: 13,
                                            color: Color(0xFFD97706),
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            tr(
                                              'Tarian Unggulan',
                                              'Featured Dance',
                                            ),
                                            style: const TextStyle(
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

                              // Harga patokan (asli) / teks harga
                              HargaTeks(_teksHargaTarian(item), ukuran: 20),
                              const SizedBox(height: 14),

                              // Deskripsi / Sinopsis Tarian dengan ExpandableReadMoreText
                              Text(
                                tr(
                                  'Sinopsis & Deskripsi Tarian',
                                  'Dance Synopsis & Description',
                                ),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: _textDark,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ExpandableReadMoreText(
                                text: deskripsi.isNotEmpty
                                    ? deskripsi
                                    : tr(
                                        'Tarian tradisional khas dipersembahkan oleh $namaSanggar dengan koreografi autentik dan busana adat lengkap.',
                                        'A signature traditional dance presented by $namaSanggar with authentic choreography and complete traditional costumes.',
                                      ),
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
                                            tr(
                                              'Dikelola langsung oleh $namaSanggar',
                                              'Managed directly by $namaSanggar',
                                            ),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: _textDark,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          // Jaminan harga hanya untuk harga paket
                                          // asli, bukan harga awal bawaan.
                                          Text(
                                            harga != null
                                                ? tr(
                                                    'Harga terkunci & dijamin resmi oleh DisBud Depok',
                                                    'Price locked & officially guaranteed by DisBud Depok',
                                                  )
                                                : tr(
                                                    'Harga perkiraan, dikonfirmasi saat pemesanan',
                                                    'Estimated price, confirmed upon booking',
                                                  ),
                                            style: const TextStyle(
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
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        // Setinggi tombol "Beli Langsung".
                                        minimumSize: const Size(0, 46),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: Text(
                                        tr('+ Keranjang', '+ Cart'),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 2,
                                    child: TombolGradien(
                                      onPressed: () {
                                        Navigator.pop(context);
                                        _bukaPaketTari(
                                          item,
                                          langsungPesan: true,
                                        );
                                      },
                                      height: 46,
                                      child: Text(
                                        tr('Beli Langsung', 'Buy Now'),
                                        style: const TextStyle(fontSize: 13.5),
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
    final namaPaket =
        paket['nama_paket']?.toString() ??
        tr('Paket $durasi Bulan', '$durasi-Month Package');
    // Paket umum (bukan dari paket_kursus): jumlah pertemuan belum pasti.
    final umum = paket['_umum'] == true;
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
                        tr('$durasi Bulan', '$durasi Months'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _primaryDark,
                        ),
                      ),
                    ),
                    if (!umum) ...[
                      const SizedBox(width: 8),
                      Text(
                        tr('$pertemuan Pertemuan', '$pertemuan Sessions'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: _textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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
                  harga > 0
                      ? formatRupiah(harga)
                      : tr(
                          'Biaya ditanyakan ke sanggar',
                          'Ask the studio for fees',
                        ),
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
                        umum
                            ? tr(
                                'Latihan rutin selama $durasi bulan',
                                'Regular practice over $durasi months',
                              )
                            : tr(
                                '$pertemuan kali pertemuan selama $durasi bulan',
                                '$pertemuan sessions over $durasi months',
                              ),
                      ),
                      const SizedBox(height: 6),
                      _detailPaketRow(
                        Icons.person_outline,
                        pelatih != null
                            ? tr('Pelatih: $pelatih', 'Instructor: $pelatih')
                            : tr(
                                'Bimbingan intensif bersama pelatih tari profesional',
                                'Intensive coaching with professional dance instructors',
                              ),
                      ),
                      const SizedBox(height: 6),
                      _detailPaketRow(
                        Icons.calendar_month_outlined,
                        jadwal != null
                            ? tr('Latihan $jadwal', 'Practice $jadwal')
                            : tr(
                                'Jadwal latihan dikonfirmasi langsung dengan sanggar',
                                'Practice schedule confirmed directly with the studio',
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                TombolGradien(
                  width: double.infinity,
                  onPressed: () {
                    Navigator.pop(context);
                    _daftarKursus(namaPaket, pertemuan);
                  },
                  child: Text(
                    tr('Daftar Kursus Ini', 'Register for This Course'),
                    style: const TextStyle(fontSize: 14),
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
    return const SizedBox(
      width: double.infinity,
      height: 8,
      child: ColoredBox(color: _bgGrey),
    );
  }
}

/// Teks yang mengisi sisa tinggi kartu: sebanyak baris yang muat (maks
/// [maks]), sisanya "…". Tanpa ini kartu ber-childAspectRatio tetap
/// menyisakan celah kosong (deskripsi pendek) atau overflow (panjang).
class _TeksPengisi extends StatelessWidget {
  const _TeksPengisi(this.teks, {required this.gaya});

  final String teks;
  final TextStyle gaya;

  static const maks = 3;

  @override
  Widget build(BuildContext context) {
    if (teks.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, c) {
        final tinggiBaris =
            MediaQuery.textScalerOf(context).scale(gaya.fontSize ?? 14) *
            (gaya.height ?? 1.2);
        final baris = (c.maxHeight / tinggiBaris).floor().clamp(0, maks);
        if (baris == 0) return const SizedBox.shrink();
        return Text(
          teks,
          maxLines: baris,
          overflow: TextOverflow.ellipsis,
          style: gaya,
        );
      },
    );
  }
}
