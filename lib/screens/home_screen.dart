import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../auth/auth_guard.dart';
import '../chat/chat_inbox_screen.dart';

import '../l10n/app_localizations.dart';
import '../services/banner_service.dart';
import '../services/chat_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../utils/foto_sanggar.dart';
import '../utils/localized_data.dart' show localizedDataList;
import '../utils/lokasi.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/language_flag.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/kartu_pengelolaan.dart';
import '../widgets/katalog_card.dart';
import '../widgets/pemusik_card.dart';
import '../widgets/sanggar_card.dart';

import 'detail_sanggar_screen.dart';
import 'detail_pemusik_screen.dart';
import 'pemusik_screen.dart';
import 'profile_screen.dart' show LanguageScreen;
import 'sanggar_screen.dart';
import '../l10n/localized_text.dart';

class _T {
  static const cardRadius = 20.0;
  static const chipRadius = 10.0;
}

String _localizedValue(
  BuildContext context,
  Map<String, dynamic> data, {
  required List<String> idKeys,
  required List<String> enKeys,
  required String fallback,
}) {
  final localeCode = Localizations.localeOf(context).languageCode;
  final keys = localeCode == 'en' ? enKeys : idKeys;

  for (final key in keys) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }

  for (final key in idKeys) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }

  for (final key in enKeys) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }

  return fallback;
}

class HomeScreen extends StatelessWidget {
  // ------------------------------------------------------------
  // Dipakai supaya tombol bahasa di header benar-benar mengganti
  // bahasa aplikasi. Disambungkan dari MainScreen:
  //
  //   HomeScreen(onLanguageChanged: _changeLanguage)
  // ------------------------------------------------------------
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const HomeScreen({super.key, this.onLanguageChanged});

  @override
  Widget build(BuildContext context) {
    // Semua bagian di bawah header const: membangun ulang HomeScreen
    // (mis. ganti bahasa dari MainScreen) hanya membangun header; bagian
    // lain membaca bahasa sendiri lewat Localizations.
    return KembaliKeAtas(
      child: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.canvas, AppColors.orangeTint],
            ),
          ),
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _HomeHeader(onLanguageChanged: onLanguageChanged),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 16)),

              const SliverToBoxAdapter(child: _SearchBox()),

              const SliverToBoxAdapter(child: SizedBox(height: 18)),

              // Panduan pengelola (Sanggar Tari / Pemusik) untuk akun yang
              // belum punya peran; kosong untuk tamu & pengelola.
              const SliverToBoxAdapter(child: KartuPilihPengelolaan()),

              // Banner bergeser antarhalaman: layer sendiri.
              const SliverToBoxAdapter(
                child: RepaintBoundary(child: _PromoBanner()),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 22)),

              // =====================================================
              // KATEGORI
              // =====================================================
              const SliverToBoxAdapter(
                child: _SectionTitle(
                  titleKey: 'homeExploreTitle',
                  subtitleKey: 'homeExploreSubtitle',
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              const SliverToBoxAdapter(child: _CategoryList()),

              const SliverToBoxAdapter(child: SizedBox(height: 30)),

              // =====================================================
              // SANGGAR
              // =====================================================
              const SliverToBoxAdapter(
                child: _SectionTitle(
                  titleKey: 'featuredStudiosTitle',
                  subtitleKey: 'featuredStudiosSubtitle',
                  tujuan: SanggarScreen(),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              // Spinner / gulir horizontal tidak melukis ulang Beranda.
              const SliverToBoxAdapter(
                child: RepaintBoundary(child: _SanggarHorizontal()),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),

              // =====================================================
              // PEMUSIK
              // =====================================================
              const SliverToBoxAdapter(
                child: _SectionTitle(
                  titleKey: 'selectedMusicians',
                  subtitleKey: 'selectedMusiciansSubtitle',
                  tujuan: PemusikScreen(),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              const SliverToBoxAdapter(
                child: RepaintBoundary(child: _PemusikHorizontal()),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),

              // =====================================================
              // KOMUNITAS
              // =====================================================
              const SliverToBoxAdapter(
                child: _SectionTitle(
                  titleKey: 'communityTitle',
                  subtitleKey: 'communitySubtitle',
                  tujuan: PemusikScreen(initialJenis: 'komunitas'),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              const SliverToBoxAdapter(
                child: RepaintBoundary(child: _KomunitasHorizontal()),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 36)),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// HEADER
// ============================================================================
//
// Ini elemen paling atas layar sekarang (tidak ada lagi AppBar
// duplikat di atasnya -- sudah dihapus dari MainScreen). Logo
// dibuat sedikit lebih besar & diberi cincin tipis supaya
// terasa seperti lambang resmi, bukan ikon aplikasi biasa.
// ============================================================================

// ============================================================
// LOGO CLUSTER
// ============================================================
//
// Logo ditampilkan apa adanya (tanpa bingkai lingkaran putih)
// supaya bentuk asli tiap logo (shield/emblem) nggak terpotong,
// dan nggak makan banyak ruang horizontal di header -- tinggi
// disamakan, lebar menyesuaikan rasio asli tiap logo:
//   1. logojayaraya.png
//   2. logo5abadjakarta.png
//   3. logo.png
// ============================================================

class _LogoCluster extends StatelessWidget {
  const _LogoCluster();

  static const List<String> _logos = [
    'assets/images/logojayaraya.png',
    'assets/images/logo5abadjakarta.png',
    'assets/images/logo.png',
  ];

  static const double _height = 32;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _logos.length; i++) ...[
            if (i != 0) const SizedBox(width: 5),
            _LogoBadge(assetPath: _logos[i]),
          ],
        ],
      ),
    );
  }
}

class _LogoBadge extends StatelessWidget {
  final String assetPath;

  const _LogoBadge({required this.assetPath});

  @override
  Widget build(BuildContext context) {
    // Logo aslinya hingga 5551x5906 px (~130 MB bila di-decode penuh)
    // untuk tampilan 32 dp; cacheHeight men-decode seukuran tampilan.
    // Hanya tinggi yang diset supaya rasio logo terjaga.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Image.asset(
      assetPath,
      height: _LogoCluster._height,
      cacheHeight: (_LogoCluster._height * dpr).ceil(),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) {
        return const Icon(
          Icons.account_balance_rounded,
          color: AppColors.primary,
          size: _LogoCluster._height * 0.7,
        );
      },
    );
  }
}

