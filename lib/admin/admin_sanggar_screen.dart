import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'tambah_sanggar_screen.dart';
import 'edit_sanggar_screen.dart';
import 'kelola_prestasi_screen.dart';
import 'kelola_karya_screen.dart';
import 'admin_upload_gambar_sanggar_screen.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminSanggarScreen extends StatefulWidget {
  const AdminSanggarScreen({super.key});

  @override
  State<AdminSanggarScreen> createState() => _AdminSanggarScreenState();
}

class _AdminSanggarScreenState extends State<AdminSanggarScreen> {
  static const orange = Color(0xFFFF6F00);
  static const background = Color(0xFFF7F7F7);

  static const amber = Color(0xFFB45309);
  static const slate = Color(0xFF1E293B);
  static const slateMuted = Color(0xFF64748B);
  static const hairline = Color(0xFFE7E5E4);

  final supabase = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> sanggar = [];

  bool loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();

    _searchController.addListener(() {
      if (!mounted) return;

      setState(() {
        _search = _searchController.text.trim().toLowerCase();
      });
    });

    loadSanggar();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> loadSanggar() async {
    if (mounted) {
      setState(() {
        loading = true;
      });
    }

    try {
      // Hanya kolom yang tampil di daftar (~85 KB -> beberapa KB untuk 69
      // sanggar): JSON di-parse di UI thread. Baris lengkap diambil saat
      // Edit dibuka.
      final data = await supabase
          .from('sanggar')
          .select(
            'id, nama_sanggar, alamat_sanggar, grade, foto_url, '
            'foto_grup_url',
          )
          .inFilter('grade', ['A', 'B']);

      final rows = List<Map<String, dynamic>>.from(data);

      _sortSanggar(rows);

      if (!mounted) return;

      setState(() {
        sanggar = rows;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      _message(
        tr(
          'Gagal mengambil data sanggar: ${pesanGalatUmum(e)}',
          'Failed to fetch studio data: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  void _sortSanggar(List<Map<String, dynamic>> rows) {
    rows.sort((a, b) {
      final gradeA = _gradeOrder(a['grade']);
      final gradeB = _gradeOrder(b['grade']);

      if (gradeA != gradeB) {
        return gradeA.compareTo(gradeB);
      }

      final namaA = (a['nama_sanggar']?.toString() ?? '').trim().toLowerCase();

      final namaB = (b['nama_sanggar']?.toString() ?? '').trim().toLowerCase();

      return namaA.compareTo(namaB);
    });
  }

  int _gradeOrder(dynamic value) {
    final grade = value?.toString().trim().toUpperCase() ?? '';

    if (grade == 'A') {
      return 0;
    }

    return 1;
  }

  List<Map<String, dynamic>> get _filteredSanggar {
    if (_search.isEmpty) {
      return sanggar;
    }

    return sanggar.where((item) {
      final nama = item['nama_sanggar']?.toString().toLowerCase() ?? '';

      final grade = item['grade']?.toString().toLowerCase() ?? '';

      final alamat = item['alamat_sanggar']?.toString().toLowerCase() ?? '';

      return nama.contains(_search) ||
          grade.contains(_search) ||
          alamat.contains(_search);
    }).toList();
  }

  Future<void> _openFoto(Map<String, dynamic> item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminUploadGambarSanggarScreen(
          sanggarId: item['id'].toString(),
          namaSanggar:
              item['nama_sanggar']?.toString() ?? tr('Sanggar', 'Studio'),
        ),
      ),
    );

    if (mounted) {
      await loadSanggar();
    }
  }

  Future<void> _openKarya(Map<String, dynamic> item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KelolaKaryaScreen(
          sanggarId: item['id'].toString(),
          namaSanggar:
              item['nama_sanggar']?.toString() ?? tr('Sanggar', 'Studio'),
        ),
      ),
    );
  }

  Future<void> deleteSanggar(String id) async {
    try {
      await supabase.from('sanggar').delete().eq('id', id);

      await loadSanggar();

      if (mounted) {
        _message(tr('Sanggar berhasil dihapus', 'Studio deleted successfully'));
      }
    } catch (e) {
      _message(
        tr(
          'Gagal menghapus sanggar: ${pesanGalatUmum(e)}',
          'Failed to delete studio: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<void> confirmDelete(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(tr('Hapus Sanggar?', 'Delete Studio?')),
          content: Text(
            tr(
              'Data ${item['nama_sanggar'] ?? ''} akan dihapus.',
              '${item['nama_sanggar'] ?? ''} will be deleted.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: Text(tr('Batal', 'Cancel')),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(
                tr('Hapus', 'Delete'),
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (ok == true) {
      await deleteSanggar(item['id'].toString());
    }
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red.shade700 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredSanggar;

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,

        title: Text(
          tr('Kelola Sanggar', 'Manage Studios'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TambahSanggarScreen()),
          );

          if (mounted) {
            await loadSanggar();
          }
        },
        backgroundColor: orange,
        label: Text(
          tr('Tambah Sanggar', 'Add Studio'),
          style: const TextStyle(color: Colors.white),
        ),
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : Column(
              children: [
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,

                    decoration: InputDecoration(
                      hintText: tr(
                        'Cari nama sanggar, grade, atau alamat',
                        'Search studio name, grade or address',
                      ),

                      filled: true,
                      fillColor: const Color(0xFFF5F5F5),

                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),

                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide.none,
                      ),

                      enabledBorder: const OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide.none,
                      ),

                      focusedBorder: const OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: orange),
                      ),

                      suffixIcon: _search.isEmpty
                          ? null
                          : TextButton(
                              onPressed: _searchController.clear,
                              child: Text(tr('Hapus', 'Delete')),
                            ),
                    ),
                  ),
                ),

                Expanded(
                  child: RefreshIndicator(
                    onRefresh: loadSanggar,

                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),

                            padding: const EdgeInsets.all(24),

                            children: [
                              Center(
                                child: Text(
                                  sanggar.isEmpty
                                      ? tr(
                                          'Belum ada data sanggar',
                                          'No studio data yet',
                                        )
                                      : tr(
                                          'Sanggar tidak ditemukan',
                                          'Studio not found',
                                        ),

                                  style: TextStyle(color: Colors.grey.shade600),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),

                            itemCount: filtered.length,

                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),

                            itemBuilder: (context, index) {
                              final item = filtered[index];

                              return _SanggarItem(
                                item: item,
                                menu: _buildMenu(item),
                                onOpenFoto: () => _openFoto(item),
                                onOpenKarya: () => _openKarya(item),
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildMenu(Map<String, dynamic> item) {
    return PopupMenuButton<String>(
      tooltip: tr('Aksi lainnya', 'More actions'),
      icon: const Icon(Icons.more_vert_rounded, color: slateMuted, size: 20),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      offset: const Offset(0, 40),

      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: hairline),
      ),

      onSelected: (value) async {
        if (value == 'edit') {
          // Daftar hanya memuat kolom ringkas; formulir edit butuh
          // baris lengkap sanggar ini.
          final Map<String, dynamic> lengkap;
          try {
            lengkap = await supabase
                .from('sanggar')
                .select()
                .eq('id', item['id'])
                .single();
          } catch (e) {
            _message(
              tr(
                'Gagal membuka data sanggar: ${pesanGalatUmum(e)}',
                'Failed to open studio data: ${pesanGalatUmum(e)}',
              ),
              error: true,
            );
            return;
          }
          if (!mounted) return;

          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => EditSanggarScreen(sanggar: lengkap),
            ),
          );

          if (mounted) {
            await loadSanggar();
          }
        } else if (value == 'karya') {
          await _openKarya(item);
        } else if (value == 'prestasi') {
          if (!context.mounted) return;
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => KelolaPrestasiScreen(
                sanggarId: item['id'].toString(),

                namaSanggar: item['nama_sanggar']?.toString() ?? '-',
              ),
            ),
          );
        } else if (value == 'hapus') {
          await confirmDelete(item);
        }
      },

      itemBuilder: (_) => [
        _menuItem('edit', Icons.edit_outlined, tr('Edit Data', 'Edit Data')),

        _menuItem(
          'karya',
          Icons.palette_outlined,
          tr('Kelola Karya / Tarian', 'Manage Works / Dances'),
        ),

        _menuItem(
          'prestasi',
          Icons.emoji_events_outlined,
          tr('Kelola Prestasi', 'Manage Achievements'),
        ),

        const PopupMenuDivider(height: 8),

        _menuItem(
          'hapus',
          Icons.delete_outline_rounded,
          tr('Hapus', 'Delete'),
          color: Colors.red.shade700,
        ),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    Color color = slate,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 46,

      child: Row(
        children: [
          Icon(icon, size: 19, color: color == slate ? slateMuted : color),

          const SizedBox(width: 12),

          Text(
            label,

            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SanggarItem extends StatelessWidget {
  const _SanggarItem({
    required this.item,
    required this.menu,
    required this.onOpenFoto,
    required this.onOpenKarya,
  });

  final Map<String, dynamic> item;
  final Widget menu;
  final VoidCallback onOpenFoto;
  final VoidCallback onOpenKarya;

  static const amber = Color(0xFFB45309);
  static const slate = Color(0xFF1E293B);
  static const slateMuted = Color(0xFF64748B);
  static const cardBackground = Color(0xFFFAFAFA);
  static const hairline = Color(0xFFE7E5E4);

  static const _bayangan = [
    BoxShadow(
      color: Color(0x08000000),
      blurRadius: 10,
      offset: Offset(0, 2),
    ),
  ];

  static Widget _buildThumbnail(String foto) {
    const placeholder = Center(
      child: Icon(Icons.image_outlined, size: 22, color: Color(0xFFB0B7C3)),
    );

    return Container(
      width: 64,
      height: 64,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1EF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: hairline),
      ),
      child: foto.trim().isNotEmpty
          ? CachedNetworkImage(
              imageUrl: foto,
              fit: BoxFit.cover,
              width: 64,
              height: 64,
              memCacheWidth: 300,
              memCacheHeight: 300,
              placeholder: (_, _) => const ColoredBox(color: Color(0xFFF1F1EF)),
              errorWidget: (_, _, _) => placeholder,
            )
          : placeholder,
    );
  }

  static Widget _buildGradeBadge(dynamic grade) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: amber.withValues(alpha: 0.25)),
      ),
      child: Text(
        'Grade ${grade ?? '-'}',
        style: const TextStyle(
          color: amber,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grup = item['foto_grup_url']?.toString() ?? '';
    final fallback = item['foto_url']?.toString() ?? '';
    final foto = grup.trim().isNotEmpty ? grup : fallback;
    final alamat = item['alamat_sanggar']?.toString().trim() ?? '';

    return Container(
      decoration: BoxDecoration(
        color: cardBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: hairline),
        boxShadow: _bayangan,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildThumbnail(foto),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['nama_sanggar']?.toString() ?? '-',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: slate,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          letterSpacing: -0.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _buildGradeBadge(item['grade']),
                      if (alamat.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          alamat,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: slateMuted,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                menu,
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: hairline),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: _CardActionButton(
                    icon: Icons.photo_library_outlined,
                    label: tr('Foto Sanggar', 'Studio Photos'),
                    onTap: onOpenFoto,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CardActionButton(
                    icon: Icons.palette_outlined,
                    label: tr('Karya / Tarian', 'Works / Dances'),
                    onTap: onOpenKarya,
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

class _CardActionButton extends StatelessWidget {
  const _CardActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const amber = _AdminSanggarScreenState.amber;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),

      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        splashColor: amber.withValues(alpha: 0.10),
        highlightColor: amber.withValues(alpha: 0.05),

        child: Ink(
          height: 46,

          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: amber.withValues(alpha: 0.35)),
          ),

          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,

            children: [
              Icon(icon, size: 18, color: amber),

              const SizedBox(width: 8),

              Flexible(
                child: Text(
                  label,

                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,

                  style: const TextStyle(
                    color: amber,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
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
