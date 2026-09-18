import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../widgets/sanggar_card.dart';
import 'detail_sanggar_screen.dart';
import '../l10n/app_localizations.dart';

class SanggarScreen extends StatefulWidget {
  const SanggarScreen({super.key});

  @override
  State<SanggarScreen> createState() => _SanggarScreenState();
}

class _SanggarScreenState extends State<SanggarScreen> {
  final TextEditingController searchController = TextEditingController();

  List<Map<String, dynamic>> sanggarList = [];

  bool loading = true;
  bool isGridView = true;
  String? selectedGrade;

  @override
  void initState() {
    super.initState();
    loadSanggar();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> loadSanggar({String? search}) async {
    setState(() {
      loading = true;
    });

    try {
      final data = await SupabaseService.getSanggar(
        search: search,
        grade: selectedGrade,
      );

      if (!mounted) return;

      setState(() {
        sanggarList = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      debugPrint('Error get sanggar: $e');
    }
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
      backgroundColor: const Color(0xFFFFFAF4),
      body: SafeArea(
        child: Column(
          children: [
            _header(context),

            _search(),

            _gradeFilter(),

            Expanded(child: _content()),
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
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Row(
        children: [
          if (canPop) ...[
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
            ),
          ],

          Expanded(
            child: Text(
              AppLocalizations.of(context).translate('sanggarTitle'),
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
          ),

          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Grid',
                  onPressed: () {
                    setState(() {
                      isGridView = true;
                    });
                  },
                  icon: Icon(
                    Icons.grid_view_rounded,
                    color: isGridView ? Colors.orange : Colors.grey,
                  ),
                ),
                IconButton(
                  tooltip: 'List',
                  onPressed: () {
                    setState(() {
                      isGridView = false;
                    });
                  },
                  icon: Icon(
                    Icons.view_list_rounded,
                    color: !isGridView ? Colors.orange : Colors.grey,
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
  // SEARCH
  // ============================================================

  Widget _search() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: TextField(
        controller: searchController,
        onChanged: (value) {
          loadSanggar(search: value.trim());
        },
        decoration: InputDecoration(
          hintText: 'Cari sanggar budaya...',
          prefixIcon: const Icon(Icons.search),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.orange, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _gradeFilter() {
    final grades = <String?>[null, 'A', 'B'];

    return SizedBox(
      height: 48,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: grades.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),

        itemBuilder: (context, index) {
          final grade = grades[index];
          final selected = selectedGrade == grade;

          return ChoiceChip(
            label: Text(grade == null ? 'Semua grade' : 'Grade $grade'),

            selected: selected,

            selectedColor: Colors.orange.shade100,

            onSelected: (_) {
              setState(() {
                selectedGrade = grade;
              });

              loadSanggar(search: searchController.text.trim());
            },
          );
        },
      ),
    );
  }

  // ============================================================
  // CONTENT
  // ============================================================

  Widget _content() {
    if (loading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.orange),
      );
    }

    if (sanggarList.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sanggar tidak ditemukan',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return isGridView ? _grid() : _list();
  }

  // ============================================================
  // GRID
  // ============================================================

  Widget _grid() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.62,
      ),
      itemCount: sanggarList.length,
      itemBuilder: (context, index) {
        final sanggar = sanggarList[index];

        return SanggarCard(
          sanggar: sanggar,
          isGrid: true,
          onTap: () {
            bukaDetail(sanggar);
          },
        );
      },
    );
  }

  // ============================================================
  // LIST
  // ============================================================

  Widget _list() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
      itemCount: sanggarList.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final sanggar = sanggarList[index];

        return SanggarCard(
          sanggar: sanggar,
          isGrid: false,
          onTap: () {
            bukaDetail(sanggar);
          },
        );
      },
    );
  }
}