class _HomeHeader extends StatelessWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const _HomeHeader({this.onLanguageChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    // Layar sempit (< 380 dp, mis. 320-360 dp): jarak dirapatkan, logo
    // boleh mengecil, dan judul turun ke dua baris ("Katalog" / "Disbud")
    // alih-alih terpotong atau menabrak ikon di kanan.
    return LayoutBuilder(
      builder: (context, constraints) {
        final sempit = constraints.maxWidth < 380;
        final tepi = sempit ? 14.0 : 20.0;
        final jarak = sempit ? 2.0 : 6.0;

        return Padding(
          padding: EdgeInsets.fromLTRB(tepi, 18, tepi, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Lebar logo dibatasi seperempat layar; bila lebih lebar,
              // gugus logo diperkecil utuh (rasio tiap logo tetap).
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.26,
                ),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _LogoCluster(),
                ),
              ),

              SizedBox(width: sempit ? 10 : 14),

              // Sisa lebar untuk judul; ikon di kanan berukuran tetap.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.translate('appTitle'),
                      softWrap: true,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: sempit ? 16 : 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.2,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.translate('homeHeaderSubtitle'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: sempit ? 11 : 12,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(width: sempit ? 4 : 10),

              ..._aksi(context, jarak),
            ],
          ),
        );
      },
    );
  }

  /// Ikon kanan header: chat, keranjang, bendera bahasa.
  List<Widget> _aksi(BuildContext context, double jarak) {
    return [
      // Kotak masuk chat di header seperti pola marketplace:
      // ikon sederhana tanpa kotak/background dekoratif, dengan
      // badge pesan belum dibaca.
      IconButton(
        onPressed: () async {
          if (!await pastikanLogin(
            context,
            alasan: tr(
              'Masuk dulu untuk melihat chat dengan sanggar.',
              'Sign in first to see chats with studios.',
            ),
          )) {
            return;
          }
          if (!context.mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatInboxScreen(
                onJelajahi: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const SanggarScreen()),
                ),
              ),
            ),
          );
        },
        tooltip: 'Chat',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        splashRadius: 20,
        icon: ValueListenableBuilder<int>(
          valueListenable: ChatService.belumDibaca,
          builder: (context, jumlah, child) => Badge(
            isLabelVisible: jumlah > 0,
            backgroundColor: AppColors.orangeDeep,
            textColor: Colors.white,
            label: Text(jumlah > 99 ? '99+' : '$jumlah'),
            child: child,
          ),
          child: const Icon(
            Icons.chat_bubble_outline_rounded,
            color: AppColors.textPrimary,
            size: 23,
          ),
        ),
      ),
      SizedBox(width: jarak),
      const CartIconButton(color: AppColors.textPrimary, compact: true),
      SizedBox(width: jarak),
      _LanguageButton(onLanguageChanged: onLanguageChanged),
    ];
  }
}

class _LanguageButton extends StatelessWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const _LanguageButton({this.onLanguageChanged});

  @override
  Widget build(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode;

    return InkResponse(
      radius: 24,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                LanguageScreen(onLanguageChanged: onLanguageChanged),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: LanguageFlag(languageCode: languageCode),
      ),
    );
  }
}

// ============================================================================
// SEARCH
// ============================================================================

class _SearchBox extends StatefulWidget {
  const _SearchBox();

  @override
  State<_SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<_SearchBox> {
  final TextEditingController controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  // Saran langsung tampil di bawah kotak cari (OverlayPortal), mengikuti
  // posisi kotak lewat LayerLink.
  final OverlayPortalController _overlay = OverlayPortalController();
  final LayerLink _link = LayerLink();
  final GlobalKey _kotakKey = GlobalKey();

  // Query saran baru dikirim 300 ms setelah berhenti mengetik. Hasil
  // disimpan per kata kunci: menghapus huruf kembali ke kata sebelumnya
  // langsung tampil tanpa query ulang.
  static const _jedaKetik = Duration(milliseconds: 300);
  final Map<String, Map<String, List<Map<String, dynamic>>>> _cacheSaran = {};
  Timer? _debounce;

  /// Kata kunci yang sedang diketik (sudah di-trim).
  String _kata = '';

  /// Saran yang tampil dan kata kunci miliknya (untuk huruf tebal).
  Map<String, List<Map<String, dynamic>>>? _saran;
  String _kataSaran = '';
  bool _memuat = false;
  bool _gagal = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_sinkronOverlay);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _sinkronOverlay() {
    final tampil = _focusNode.hasFocus && _kata.isNotEmpty;
    if (tampil == _overlay.isShowing) return;
    if (tampil) {
      _overlay.show();
    } else {
      _overlay.hide();
    }
  }

  void _saatMengetik(String teks) {
    final kata = teks.trim();
    if (kata == _kata) return;
    _kata = kata;
    _debounce?.cancel();

    final tersimpan = _cacheSaran[kata.toLowerCase()];
    if (kata.isEmpty || tersimpan != null) {
      setState(() {
        _saran = tersimpan;
        _kataSaran = kata;
        _memuat = false;
        _gagal = false;
      });
    } else {
      if (!_memuat) setState(() => _memuat = true);
      _debounce = Timer(_jedaKetik, () => _muatSaran(kata));
    }
    _sinkronOverlay();
  }

  Future<void> _muatSaran(String kata) async {
    try {
      final hasil = await SupabaseService.saranPencarian(kata);
      if (_cacheSaran.length >= 50) _cacheSaran.remove(_cacheSaran.keys.first);
      _cacheSaran[kata.toLowerCase()] = hasil;

      // Jawaban untuk kata kunci yang sudah diganti diabaikan.
      if (!mounted || kata != _kata) return;
      setState(() {
        _saran = hasil;
        _kataSaran = kata;
        _memuat = false;
        _gagal = false;
      });
    } catch (e) {
      debugPrint('SARAN PENCARIAN ERROR: $e');
      if (!mounted || kata != _kata) return;
      setState(() {
        _memuat = false;
        _gagal = true;
      });
    }
  }

