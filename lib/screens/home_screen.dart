import 'dart:async';

import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import '../chat/chat_inbox_screen.dart';

import '../l10n/app_localizations.dart';
import '../services/chat_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../utils/foto_sanggar.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/language_flag.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/kembali_ke_atas.dart';

import 'detail_sanggar_screen.dart';
import 'detail_pemusik_screen.dart';
import 'pemusik_screen.dart';
import 'profile_screen.dart' show LanguageScreen;
import 'sanggar_screen.dart';

class _T {
  static const bg = Color(0xFFFFF8F1);
  static const orange = Color(0xFFE87519);
  static const orangeDeep = Color(0xFFB94B0A);
  static const ink = Color(0xFF1F2937);
  static const muted = Color(0xFF6B7280);
  static const border = Color(0xFFEAD7C2);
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
    final l10n = AppLocalizations.of(context);

    return KembaliKeAtas(
      child: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF8F1), Color(0xFFFFF3E8)],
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

              const SliverToBoxAdapter(child: _PromoBanner()),

              const SliverToBoxAdapter(child: SizedBox(height: 22)),

              // =====================================================
              // KATEGORI
              // =====================================================
              SliverToBoxAdapter(
                child: _SectionTitle(
                  title: l10n.translate('homeExploreTitle'),
                  subtitle: l10n.translate('homeExploreSubtitle'),
                  showSeeAll: false,
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              const SliverToBoxAdapter(child: _CategoryList()),

              const SliverToBoxAdapter(child: SizedBox(height: 30)),

              // =====================================================
              // SANGGAR
              // =====================================================
              SliverToBoxAdapter(
                child: _SectionTitle(
                  title: l10n.translate('featuredStudiosTitle'),
                  subtitle: l10n.translate('featuredStudiosSubtitle'),
                  showSeeAll: true,
                  onSeeAll: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SanggarScreen()),
                    );
                  },
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              const SliverToBoxAdapter(child: _SanggarHorizontal()),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),

              // =====================================================
              // PEMUSIK
              // =====================================================
              SliverToBoxAdapter(
                child: _SectionTitle(
                  title: l10n.translate('selectedMusicians'),
                  subtitle: l10n.translate('selectedMusiciansSubtitle'),
                  showSeeAll: true,
                  onSeeAll: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PemusikScreen()),
                    );
                  },
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              const SliverToBoxAdapter(child: _PemusikHorizontal()),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),

              // =====================================================
              // KOMUNITAS
              // =====================================================
              SliverToBoxAdapter(
                child: _SectionTitle(
                  title: l10n.translate('communityTitle'),
                  subtitle: l10n.translate('communitySubtitle'),
                  showSeeAll: true,
                  onSeeAll: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const PemusikScreen(initialJenis: 'komunitas'),
                      ),
                    );
                  },
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

              const SliverToBoxAdapter(child: _KomunitasHorizontal()),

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
          color: _T.orange,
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const _LogoCluster(),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate('appTitle'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _T.ink,
                    letterSpacing: -0.2,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.translate('homeHeaderSubtitle'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: _T.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // Kotak masuk chat di header seperti pola marketplace:
          // ikon sederhana tanpa kotak/background dekoratif, dengan
          // badge pesan belum dibaca.
          IconButton(
            onPressed: () async {
              if (!await pastikanLogin(
                context,
                alasan: 'Masuk dulu untuk melihat chat dengan sanggar.',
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
                backgroundColor: _T.orangeDeep,
                textColor: Colors.white,
                label: Text(jumlah > 99 ? '99+' : '$jumlah'),
                child: child,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: _T.ink,
                size: 23,
              ),
            ),
          ),
          const SizedBox(width: 6),
          const CartIconButton(color: _T.ink, compact: true),
          const SizedBox(width: 6),
          _LanguageButton(onLanguageChanged: onLanguageChanged),
        ],
      ),
    );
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
            colors: [Color(0xFFFFFFFF), Color(0xFFFFF5EE)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFEAD8C7), width: 1),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF111827).withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Icon(Icons.search_rounded, color: _T.orange, size: 21),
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
                  color: _T.ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: l10n.translate('homeSearchPlaceholder'),
                  hintStyle: const TextStyle(color: _T.muted, fontSize: 13.5),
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
                  backgroundColor: _T.orange,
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
// Jenis katalog di pencarian: ikon, label, nama tampil, dan halaman detail.
// Dipakai saran langsung dan halaman hasil supaya keduanya selalu sama.
// ----------------------------------------------------------------------------

