import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import '../chat/chat_room_screen.dart';
import '../services/chat_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/app_localizations.dart';
import '../utils/harga.dart';
import 'pilih_paket_screen.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/bagian_lazy.dart';
import '../widgets/galeri_layar_penuh.dart';
import '../widgets/ulasan_publik_section.dart';
import '../services/ulasan_publik_service.dart';
import '../services/sanggar_service.dart';
import '../services/auth_service.dart';
import '../services/take_down_service.dart';
import '../widgets/take_down.dart';
import '../utils/localized_data.dart';
import '../l10n/localized_text.dart';
import '../services/whatsapp_helper.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/rute_ringan.dart';
import 'detail_sanggar_widgets/gaya_sanggar.dart';
import 'detail_sanggar_widgets/sanggar_bottom_bar.dart';
import 'detail_sanggar_widgets/sanggar_gagal_dimuat.dart';
import 'detail_sanggar_widgets/sanggar_harga_judul.dart';
import 'detail_sanggar_widgets/sanggar_hero_carousel.dart';
import 'detail_sanggar_widgets/sanggar_kartu_merchant.dart';
import 'detail_sanggar_widgets/sanggar_katalog_tarian.dart';
import 'detail_sanggar_widgets/sanggar_kontak_section.dart';
import 'detail_sanggar_widgets/sanggar_kursus_section.dart';
import 'detail_sanggar_widgets/sanggar_layanan_section.dart';
import 'detail_sanggar_widgets/sanggar_lokasi_section.dart';
import 'detail_sanggar_widgets/sanggar_prestasi_section.dart';
import 'detail_sanggar_widgets/sanggar_tentang_section.dart';
import 'detail_sanggar_widgets/sheet_detail_kursus.dart';
import 'detail_sanggar_widgets/sheet_detail_tarian.dart';