  void search() {
    final query = controller.text.trim();

    if (query.isEmpty) {
      _focusNode.requestFocus();
      return;
    }

    // Lepas fokus dulu: saran tertutup, dan kembali dari hasil tidak
    // membuka keyboard lagi.
    _focusNode.unfocus();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SearchResultScreen(query: query)),
    );
  }

  void _pilihSaran(_JenisKatalog jenis, Map<String, dynamic> item) {
    _focusNode.unfocus();
    jenis.buka(context, item);
  }

  Widget _bangunSaran(BuildContext context) {
    final kotak = _kotakKey.currentContext?.findRenderObject() as RenderBox?;
    if (kotak == null || !kotak.hasSize) return const SizedBox.shrink();

    // Tinggi maksimal = sisa layar di bawah kotak cari, di atas keyboard.
    final tinggiLayar = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final bawahKotak = kotak.localToGlobal(Offset(0, kotak.size.height)).dy;
    final sisa = tinggiLayar - keyboard - bawahKotak - 24;

    return Positioned(
      left: 0,
      top: 0,
      width: kotak.size.width,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        targetAnchor: Alignment.bottomLeft,
        offset: const Offset(0, 8),
        // Ketukan di daftar saran tidak dihitung "di luar" TextField,
        // jadi onTapOutside tidak menutupnya sebelum saran terpilih.
        child: TextFieldTapRegion(
          child: _SaranPencarian(
            kata: _kata,
            kataSaran: _kataSaran,
            saran: _saran,
            memuat: _memuat,
            gagal: _gagal,
            tinggiMaks: sisa.clamp(140.0, 420.0),
            onPilih: _pilihSaran,
            onCariSemua: search,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: OverlayPortal(
        controller: _overlay,
        overlayChildBuilder: _bangunSaran,
        child: CompositedTransformTarget(
          link: _link,
          // Seluruh kotak (ikon, tombol Cari) satu wilayah dengan TextField:
          // mengetuknya tidak melepas fokus dan tidak menutup saran.
          child: TextFieldTapRegion(child: _kotakCari(l10n)),
        ),
      ),
    );
  }

  Widget _kotakCari(AppLocalizations l10n) {
    return InkWell(
      key: _kotakKey,
      onTap: () => _focusNode.requestFocus(),
      borderRadius: BorderRadius.circular(22),
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [AppColors.surface, AppColors.orangeTint],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border, width: 1),
          boxShadow: const [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Icon(
              Icons.search_rounded,
              color: AppColors.primary,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                focusNode: _focusNode,
                controller: controller,
                textInputAction: TextInputAction.search,
                onChanged: _saatMengetik,
                onSubmitted: (_) => search(),
                onTapOutside: (_) => _focusNode.unfocus(),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: l10n.translate('homeSearchPlaceholder'),
                  hintStyle: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            // Tombol "Cari" ala Tokopedia: radius dalam = radius kotak
            // (22) dikurangi jarak tepinya (8).
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                onPressed: search,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: Text(l10n.translate('searchButton')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Jenis katalog di pencarian: label, nama & subjudul tampil, halaman detail.
// Dipakai saran langsung dan halaman hasil supaya keduanya selalu sama.
// ----------------------------------------------------------------------------

enum _JenisKatalog {
  sanggar('sanggarLabel'),
  pemusik('pemusikLabel'),
  komunitas('categoryCommunity');

  const _JenisKatalog(this.labelKey);

  final String labelKey;

  String nama(BuildContext context, Map<String, dynamic> item) {
    final l10n = AppLocalizations.of(context);
    return switch (this) {
      _JenisKatalog.sanggar => _localizedValue(
        context,
        item,
        idKeys: const ['nama_sanggar', 'nama_studio'],
        enKeys: const ['nama_sanggar_en', 'nama_studio_en', 'english_name'],
        fallback: l10n.translate('defaultStudioName'),
      ),
      _JenisKatalog.pemusik => _localizedValue(
        context,
        item,
        idKeys: const ['nama_musisi', 'nama_pemusik', 'nama', 'nama_lengkap'],
        enKeys: const [
          'nama_musisi_en',
          'nama_pemusik_en',
          'nama_en',
          'nama_lengkap_en',
        ],
        fallback: l10n.translate('defaultMusicianName'),
      ),
      _JenisKatalog.komunitas => _localizedValue(
        context,
        item,
        idKeys: const ['nama_komunitas', 'nama_community'],
        enKeys: const [
          'nama_komunitas_en',
          'nama_community_en',
          'english_name',
        ],
        fallback: l10n.translate('defaultCommunityName'),
      ),
    };
  }

  /// Subjudul hasil pencarian: genre (pemusik/komunitas) dan wilayah;
  /// tanpa keduanya -> nama jenis katalog.
  String subjudul(BuildContext context, Map<String, dynamic> item) {
    final genre = switch (this) {
      _JenisKatalog.sanggar => const <String>[],
      _JenisKatalog.pemusik => localizedDataList(
        context,
        item,
        idKeys: const ['genre_musik'],
        enKeys: const ['genre_musik_en'],
      ),
      _JenisKatalog.komunitas => localizedDataList(
        context,
        item,
        idKeys: const ['jenis_musik'],
        enKeys: const ['jenis_musik_en'],
      ),
    };
    final wilayah = item['wilayah']?.toString().trim() ?? '';
    final lokasi = wilayah.isNotEmpty
        ? wilayah
        : lokasiSingkat(
            item['alamat_sanggar'] ?? item['alamat_lengkap'] ?? item['alamat'],
          );

    final bagian = [if (genre.isNotEmpty) genre.first, lokasi]
      ..removeWhere((s) => s.trim().isEmpty);
    return bagian.isEmpty
        ? AppLocalizations.of(context).translate(labelKey)
        : bagian.join(' · ');
  }

  void buka(BuildContext context, Map<String, dynamic> item) {
    Navigator.push(context, switch (this) {
      _JenisKatalog.sanggar => MaterialPageRoute<void>(
        builder: (_) => DetailSanggarScreen(sanggarId: item['id'].toString()),
      ),
      _JenisKatalog.pemusik || _JenisKatalog.komunitas => ruteRingan<void>(
        (_) => DetailPemusikScreen(data: item),
      ),
    });
  }
}

/// Avatar saran & hasil pencarian: logo sanggar (utuh, di atas putih),
/// atau foto sampul (dipotong rapi); tanpa gambar / gagal dimuat ->
/// huruf pertama nama di atas latar jingga lembut.
class _AvatarKatalog extends StatelessWidget {
  const _AvatarKatalog({
    required this.jenis,
    required this.item,
    this.ukuran = 40,
  });

  final _JenisKatalog jenis;
  final Map<String, dynamic> item;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final logo = jenis == _JenisKatalog.sanggar
        ? urlFotoValid(item['logo_url'])
        : '';
    final foto = logo.isNotEmpty
        ? logo
        : jenis == _JenisKatalog.sanggar
        ? fotoSanggar(item)
        : urlFotoValid(item['foto_url']);

    final nama = jenis.nama(context, item).trim();
    final inisial = ColoredBox(
      color: AppColors.orangeDeep.withValues(alpha: 0.1),
      child: Center(
        child: Text(
          nama.isEmpty ? '?' : nama.characters.first.toUpperCase(),
          style: TextStyle(
            color: AppColors.orangeDeep,
            fontSize: ukuran * 0.42,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );

    return Container(
      width: ukuran,
      height: ukuran,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: foto.isEmpty
          ? inisial
          // Cache disk; decode seukuran avatar x kepadatan layar.
          : GambarJaringan(
              foto,
              // Logo jangan terpotong; foto boleh dipotong mengisi kotak.
              fit: logo.isNotEmpty ? BoxFit.contain : BoxFit.cover,
              latar: AppColors.surface,
              lebarTampil: ukuran,
              tinggiTampil: ukuran,
              pudarMasuk: const Duration(milliseconds: 150),
              saatGagal: inisial,
            ),
    );
  }
}

// ----------------------------------------------------------------------------
// Daftar saran langsung di bawah kotak cari: maks. 3 per jenis, dikelompokkan
// dengan ikon; ketuk saran -> detail, baris terakhir -> halaman hasil lengkap.
// ----------------------------------------------------------------------------

class _SaranPencarian extends StatelessWidget {
  const _SaranPencarian({
    required this.kata,
    required this.kataSaran,
    required this.saran,
    required this.memuat,
    required this.gagal,
    required this.tinggiMaks,
    required this.onPilih,
    required this.onCariSemua,
  });

  final String kata;
  final String kataSaran;
  final Map<String, List<Map<String, dynamic>>>? saran;
  final bool memuat;
  final bool gagal;
  final double tinggiMaks;
  final void Function(_JenisKatalog jenis, Map<String, dynamic> item) onPilih;
  final VoidCallback onCariSemua;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saran = this.saran;
    final kelompok = [
      for (final jenis in _JenisKatalog.values)
        if (saran?[jenis.name]?.isNotEmpty ?? false) jenis,
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowStrong,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: tinggiMaks),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Slot tetap 2 px supaya daftar tidak bergeser saat memuat.
              SizedBox(
                height: 2,
                child: memuat
                    ? const LinearProgressIndicator(
                        color: AppColors.primary,
                        backgroundColor: Colors.transparent,
                      )
                    : null,
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(top: 4),
                  children: [
                    if (gagal)
                      _info(l10n.translate('searchSuggestFail'))
                    else if (saran != null && kelompok.isEmpty && !memuat)
                      _info(
                        l10n.translate(
                          'searchNoSuggestions',
                          args: {'query': kataSaran},
                        ),
                      ),
                    for (final jenis in kelompok) ...[
                      _judul(l10n.translate(jenis.labelKey)),
                      for (final item in saran![jenis.name]!)
                        _baris(context, jenis, item),
                    ],
                    const Divider(height: 1, color: AppColors.border),
                    InkWell(
                      onTap: onCariSemua,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: AppColors.orangeDeep,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.translate(
                                  'searchSeeAll',
                                  args: {'query': kata},
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.orangeDeep,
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _info(String teks) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
      ),
    );
  }

  Widget _judul(String teks) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text(
        teks.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _baris(
    BuildContext context,
    _JenisKatalog jenis,
    Map<String, dynamic> item,
  ) {
    return InkWell(
      onTap: () => onPilih(jenis, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _AvatarKatalog(jenis: jenis, item: item),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                _sorot(jenis.nama(context, item), kataSaran),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  /// Bagian nama yang cocok dengan kata kunci ditebalkan.
  static TextSpan _sorot(String nama, String kata) {
    const biasa = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: AppColors.textPrimary,
    );
    final i = kata.isEmpty
        ? -1
        : nama.toLowerCase().indexOf(kata.toLowerCase());
    if (i < 0 || i + kata.length > nama.length) {
      return TextSpan(text: nama, style: biasa);
    }
    return TextSpan(
      style: biasa,
      children: [
        TextSpan(text: nama.substring(0, i)),
        TextSpan(
          text: nama.substring(i, i + kata.length),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        TextSpan(text: nama.substring(i + kata.length)),
      ],
    );
  }
}

// ============================================================================
// PROMO
// ============================================================================

/// Decode lebih dulu gambar yang tampil di frame pertama Beranda (banner
/// pertama, logo header, ikon kategori) dengan provider yang SAMA persis
/// dengan widget-nya, jadi kena entri cache yang sama. Dipanggil SplashPage
/// selama animasinya: peralihan ke Beranda tidak lagi ikut men-decode
/// gambar di tengah transisi.
Future<void> precacheAsetBeranda(BuildContext context) {
  final mq = MediaQuery.of(context);
  final dpr = mq.devicePixelRatio;
  final lebarBanner = _BannerCard.hitungLebarDecode(
    mq.size.width - mq.padding.horizontal - _PromoBannerState._jarakTepi * 2,
    _PromoBannerState._tinggi,
    dpr,
  );
  final tinggiLogo = (_LogoCluster._height * dpr).ceil();

  // Banner bawaan pertama: tampil bila tabel banners kosong / gagal dimuat.
  return Future.wait([
    precacheImage(
      _BannerCard.penyedia(_PromoBannerState._bawaan.first, lebarBanner),
      context,
    ),
    for (final logo in _LogoCluster._logos)
      precacheImage(ResizeImage(AssetImage(logo), height: tinggiLogo), context),
    for (final ikon in const [
      'assets/icons/icon_sanggar.png',
      'assets/icons/icon_pemusik.png',
      'assets/icons/icon_komunitas.png',
      'assets/icons/icon_booking.png',
    ])
      precacheImage(ResizeImage(AssetImage(ikon), width: 120), context),
  ]);
}

class _PromoBanner extends StatefulWidget {
  const _PromoBanner();

  @override
  State<_PromoBanner> createState() => _PromoBannerState();
}

// Banner dari tabel public.banners (BannerService): bergeser otomatis,
// diketuk membuka detail sanggar atau URL. Selama dimuat tampil kerangka
// seukuran carousel; bila kosong / gagal, banner bawaan (aset) dipakai
// supaya Beranda tidak kehilangan banner.
class _PromoBannerState extends State<_PromoBanner> {
  final PageController controller = PageController();

  // Halaman aktif: hanya titik indikator yang mendengarkan, bukan
  // seluruh carousel.
  final ValueNotifier<int> _halaman = ValueNotifier<int>(0);

  static const _tinggi = 172.0;
  static const _jarakTepi = 20.0;
  static const _jedaGeser = Duration(seconds: 5);

  static List<_BannerData> get _bawaan => [
    _BannerData(
      tag: tr('ETALASE BUDAYA JAKARTA', 'JAKARTA CULTURAL SHOWCASE'),
      title: tr(
        'Lestarikan Seni,\nSemarakkan Acaramu!',
        'Preserve the Arts,\nLiven Up Your Event!',
      ),
      subtitle: tr(
        'Sewa sanggar tari Betawi resmi & terpercaya langsung dari sanggar pilihan.',
        'Book official, trusted Betawi dance studios directly.',
      ),
      asetLokal: 'assets/images/iklan1.jpg',
      fokus: const Alignment(-0.2, -0.45),
    ),
    _BannerData(
      tag: tr('MUSIK TRADISIONAL BETAWI', 'BETAWI TRADITIONAL MUSIC'),
      title: tr(
        'Meriahkan Momen Spesial\ndengan Gambang Kromong!',
        'Make Special Moments Lively\nwith Gambang Kromong!',
      ),
      subtitle: tr(
        'Hadirkan nuansa budaya autentik untuk pernikahan, festival & pentas.',
        'Bring an authentic cultural touch to weddings, festivals & performances.',
      ),
      asetLokal: 'assets/images/iklan2.jpg',
    ),
    _BannerData(
      tag: tr('BOOKING PRAKTIS & AMAN', 'EASY & SECURE BOOKING'),
      title: tr(
        'Pesan Jasa Seni Kapan Saja\n& Transparan',
        'Book Art Services Anytime\n& Transparently',
      ),
      subtitle: tr(
        'Cek ulasan publik, pilih tanggal pertunjukan, dan bayar dengan mudah.',
        'Check public reviews, pick a performance date, and pay easily.',
      ),
      asetLokal: 'assets/images/iklan3.jpg',
    ),
  ];

  bool _memuat = true;

  /// Banner dari Supabase; null = pakai [_bawaan].
  List<_BannerData>? _dinamis;

  List<_BannerData> get _banners => _dinamis ?? _bawaan;

  Timer? _otomatis;

  /// Lebar decode foto banner (px); null sebelum layout diketahui.
  int? _lebarDecode;

  bool _mulai = false;

  /// Permintaan dikirim segera (jaringan berjalan selama transisi masuk),
  /// hasilnya baru diterapkan setelah transisi tuntas.
  Future<void> _muat() async {
    List<BannerBeranda>? data;
    try {
      data = await BannerService.aktif();
    } catch (e) {
      debugPrint('[Banner] Gagal memuat, pakai banner bawaan: $e');
    }
    if (!mounted) return;
    // Kerangka -> carousel (dan decode foto banner) baru setelah transisi
    // masuk Beranda (dari splash / login) tuntas, bukan di tengahnya.
    await tungguTransisiMasuk(context);
    if (!mounted) return;
    setState(() {
      _dinamis = data == null || data.isEmpty
          ? null
          : [for (final b in data) _dariBanner(b)];
      _memuat = false;
    });
    _halaman.value = 0;
    _precacheTetangga(0);
    _mulaiOtomatis();
  }

  _BannerData _dariBanner(BannerBeranda b) => _BannerData(
    title: b.title,
    url: b.imageUrl,
    onTap: switch (b.aksi) {
      AksiBanner.detailSanggar => () => _bukaSanggar(b.targetId!),
      AksiBanner.urlLuar => () => _bukaUrl(b.targetId!),
      AksiBanner.tidakAda => null,
    },
  );

  void _bukaSanggar(String id) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DetailSanggarScreen(sanggarId: id),
      ),
    );
  }

  Future<void> _bukaUrl(String url) async {
    final uri = BannerBeranda.urlAman(url);
    var terbuka = false;
    if (uri != null) {
      try {
        terbuka = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (e) {
        debugPrint('[Banner] Gagal membuka $url: $e');
      }
    }
    if (!terbuka && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Tautan tidak dapat dibuka.', 'The link could not be opened.'),
          ),
        ),
      );
    }
  }

  // ---------------------------------------------------------
  // Geser otomatis
  // ---------------------------------------------------------

  /// Mulai / ulang hitungan geser otomatis. Dipanggil lagi setiap
  /// halaman berganti, jadi banner yang baru digeser pengguna tetap
  /// tampil penuh [_jedaGeser].
  void _mulaiOtomatis() {
    _otomatis?.cancel();
    if (!mounted || _memuat || _banners.length < 2) return;
    // Pengaturan "kurangi gerakan" di perangkat: tidak bergeser sendiri.
    if (MediaQuery.disableAnimationsOf(context)) return;
    _otomatis = Timer.periodic(_jedaGeser, (_) => _geserBerikut());
  }

  void _geserBerikut() {
    if (!mounted || !controller.hasClients) return;
    // Halaman lain menutupi Beranda: jangan bergeser di belakangnya.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (!TickerMode.getValuesNotifier(context).value.enabled) return;
    // Banner tergulir keluar layar, atau Beranda sedang digulir: animasi
    // geser tidak terlihat / menumpuk dengan frame gulir. Lewati giliran.
    if (!_terlihat()) return;
    if (Scrollable.maybeOf(context)?.position.isScrollingNotifier.value ??
        false) {
      return;
    }
    final berikut = (_halaman.value + 1) % _banners.length;
    controller.animateToPage(
      berikut,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
    );
  }

  /// true bila sebagian banner berada di dalam layar.
  bool _terlihat() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final atas = box.localToGlobal(Offset.zero).dy;
    return atas + box.size.height > 0 &&
        atas < MediaQuery.sizeOf(context).height;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // tungguTransisiMasuk butuh ModalRoute: tidak boleh dari initState.
    if (!_mulai) {
      _mulai = true;
      _muat();
    }
    // Lebar kartu = lebar layar - inset aman kiri/kanan (SafeArea di
    // HomeScreen) - padding 20 di kedua sisi.
    final mq = MediaQuery.of(context);
    final lebarKartu = mq.size.width - mq.padding.horizontal - _jarakTepi * 2;
    final lebar = _BannerCard.hitungLebarDecode(
      lebarKartu,
      _tinggi,
      mq.devicePixelRatio,
    );
    if (lebar != _lebarDecode) {
      _lebarDecode = lebar;
      _precacheTetangga(_halaman.value);
    }
  }

  /// Decode banner sebelah kiri/kanan lebih dulu supaya tidak ada
  /// frame berat saat digeser. Provider-nya identik dengan yang
  /// dipakai _BannerCard, jadi kena cache yang sama.
  void _precacheTetangga(int index) {
    final lebar = _lebarDecode;
    if (lebar == null || _memuat) return;
    final banners = _banners;
    for (final i in [index - 1, index + 1]) {
      if (i < 0 || i >= banners.length) continue;
      precacheImage(
        _BannerCard.penyedia(banners[i], lebar),
        context,
        // Gagal unduh ditangani errorBuilder kartu saat tampil.
        onError: (_, _) {},
      );
    }
  }

  @override
  void dispose() {
    _otomatis?.cancel();
    controller.dispose();
    _halaman.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_memuat) {
      // Kerangka setinggi carousel + titik: tata letak tidak melompat.
      return const Padding(
        padding: EdgeInsets.fromLTRB(_jarakTepi, 0, _jarakTepi, 16),
        child: SizedBox(
          height: _tinggi,
          child: ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(22)),
            child: _LatarBanner(),
          ),
        ),
      );
    }

    final banners = _banners;

    return Column(
      children: [
        SizedBox(
          height: _tinggi,
          // Jeda geser otomatis selama jari menahan / menggeser banner.
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification && n.dragDetails != null) {
                _otomatis?.cancel();
              } else if (n is ScrollEndNotification) {
                _mulaiOtomatis();
              }
              return false;
            },
            child: PageView.builder(
              controller: controller,
              itemCount: banners.length,
              onPageChanged: (index) {
                _halaman.value = index;
                _precacheTetangga(index);
              },
              // Kartu statis: berganti halaman tidak membangun ulang kartu.
              itemBuilder: (_, index) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _jarakTepi),
                  child: _BannerCard(
                    data: banners[index],
                    lebarDecode: _lebarDecode,
                  ),
                );
              },
            ),
          ),
        ),

        const SizedBox(height: 10),

        ValueListenableBuilder<int>(
          valueListenable: _halaman,
          builder: (_, halaman, _) => banners.length < 2
              ? const SizedBox(height: 6)
              : _TitikHalaman(jumlah: banners.length, aktif: halaman),
        ),
      ],
    );
  }
}

