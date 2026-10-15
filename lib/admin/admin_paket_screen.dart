import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/app_localizations.dart';
import '../utils/localized_data.dart';
import 'kelola_paket_sanggar_screen.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// ADMIN: PILIH SANGGAR UNTUK KELOLA PAKET
// ============================================================
//
// Tampilan premium: header gelap, status badge per sanggar
// (belum diatur / sebagian / lengkap) supaya admin langsung
// tahu sanggar mana yang belum diisi harga paketnya.
// ============================================================

class AdminPaketScreen extends StatefulWidget {
  const AdminPaketScreen({super.key});

  @override
  State<AdminPaketScreen> createState() => _AdminPaketScreenState();
}

class _AdminPaketScreenState extends State<AdminPaketScreen> {
  static const Color _orange = Color(0xFFD97706);
  static const Color _orangeDeep = Color(0xFF92400E);
  static const Color _charcoal = Color(0xFF1C1917);
  static const Color _background = Color(0xFFFAF7F2);

  List<Map<String, dynamic>> sanggarList = [];
  List<Map<String, dynamic>> filteredList = [];

  // sanggarId -> jumlah paket aktif yang sudah diisi (0-3)
  final Map<String, int> jumlahPaketPerSanggar = {};

  bool loading = true;
  final searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    searchController.addListener(_filter);
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => loading = true);

    try {
      final sanggarData = await Supabase.instance.client
          .from('sanggar')
          .select('*')
          .order('nama_sanggar');

      final paketData = await Supabase.instance.client
          .from('paket_sanggar')
          .select('sanggar_id, is_aktif');

      final counts = <String, int>{};

      for (final row in List<Map<String, dynamic>>.from(paketData)) {
        if (row['is_aktif'] != true) continue;
        final id = row['sanggar_id'].toString();
        counts[id] = (counts[id] ?? 0) + 1;
      }

      if (!mounted) return;

      setState(() {
        sanggarList = List<Map<String, dynamic>>.from(sanggarData);
        filteredList = sanggarList;
        jumlahPaketPerSanggar
          ..clear()
          ..addAll(counts);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Gagal memuat sanggar: ${pesanGalatUmum(e)}',
                'Failed to load studios: ${pesanGalatUmum(e)}',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _filter() {
    final query = searchController.text.trim().toLowerCase();

    setState(() {
      filteredList = sanggarList
          .where(
            (s) => (s['nama_sanggar'] ?? '').toString().toLowerCase().contains(
              query,
            ),
          )
          .toList();
    });
  }

  ({String label, Color color, Color bg, IconData icon}) _statusFor(
    int jumlah,
    AppLocalizations l10n,
  ) {
    if (jumlah >= 3) {
      return (
        label: l10n.translate('statusComplete'),
        color: const Color(0xFF15803D),
        bg: const Color(0xFFDCFCE7),
        icon: Icons.check_circle_rounded,
      );
    }
    if (jumlah > 0) {
      return (
        label: '$jumlah/3 ${l10n.translate('packageLabel')}',
        color: _orangeDeep,
        bg: const Color(0xFFFEF3C7),
        icon: Icons.hourglass_bottom_rounded,
      );
    }
    return (
      label: l10n.translate('statusNotSet'),
      color: const Color(0xFF9CA3AF),
      bg: const Color(0xFFF3F4F6),
      icon: Icons.remove_circle_outline_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: CustomScrollView(
        slivers: [
          _buildHeader(),
          SliverToBoxAdapter(child: _buildSearch()),
          if (loading)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator(color: _orange)),
            )
          else if (filteredList.isEmpty)
            SliverFillRemaining(child: _buildKosong())
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverList.builder(
                itemCount: filteredList.length,
                itemBuilder: (context, index) =>
                    _buildSanggarCard(filteredList[index]),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _buildHeader() {
    final l10n = AppLocalizations.of(context);
    final total = sanggarList.length;
    final lengkap = sanggarList
        .where((s) => (jumlahPaketPerSanggar[s['id'].toString()] ?? 0) >= 3)
        .length;

    return SliverAppBar(
      pinned: true,
      expandedHeight: 148,
      backgroundColor: _charcoal,
      foregroundColor: Colors.white,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_charcoal, Color(0xFF3B2A1A)],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          color: _orange,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.translate('manageDancePackages'),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    total == 0
                        ? l10n.translate('managePackagesHint')
                        : l10n.translate(
                            'managePackagesProgress',
                            args: {'complete': '$lengkap', 'total': '$total'},
                          ),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // SEARCH
  // ============================================================

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: TextField(
          controller: searchController,
          decoration: InputDecoration(
            hintText: AppLocalizations.of(
              context,
            ).translate('searchHintSanggar'),
            hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
            prefixIcon: Icon(Icons.search_rounded, color: Colors.grey.shade400),
            filled: true,
            fillColor: Colors.transparent,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKosong() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          AppLocalizations.of(context).translate('noResultsSanggar'),
          style: const TextStyle(color: Colors.grey),
        ),
      ),
    );
  }

  // ============================================================
  // SANGGAR CARD
  // ============================================================

  Widget _buildSanggarCard(Map<String, dynamic> sanggar) {
    final l10n = AppLocalizations.of(context);
    final id = sanggar['id'].toString();
    final jumlah = jumlahPaketPerSanggar[id] ?? 0;
    final status = _statusFor(jumlah, l10n);
    final nama = localizedDataValue(
      context,
      sanggar,
      idKeys: const ['nama_sanggar'],
      enKeys: const [
        'nama_sanggar_en',
        'nama_sanggar_english',
        'nama_sanggar_inggris',
        'english_name',
      ],
      fallback: l10n.translate('defaultStudioName'),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    KelolaPaketSanggarScreen(sanggarId: id, namaSanggar: nama),
              ),
            );
            _load();
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE7DED4)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFDF1DF), Color(0xFFE7C98B)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.theater_comedy_rounded,
                    color: _orangeDeep,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: status.bg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  status.icon,
                                  size: 12,
                                  color: status.color,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  status.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: status.color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$jumlah/3 ${l10n.translate('activePackages')}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
