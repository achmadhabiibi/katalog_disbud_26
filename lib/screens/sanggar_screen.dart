import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../widgets/sanggar_card.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/wilayah_filter.dart';
import 'detail_sanggar_screen.dart';
import '../l10n/localized_text.dart';

class SanggarScreen extends StatefulWidget {
  const SanggarScreen({super.key});

  @override
  State<SanggarScreen> createState() => _SanggarScreenState();
}

class _SanggarScreenState extends State<SanggarScreen> {
  final TextEditingController searchController = TextEditingController();
  Timer? _debounce;

  List<Map<String, dynamic>> sanggarList = [];

  bool loading = true;
  bool isGridView = true;
  String? selectedGrade;
  String? selectedWilayah;

  /// Pemuatan terakhir gagal (jaringan/server), beda dengan hasil kosong.
  bool gagal = false;

  bool get _adaFilter =>
      selectedGrade != null ||
      selectedWilayah != null ||
      searchController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    loadSanggar();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    searchController.dispose();
    super.dispose();
  }

  Future<void> loadSanggar() async {
    if (!mounted) return;
    setState(() => loading = sanggarList.isEmpty || loading);

    try {
      final data = await SupabaseService.getSanggar(
        search: searchController.text.trim(),
        grade: selectedGrade,
        wilayah: selectedWilayah,
      );

      if (!mounted) return;
      setState(() {
        sanggarList = data;
        gagal = false;
        loading = false;
      });
    } catch (e) {
      // Pesan Supabase lengkap sudah dicetak di getSanggar.
      debugPrint('Error get sanggar: $e');
      if (!mounted) return;
      // Jangan tampilkan daftar lama di bawah filter baru: kosongkan dan
      // beri tahu bahwa pemuatan gagal (bukan "tidak ditemukan").
      setState(() {
        sanggarList = [];
        gagal = true;
        loading = false;
      });
    }
  }

  /// Tunggu pengguna selesai mengetik sebelum mencari.
  /// Tombol hapus di kolom cari ikut controller (ValueListenableBuilder),
  /// jadi ketikan tidak membangun ulang seluruh grid.
  void _cariDenganJeda(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      setState(() => loading = true);
      loadSanggar();
    });
  }

  void _resetFilter() {
    searchController.clear();
    setState(() {
      selectedGrade = null;
      selectedWilayah = null;
      loading = true;
    });
    loadSanggar();
  }

  void bukaDetail(Map<String, dynamic> sanggar) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailSanggarScreen(sanggarId: sanggar['id']),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(context),
            _search(),
            _gradeFilter(),
            Expanded(
              child: KembaliKeAtas(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _content(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _header(BuildContext context) {
    final canPop = Navigator.canPop(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(canPop ? 8 : 20, 16, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (canPop)
            IconButton(
              tooltip: tr('Kembali', 'Back'),
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('ETALASE', 'SHOWCASE'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                    color: AppColors.orangeDeep,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocalizations.of(context).translate('sanggarTitle'),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
          _TampilanToggle(
            grid: isGridView,
            onChanged: (grid) => setState(() => isGridView = grid),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SEARCH & FILTER
  // ============================================================

  Widget _search() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: searchController,
        builder: (context, nilai, _) => TextField(
          controller: searchController,
          onChanged: _cariDenganJeda,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: tr('Cari nama sanggar', 'Search studio name'),
            fillColor: Colors.white,
            suffixIcon: nilai.text.isEmpty
                ? null
                : IconButton(
                    tooltip: tr('Hapus pencarian', 'Clear search'),
                    onPressed: () {
                      searchController.clear();
                      _cariDenganJeda('');
                    },
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
          ),
        ),
      ),
    );
  }

  /// Satu baris geser: chip grade, pemisah, lalu chip wilayah Jakarta.
  Widget _gradeFilter() {
    const grades = <String?>[null, 'A', 'B'];

    final chips = <Widget>[
      for (final grade in grades)
        ChoiceChip(
          label: Text(grade == null ? tr('Semua', 'All') : 'Grade $grade'),
          selected: selectedGrade == grade,
          onSelected: (_) {
            setState(() {
              selectedGrade = grade;
              loading = true;
            });
            loadSanggar();
          },
        ),
      const VerticalDivider(width: 9, indent: 8, endIndent: 8),
      ...chipWilayah(
        terpilih: selectedWilayah,
        onPilih: (wilayah) {
          setState(() {
            selectedWilayah = wilayah;
            loading = true;
          });
          loadSanggar();
        },
      ),
    ];

    return SizedBox(
      height: 46,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => chips[index],
      ),
    );
  }

  // ============================================================
  // CONTENT
  // ============================================================

  Widget _content() {
    if (loading) {
      return _Kerangka(key: const ValueKey('memuat'), grid: isGridView);
    }

    if (sanggarList.isEmpty) {
      return _Kosong(
        key: const ValueKey('kosong'),
        gagal: gagal,
        adaFilter: _adaFilter,
        onReset: _resetFilter,
        onMuatUlang: () {
          setState(() => loading = true);
          loadSanggar();
        },
      );
    }

    return RefreshIndicator(
      key: ValueKey('isi-$isGridView'),
      onRefresh: loadSanggar,
      child: isGridView ? _grid() : _list(),
    );
  }

  Widget _grid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const padding = 20.0;
        const jarak = 14.0;
        final kolom = constraints.maxWidth >= 700 ? 3 : 2;
        final lebar =
            (constraints.maxWidth - padding * 2 - jarak * (kolom - 1)) / kolom;

        return GridView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(padding, 12, padding, 32),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: kolom,
            crossAxisSpacing: jarak,
            mainAxisSpacing: jarak + 4,
            mainAxisExtent: SanggarCard.gridExtent(context, lebar),
          ),
          itemCount: sanggarList.length,
          itemBuilder: (context, index) {
            final sanggar = sanggarList[index];
            return SanggarCard(
              sanggar: sanggar,
              onTap: () => bukaDetail(sanggar),
            );
          },
        );
      },
    );
  }

  Widget _list() {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      itemCount: sanggarList.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final sanggar = sanggarList[index];
        return SanggarCard(
          sanggar: sanggar,
          isGrid: false,
          onTap: () => bukaDetail(sanggar),
        );
      },
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