/// Latar hangat selama foto banner dimuat atau bila gagal dimuat.
class _LatarBanner extends StatelessWidget {
  const _LatarBanner({this.gagal = false});

  final bool gagal;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.creamDeep, AppColors.greyLight],
        ),
      ),
      child: Center(
        child: Icon(
          gagal ? Icons.image_not_supported_outlined : Icons.image_outlined,
          size: 34,
          color: AppColors.primary.withValues(alpha: 0.28),
        ),
      ),
    );
  }
}

/// Indikator titik carousel; hanya ini yang dibangun ulang saat geser.
class _TitikHalaman extends StatelessWidget {
  const _TitikHalaman({required this.jumlah, required this.aktif});

  final int jumlah;
  final int aktif;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(jumlah, (index) {
        final selected = index == aktif;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: selected ? 20 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary
                : AppColors.primary.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(10),
          ),
        );
      }),
    );
  }
}

class _BannerData {
  final String? tag;
  final String? title;
  final String? subtitle;

  /// Salah satu diisi: aset lokal (banner bawaan) atau URL foto
  /// (tabel banners).
  final String? asetLokal;
  final String? url;

  /// Titik fokus potongan foto (mis. wajah penari utama).
  final Alignment fokus;

  /// null: banner tidak bisa diketuk.
  final VoidCallback? onTap;