// Tampilan tiap bagian ada di detail_sanggar_widgets/; layar ini
// memegang data (Supabase), aksi (pesan, chat, WhatsApp, take down),
// dan menyusun bagian-bagian tersebut.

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
  ///
  /// Indeks pil "1/N" carousel dirapikan oleh [SanggarHeroCarousel]
  /// sendiri saat galeri menyusut.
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
  }

  // ============================================================
  // GALLERY COLLECTIONS
  // ============================================================
  //
  // Dihitung sekali per data (dan per bahasa, karena nama tarian
  // dilokalkan), bukan di setiap build. Cache dikosongkan di loadData.

  ({String bahasa, List<KoleksiFoto> koleksi, List<String> semua, Map<String, String> keterangan})?
  _cacheGaleri;

  ({List<KoleksiFoto> koleksi, List<String> semua, Map<String, String> keterangan}) get _galeri {
    final bahasa = Localizations.localeOf(context).languageCode;
    final cache = _cacheGaleri;
    if (cache != null && cache.bahasa == bahasa) {
      return (koleksi: cache.koleksi, semua: cache.semua, keterangan: cache.keterangan);
    }

    final koleksi = _hitungFotoCollections();
    final keterangan = _hitungFotoKeterangan();
    final semua = <String>[];
    final seen = <String>{};
    for (final col in koleksi) {
      for (final u in col.urls) {
        if (seen.add(u)) semua.add(u);
      }
    }
    _cacheGaleri = (bahasa: bahasa, koleksi: koleksi, semua: semua, keterangan: keterangan);
    return (koleksi: koleksi, semua: semua, keterangan: keterangan);
  }

  Map<String, String> _hitungFotoKeterangan() {
    if (sanggar == null) return {};
    final captions = <String, String>{};
    final l10n = AppLocalizations.of(context);
    final nama = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'english_name'],
      fallback: l10n.translate('defaultStudioName'),
    );

    // 1. Foto Utama Sanggar
    final urlUtama = sanggar!['foto_url']?.toString().trim() ?? '';
    if (urlUtama.isNotEmpty) {
      captions[urlUtama] = tr(
        'Foto profil utama $nama',
        'Main profile photo of $nama',
      );
    }

    // 2. Foto Grup Tari
    final urlGrup = sanggar!['foto_grup_url']?.toString().trim() ?? '';
    if (urlGrup.isNotEmpty) {
      captions[urlGrup] = tr(
        'Grup tari dan anggota penari $nama',
        'Dance troupe and performers of $nama',
      );
    }

    // 3. Foto Ketua Sanggar
    final urlKetua = sanggar!['foto_ketua_url']?.toString().trim() ?? '';
    if (urlKetua.isNotEmpty) {
      final pic = _namaPicSanggar().trim();
      captions[urlKetua] = pic.isNotEmpty
          ? tr('Ketua / Pimpinan Sanggar: $pic', 'Studio Leader: $pic')
          : tr('Pimpinan dan pengelola Sanggar $nama', 'Studio leader and management of $nama');
    }

    // 4. Foto Galeri Beranda (Aktivitas)
    for (final item in foto) {
      final u = item['foto_url']?.toString().trim() ?? '';
      if (u.isNotEmpty && !captions.containsKey(u)) {
        final ket = item['keterangan']?.toString().trim() ?? '';
        captions[u] = ket.isNotEmpty
            ? ket
            : tr(
                'Dokumentasi aktivitas dan latihan $nama',
                'Activity and rehearsal documentation of $nama',
              );
      }
    }

    // 5. Foto Tarian
    for (final item in karya) {
      final karyaId = item['id']?.toString().trim() ?? '';
      if (karyaId.isEmpty) continue;
      final namaTari = localizedDataValue(
        context,
        item,
        idKeys: const ['nama_karya', 'nama_tari', 'nama'],
        enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
        fallback: tr('Tari', 'Dance'),
      ).toString().trim();

      final deskripsi = localizedDataValue(
        context,
        item,
        idKeys: const ['deskripsi'],
        enKeys: const ['deskripsi_en'],
        fallback: '',
      ).toString().trim();

      final captionTari = deskripsi.isNotEmpty
          ? '$namaTari · $deskripsi'
          : tr('Dokumentasi pertunjukan karya tari $namaTari', 'Performance documentation of $namaTari dance');

      final urlsTari = <String>[
        ...?fotoTarian[karyaId],
        if (item['foto_url'] != null) item['foto_url'].toString().trim(),
      ];
      for (final u in urlsTari) {
        if (u.isNotEmpty && !captions.containsKey(u)) {
          captions[u] = captionTari;
        }
      }
    }

    return captions;
  }

  List<KoleksiFoto> _hitungFotoCollections() {
    if (sanggar == null) return [];
    final collections = <KoleksiFoto>[];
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
      collections.add((judul: title, urls: urls));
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

  /// Nama ketua / PIC sanggar; kosong bila tidak diisi.
  String _namaPicSanggar() =>
      sanggar!['nama_pic']?.toString() ??
      localizedDataValue(
        context,
        sanggar!,
        idKeys: const ['ketua_sanggar'],
        enKeys: const ['ketua_sanggar_en'],
        fallback: '',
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

  void _hubungiWhatsApp({String? topik, String? targetNomor}) async {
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

    final namaPic = _namaPicSanggar();

    String? nomor = targetNomor;
    if (nomor == null || nomor.isEmpty) {
      final parsed = WhatsAppHelper.parseNumbers(
        sanggar!['nomor_pic'] ??
            sanggar!['no_wa'] ??
            sanggar!['whatsapp_url'] ??
            sanggar!['whatsapp'] ??
            sanggar!['no_telepon'] ??
            sanggar!['telepon'],
        sanggar!['nomor_pic_2'] ?? sanggar!['no_wa_2'],
      );
      nomor = parsed.primary;
    }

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
    final success = await WhatsAppHelper.launchWhatsApp(
      nomor,
      message:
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

  void _daftarKursus(String namaPaket, Object pertemuan) {
    _hubungiWhatsApp(
      topik:
          'Saya tertarik mendaftar Kursus Tari $namaPaket ($pertemuan Pertemuan). Mohon informasi jadwal dan pendaftarannya.',
    );
  }

  /// Galeri layar penuh (widgets/galeri_layar_penuh.dart). Tanpa [info]:
  /// nama sanggar, rentang harga paket, dan tombol Pesan Tarian.
  void _showFullGallery(
    List<String> urls,
    int initialIndex, {
    String? title,
    InfoGaleri? info,
    Map<String, String>? kategoriPerFoto,
  }) {
    final s = sanggar;
    final galeri = _galeri;
    final mapKategori = Map<String, String>.from(kategoriPerFoto ?? const {});
    if (mapKategori.isEmpty) {
      for (final col in galeri.koleksi) {
        for (final u in col.urls) {
          mapKategori.putIfAbsent(u, () => col.judul);
        }
      }
    }

    bukaGaleriLayarPenuh(
      context,
      foto: urls,
      indeksAwal: initialIndex,
      judul: title,
      kategoriPerFoto: mapKategori,
      fotoUlasan: fotoDariUlasan(ulasan.ulasan),
      info:
          info ??
          (s != null
              ? InfoGaleri(
                  judul: localizedDataValue(
                    context,
                    s,
                    idKeys: const ['nama_sanggar'],
                    enKeys: const [
                      'nama_sanggar_en',
                      'nama_sanggar_english',
                      'english_name',
                    ],
                    fallback: tr('Sanggar', 'Studio'),
                  ),
                  harga: _teksHargaSanggar(),
                  labelAksi: tr('Pesan Tarian', 'Order Dance'),
                  onAksi: () => _bukaPaketTari(null, langsungPesan: true),
                )
              : null),
    );
  }

  // ============================================================
  // DETAIL ETALASE TARIAN & PAKET KURSUS (Bottom Sheet)
  // ============================================================

  void _lihatDetailTarian(Map<String, dynamic> item) {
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
    ).trim();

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

    final namaSanggar = localizedDataValue(
      context,
      sanggar!,
      idKeys: const ['nama_sanggar'],
      enKeys: const ['nama_sanggar_en', 'nama_sanggar_english', 'english_name'],
      fallback: tr('Sanggar', 'Studio'),
    );

    bukaSheetDetailTarian(
      context,
      nama: nama,
      deskripsi: deskripsi,
      foto: tarianPhotos,
      youtubeUrl: item['youtube_url']?.toString().trim() ?? '',
      isUnggulan: item['is_unggulan'] == true,
      namaSanggar: namaSanggar,
      teksHarga: _teksHargaTarian(item),
      hargaTerjamin: hargaSatuTarian != null,
      onTapFoto: (sheetContext, idx) => _showFullGallery(
        tarianPhotos,
        idx,
        title: nama,
        info: InfoGaleri(
          judul: nama,
          harga: _teksHargaTarian(item),
          labelAksi: tr('Beli Langsung', 'Buy Now'),
          // Tutup juga lembar detail tarian.
          onAksi: () {
            Navigator.pop(sheetContext);
            _bukaPaketTari(item, langsungPesan: true);
          },
        ),
      ),
      onKeranjang: () => _bukaPaketTari(item, langsungPesan: false),
      onBeliLangsung: () => _bukaPaketTari(item, langsungPesan: true),
    );
  }

  void _lihatDetailKursus(Map<String, dynamic> paket) {
    bukaSheetDetailKursus(context, paket: paket, onDaftar: _daftarKursus);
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
        body: Center(
          child: CircularProgressIndicator(color: PaletSanggar.primary),
        ),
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
              color: PaletSanggar.textDark,
            ),
          ),
        ),
        body: SanggarGagalDimuat(
          onCobaLagi: () {
            setState(() => isLoading = true);
            loadData();
          },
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

    final latitude = (sanggar!['latitude'] as num?)?.toDouble();
    final longitude = (sanggar!['longitude'] as num?)?.toDouble();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: PaletSanggar.textDark),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          namaSanggar,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: PaletSanggar.textDark,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: const [CartIconButton(), SizedBox(width: 4)],
      ),
      body: KembaliKeAtas(
        child: RefreshIndicator(
          color: PaletSanggar.primary,
          onRefresh: loadData,
          // Bagian dibangun lazily (lihat widgets/bagian_lazy.dart).
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverBagianLazy([
                // ── 1. Hero Image Carousel (Tokopedia Edge-to-Edge with 1/N badge) ──
                (_) {
                  final galeri = _galeri;
                  return SanggarHeroCarousel(
                    koleksi: galeri.koleksi,
                    semuaFoto: galeri.semua,
                    captions: galeri.keterangan,
                    isAdmin: _isAdmin,
                    onBukaGaleri: (foto, indeks) => _showFullGallery(
                      foto,
                      indeks,
                    ),
                    onTakeDownFoto: _takeDownFoto,
                  );
                },

                // ── 2. PDP Main Pricing & Product Title (Tokopedia Style) ──
                (_) => SanggarHargaJudul(
                  teksHarga: _teksHargaSanggar(),
                  nama: namaSanggar,
                  tagline: tagline,
                  alamat: alamatSanggar,
                  grade: sanggar!['grade']?.toString(),
                  ratingAverage: ratingAverage,
                  ratingCount: ratingCount,
                  terjual: _terjual,
                  latitude: latitude,
                  longitude: longitude,
                ),

                // Spacer
                (_) => const PembatasBagian(),

                // ── 3. Official Store Merchant Card ──
                (_) {
                  final logoUrl = sanggar!['logo_url']?.toString().trim() ?? '';
                  return SanggarKartuMerchant(
                    nama: namaSanggar,
                    logoUrl: logoUrl,
                    namaPic: _namaPicSanggar(),
                    onBukaLogo: () =>
                        _showFullGallery([logoUrl], 0, title: namaSanggar),
                    onChat: _bukaChat,
                  );
                },

                // Spacer
                (_) => const PembatasBagian(),

                // ── 5. Katalog Tarian Unggulan (Tokopedia Catalog Cards) ──
                (_) => SanggarKatalogTarian(
                  karya: karya,
                  isAdmin: _isAdmin,
                  teksHarga: _teksHargaTarian,
                  onLihatDetail: _lihatDetailTarian,
                  onPesan: (item) => _bukaPaketTari(item, langsungPesan: true),
                  onTakeDown: _takeDownKarya,
                ),

                // Spacer
                (_) => const PembatasBagian(),

                // ── 6. Kursus & Latihan Tari (Grid Etalase Paket Kursus) ──
                //    Tanpa kelas di paket_kursus: paket umum + tanya ke sanggar.
                (_) => SanggarKursusSection(
                  paketKursus: paketKursus,
                  onLihatDetail: _lihatDetailKursus,
                  onDaftar: _daftarKursus,
                ),

                // Spacer
                (_) => const PembatasBagian(),

                // ── 7. Fasilitas & Layanan ──
                (_) => SanggarLayananSection(
                  layanan: localizedDataList(
                    context,
                    sanggar!,
                    idKeys: const ['layanan'],
                    enKeys: const [
                      'layanan_en',
                      'services_en',
                      'layanan_english',
                    ],
                  ),
                ),

                // Spacer
                (_) => const PembatasBagian(),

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
                (_) => const PembatasBagian(),

                // ── 9. Tentang Sanggar & Prestasi ──
                (_) => SanggarTentangSection(deskripsi: deskripsi),

                if (prestasi.isNotEmpty) ...[
                  (_) => const PembatasBagian(),
                  (_) => SanggarPrestasiSection(prestasi: prestasi),
                ],

                // Spacer
                (_) => const PembatasBagian(),

                // ── Lokasi Sanggar & Petunjuk Arah Google Maps ──
                (_) => SanggarLokasiSection(
                  namaSanggar: namaSanggar,
                  alamatSanggar: alamatSanggar,
                  latitude: latitude,
                  longitude: longitude,
                ),

                // Spacer
                (_) => const PembatasBagian(),

                // ── 10. Kontak & Media Sosial ──
                (_) => SanggarKontakSection(
                  sanggar: sanggar!,
                  namaSanggar: namaSanggar,
                  alamatSanggar: alamatSanggar,
                  onWhatsApp: ([targetNomor]) =>
                      _hubungiWhatsApp(targetNomor: targetNomor),
                ),

                // Bottom padding so content is not obscured by sticky bottom bar
                (_) => const SizedBox(height: 100),
              ]),
            ],
          ),
        ),
      ),

      // ── 11. Tokopedia Sticky Bottom Action Bar ──
      bottomNavigationBar: SanggarBottomBar(
        membukaChat: _membukaChat,
        onChat: _bukaChat,
        onKeranjang: () => _bukaPaketTari(null),
        onPesan: () => _bukaPaketTari(null, langsungPesan: true),
      ),
    );
  }
}