/// Pengalih tampilan grid / daftar.
class _TampilanToggle extends StatelessWidget {
  const _TampilanToggle({required this.grid, required this.onChanged});

  final bool grid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tombol(bool nilai, IconData icon, String tooltip) {
      final aktif = grid == nilai;
      return IconButton(
        tooltip: tooltip,
        onPressed: () => onChanged(nilai),
        style: IconButton.styleFrom(
          backgroundColor: aktif ? AppColors.orangeTint : Colors.transparent,
          foregroundColor: aktif ? AppColors.orangeDeep : AppColors.muted,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
        ),
        icon: Icon(icon, size: 20),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tombol(
            true,
            Icons.grid_view_rounded,
            tr('Tampilan grid', 'Grid view'),
          ),
          tombol(
            false,
            Icons.view_agenda_outlined,
            tr('Tampilan daftar', 'List view'),
          ),
        ],
      ),
    );
  }
}

/// Kerangka kartu yang berdenyut halus selama data dimuat.
class _Kerangka extends StatefulWidget {
  const _Kerangka({super.key, required this.grid});

  final bool grid;

  @override
  State<_Kerangka> createState() => _KerangkaState();
}

class _KerangkaState extends State<_Kerangka>
    with SingleTickerProviderStateMixin {
  late final AnimationController _denyut = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _denyut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget blok({double? width, required double height, double radius = 8}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.creamDeep,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
    }

    Widget kartu() {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        padding: const EdgeInsets.all(12),
        child: widget.grid
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: blok(height: double.infinity, radius: 14)),
                  const SizedBox(height: 12),
                  blok(width: 110, height: 13),
                  const SizedBox(height: 8),
                  blok(width: 80, height: 10),
                ],
              )
            : Row(
                children: [
                  blok(width: 96, height: 96, radius: 14),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        blok(width: 140, height: 14),
                        const SizedBox(height: 10),
                        blok(width: 90, height: 10),
                      ],
                    ),
                  ),
                ],
              ),
      );
    }

    return FadeTransition(
      opacity: Tween(begin: 0.55, end: 1.0).animate(_denyut),
      child: widget.grid
          ? GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 18,
                childAspectRatio: 0.66,
              ),
              itemCount: 4,
              itemBuilder: (_, _) => kartu(),
            )
          : ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, _) => SizedBox(height: 120, child: kartu()),
            ),
    );
  }
}

class _Kosong extends StatelessWidget {
  const _Kosong({
    super.key,
    required this.gagal,
    required this.adaFilter,
    required this.onReset,
    required this.onMuatUlang,
  });

  final bool gagal;
  final bool adaFilter;
  final VoidCallback onReset;
  final VoidCallback onMuatUlang;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(40, 72, 40, 32),
      children: [
        Text(
          gagal
              ? tr('Gagal memuat sanggar', 'Failed to load studios')
              : tr('Sanggar tidak ditemukan', 'Studio not found'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          gagal
              ? tr(
                  'Periksa koneksi internet, lalu coba lagi.',
                  'Check your internet connection, then try again.',
                )
              : adaFilter
              ? tr(
                  'Coba kata kunci lain, wilayah lain, atau tampilkan semua.',
                  'Try another keyword or area, or show all.',
                )
              : tr(
                  'Katalog sanggar belum dapat dimuat.',
                  'The studio catalog could not be loaded.',
                ),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.inkSoft,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: OutlinedButton(
            onPressed: adaFilter && !gagal ? onReset : onMuatUlang,
            child: Text(
              adaFilter && !gagal
                  ? tr('Hapus Filter', 'Clear Filter')
                  : tr('Muat Ulang', 'Reload'),
            ),
          ),
        ),
      ],
    );
  }
}