  const _BannerData({
    this.tag,
    this.title,
    this.subtitle,
    this.asetLokal,
    this.url,
    this.fokus = Alignment.center,
    this.onTap,
  }) : assert((asetLokal == null) != (url == null));
}

/// Banner: foto, gradasi hangat dari bawah, teks di kiri bawah dengan
/// garis amber.
///
/// Performa (raster): kartu sepenuhnya statis. Sebelumnya foto diberi
/// gerak Ken Burns tanpa henti (AnimationController berulang 14 detik),
/// yang memaksa raster ulang foto + klip sudut + bayangan di SETIAP
/// frame walau Beranda diam; teks juga memakai bayangan blur per huruf.
/// Kini satu-satunya gerak adalah geser antarhalaman PageView. Foto aset
/// aslinya ~4000 px di-decode seukuran kartu ([lebarDecode]).
class _BannerCard extends StatelessWidget {
  final _BannerData data;

  /// Lebar decode (px) foto; null = belum diketahui, pakai aset asli.
  final int? lebarDecode;

  const _BannerCard({required this.data, required this.lebarDecode});

  /// Lebar decode untuk BoxFit.cover di kotak [lebar] x [tinggi] dp:
  /// cukup untuk foto lanskap s.d. 16:9. Hanya lebar yang diset supaya
  /// rasio foto terjaga.
  static int hitungLebarDecode(double lebar, double tinggi, double dpr) {
    final logis = lebar > tinggi * 16 / 9 ? lebar : tinggi * 16 / 9;
    return (logis * dpr).ceil();
  }