enum _JenisKatalog {
  sanggar(Icons.theater_comedy_rounded, _T.orange, 'sanggarLabel'),
  pemusik(Icons.music_note_rounded, Colors.deepPurple, 'pemusikLabel'),
  komunitas(Icons.groups_rounded, Color(0xFF2E6FE0), 'categoryCommunity');

  const _JenisKatalog(this.ikon, this.warna, this.labelKey);

  final IconData ikon;
  final Color warna;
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
        boxShadow: [
          BoxShadow(
            color: _T.ink.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: _T.border),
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
                        color: _T.orange,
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
                    const Divider(height: 1, color: _T.border),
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
                              color: _T.orangeDeep,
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
                                  color: _T.orangeDeep,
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
      child: Text(teks, style: const TextStyle(fontSize: 13, color: _T.muted)),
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
          color: _T.muted,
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
            DecoratedBox(
              decoration: BoxDecoration(
                color: jenis.warna.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SizedBox.square(
                dimension: 34,
                child: Icon(jenis.ikon, size: 18, color: jenis.warna),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                _sorot(jenis.nama(context, item), kataSaran),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 20, color: _T.muted),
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
      color: _T.ink,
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

  return Future.wait([
    precacheImage(
      _BannerCard.gambar(_PromoBannerState._gambar.first, lebarBanner),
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

class _PromoBannerState extends State<_PromoBanner> {
  final PageController controller = PageController();

  // Halaman aktif: hanya titik indikator & status "aktif" tiap banner
  // yang mendengarkan, bukan seluruh carousel.
  final ValueNotifier<int> _halaman = ValueNotifier<int>(0);

  static const _tinggi = 172.0;
  static const _jarakTepi = 20.0;

  static const _gambar = [
    'assets/images/iklan1.jpg',
    'assets/images/iklan2.jpg',
    'assets/images/iklan3.jpg',
  ];

  /// Lebar decode foto banner (px); null sebelum layout diketahui.
  int? _lebarDecode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
    if (lebar == null) return;
    for (final i in [index - 1, index + 1]) {
      if (i < 0 || i >= _gambar.length) continue;
      precacheImage(_BannerCard.gambar(_gambar[i], lebar), context);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    _halaman.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = <_BannerData>[
      _BannerData(
        tag: 'ETALASE BUDAYA JAKARTA',
        title: 'Lestarikan Seni,\nSemarakkan Acaramu!',
        subtitle:
            'Sewa sanggar tari Betawi resmi & terpercaya langsung dari sanggar pilihan.',
        imagePath: _gambar[0],
        fokus: const Alignment(-0.2, -0.45),
      ),
      _BannerData(
        tag: 'MUSIK TRADISIONAL BETAWI',
        title: 'Meriahkan Momen Spesial\ndengan Gambang Kromong!',
        subtitle:
            'Hadirkan nuansa budaya autentik untuk pernikahan, festival & pentas.',
        imagePath: _gambar[1],
      ),
      _BannerData(
        tag: 'BOOKING PRAKTIS & AMAN',
        title: 'Pesan Jasa Seni Kapan Saja\n& Transparan',
        subtitle:
            'Cek ulasan publik, pilih tanggal pertunjukan, dan bayar dengan mudah.',
        imagePath: _gambar[2],
      ),
    ];

    return Column(
      children: [
        SizedBox(
          height: _tinggi,
          child: PageView.builder(
            controller: controller,
            itemCount: banners.length,
            onPageChanged: (index) {
              _halaman.value = index;
              _precacheTetangga(index);
            },
            itemBuilder: (_, index) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: _jarakTepi),
                child: ValueListenableBuilder<int>(
                  valueListenable: _halaman,
                  builder: (_, halaman, _) => _BannerCard(
                    data: banners[index],
                    aktif: index == halaman,
                    lebarDecode: _lebarDecode,
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 10),

        ValueListenableBuilder<int>(
          valueListenable: _halaman,
          builder: (_, halaman, _) =>
              _TitikHalaman(jumlah: banners.length, aktif: halaman),
        ),
      ],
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
            color: selected ? _T.orange : _T.orange.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(10),
          ),
        );
      }),
    );
  }
}

class _BannerData {
  final String tag;
  final String title;
  final String subtitle;
  final String imagePath;

  /// Titik fokus potongan foto (mis. wajah penari utama).
  final Alignment fokus;

  const _BannerData({
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.imagePath,
    this.fokus = Alignment.center,
  });
}

/// Banner sinematik: foto bergeser-perbesar sangat pelan saat tampil,
/// gradasi hangat dari bawah, teks di kiri bawah dengan garis amber.
///
/// Performa (raster): foto aset aslinya ~4000 px; di sini di-decode
/// seukuran kartu ([lebarDecode]) sehingga gerak Ken Burns tiap frame
/// hanya menggambar ~1200 px. Foto yang bergerak berada di layer
/// sendiri (RepaintBoundary), sedangkan gradasi, teks berbayang, dan
/// bingkai di layer statis yang tidak dilukis ulang tiap frame.
class _BannerCard extends StatefulWidget {
  final _BannerData data;
  final bool aktif;

  /// Lebar decode (px) foto; null = belum diketahui, pakai aset asli.
  final int? lebarDecode;

  const _BannerCard({
    required this.data,
    required this.aktif,
    required this.lebarDecode,
  });

  static const _skalaMaks = 1.08;

  /// Lebar decode untuk BoxFit.cover di kotak [lebar] x [tinggi] dp:
  /// cukup untuk foto lanskap s.d. 16:9 dan perbesaran Ken Burns.
  /// Hanya lebar yang diset supaya rasio foto terjaga.
  static int hitungLebarDecode(double lebar, double tinggi, double dpr) {
    final logis = lebar > tinggi * 16 / 9 ? lebar : tinggi * 16 / 9;
    return (logis * _skalaMaks * dpr).ceil();
  }

  /// Provider yang sama untuk tampilan & precache (kunci cache identik).
  static ImageProvider gambar(String path, int lebar) =>
      ResizeImage(AssetImage(path), width: lebar);

  @override
  State<_BannerCard> createState() => _BannerCardState();
}

class _BannerCardState extends State<_BannerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _gerak = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  late final Animation<double> _skala = Tween<double>(
    begin: 1.02,
    end: _BannerCard._skalaMaks,
  ).animate(CurvedAnimation(parent: _gerak, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    _atur();
  }

  @override
  void didUpdateWidget(_BannerCard old) {
    super.didUpdateWidget(old);
    if (old.aktif != widget.aktif) _atur();
  }

  void _atur() {
    final hemat = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (widget.aktif && !hemat) {
      _gerak.repeat(reverse: true);
    } else {
      _gerak.stop();
    }
  }

  @override
  void dispose() {
    _gerak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final lebar = widget.lebarDecode;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2616130F),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Foto dengan gerak Ken Burns yang nyaris tak terasa.
            // ScaleTransition hanya melukis ulang (tanpa rebuild widget)
            // dan dibatasi RepaintBoundary-nya sendiri.
            RepaintBoundary(
              child: ScaleTransition(
                scale: _skala,
                alignment: data.fokus,
                child: Image(
                  image: lebar == null
                      ? AssetImage(data.imagePath)
                      : _BannerCard.gambar(data.imagePath, lebar),
                  fit: BoxFit.cover,
                  alignment: data.fokus,
                  // Sudah seukuran tampilan: tidak perlu mipmap (medium).
                  filterQuality: FilterQuality.low,
                  gaplessPlayback: true,
                ),
              ),
            ),

            // Lapisan statis (gradasi, teks berbayang, bingkai) di layer
            // terpisah: tidak dilukis ulang selama foto bergerak.
            RepaintBoundary(child: _overlay(data)),
          ],
        ),
      ),
    );
  }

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
              colors: [Color(0xE016130F), Color(0x5516130F), Color(0x00000000)],
              stops: [0, 0.5, 0.9],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0x662A1405), Color(0x00000000)],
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
              Row(
                children: [
                  Container(width: 16, height: 1.2, color: AppColors.yellow),
                  const SizedBox(width: 8),
                  Text(
                    data.tag,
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
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  data.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    shadows: [Shadow(color: Color(0x6616130F), blurRadius: 12)],
                  ),
                ),
              ),
              const SizedBox(height: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  data.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 12,
                    height: 1.35,
                    shadows: const [
                      Shadow(color: Color(0x4416130F), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Garis rambut dalam: tepi terasa "dibingkai".
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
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
          width: 60,
          height: 60,
          cacheWidth: 120,
          fit: BoxFit.cover,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Sanggar: $error');
            return const Icon(
              Icons.theater_comedy_rounded,
              size: 30,
              color: _T.orangeDeep,
            );
          },
        ),
        backgroundColor: const Color(0xFFFFE7CF),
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
          width: 60,
          height: 60,
          cacheWidth: 120,
          fit: BoxFit.cover,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Pemusik: $error');
            return const Icon(
              Icons.music_note_rounded,
              size: 30,
              color: Colors.deepPurple,
            );
          },
        ),
        backgroundColor: const Color(0xFFE9DEFF),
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
          width: 60,
          height: 60,
          cacheWidth: 120,
          fit: BoxFit.cover,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Komunitas: $error');
            return const Icon(
              Icons.groups_rounded,
              size: 30,
              color: Color(0xFF1B8755),
            );
          },
        ),
        backgroundColor: const Color(0xFFDDF5E9),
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
          width: 60,
          height: 60,
          cacheWidth: 120,
          fit: BoxFit.cover,
          errorBuilder: (_, error, _) {
            debugPrint('[HomeScreen Category Icon Error] Booking: $error');
            return const Icon(
              Icons.confirmation_number_rounded,
              size: 30,
              color: _T.orangeDeep,
            );
          },
        ),
        backgroundColor: const Color(0xFFFFE9CF),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SanggarScreen()),
          );
        },
      ),
    ];

    return SizedBox(
      height: 128,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final item = categories[index];

          return SizedBox(
            width: 76,
            child: InkWell(
              onTap: item.onTap,
              borderRadius: BorderRadius.circular(18),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: item.backgroundColor,
                      shape: BoxShape.circle,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Center(child: item.customIcon),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: _T.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ============================================================================
// SANGGAR
// ============================================================================

const String _kDefaultSanggarPhoto =
    'https://images.unsplash.com/photo-1546707012-0c9f63da0956?auto=format&fit=crop&w=600&q=80';
const String _kDefaultPemusikPhoto =
    'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?auto=format&fit=crop&w=600&q=80';

// Bagian horizontal di bawah menyimpan Future-nya di State: query
// berjalan sekali saat bagian dibuat, bukan di setiap build (ganti
// bahasa / rebuild induk tidak memicu query & spinner ulang).

class _SanggarHorizontal extends StatefulWidget {
  const _SanggarHorizontal();

  @override
  State<_SanggarHorizontal> createState() => _SanggarHorizontalState();
}

class _SanggarHorizontalState extends State<_SanggarHorizontal> {
  // Sanggar berfoto didahulukan (lihat urutkanSanggarUnggulan); getSanggar
  // sendiri tetap urut nama karena dipakai juga oleh katalog & pencarian.
  late final Future<List<Map<String, dynamic>>> _data =
      SupabaseService.getSanggar().then(urutkanSanggarUnggulan);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 225,
            child: Center(child: CircularProgressIndicator(color: _T.orange)),
          );
        }

        if (snapshot.hasError) {
          debugPrint('HOME SANGGAR ERROR: ${snapshot.error}');

          return _errorBox(l10n.translate('failedLoadStudio'));
        }

        final data = snapshot.data ?? [];

        if (data.isEmpty) {
          return _emptyBox(l10n.translate('emptyStudio'));
        }

        return SizedBox(
          height: 248,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: data.length,
            itemBuilder: (_, index) {
              return _SanggarHomeCard(sanggar: data[index]);
            },
          ),
        );
      },
    );
  }
}

