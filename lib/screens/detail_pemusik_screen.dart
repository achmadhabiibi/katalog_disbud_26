import 'dart:async';

import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/harga.dart';
import '../widgets/daftar_fasilitas.dart';
import '../widgets/harga_teks.dart';

import 'edit_pemusik_screen.dart';
import 'booking_pemusik_screen.dart';
import '../widgets/bagian_lazy.dart';
import '../widgets/expandable_read_more_text.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/kilau_memuat.dart';
import '../widgets/galeri_layar_penuh.dart';
import '../widgets/rute_ringan.dart';
import '../admin/kelola_produk_pemusik_screen.dart';
import '../admin/admin_upload_gambar_pemusik_screen.dart';
import '../chat/chat_room_screen.dart';
import '../services/chat_service.dart';
import '../utils/etalase_pemusik.dart';
import '../utils/localized_data.dart';
import '../services/whatsapp_helper.dart';
import '../services/maps_launcher_helper.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/kartu_kontak.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/ulasan_publik_section.dart';
import '../widgets/terjual_teks.dart';
import '../services/ulasan_publik_service.dart';
import '../services/pemusik_service.dart';
import '../services/auth_service.dart';
import '../services/take_down_service.dart';
import '../models/komunitas.dart';
import '../admin/form_komunitas_screen.dart';
import '../widgets/take_down.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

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
  bool _pengalamanTerbuka = false;
  bool loadingProduk = true;
  bool _loadingFotoPemusik = true;
  bool isAdmin = false;
  String? _fotoGalat;

  List<Map<String, dynamic>> produkList = [];
  List<Map<String, dynamic>> fotoAlatMusikList = [];
  List<Map<String, dynamic>> fotoPenampilanList = [];
  bool showAllKarya = false;

  final PageController _heroCarouselController = PageController();
  // Indeks foto hero: hanya pil "1/N" yang mendengarkan, jadi geser
  // carousel tidak membangun ulang seluruh halaman.
  final ValueNotifier<int> _indeksCarousel = ValueNotifier<int>(0);
  int _selectedCategoryIndex = 0;

  double? minHargaProduk;
  double? maxHargaProduk;

  // Query Supabase mulai SEKARANG (tanpa menambah latensi), tetapi
  // hasilnya baru di-setState setelah transisi masuk selesai: tidak
  // ada rebuild seluruh halaman di tengah animasi. Beberapa hasil
  // yang tiba bersamaan digabung Flutter dalam satu frame.
  final Completer<void> _transisiSelesai = Completer<void>();
  bool _transisiDipantau = false;

  @override
  void initState() {
    super.initState();
    item = widget.pemusik;
    _loadProduk();
    _loadFotoPemusik();
    _loadUlasan();
    _mulaiTerjual();
    _checkAdmin();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_transisiDipantau) {
      _transisiDipantau = true;
      tungguTransisiMasuk(context).then((_) {
        if (!_transisiSelesai.isCompleted) _transisiSelesai.complete();
      });
    }
  }

  /// setState yang menunggu transisi masuk selesai lebih dulu.
  Future<void> _terapkan(VoidCallback ubah) async {
    await _transisiSelesai.future;
    if (mounted) setState(ubah);
  }

  // Ulasan semua pembeli untuk pemusik/komunitas ini (bukan hanya
  // milik akun yang login); gagal dimuat = tampil "Belum ada ulasan".
  RingkasanUlasan _ulasan = RingkasanUlasan.kosong;
  bool _memuatUlasan = true;

  Future<void> _loadUlasan() async {
    final id = item['id']?.toString().trim() ?? '';
    final hasil = id.isEmpty
        ? RingkasanUlasan.kosong
        : await UlasanPublikService.pemusikAtauKomunitas(id);
    await _terapkan(() {
      _ulasan = hasil;
      _memuatUlasan = false;
    });
  }

  // "Terjual X": pesanan selesai dari semua pembeli, diperbarui
  // real-time (PemusikService.dengarTerjual). null = belum dimuat.
  int? _terjual;
  RealtimeChannel? _terjualChannel;

  void _mulaiTerjual() {
    final id = item['id']?.toString().trim() ?? '';
    if (id.isEmpty) return;
    _muatTerjual(id);
    _terjualChannel = PemusikService.dengarTerjual(
      pemusikId: id,
      onBerubah: () => _muatTerjual(id),
    );
  }

  Future<void> _muatTerjual(String id) async {
    try {
      final jumlah = await PemusikService.getSoldQuantityCount(id);
      await _terapkan(() => _terjual = jumlah);
    } catch (e) {
      // Gagal dimuat (jaringan / migrasi belum dijalankan): disembunyikan.
      debugPrint('[Terjual] pemusik $id: $e');
    }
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

  // ============================================================
  // CEK ADMIN
  // ============================================================

  Future<void> _checkAdmin() async {
    // Admin Pusat saja (email admin utama atau role admin), sama dengan
    // AuthService.isAdmin; gagal dicek = bukan admin.
    final admin = await AuthService().isAdmin();
    await _terapkan(() => isAdmin = admin);
  }

  // ============================================================
  // LOAD PRODUK PEMUSIK
  // ============================================================

  Future<void> _loadProduk() async {
    try {
      final data = await supabase
          .from('pemusik_karya')
          .select()
          .eq(_isKomunitas ? 'komunitas_id' : 'pemusik_id', item['id'])
          .order('urutan', ascending: true);

      final list = List<Map<String, dynamic>>.from(data);

      await _terapkan(() {
        _setProduk(list);
        loadingProduk = false;
      });
    } catch (e) {
      debugPrint('LOAD PRODUK PEMUSIK ERROR: $e');
      await _terapkan(() {
        produkList = [];
        loadingProduk = false;
      });
    }
  }

  // ============================================================
  // LOAD FOTO PEMUSIK (ALAT MUSIK & PENAMPILAN)
  // ============================================================

  Future<void> _loadFotoPemusik() async {
    await _terapkan(() => _loadingFotoPemusik = true);
    try {
      final ownerColumn = _isKomunitas ? 'komunitas_id' : 'pemusik_id';
      final results = await Future.wait([
        supabase
            .from('pemusik_foto')
            .select('id, foto_url, keterangan, urutan')
            .eq(ownerColumn, item['id'])
            .eq('jenis_foto', 'alat_musik')
            .order('urutan', ascending: true),
        supabase
            .from('pemusik_foto')
            .select('id, foto_url, keterangan, urutan')
            .eq(ownerColumn, item['id'])
            .eq('jenis_foto', 'penampilan')
            .order('urutan', ascending: true),
      ]);

      await _terapkan(() {
        fotoAlatMusikList = List<Map<String, dynamic>>.from(results[0] as List);
        fotoPenampilanList = List<Map<String, dynamic>>.from(
          results[1] as List,
        );
        _loadingFotoPemusik = false;
        _fotoGalat = null;
      });
    } catch (e) {
      debugPrint('LOAD FOTO PEMUSIK ERROR: $e');
      await _terapkan(() {
        fotoAlatMusikList = [];
        fotoPenampilanList = [];
        _loadingFotoPemusik = false;
        _fotoGalat = pesanGalatUmum(e);
      });
    }
  }

  /// Ganti daftar produk beserta rentang harganya (panggil di setState).
  void _setProduk(List<Map<String, dynamic>> list) {
    double? minP;
    double? maxP;
    for (final p in list) {
      final h = _toDouble(p['harga']);
      if (h > 0) {
        if (minP == null || h < minP) minP = h;
        if (maxP == null || h > maxP) maxP = h;
      }
    }
    produkList = list;
    minHargaProduk = minP;
    maxHargaProduk = maxP;
  }

  // ============================================================
  // TAKE DOWN KONTEN (ADMIN PUSAT)
  // ============================================================

  /// Take down satu foto galeri. URL yang sama bisa dipakai beberapa
  /// sumber (foto utama, foto alat musik / penampilan, sampul karya):
  /// semuanya dibersihkan agar foto benar-benar hilang dari halaman,
  /// lalu berkasnya dihapus dari Storage.
  Future<void> _takeDownFoto(String url) async {
    bool sama(Object? nilai) => nilai?.toString().trim() == url;

    final fotoUtama = sama(item['foto_url']);
    final barisFoto = [
      ...fotoAlatMusikList,
      ...fotoPenampilanList,
    ].where((f) => sama(f['foto_url'])).toList();
    final produkTerdampak = produkList
        .where((p) => sama(p['foto_url']))
        .toList();

    final hasil = await jalankanTakeDown(context, () async {
      if (fotoUtama) {
        await TakeDownService.ubahBaris(
          _isKomunitas ? 'komunitas_pemusik' : 'pemusik',
          item['id'],
          {'foto_url': null},
        );
      }
      for (final f in barisFoto) {
        await TakeDownService.hapusBaris('pemusik_foto', f['id']);
      }
      for (final p in produkTerdampak) {
        await TakeDownService.ubahBaris('pemusik_karya', p['id'], {
          'foto_url': null,
        });
      }
      await TakeDownService.hapusBerkas([url]);
    });

    if (!mounted || hasil == null) return;
    // Gagal di tengah jalan: sebagian sumber mungkin sudah berubah.
    if (hasil == false) {
      await Future.wait([_loadProduk(), _loadFotoPemusik()]);
      return;
    }

    // List baru (bukan diubah di tempat): cache galeri dihitung ulang.
    setState(() {
      if (fotoUtama) item = {...item, 'foto_url': null};
      fotoAlatMusikList = fotoAlatMusikList
          .where((f) => !sama(f['foto_url']))
          .toList();
      fotoPenampilanList = fotoPenampilanList
          .where((f) => !sama(f['foto_url']))
          .toList();
      _setProduk([
        for (final p in produkList)
          sama(p['foto_url']) ? {...p, 'foto_url': null} : p,
      ]);
    });
    _rapikanIndeksCarousel();
  }

  /// Take down satu karya / jasa (pemusik_karya) beserta fotonya.
  Future<void> _takeDownProduk(Map<String, dynamic> produk) async {
    final id = produk['id'];
    if (id == null) return;

    final hasil = await jalankanTakeDown(context, () async {
      await TakeDownService.hapusBaris('pemusik_karya', id);
      await TakeDownService.hapusBerkas([produk['foto_url']?.toString()]);
    });
    if (!mounted || hasil != true) return;

    setState(() {
      _setProduk(produkList.where((p) => p['id'] != id).toList());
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
  // EDIT & HAPUS PEMUSIK
  // ============================================================

  Future<void> _bukaEdit() async {
    if (_isKomunitas) {
      await Navigator.push<String>(
        context,
        ruteRingan(
          (_) => FormKomunitasScreen(komunitas: Komunitas.fromMap(item)),
        ),
      );
      if (!mounted) return;
      try {
        final updated = await supabase
            .from('komunitas_pemusik')
            .select()
            .eq('id', item['id'])
            .single();
        if (mounted) setState(() => item = Map<String, dynamic>.from(updated));
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${tr('Gagal memuat perubahan komunitas', 'Failed to reload community')}: '
                '${pesanGalatUmum(e)}',
              ),
            ),
          );
        }
      }
      await Future.wait([_loadProduk(), _loadFotoPemusik()]);
      return;
    }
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
    final nama = _namaPenyedia;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _isKomunitas
              ? tr('Hapus komunitas?', 'Delete community?')
              : tr('Hapus pemusik?', 'Delete musician?'),
        ),
        content: Text(
          tr(
            'Data "$nama" akan dihapus permanen, termasuk semua produk '
                'etalasenya.',
            '"$nama" will be permanently deleted, including all of its showcase products.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (!mounted) return;

    setState(() => deleting = true);

    try {
      if (_isKomunitas) {
        await supabase.from('komunitas_pemusik').delete().eq('id', item['id']);
      } else {
        await supabase
            .from('pemusik_karya')
            .delete()
            .eq('pemusik_id', item['id']);
        await supabase.from('pemusik').delete().eq('id', item['id']);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Data pemusik berhasil dihapus',
              'Musician deleted successfully',
            ),
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menghapus: ${pesanGalatUmum(e)}',
              'Failed to delete: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  // ============================================================
  // KELOLA PRODUK ADMIN & BOOKING
  // ============================================================

  Future<void> _bukaKelolaProduk() async {
    final nama = _namaPenyedia;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KelolaProdukPemusikScreen(
          pemusikId: item['id'].toString(),
          namaPemusik: nama,
          komunitas: _isKomunitas,
        ),
      ),
    );

    if (!mounted) return;
    await _loadProduk();
  }

  Future<void> _bukaKelolaFoto() async {
    if (_isKomunitas) {
      await _bukaEdit();
      return;
    }
    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : tr('Pemusik', 'Musician');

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

  // Halaman ini juga dipakai untuk komunitas (baris komunitas_pemusik).
  // Id komunitas harus masuk komunitas_id, bukan pemusik_id -- kalau
  // tertukar, insert keranjang ditolak FK keranjang_pemusik_id_fkey.
  bool get _isKomunitas =>
      item.containsKey('nama_komunitas') && !item.containsKey('nama_musisi');

  String get _namaPenyedia =>
      (_isKomunitas ? item['nama_komunitas'] : item['nama_musisi'])
          ?.toString() ??
      'Pemusik';

  /// Pesan [produk] (null = tanpa produk terpilih). Seperti Tokopedia:
  /// [langsungPesan] (Beli Langsung) berlanjut ke Checkout untuk pesanan
  /// ini saja; false = + Keranjang.
  Future<void> _bukaBookingProduk(
    Map<String, dynamic>? produk, {
    bool langsungPesan = true,
  }) async {
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk memesan layanan musik.',
        'Sign in first to order music services.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    final judul = produk?['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk!['judul_karya'].toString()
        : 'Produk Musik';

    final instrumen = _arrayToString(produk?['instrumen']);

    await Navigator.push(
      context,
      ruteRingan(
        (_) => BookingPemusikScreen(
          providerId: item['id']?.toString() ?? '',
          nama: _namaPenyedia,
          komunitas: _isKomunitas,
          produkNama: produk == null ? null : judul,
          produkInstrumen: instrumen.isEmpty ? null : instrumen,
          produkId: produk?['id']?.toString(),
          produkHarga: produk == null ? null : _toDouble(produk['harga']),
          // Semua karya / jasa pemusik: bisa diganti di formulir pesanan.
          pilihanProduk: produkList,
          langsungPesan: langsungPesan,
        ),
      ),
    );
  }

  // ============================================================
  // GALLERY COLLECTIONS
  // ============================================================

  // Dihitung ulang hanya bila sumbernya berganti (list baru dari
  // loader / item hasil edit), bukan di setiap build.
  List<Object>? _sumberGaleri;
  ({List<Map<String, dynamic>> koleksi, List<String> semua})? _cacheGaleri;

  ({List<Map<String, dynamic>> koleksi, List<String> semua}) get _galeri {
    final sumber = <Object>[
      item,
      fotoAlatMusikList,
      fotoPenampilanList,
      produkList,
    ];
    final lama = _sumberGaleri;
    final cache = _cacheGaleri;
    if (cache != null &&
        lama != null &&
        List.generate(
          sumber.length,
          (i) => identical(sumber[i], lama[i]),
        ).every((sama) => sama)) {
      return cache;
    }

    final koleksi = _hitungFotoCollections();
    final semua = <String>[];
    final seen = <String>{};
    for (final col in koleksi) {
      for (final u in col['urls'] as List<String>) {
        if (seen.add(u)) semua.add(u);
      }
    }
    _sumberGaleri = sumber;
    return _cacheGaleri = (koleksi: koleksi, semua: semua);
  }

  List<Map<String, dynamic>> get _fotoCollections => _galeri.koleksi;

  List<String> get _allFlattenedPhotos => _galeri.semua;

  List<Map<String, dynamic>> _hitungFotoCollections() {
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
    addCollection(tr('Utama', 'Main'), [item['foto_url']]);

    if (_isKomunitas) {
      final fotoPerKategori = <String, List<String>>{};
      for (final foto in [...fotoAlatMusikList, ...fotoPenampilanList]) {
        final url = foto['foto_url']?.toString().trim() ?? '';
        if (url.isEmpty) continue;
        final kategori = foto['keterangan']?.toString().trim();
        final title = kategori == null || kategori.isEmpty
            ? tr('Foto Komunitas', 'Community Photos')
            : kategori;
        fotoPerKategori.putIfAbsent(title, () => []).add(url);
      }
      for (final entry in fotoPerKategori.entries) {
        addCollection(entry.key, entry.value);
      }
      final karyaUrls = [
        for (final karya in produkList)
          if (karya['foto_url'] != null) karya['foto_url'],
      ];
      addCollection(tr('Karya Musik', 'Music Works'), karyaUrls);
      return collections;
    }

    // 2. Foto Alat Musik (dikelompokkan per instrumen)
    final Map<String, List<String>> alatMap = {};
    for (final f in fotoAlatMusikList) {
      final alat = f['keterangan']?.toString().split(' | ').first.trim() ?? '';
      final url = f['foto_url']?.toString().trim() ?? '';
      if (url.isNotEmpty) {
        final key = alat.isNotEmpty
            ? alat
            : tr('Alat Musik', 'Musical Instruments');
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
    addCollection(tr('Penampilan', 'Performances'), penampilanUrls);

    // 4. Foto Karya / Portofolio
    final karyaUrls = <String>[];
    for (final p in produkList) {
      final url = p['foto_url']?.toString().trim() ?? '';
      if (url.isNotEmpty) karyaUrls.add(url);
    }
    addCollection(tr('Portofolio', 'Portfolio'), karyaUrls);

    return collections;
  }

  /// Galeri layar penuh (widgets/galeri_layar_penuh.dart). Tanpa [info]:
  /// nama pemusik, rentang harga produk, dan tombol Pesan Pemusik.
  void _showFullGallery(
    List<String> urls,
    String title,
    int initialIndex, {
    InfoGaleri? info,
  }) {
    final produk = _produkUtama;
    bukaGaleriLayarPenuh(
      context,
      foto: urls,
      indeksAwal: initialIndex,
      judul: title,
      fotoUlasan: fotoDariUlasan(_ulasan.ulasan),
      info:
          info ??
          InfoGaleri(
            judul: localizedDataValue(
              context,
              item,
              idKeys: const ['nama_komunitas', 'nama_musisi', 'nama_panggung'],
              enKeys: const [
                'nama_musisi_en',
                'nama_panggung_en',
                'english_name',
              ],
              fallback: _namaPenyedia,
            ),
            harga: _teksHargaPemusik(),
            labelAksi: tr('Pesan Pemusik', 'Order Musician'),
            onAksi: () => _bukaBookingProduk(produk),
          ),
    );
  }

  /// Produk tombol pesan utama: produk berharga pertama, lalu produk
  /// pertama (null bila belum ada produk).
  Map<String, dynamic>? get _produkUtama {
    for (final p in produkList) {
      if (_toDouble(p['harga']) > 0) return p;
    }
    return produkList.isEmpty ? null : produkList.first;
  }

  // ============================================================
  // HELPERS
  // ============================================================

  /// Rentang harga produk asli; tanpa produk berharga -> harga_label
  /// pemusik -> teks harga bawaan.
  String _teksHargaPemusik() => teksHarga(
    min: minHargaProduk,
    max: maxHargaProduk,
    label: [item['harga_label']],
  );

  /// Harga satu produk; harga 0 -> harga_label pemusik / teks bawaan.
  String _teksHargaProduk(double harga) => teksHarga(
    min: harga > 0 ? harga : null,
    max: harga > 0 ? harga : null,
    label: [item['harga_label']],
  );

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
    return const SizedBox(
      width: double.infinity,
      height: 8,
      child: ColoredBox(color: _bgGrey),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final nama = localizedDataValue(
      context,
      item,
      idKeys: const ['nama_komunitas', 'nama_musisi', 'nama_panggung'],
      enKeys: const [
        'nama_komunitas_en',
        'nama_musisi_en',
        'nama_panggung_en',
        'english_name',
      ],
      fallback: _isKomunitas
          ? tr('Komunitas Pemusik', 'Musician Community')
          : tr('Pemusik', 'Musician'),
    );
    final panggung = localizedDataValue(
      context,
      item,
      idKeys: _isKomunitas
          ? const ['ketua_komunitas']
          : const ['nama_panggung'],
      enKeys: const ['nama_panggung_en'],
      fallback: '',
    ).trim();
    final jenis = _isKomunitas
        ? _arrayToString(item['jenis_musik'])
        : item['jenis_pemusik']?.toString().trim() ?? '';
    final alamat = localizedDataValue(
      context,
      item,
      idKeys: _isKomunitas
          ? const ['alamat', 'wilayah']
          : const ['alamat_lengkap'],
      enKeys: const ['alamat_lengkap_en', 'address_en'],
      fallback: '',
    ).trim();
    final bio = localizedDataValue(
      context,
      item,
      idKeys: _isKomunitas ? const ['deskripsi'] : const ['deskripsi_biografi'],
      enKeys: const [
        'deskripsi_en',
        'deskripsi_biografi_en',
        'deskripsi_biografi_english',
        'description_en',
      ],
      fallback: '',
    ).trim();
    final genre = localizedDataList(
      context,
      item,
      idKeys: _isKomunitas ? const ['jenis_musik'] : const ['genre_musik'],
      enKeys: _isKomunitas
          ? const ['jenis_musik_en']
          : const ['genre_musik_en', 'genre_en'],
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
      idKeys: const ['prestasi_penghargaan', 'prestasi'],
      enKeys: const [
        'prestasi_penghargaan_en',
        'prestasi_penghargaan_english',
        'achievements_en',
      ],
      fallback: '',
    ).trim();
    final pengalaman = localizedDataList(
      context,
      item,
      idKeys: const ['pengalaman_berkesenian'],
      enKeys: const ['pengalaman_berkesenian_en'],
    );
    final dokumentasi = TautanSosial.website(
      item['link_dokumentasi']?.toString(),
    );
    final mediaSosial = item['media_sosial'] is Map
        ? Map<String, dynamic>.from(item['media_sosial'] as Map)
        : const <String, dynamic>{};
    final instagram =
        (mediaSosial['instagram'] ?? item['link_instagram'])
            ?.toString()
            .trim() ??
        '';
    final facebook =
        (mediaSosial['facebook'] ?? item['link_facebook'])?.toString().trim() ??
        '';
    final youtube =
        (mediaSosial['youtube'] ?? item['link_youtube'])?.toString().trim() ??
        '';
    final tiktok =
        (mediaSosial['tiktok'] ?? item['link_tiktok'])?.toString().trim() ?? '';
    final kontak =
        (item['nomor_kontak_pic'] ?? item['kontak_wa'])?.toString().trim() ??
        '';
    final email = item['email']?.toString().trim() ?? '';
    final contactPerson = item['nama_kontak_pic']?.toString().trim() ?? '';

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
              tooltip: tr('Ubah', 'Edit'),
              onPressed: deleting ? null : _bukaEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
          if (isAdmin)
            IconButton(
              tooltip: tr('Hapus', 'Delete'),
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
      body: KembaliKeAtas(
        child: RefreshIndicator(
          color: orange,
          onRefresh: () async {
            await _loadProduk();
            await _loadFotoPemusik();
            await _loadUlasan();
            await _checkAdmin();
          },
          // Bagian dibangun lazily (lihat widgets/bagian_lazy.dart):
          // frame pertama transisi hanya membangun bagian yang tampil.
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverBagianLazy([
                // ── 1. Hero Image Carousel (Tokopedia Edge-to-Edge) ──
                (_) => _buildTokopediaHeroCarousel(),

                // ── 2. PDP Main Pricing & Musician Title (Tokopedia Style) ──
                (_) => _buildMainPriceAndTitle(nama, panggung, jenis, alamat),

                // Spacer
                (_) => _dividerSpacer(),

                // ── 3. Official Store Merchant Card ──
                (_) => _buildMerchantCard(nama, panggung, jenis, kontak),

                // ── Admin Action Buttons (If Admin) ──
                // Slot tetap (kosong bila bukan admin): isAdmin datang
                // belakangan, dan indeks bagian lazy harus tetap stabil.
                (_) => isAdmin
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [_buildAdminBar(), _dividerSpacer()],
                      )
                    : const SizedBox.shrink(),

                // ── 5. Katalog Karya & Layanan Musik (Tokopedia 2-Column Grid) ──
                (_) => _dividerSpacer(),
                (_) => _buildKatalogMusik(nama),
                if (_isKomunitas &&
                    produkList.any(
                      (karya) => karya['is_unggulan'] == true,
                    )) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildFeaturedTracks(),
                ],

                // ── Ulasan Pembeli (semua pembeli, sama untuk setiap akun) ──
                (_) => _dividerSpacer(),
                (context) => UlasanPublikSection(
                  ringkasan: _ulasan,
                  memuat: _memuatUlasan,
                  pemusikId: item['id']?.toString(),
                  namaItem: nama,
                  onUlasanBerubah: () async {
                    final id = item['id']?.toString().trim() ?? '';
                    if (id.isEmpty) return;
                    final baru = await UlasanPublikService.pemusikAtauKomunitas(
                      id,
                    );
                    if (mounted) setState(() => _ulasan = baru);
                  },
                  teksKosong: t(
                    context,
                    'Belum ada ulasan pembeli untuk pemusik ini.',
                    'No customer reviews for this musician yet.',
                  ),
                ),

                // ── 6. Tentang Pemusik (Biografi) ──
                if (bio.isNotEmpty) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildTentangPemusik(bio),
                ],

                if (_isKomunitas &&
                    (_loadingFotoPemusik ||
                        _fotoGalat != null ||
                        _allFlattenedPhotos.isNotEmpty)) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildCommunityPhotoGrid(),
                ],

                // ── Pengalaman Berkesenian ──
                if (pengalaman.isNotEmpty) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildPengalamanSection(pengalaman),
                ],

                // ── 7. Genre Musik ──
                if (genre.isNotEmpty) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildGenreSection(genre),
                ],

                // ── 8. Alat Musik ──
                if (alat.isNotEmpty) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildAlatMusikSection(alat),
                ],

                // ── 9. Layanan Tambahan ──
                if (layanan.isNotEmpty) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildLayananSection(layanan),
                ],

                // ── 10. Prestasi / Penghargaan ──
                if (prestasi.isNotEmpty) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildPrestasiSection(prestasi),
                ],

                // ── Dokumentasi (Google Drive, dsb.) ──
                if (dokumentasi != null) ...[
                  (_) => _dividerSpacer(),
                  (_) => _buildDokumentasiSection(dokumentasi),
                ],

                // ── Lokasi Pemusik & Petunjuk Arah Google Maps ──
                (_) => _dividerSpacer(),
                (_) => _buildLokasiSection(nama, alamat),

                // ── 11. Kontak & Media Sosial ──
                (_) => _dividerSpacer(),
                (_) => _buildKontakSection(
                  nama: nama,
                  alamat: alamat,
                  kontak: kontak,
                  contactPerson: contactPerson,
                  email: email,
                  instagram: instagram,
                  facebook: facebook,
                  youtube: youtube,
                  tiktok: tiktok,
                ),

                // Bottom padding so content is not obscured by bottom bar
                (_) => const SizedBox(height: 100),
              ]),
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

  Widget _buildCommunityPhotoGrid() {
    if (_fotoGalat != null && !_loadingFotoPemusik) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Karya & Foto Sanggar/Komunitas', 'Community Photos & Works'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${tr('Foto gagal dimuat', 'Photos could not be loaded')}: $_fotoGalat',
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
            TextButton.icon(
              onPressed: _loadFotoPemusik,
              icon: const Icon(Icons.refresh),
              label: Text(tr('Coba lagi', 'Retry')),
            ),
          ],
        ),
      );
    }

    final photos = _allFlattenedPhotos;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Karya & Foto Sanggar/Komunitas', 'Community Photos & Works'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          if (_loadingFotoPemusik && photos.isEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var index = 0; index < 4; index++)
                  SizedBox(
                    width: (MediaQuery.sizeOf(context).width - 48) / 2,
                    height: 140,
                    child: const KilauMemuat(warna: Color(0xFFF3F4F6)),
                  ),
              ],
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 600 ? 3 : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: photos.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 1.15,
                  ),
                  itemBuilder: (context, index) => GestureDetector(
                    onTap: () => _showFullGallery(
                      photos,
                      tr('Karya & Foto Komunitas', 'Community Photos & Works'),
                      index,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: GambarJaringan(
                        photos[index],
                        latar: const Color(0xFFF3F4F6),
                        rasioDecodeMaks: GambarJaringan.rasioFotoKamera,
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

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
                      tr('Portofolio Pemusik', 'Musician Portfolio'),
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
                  tr('Portofolio Pemusik', 'Musician Portfolio'),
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
            if (isAdmin)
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
    final organisasi = item['organisasi']?.toString().trim() ?? '';
    final established = item['tahun_berdiri']?.toString().trim() ?? '';
    final members = item['jumlah_anggota']?.toString().trim() ?? '';
    final wilayah = item['wilayah']?.toString().trim() ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_isKomunitas) ...[
            HargaTeks(_teksHargaPemusik(), ukuran: 20),
            const SizedBox(height: 8),
          ],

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
              _isKomunitas
                  ? '${tr('Ketua', 'Leader')}: $panggung'
                  : panggung,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFFD9530F),
              ),
            ),
          ],

          if (organisasi.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.groups_outlined,
                    size: 16,
                    color: _textMuted,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    organisasi,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                      color: _textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (_isKomunitas &&
              (established.isNotEmpty ||
                  members.isNotEmpty ||
                  wilayah.isNotEmpty)) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (wilayah.isNotEmpty)
                  _communityDetail(Icons.location_on_outlined, wilayah),
                if (established.isNotEmpty)
                  _communityDetail(
                    Icons.event_outlined,
                    '${tr('Berdiri', 'Established')} $established',
                  ),
                if (members.isNotEmpty)
                  _communityDetail(
                    Icons.people_outline,
                    '$members ${tr('anggota', 'members')}',
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),

          // Social Proof Row (Tokopedia Social Proof)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              // Rating: rata-rata semua ulasan pembeli (bukan angka tetap).
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    color: Color(0xFFFFB800),
                    size: 18,
                  ),
                  const SizedBox(width: 3),
                  if (_ulasan.adaRating) ...[
                    Text(
                      _ulasan.rataRata.toStringAsFixed(1),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '(${_ulasan.jumlahRating} ${t(context, 'ulasan', 'reviews')})',
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ] else
                    Text(
                      _memuatUlasan
                          ? '…'
                          : t(context, 'Belum ada ulasan', 'No reviews yet'),
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                ],
              ),

              // Terjual (seperti Tokopedia: disembunyikan bila belum ada).
              if (_terjual case final jumlah? when jumlah > 0) ...[
                const Text('•', style: TextStyle(color: Color(0xFFD1D5DB))),
                TerjualTeks(jumlah),
              ],

              if (!_isKomunitas || item['is_verified'] == true) ...[
                const Text('•', style: TextStyle(color: Color(0xFFD1D5DB))),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.verified, size: 13, color: orange),
                      const SizedBox(width: 3),
                      Text(
                        tr('Mitra Resmi DisBud', 'Official DisBud Partner'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: orange,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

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
                    Text(
                      tr('Peta', 'Map'),
                      style: const TextStyle(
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

  Widget _communityDetail(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: _textMuted),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: _textMuted)),
      ],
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
    final verified = !_isKomunitas || item['is_verified'] == true;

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
                  onTap: foto.isNotEmpty
                      ? () => _showFullGallery([foto], nama, 0)
                      : null,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      width: 48,
                      height: 48,
                      color: const Color(0xFFF3F4F6),
                      child: foto.isNotEmpty
                          ? GambarJaringan(
                              foto,
                              saatGagal: const LogoCadangan(
                                latar: Colors.white,
                              ),
                            )
                          : const LogoCadangan(latar: Colors.white),
                    ),
                  ),
                ),
                if (verified)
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
                        ? _isKomunitas
                              ? tr('Ketua: $panggung', 'Leader: $panggung')
                              : tr(
                                  'Panggung: $panggung',
                                  'Stage name: $panggung',
                                )
                        : (jenis.isNotEmpty
                              ? jenis
                              : item['wilayah']?.toString() ??
                                    tr(
                                      'Lokasi belum diisi',
                                      'Location not set',
                                    )),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                  if (verified) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          size: 12,
                          color: orange,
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
                              color: orange,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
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
                  child: Text(
                    tr('Kelola Foto', 'Manage Photos'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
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
                  child: Text(
                    tr('Kelola Etalase', 'Manage Showcase'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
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
            child: Center(
              child: Text(
                tr('Edit Profil', 'Edit Profile'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 5. KATALOG KARYA & LAYANAN MUSIK (Tokopedia Product Cards)
  // ============================================================

  /// Label kategori dari jenis_karya ('jasa' / 'musik' / isian admin).
  String _labelKategori(Map<String, dynamic> produk) {
    final jenis = produk['jenis_karya']?.toString().trim() ?? '';
    return switch (jenis.toLowerCase()) {
      'jasa' || '' => tr('Jasa Musik', 'Music Service'),
      'musik' || 'karya' => tr('Karya Musik', 'Music Work'),
      _ => tr(jenis, produk['jenis_karya_en']?.toString().trim() ?? jenis),
    };
  }

  Widget _buildKatalogMusik(String namaPemusik) {
    // Contoh baru tampil setelah data dimuat, agar tidak berkedip
    // berganti ke jasa sungguhan.
    if (loadingProduk && produkList.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2, color: orange),
          ),
        ),
      );
    }

    // Jasa otomatis dari alat musik bila belum ada karya (sama dengan
    // daftar di Dashboard Pemusik).
    final contoh = produkList.isEmpty;
    final layananKomunitas = _arrayToList(item['layanan']);
    final daftar = _isKomunitas && layananKomunitas.isNotEmpty && contoh
        ? [
            for (final layanan in layananKomunitas)
              {'_contoh': true, 'jenis_karya': 'jasa', 'judul_karya': layanan},
          ]
        : etalasePemusik(produkList, item);
    final tampil = showAllKarya ? daftar : daftar.take(4).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Karya & Layanan Musik', 'Works & Music Services'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      contoh
                          ? tr(
                              'Harga final dikonfirmasi pemusik saat pemesanan',
                              'Final price is confirmed by the musician when booking',
                            )
                          : tr(
                              '${daftar.length} karya & layanan siap dipesan',
                              '${daftar.length} works & services ready to book',
                            ),
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
              if (daftar.length > 4)
                InkWell(
                  onTap: () => setState(() => showAllKarya = !showAllKarya),
                  child: Text(
                    showAllKarya
                        ? tr('Sembunyikan', 'Hide')
                        : tr(
                            'Lihat Semua (${daftar.length})',
                            'See All (${daftar.length})',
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
                      item['judul_karya']?.toString() ??
                      tr('Layanan Musik', 'Music Service');
                  final instrumen = _arrayToString(item['instrumen']);
                  final durasi = item['durasi']?.toString().trim() ?? '';
                  final deskripsi = item['deskripsi']?.toString().trim() ?? '';
                  final fotoUrl = item['foto_url']?.toString();
                  final harga = _toDouble(item['harga']);
                  final tahun = item['tahun_karya']?.toString() ?? '';

                  final info = [
                    if (tahun.isNotEmpty) tahun,
                    if (durasi.isNotEmpty)
                      tr('Durasi $durasi', 'Duration $durasi'),
                  ].join(' · ');
                  final subtitle = info.isNotEmpty
                      ? info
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
                          // Product Image + category tag
                          AspectRatio(
                            aspectRatio: 1.25,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(
                                  color: const Color(0xFFF3F4F6),
                                  child:
                                      fotoUrl != null &&
                                          fotoUrl.trim().isNotEmpty
                                      ? GambarJaringan(
                                          fotoUrl,
                                          saatGagal: _karyaPlaceholder(
                                            instrumen,
                                          ),
                                        )
                                      : _karyaPlaceholder(instrumen),
                                ),
                                Positioned(
                                  top: 8,
                                  left: 8,
                                  right: 8,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.92,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        _labelKategori(item),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: _primaryDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Admin Pusat: take down karya / jasa
                                // (bukan kartu contoh).
                                if (isAdmin && !contoh)
                                  Positioned(
                                    bottom: 6,
                                    right: 6,
                                    child: TombolTakeDown(
                                      onPressed: () => _takeDownProduk(item),
                                    ),
                                  ),
                              ],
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
                                  HargaTeks(
                                    _teksHargaProduk(harga),
                                    ukuran: 13,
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
                                              _bukaBookingProduk(item),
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
                                              style: const TextStyle(
                                                fontSize: 10,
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

  Widget _buildFeaturedTracks() {
    final featured = produkList
        .where((karya) => karya['is_unggulan'] == true)
        .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Karya Musik Unggulan', 'Featured Music Works'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 174,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: featured.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final karya = featured[index];
                final fotoUrl = karya['foto_url']?.toString().trim() ?? '';
                final title = karya['judul_karya']?.toString().trim() ?? '';
                return SizedBox(
                  width: 150,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 150,
                          height: 112,
                          child: fotoUrl.isEmpty
                              ? const ColoredBox(
                                  color: Color(0xFFF3F4F6),
                                  child: Icon(Icons.music_note_rounded),
                                )
                              : GambarJaringan(fotoUrl),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Jasa tanpa foto: ikon alat musik + nama alatnya sebagai label.
  Widget _karyaPlaceholder([String alat = '']) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.music_note_rounded, color: orange, size: 32),
          if (alat.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                alat,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _primaryDark,
                ),
              ),
            ),
          ],
        ],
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
          Text(
            _isKomunitas
                ? tr('Tentang Komunitas', 'About the Community')
                : tr('Tentang Pemusik', 'About the Musician'),
            style: const TextStyle(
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

  // ============================================================
  // 7. GENRE MUSIK & 8. ALAT MUSIK
  // ============================================================

  Widget _buildGenreSection(List<String> genre) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isKomunitas
                ? tr('Kategori / Genre Musik', 'Music Category / Genres')
                : tr('Genre Musik', 'Music Genres'),
            style: const TextStyle(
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
          Text(
            tr('Alat Musik', 'Musical Instruments'),
            style: const TextStyle(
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
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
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
          Text(
            tr('Layanan & Fasilitas Musik', 'Music Services & Facilities'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          DaftarFasilitas(items: layanan, warna: orange, warnaTeks: textDark),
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
          Text(
            tr('Prestasi & Penghargaan', 'Achievements & Awards'),
            style: const TextStyle(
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
                  child: ExpandableReadMoreText(
                    text: prestasi,
                    trimLines: 3,
                    linkColor: _primaryDark,
                    readMoreText: t(context, 'Lihat Selengkapnya', 'Read More'),
                    readLessText: t(context, 'Tutup', 'Show Less'),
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
  // PENGALAMAN BERKESENIAN
  // ============================================================
  //
  // Daftar berpoin; lebih dari 4 item dibuka lewat "Lihat Semua".

  Widget _buildPengalamanSection(List<String> pengalaman) {
    const batas = 4;
    final tampil = _pengalamanTerbuka
        ? pengalaman
        : pengalaman.take(batas).toList();
    final sisa = pengalaman.length - batas;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Pengalaman Berkesenian', 'Artistic Experience'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          for (final teks in tampil)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.music_note_rounded,
                      size: 16,
                      color: orange,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      teks,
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
          if (sisa > 0)
            TextButton(
              onPressed: () =>
                  setState(() => _pengalamanTerbuka = !_pengalamanTerbuka),
              style: TextButton.styleFrom(
                foregroundColor: _primaryDark,
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(
                _pengalamanTerbuka
                    ? t(context, 'Tutup', 'Show Less')
                    : t(
                        context,
                        'Lihat Semua (+$sisa lainnya)',
                        'Show All (+$sisa more)',
                      ),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // DOKUMENTASI (GOOGLE DRIVE)
  // ============================================================

  Widget _buildDokumentasiSection(Tautan dokumentasi) {
    final drive = dokumentasi.uri.host.contains('drive.google.com');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Dokumentasi', 'Documentation'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 10),
          KartuKontak(
            items: [
              ItemKontak(
                ikon: Icons.folder_shared_outlined,
                judul: drive
                    ? t(
                        context,
                        'Dokumentasi Google Drive',
                        'Google Drive Documentation',
                      )
                    : t(
                        context,
                        'Dokumentasi Pemusik',
                        'Musician Documentation',
                      ),
                subjudul: t(
                  context,
                  'Foto & video penampilan',
                  'Performance photos & videos',
                ),
                sorot: true,
                onTap: () => TautanSosial.buka(context, dokumentasi.uri),
              ),
            ],
            warnaUtama: orange,
            warnaTeks: textDark,
            warnaMuted: _textMuted,
            warnaGaris: _borderColor,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LOKASI PEMUSIK (sama dengan Lokasi Sanggar)
  // ============================================================
  //
  // Tanpa kartu: judul, alamat dengan ikon pin, lalu tautan teks ke
  // Google Maps (dan salin alamat).

  Widget _buildLokasiSection(String namaPemusik, String alamatPemusik) {
    final alamat = alamatPemusik.trim().isEmpty
        ? t(context, 'Kota Depok, Jawa Barat', 'Depok City, West Java')
        : alamatPemusik.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Lokasi Pemusik', 'Musician Location'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textDark,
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
                  color: orange,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      namaPemusik,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: textDark,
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
                    label: namaPemusik,
                    latitude: (item['latitude'] as num?)?.toDouble(),
                    longitude: (item['longitude'] as num?)?.toDouble(),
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
                    title: namaPemusik,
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
  // 11. KONTAK & MEDIA SOSIAL SECTION
  // ============================================================

  Widget _buildKontakSection({
    required String nama,
    required String alamat,
    required String kontak,
    required String contactPerson,
    required String email,
    required String instagram,
    required String facebook,
    required String youtube,
    required String tiktok,
  }) {
    final lintang = (item['latitude'] as num?)?.toDouble();
    final bujur = (item['longitude'] as num?)?.toDouble();
    final adaLokasi = alamat.isNotEmpty || (lintang != null && bujur != null);

    final items = <ItemKontak>[
      if (kontak.isNotEmpty)
        ItemKontak(
          ikon: Icons.chat_bubble_outline_rounded,
          judul: 'WhatsApp',
          subjudul: t(
            context,
            _isKomunitas
                ? 'Chat langsung dengan komunitas'
                : 'Chat langsung dengan pemusik',
            _isKomunitas
                ? 'Chat directly with the community'
                : 'Chat directly with the musician',
          ),
          sorot: true,
          onTap: () => _hubungiWhatsApp(kontak),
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
            query: alamat.isNotEmpty ? alamat : nama,
            label: nama,
            latitude: lintang,
            longitude: bujur,
          ),
        ),
      ..._itemTautan([
        (Icons.email_outlined, 'Email', TautanSosial.email(email)),
        (
          Icons.camera_alt_outlined,
          'Instagram',
          TautanSosial.instagram(instagram),
        ),
        (Icons.facebook_outlined, 'Facebook', TautanSosial.facebook(facebook)),
        (Icons.play_circle_outline, 'YouTube', TautanSosial.youtube(youtube)),
        (Icons.music_note_outlined, 'TikTok', TautanSosial.tiktok(tiktok)),
      ]),
    ];

    if (items.isEmpty && contactPerson.isEmpty) {
      return const SizedBox.shrink();
    }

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
              color: textDark,
            ),
          ),
          if (contactPerson.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '${tr('Kontak person', 'Contact person')}: $contactPerson',
              style: const TextStyle(fontSize: 12, color: _textMuted),
            ),
          ],
          const SizedBox(height: 10),
          KartuKontak(
            items: items,
            warnaUtama: orange,
            warnaTeks: textDark,
            warnaMuted: _textMuted,
            warnaGaris: _borderColor,
          ),
        ],
      ),
    );
  }

  /// Baris kontak untuk tautan yang datanya ada (yang kosong dilewati).
  List<ItemKontak> _itemTautan(List<(IconData, String, Tautan?)> daftar) => [
    for (final (ikon, judul, tautan) in daftar)
      if (tautan != null)
        ItemKontak(
          ikon: ikon,
          judul: judul,
          subjudul: tautan.pratinjau,
          onTap: () => TautanSosial.buka(context, tautan.uri),
        ),
  ];

  // ============================================================
  // DETAIL PRODUK BOTTOM SHEET
  // ============================================================

  Widget _infoProduk(IconData ikon, String teks) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(ikon, size: 15, color: _textMuted),
        const SizedBox(width: 5),
        Text(
          teks,
          style: const TextStyle(
            fontSize: 12.5,
            color: _textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  void _lihatDetailProduk(Map<String, dynamic> produk) {
    final judul = produk['judul_karya']?.toString().trim().isNotEmpty == true
        ? produk['judul_karya'].toString()
        : 'Produk Musik';
    final instrumen = _arrayToString(produk['instrumen']);
    final deskripsi = produk['deskripsi']?.toString().trim() ?? '';
    final durasi = produk['durasi']?.toString().trim() ?? '';
    final tahun = produk['tahun_karya']?.toString() ?? '';
    final foto = produk['foto_url']?.toString().trim() ?? '';
    final harga = _toDouble(produk['harga']);
    final namaMusisi = _namaPenyedia;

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
                                ? () => _showFullGallery(
                                    [foto],
                                    judul,
                                    0,
                                    info: InfoGaleri(
                                      judul: judul,
                                      harga: _teksHargaProduk(harga),
                                      labelAksi: tr('Pesan', 'Order'),
                                      // Tutup juga lembar detail produk.
                                      onAksi: () {
                                        Navigator.pop(context);
                                        _bukaBookingProduk(produk);
                                      },
                                    ),
                                  )
                                : null,
                            child: SizedBox(
                              width: double.infinity,
                              height: 210,
                              child: foto.isNotEmpty
                                  ? GambarJaringan(
                                      foto,
                                      saatGagal: _karyaPlaceholder(instrumen),
                                    )
                                  : _karyaPlaceholder(instrumen),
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
                        HargaTeks(_teksHargaProduk(harga), ukuran: 20),

                        // Tahun karya & durasi
                        if (tahun.isNotEmpty || durasi.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 14,
                            runSpacing: 4,
                            children: [
                              if (tahun.isNotEmpty)
                                _infoProduk(
                                  Icons.calendar_today_outlined,
                                  tr('Tahun: $tahun', 'Year: $tahun'),
                                ),
                              if (durasi.isNotEmpty)
                                _infoProduk(
                                  Icons.schedule_rounded,
                                  tr('Durasi: $durasi', 'Duration: $durasi'),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),

                        // Deskripsi / Detail Produk dengan ExpandableReadMoreText
                        if (deskripsi.isNotEmpty) ...[
                          Text(
                            tr('Deskripsi Layanan', 'Service Description'),
                            style: const TextStyle(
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
                                      tr(
                                        'Pemusik Terverifikasi DisBud Depok',
                                        'DisBud Depok Verified Musician',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      tr(
                                        'Pemesanan resmi langsung terhubung dengan pemusik',
                                        'Official bookings connect directly with the musician',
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

                        // Action Button: Pesan
                        TombolGradien(
                          width: double.infinity,
                          onPressed: () {
                            Navigator.pop(context);
                            _bukaBookingProduk(produk);
                          },
                          child: Text(
                            tr(
                              'Pesan Layanan Musik Ini',
                              'Order This Music Service',
                            ),
                            style: const TextStyle(fontSize: 13.5),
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
  // CHAT DALAM APLIKASI
  // ============================================================

  bool _membukaChat = false;

  /// Buka ruang chat dengan pemusik / komunitas ini (login diperlukan).
  /// Percakapan dibuat lewat RPC mulai_chat_pemusik; WhatsApp tetap
  /// tersedia di bagian Kontak & Media Sosial.
  Future<void> _bukaChat() async {
    final id = item['id']?.toString().trim() ?? '';
    if (_membukaChat || id.isEmpty) return;
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk chat dengan pemusik.',
        'Sign in first to chat with the musician.',
      ),
    )) {
      return;
    }
    if (!mounted) return;

    final komunitas = _isKomunitas;
    final foto = item['foto_url']?.toString().trim() ?? '';
    setState(() => _membukaChat = true);
    try {
      final mulai = await ChatService.mulaiChatPemusik(
        id,
        komunitas: komunitas,
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            percakapanId: mulai.percakapanId,
            peran: PeranChat.pelanggan,
            judul: _namaPenyedia,
            fotoUrl: foto.isEmpty ? null : foto,
            adaPengelola: mulai.adaPengelola,
            // Header membuka profil pemusik; komunitas tidak ada di
            // tabel pemusik, jadi tanpa tautan profil.
            lawanId: komunitas ? null : id,
            jenisLawan: JenisLawanChat.pemusik,
          ),
        ),
      );
    } catch (e) {
      debugPrint('[Chat] mulai_chat_pemusik gagal: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Chat belum dapat dibuka: ${pesanGalatUmum(e)}',
                'Chat could not be opened: ${pesanGalatUmum(e)}',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _membukaChat = false);
    }
  }

  // ============================================================
  // WHATSAPP HELPER
  // ============================================================

  void _hubungiWhatsApp(String kontak) async {
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk menghubungi pemusik.',
        'Sign in first to contact the musician.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    final nama = _namaPenyedia;

    if (kontak.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Nomor WhatsApp pemusik belum tersedia.',
              'The musician\'s WhatsApp number is not available yet.',
            ),
          ),
        ),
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
        SnackBar(
          content: Text(
            tr(
              'Tidak dapat membuka aplikasi WhatsApp.',
              'Could not open WhatsApp.',
            ),
          ),
        ),
      );
    }
  }

  // ============================================================
  // STICKY BOTTOM ACTION BAR (Tokopedia Style - Identik Sanggar)
  // ============================================================

  Widget _buildStickyBottomBar(String nama, String kontak) {
    final firstBookable = _produkUtama;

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
              // Chat dalam aplikasi (WhatsApp ada di Kontak & Media Sosial).
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _borderColor),
                ),
                child: IconButton(
                  tooltip: tr('Chat pemusik', 'Chat with musician'),
                  onPressed: _membukaChat ? null : _bukaChat,
                  icon: _membukaChat
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: orange,
                          ),
                        )
                      : const Icon(
                          Icons.chat_bubble_outline_rounded,
                          color: orange,
                          size: 20,
                        ),
                ),
              ),
              const SizedBox(width: 6),

              // + Keranjang: garis & teks jingga (sama dengan sanggar).
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () =>
                        _bukaBookingProduk(firstBookable, langsungPesan: false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: orange,
                      side: const BorderSide(color: orange, width: 1.2),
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

              // Primary CTA: Pesan Pemusik -> langsung Checkout
              Expanded(
                flex: 6,
                child: TombolGradien(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () => _bukaBookingProduk(firstBookable),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tr('Pesan Pemusik', 'Order Musician'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
}