  /// Provider yang sama untuk tampilan & precache (kunci cache identik).
  /// Foto jaringan lewat cached_network_image: tersimpan di cache disk,
  /// tidak diunduh ulang setiap membuka Beranda.
  static ImageProvider penyedia(_BannerData data, int? lebar) {
    final url = data.url;
    final ImageProvider dasar = url != null
        ? CachedNetworkImageProvider(url)
        : AssetImage(data.asetLokal!);
    return lebar == null ? dasar : ResizeImage(dasar, width: lebar);
  }

  static const _radius = BorderRadius.all(Radius.circular(22));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      // Bayangan ringan: blur kecil = biaya raster kecil saat digeser.
      decoration: const BoxDecoration(
        borderRadius: _radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowStrong,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: _radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: penyedia(data, lebarDecode),
              fit: BoxFit.cover,
              alignment: data.fokus,
              // Sudah seukuran tampilan: tidak perlu mipmap (medium).
              filterQuality: FilterQuality.low,
              gaplessPlayback: true,
              // Foto jaringan: latar hangat lalu foto memudar masuk.
              frameBuilder: data.url == null ? null : _pudarMasuk,
              errorBuilder: (_, _, _) => const _LatarBanner(gagal: true),
            ),

            _overlay(data),

            if (data.onTap != null)
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: data.onTap),
              ),
          ],
        ),
      ),
    );
  }

  static Widget _pudarMasuk(
    BuildContext context,
    Widget child,
    int? frame,
    bool sinkron,
  ) {
    // Sudah ada di cache memori: langsung tampil tanpa animasi.
    if (sinkron) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        const _LatarBanner(),
        AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          child: child,
        ),
      ],
    );
  }

  // Teks tanpa bayangan blur (mahal per huruf); keterbacaan dijaga oleh
  // gradasi gelap di bawahnya.
  Widget _overlay(_BannerData data) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Gradasi sinematik: gelap hangat dari bawah-kiri.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                AppColors.scrim,
                AppColors.scrimSoft,
                Colors.transparent,
              ],
              stops: [0, 0.5, 0.9],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [AppColors.scrimWarm, Colors.transparent],
              stops: [0, 0.65],
            ),
          ),
        ),

        // Teks
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (data.tag case final tag?) ...[
                Row(
                  children: [
                    Container(width: 16, height: 1.2, color: AppColors.yellow),
                    const SizedBox(width: 8),
                    Text(
                      tag,
                      style: const TextStyle(
                        color: AppColors.yellow,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2.4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (data.title case final title?)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              if (data.subtitle case final subtitle?) ...[
                const SizedBox(height: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.onImage,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Garis rambut dalam: tepi terasa "dibingkai".
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: _radius,
              border: Border.fromBorderSide(
                BorderSide(color: AppColors.onImageLine),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// CATEGORY
// ============================================================================

class _CategoryItem {
  final String title;
  final Widget customIcon;
  final Color backgroundColor;
  final VoidCallback onTap;

  const _CategoryItem({
    required this.title,
    required this.customIcon,
    required this.backgroundColor,
    required this.onTap,
  });
}

class _CategoryList extends StatelessWidget {
  const _CategoryList();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final categories = <_CategoryItem>[
      _CategoryItem(
        title: l10n.translate('categoryStudio'),
        customIcon: Image.asset(
          'assets/icons/icon_sanggar.png',
          width: _ukuranIkonKategori,
          height: _ukuranIkonKategori,
          cacheWidth: 120,
          fit: BoxFit.contain,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Sanggar: $error');
            return const Icon(
              Icons.theater_comedy_rounded,
              size: 26,
              color: AppColors.orangeDeep,
            );
          },
        ),
        backgroundColor: AppColors.orangeSoft,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SanggarScreen()),
          );
        },
      ),
      _CategoryItem(
        title: l10n.translate('categoryMusician'),
        customIcon: Image.asset(
          'assets/icons/icon_pemusik.png',
          width: _ukuranIkonKategori,
          height: _ukuranIkonKategori,
          cacheWidth: 120,
          fit: BoxFit.contain,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Pemusik: $error');
            return const Icon(
              Icons.music_note_rounded,
              size: 26,
              color: AppColors.violet,
            );
          },
        ),
        backgroundColor: AppColors.violetTint,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PemusikScreen()),
          );
        },
      ),
      _CategoryItem(
        title: l10n.translate('categoryCommunity'),
        customIcon: Image.asset(
          'assets/icons/icon_komunitas.png',
          width: _ukuranIkonKategori,
          height: _ukuranIkonKategori,
          cacheWidth: 120,
          fit: BoxFit.contain,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Komunitas: $error');
            return const Icon(
              Icons.groups_rounded,
              size: 26,
              color: AppColors.success,
            );
          },
        ),
        backgroundColor: AppColors.successTint,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const PemusikScreen(initialJenis: 'komunitas'),
            ),
          );
        },
      ),
      _CategoryItem(
        title: l10n.translate('categoryBooking'),
        customIcon: Image.asset(
          'assets/icons/icon_booking.png',
          width: _ukuranIkonKategori,
          height: _ukuranIkonKategori,
          cacheWidth: 120,
          fit: BoxFit.contain,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Booking: $error');
            return const Icon(
              Icons.confirmation_number_rounded,
              size: 26,
              color: AppColors.orangeDeep,
            );
          },
        ),
        backgroundColor: AppColors.orangeSoft,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SanggarScreen()),
          );
        },
      ),
    ];

    // Empat menu dibagi rata selebar layar (tanpa gulir horizontal).
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in categories)
            Expanded(
              child: InkWell(
                onTap: item.onTap,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: _ukuranIkonKategori,
                        height: _ukuranIkonKategori,
                        decoration: BoxDecoration(
                          color: item.backgroundColor,
                          shape: BoxShape.circle,
                        ),
                        clipBehavior: Clip.antiAlias,
                        alignment: Alignment.center,
                        child: item.customIcon,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.title,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Diameter lingkaran ikon menu Jelajahi (gambar ikon mengisi penuh,
/// BoxFit.contain agar tidak terpotong).
const double _ukuranIkonKategori = 58;

// ============================================================================
// SANGGAR
// ============================================================================

// Kartu sanggar & pemusik di Beranda = kartu katalog yang sama
// (KatalogCard), selebar [_lebarKartuBeranda] dalam baris horizontal.
const double _lebarKartuBeranda = 180;
const double _rasioFotoBeranda = 1.25;

/// Tinggi baris kartu horizontal, termasuk ruang bayangan kartu.
double _tinggiBarisKartu(BuildContext context) =>
    KatalogCard.tinggi(context, _lebarKartuBeranda, rasio: _rasioFotoBeranda) +
    14;

Widget _barisKartu(
  BuildContext context, {
  required int itemCount,
  required IndexedWidgetBuilder itemBuilder,
}) {
  // itemExtent tetap (kartu + jarak 12): posisi tiap kartu dihitung
  // langsung tanpa mengukur kartu, jadi daftar panjang tetap ringan.
  // Jarak ada di kanan tiap kartu; padding kanan dikurangi 12 supaya
  // tepi akhir tetap 20.
  return SizedBox(
    height: _tinggiBarisKartu(context),
    child: ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 14),
      scrollDirection: Axis.horizontal,
      // Sama dengan grid Sanggar: kartu tanpa state, satu
      // RepaintBoundary per kartu.
      addAutomaticKeepAlives: false,
      addRepaintBoundaries: true,
      itemCount: itemCount,
      itemExtent: _lebarKartuBeranda + 12,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(right: 12),
        child: itemBuilder(context, index),
      ),
    ),
  );
}