class _SanggarHomeCard extends StatelessWidget {
  final Map<String, dynamic> sanggar;

  const _SanggarHomeCard({required this.sanggar});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final nama = _localizedValue(
      context,
      sanggar,
      idKeys: const ['nama_sanggar', 'nama_studio'],
      enKeys: const [
        'nama_sanggar_en',
        'nama_sanggar_english',
        'nama_sanggar_inggris',
        'nama_studio_en',
        'english_name',
      ],
      fallback: l10n.translate('defaultStudioName'),
    );

    final grade = sanggar['grade']?.toString() ?? '';
    final id = sanggar['id'];

    final foto = fotoSanggar(sanggar);
    final effectiveFoto = foto.isNotEmpty ? foto : _kDefaultSanggarPhoto;

    // Lokasi
    String lokasi = '';
    for (final key in ['lokasi', 'kecamatan', 'alamat', 'wilayah']) {
      final v = sanggar[key]?.toString() ?? '';
      if (v.trim().isNotEmpty) {
        lokasi = v;
        break;
      }
    }

    // Rating
    final ratingAvg = (sanggar['rating_average'] as num?)?.toDouble() ?? 0.0;
    final ratingCount = (sanggar['rating_count'] as num?)?.toInt() ?? 0;
    final hasRating = ratingAvg >= 1.0 && ratingCount > 0;

    // Grade color
    Color gradeColor;
    switch (grade.toUpperCase()) {
      case 'A':
        gradeColor = const Color(0xFF16A34A);
        break;
      case 'B':
        gradeColor = const Color(0xFF2563EB);
        break;
      default:
        gradeColor = _T.orangeDeep;
    }

    return SizedBox(
      width: 196,
      child: Padding(
        padding: const EdgeInsets.only(right: 13),
        child: InkWell(
          borderRadius: BorderRadius.circular(_T.cardRadius),
          onTap: id == null
              ? null
              : () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DetailSanggarScreen(sanggarId: id),
                    ),
                  );
                },
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(_T.cardRadius),
              border: Border.all(color: _T.border),
              boxShadow: [
                BoxShadow(
                  color: _T.ink.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Foto ──────────────────────────────────────────
                Stack(
                  children: [
                    SizedBox(
                      height: 128,
                      width: double.infinity,
                      child: GambarJaringan(
                        effectiveFoto,
                        latar: const Color(0xFFF5EBDC),
                        lebarTampil: 196,
                        tinggiTampil: 128,
                        saatGagal: _photoPlaceholder(),
                      ),
                    ),
                    // Rating badge top-right
                    if (hasRating)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 11,
                                color: Color(0xFFFBBF24),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                ratingAvg.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),

                // ── Info ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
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
                          color: _T.ink,
                          height: 1.25,
                        ),
                      ),

                      if (lokasi.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 11,
                              color: _T.muted,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                lokasi,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: _T.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 8),

                      // Grade badge
                      if (grade.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: gradeColor.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(_T.chipRadius),
                          ),
                          child: Text(
                            '${l10n.translate('gradeLabel')} $grade',
                            style: TextStyle(
                              color: gradeColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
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
      ),
    );
  }