// Bagian horizontal di bawah menyimpan Future-nya di State: query
// berjalan sekali saat bagian dibuat, bukan di setiap build (ganti
// bahasa / rebuild induk tidak memicu query & spinner ulang).
//
// Query katalog berjalan SESUDAH banner (data ringan, dimuat di
// initState-nya): menunggu transisi masuk Beranda (mis. dari Login)
// tuntas dan satu frame tergambar, lalu bergiliran per [_jedaBagian].
// Tiga respons + decode foto kartu tidak lagi menumpuk di tengah
// animasi atau jatuh di frame yang sama.
const _jedaBagian = Duration(milliseconds: 150);

Future<T> _muatSetelahTransisi<T>(
  BuildContext context,
  int urutan,
  Future<T> Function() muat,
) async {
  await tungguTransisiMasuk(context);
  final frame = Completer<void>();
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => frame.complete())
    ..scheduleFrame();
  await frame.future;
  if (urutan > 0) await Future<void>.delayed(_jedaBagian * urutan);
  return muat();
}

class _SanggarHorizontal extends StatefulWidget {
  const _SanggarHorizontal();

  @override
  State<_SanggarHorizontal> createState() => _SanggarHorizontalState();
}

class _SanggarHorizontalState extends State<_SanggarHorizontal> {
  // Sanggar berfoto didahulukan (lihat urutkanSanggarUnggulan); getSanggar
  // sendiri tetap urut nama karena dipakai juga oleh katalog & pencarian.
  late Future<List<Map<String, dynamic>>> _data = _muatSetelahTransisi(
    context,
    0,
    _muat,
  );

  Future<List<Map<String, dynamic>>> _muat() =>
      SupabaseService.getSanggar().then(urutkanSanggarUnggulan);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SizedBox(
            height: _tinggiBarisKartu(context),
            child: const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        if (snapshot.hasError) {
          debugPrint('HOME SANGGAR ERROR: ${snapshot.error}');

          return _errorBox(
            l10n.translate('failedLoadStudio'),
            onRetry: () => setState(() => _data = _muat()),
          );
        }

        final data = snapshot.data ?? [];

        if (data.isEmpty) {
          return _emptyBox(l10n.translate('emptyStudio'));
        }

        return _barisKartu(
          context,
          itemCount: data.length,
          itemBuilder: (context, index) => SanggarCard(
            sanggar: data[index],
            rasioFoto: _rasioFotoBeranda,
            onTap: () => _JenisKatalog.sanggar.buka(context, data[index]),
          ),
        );
      },
    );
  }
}

// ============================================================================
// PEMUSIK
// ============================================================================

class _PemusikHorizontal extends StatefulWidget {
  const _PemusikHorizontal();

  @override
  State<_PemusikHorizontal> createState() => _PemusikHorizontalState();
}

class _PemusikHorizontalState extends State<_PemusikHorizontal> {
  // Semua pemusik, bukan hanya is_unggulan = true: pemusik baru (default
  // bukan unggulan) langsung tampil. getPemusik sudah mendahulukan unggulan.
  late final Future<List<Map<String, dynamic>>> _data = _muatSetelahTransisi(
    context,
    1,
    SupabaseService.getPemusik,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SizedBox(
            height: _tinggiBarisKartu(context),
            child: const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        if (snapshot.hasError) {
          debugPrint('HOME PEMUSIK ERROR: ${snapshot.error}');

          return _errorBox(l10n.translate('failedLoadMusician'));
        }

        final data = snapshot.data ?? [];

        if (data.isEmpty) {
          return _emptyBox(l10n.translate('emptyMusician'));
        }

        return _barisKartu(
          context,
          itemCount: data.length,
          itemBuilder: (context, index) => PemusikCard(
            pemusik: data[index],
            rasioFoto: _rasioFotoBeranda,
            onTap: () => _JenisKatalog.pemusik.buka(context, data[index]),
          ),
        );
      },
    );
  }
}

// ============================================================================
// KOMUNITAS
// ============================================================================

class _KomunitasHorizontal extends StatefulWidget {
  const _KomunitasHorizontal();

  @override
  State<_KomunitasHorizontal> createState() => _KomunitasHorizontalState();
}

class _KomunitasHorizontalState extends State<_KomunitasHorizontal> {
  // Semua komunitas (unggulan didahulukan oleh getKomunitas), supaya
  // komunitas yang baru ditambahkan ikut tampil.
  late final Future<List<Map<String, dynamic>>> _data = _muatSetelahTransisi(
    context,
    2,
    SupabaseService.getKomunitas,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 240,
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        if (snapshot.hasError) {
          debugPrint('HOME KOMUNITAS ERROR: ${snapshot.error}');

          return _errorBox(l10n.translate('failedLoadCommunity'));
        }

        final data = snapshot.data ?? [];

        if (data.isEmpty) {
          return _emptyBox(l10n.translate('emptyCommunity'));
        }

        return SizedBox(
          height: 256,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: data.length,
            // = lebar _KomunitasHomeCard (termasuk jarak kanannya).
            itemExtent: _KomunitasHomeCard.lebar,
            itemBuilder: (_, index) {
              return _KomunitasHomeCard(komunitas: data[index]);
            },
          ),
        );
      },
    );
  }
}

class _KomunitasHomeCard extends StatelessWidget {
  final Map<String, dynamic> komunitas;

  const _KomunitasHomeCard({required this.komunitas});

  static const double lebar = 270;