  Widget _photoPlaceholder() {
    return Container(
      color: const Color(0xFFF5EBDC),
      child: const Center(
        child: Icon(Icons.theater_comedy_rounded, color: _T.orange, size: 40),
      ),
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
  late final Future<List<Map<String, dynamic>>> _data =
      SupabaseService.getPemusik(unggulan: true);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 224,
            child: Center(child: CircularProgressIndicator(color: _T.orange)),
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

        final featured = data.length > 6 ? data.sublist(0, 6) : data;

        return SizedBox(
          height: 236,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: featured.length,
            itemBuilder: (_, index) {
              return _PemusikHomeCard(pemusik: featured[index]);
            },
          ),
        );
      },
    );
  }
}

class _PemusikHomeCard extends StatelessWidget {
  final Map<String, dynamic> pemusik;

  const _PemusikHomeCard({required this.pemusik});

  String _value(List<String> keys) {
    for (final key in keys) {
      final value = pemusik[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return '';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final nama = _localizedValue(
      context,
      pemusik,
      idKeys: const ['nama_musisi', 'nama_pemusik', 'nama', 'nama_lengkap'],
      enKeys: const [
        'nama_musisi_en',
        'nama_pemusik_en',
        'nama_en',
        'nama_lengkap_en',
      ],
      fallback: l10n.translate('defaultMusicianName'),
    );

    final panggung = _value(['nama_panggung']);

    final jenis = _value(['jenis_pemusik']);

    String foto = '';
    for (final key in ['foto_url', 'image_url', 'foto', 'photo_url', 'photo']) {
      final v = pemusik[key]?.toString().trim() ?? '';
      if (v.isNotEmpty &&
          (v.startsWith('http://') || v.startsWith('https://'))) {
        foto = v;
        break;
      }
    }

    final effectiveFoto = foto.isNotEmpty ? foto : _kDefaultPemusikPhoto;

    final genreValue = pemusik['genre_musik'];

    String genre = '';

    if (genreValue is List && genreValue.isNotEmpty) {
      genre = genreValue.map((e) => e.toString()).join(', ');
    } else if (genreValue != null) {
      genre = genreValue.toString();
    }

    final ratingAvg = (pemusik['rating_average'] as num?)?.toDouble() ?? 0.0;
    final ratingCount = (pemusik['rating_count'] as num?)?.toInt() ?? 0;
    final hasRating = ratingAvg >= 1.0 && ratingCount > 0;

    return SizedBox(
      width: 196,
      height: 232,
      child: Padding(
        padding: const EdgeInsets.only(right: 13),
        child: InkWell(
          borderRadius: BorderRadius.circular(_T.cardRadius),
          onTap: () {
            Navigator.push(
              context,
              ruteRingan((_) => DetailPemusikScreen(data: pemusik)),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(_T.cardRadius),
              border: Border.all(color: _T.border),
              boxShadow: [
                BoxShadow(
                  color: _T.ink.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Foto ──────────────────────────────────────────
                Stack(
                  children: [
                    SizedBox(
                      height: 110,
                      width: double.infinity,
                      child: _foto(effectiveFoto),
                    ),
                    if (hasRating)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 11,
                                color: Color(0xFFFBBF24),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                ratingAvg.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        nama.isEmpty
                            ? l10n.translate('defaultMusicianName')
                            : nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _T.ink,
                        ),
                      ),

                      if (panggung.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          panggung,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: _T.muted,
                          ),
                        ),
                      ],

                      const SizedBox(height: 7),

                      if (jenis.isNotEmpty)
                        _smallTag(jenis, Colors.deepPurple.shade400),

                      if (genre.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          genre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10, color: _T.muted),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _foto(String url) {
    final effectiveUrl = url.trim().isNotEmpty
        ? url.trim()
        : _kDefaultPemusikPhoto;

    return GambarJaringan(
      effectiveUrl,
      latar: const Color(0xFFF0EAFB),
      lebarTampil: 196,
      tinggiTampil: 110,
      saatGagal: _placeholder(),
    );
  }

  Widget _placeholder() {
    return Container(
      color: const Color(0xFFF0EAFB),
      child: const Center(
        child: Icon(
          Icons.music_note_rounded,
          size: 40,
          color: Colors.deepPurple,
        ),
      ),
    );
  }

  Widget _smallTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(_T.chipRadius),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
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
  late final Future<List<Map<String, dynamic>>> _data =
      SupabaseService.getKomunitas(unggulan: true);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 240,
            child: Center(child: CircularProgressIndicator(color: _T.orange)),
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

        final featured = data.length > 6 ? data.sublist(0, 6) : data;

        return SizedBox(
          height: 256,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: featured.length,
            itemBuilder: (_, index) {
              return _KomunitasHomeCard(komunitas: featured[index]);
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
      width: 270,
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
              border: Border.all(color: _T.border),
              boxShadow: [
                BoxShadow(
                  color: _T.ink.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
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
                  color: const Color(0xFFEAF1FF),
                  child: const Center(
                    child: Icon(
                      Icons.groups_rounded,
                      size: 46,
                      color: Color(0xFF2E6FE0),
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
                            color: _T.ink,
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
                              color: _T.muted,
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
                              color: _T.muted,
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
                                color: Color(0xFF2E6FE0),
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

class _SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool showSeeAll;
  final VoidCallback? onSeeAll;

  const _SectionTitle({
    required this.title,
    required this.subtitle,
    this.showSeeAll = true,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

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
                    color: _T.ink,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _T.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          if (showSeeAll)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onSeeAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  l10n.translate('seeAll'),
                  style: const TextStyle(
                    color: _T.orangeDeep,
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
      child: Text(text, style: const TextStyle(color: _T.muted)),
    ),
  );
}

Widget _errorBox(String text) {
  return SizedBox(
    height: 150,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, color: _T.muted, size: 30),
          const SizedBox(height: 8),
          Text(text, style: const TextStyle(color: _T.muted)),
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
      backgroundColor: _T.bg,
      appBar: AppBar(
        backgroundColor: _T.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          l10n.translate('searchResultsTitle'),
          style: const TextStyle(color: _T.ink, fontWeight: FontWeight.w800),
        ),
        iconTheme: const IconThemeData(color: _T.ink),
      ),
      body: FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
        future: _hasil,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: _T.orange),
            );
          }

          if (snapshot.hasError) {
            debugPrint('SEARCH ERROR: ${snapshot.error}');

            return Center(
              child: Text(
                l10n.translate('searchFail'),
                style: const TextStyle(color: _T.muted),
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
                    Text(teksKosong, style: const TextStyle(color: _T.muted)),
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
                          color: _T.ink,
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
        color: _T.ink,
      ),
    );
  }
}

class _SearchResultCard extends StatelessWidget {
  final _JenisKatalog jenis;
  final Map<String, dynamic> item;

  const _SearchResultCard({required this.jenis, required this.item});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => jenis.buka(context, item),
      borderRadius: BorderRadius.circular(15),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: _T.border),
        ),
        child: Row(
          children: [
            Icon(jenis.ikon, color: jenis.warna),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                jenis.nama(context, item),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _T.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