  String _listValue(String key) {
    final value = komunitas[key];

    if (value is List) {
      return value.map((e) => e.toString()).join(', ');
    }

    if (value == null) {
      return '';
    }

    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final nama = _localizedValue(
      context,
      komunitas,
      idKeys: const ['nama_komunitas', 'nama_community'],
      enKeys: const ['nama_komunitas_en', 'nama_community_en', 'english_name'],
      fallback: l10n.translate('defaultCommunityName'),
    );

    final ketua = komunitas['ketua_komunitas']?.toString() ?? '';

    final anggota = komunitas['jumlah_anggota']?.toString() ?? '';

    final tahun = komunitas['tahun_berdiri']?.toString() ?? '';

    final jenisMusik = _listValue('jenis_musik');

    return SizedBox(
      width: lebar,
      child: Padding(
        padding: const EdgeInsets.only(right: 13),
        child: InkWell(
          borderRadius: BorderRadius.circular(_T.cardRadius),
          onTap: () {
            Navigator.push(
              context,
              ruteRingan((_) => DetailPemusikScreen(data: komunitas)),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(_T.cardRadius),
              border: Border.all(color: AppColors.border),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.shadowSoft,
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 104,
                  width: double.infinity,
                  color: AppColors.infoTint,
                  child: const Center(
                    child: Icon(
                      Icons.groups_rounded,
                      size: 46,
                      color: AppColors.info,
                    ),
                  ),
                ),

                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nama,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),

                        const SizedBox(height: 6),

                        if (ketua.isNotEmpty)
                          Text(
                            l10n.translate(
                              'communityLeader',
                              args: {'name': ketua},
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.textSecondary,
                            ),
                          ),

                        if (tahun.isNotEmpty || anggota.isNotEmpty)
                          const SizedBox(height: 5),

                        if (tahun.isNotEmpty || anggota.isNotEmpty)
                          Text(
                            [
                              if (tahun.isNotEmpty)
                                l10n.translate(
                                  'communityFoundedYear',
                                  args: {'year': tahun},
                                ),
                              if (anggota.isNotEmpty)
                                l10n.translate(
                                  'communityMembersCount',
                                  args: {'count': anggota},
                                ),
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),

                        const Spacer(),

                        if (jenisMusik.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF2E6FE0,
                              ).withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(
                                _T.chipRadius,
                              ),
                            ),
                            child: Text(
                              jenisMusik,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.info,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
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
}

// ============================================================================
// SECTION TITLE
// ============================================================================
//
// Tambahan aksen bar kecil di depan judul -- ciri khas visual
// yang bikin section terasa "diberi tanda", bukan cuma teks
// bold biasa seperti template pada umumnya.
// ============================================================================

/// Judul bagian Beranda. Menerima kunci terjemahan (bukan teks) dan
/// halaman tujuan "Lihat Semua" sebagai widget const, sehingga judul
/// bisa dibuat const dan tidak ikut dibangun ulang bersama induknya.
class _SectionTitle extends StatelessWidget {
  final String titleKey;
  final String subtitleKey;

  /// Halaman "Lihat Semua"; null = tanpa tautan.
  final Widget? tujuan;

  const _SectionTitle({
    required this.titleKey,
    required this.subtitleKey,
    this.tujuan,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = l10n.translate(titleKey);
    final subtitle = l10n.translate(subtitleKey);
    final tujuan = this.tujuan;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          if (tujuan != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => tujuan),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  l10n.translate('seeAll'),
                  style: const TextStyle(
                    color: AppColors.orangeDeep,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// EMPTY / ERROR
// ============================================================================

Widget _emptyBox(String text) {
  return SizedBox(
    height: 150,
    child: Center(
      child: Text(text, style: const TextStyle(color: AppColors.textSecondary)),
    ),
  );
}

Widget _errorBox(String text, {VoidCallback? onRetry}) {
  return SizedBox(
    height: 150,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.textSecondary,
            size: 30,
          ),
          const SizedBox(height: 8),
          Text(text, style: const TextStyle(color: AppColors.textSecondary)),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(tr('Coba lagi', 'Try again')),
            ),
        ],
      ),
    ),
  );
}

// ============================================================================
// SEARCH RESULT
// ============================================================================

class SearchResultScreen extends StatefulWidget {
  final String query;

  const SearchResultScreen({super.key, required this.query});

  @override
  State<SearchResultScreen> createState() => _SearchResultScreenState();
}

class _SearchResultScreenState extends State<SearchResultScreen> {
  // Pencarian sekali per layar, bukan di setiap build.
  late final Future<Map<String, List<Map<String, dynamic>>>> _hasil =
      SupabaseService.searchAll(widget.query);

  String get query => widget.query;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        // Tanpa tooltip (label "Kembali" yang muncul di bawah panah);
        // label tetap dibacakan pembaca layar lewat Semantics.
        leading: Semantics(
          label: MaterialLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        ),
        title: Text(
          l10n.translate('searchResultsTitle'),
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      body: FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
        future: _hasil,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          if (snapshot.hasError) {
            debugPrint('SEARCH ERROR: ${snapshot.error}');

            return Center(
              child: Text(
                l10n.translate('searchFail'),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            );
          }

          final result = snapshot.data ?? {};

          final sanggar = result['sanggar'] ?? [];

          final pemusik = result['pemusik'] ?? [];

          final komunitas = result['komunitas'] ?? [];

          // Kartu hasil dibangun lazily per kelompok (SliverList.builder);
          // hanya yang tampil di layar yang dibuat & dilukis.
          Widget teks(Widget child) => SliverToBoxAdapter(child: child);
          const jarakKelompok = SliverToBoxAdapter(child: SizedBox(height: 24));
          const jarakJudul = SliverToBoxAdapter(child: SizedBox(height: 10));

          Widget kelompok(
            String judul,
            String teksKosong,
            List<Map<String, dynamic>> data,
            Widget Function(Map<String, dynamic> item) kartu,
          ) {
            return SliverMainAxisGroup(
              slivers: [
                teks(_resultSectionLabel(judul)),
                jarakJudul,
                if (data.isEmpty)
                  teks(
                    Text(
                      teksKosong,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: data.length,
                    itemBuilder: (_, i) => kartu(data[i]),
                  ),
              ],
            );
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(20),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    teks(
                      Text(
                        l10n.translate('resultsFor', args: {'query': query}),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    jarakKelompok,
                    kelompok(
                      l10n.translate('sanggarLabel'),
                      l10n.translate('noResultsSanggar'),
                      sanggar,
                      (item) => _SearchResultCard(
                        jenis: _JenisKatalog.sanggar,
                        item: item,
                      ),
                    ),
                    jarakKelompok,
                    kelompok(
                      l10n.translate('pemusikLabel'),
                      l10n.translate('noResultsPemusik'),
                      pemusik,
                      (item) => _SearchResultCard(
                        jenis: _JenisKatalog.pemusik,
                        item: item,
                      ),
                    ),
                    jarakKelompok,
                    kelompok(
                      l10n.translate('categoryCommunity'),
                      l10n.translate('noResultsCommunity'),
                      komunitas,
                      (item) => _SearchResultCard(
                        jenis: _JenisKatalog.komunitas,
                        item: item,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _resultSectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: AppColors.textPrimary,
      ),
    );
  }
}

class _SearchResultCard extends StatelessWidget {
  final _JenisKatalog jenis;
  final Map<String, dynamic> item;

  const _SearchResultCard({required this.jenis, required this.item});

  static final _sudut = BorderRadius.circular(14);

  @override
  Widget build(BuildContext context) {
    // Kartu putih tanpa garis tepi, bayangan tipis di atas kanvas hangat.
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: _sudut,
        boxShadow: const [
          BoxShadow(color: AppColors.shadowSoft, blurRadius: 8),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => jenis.buka(context, item),
          borderRadius: _sudut,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _AvatarKatalog(jenis: jenis, item: item, ukuran: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        jenis.nama(context, item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        jenis.subjudul(context, item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
