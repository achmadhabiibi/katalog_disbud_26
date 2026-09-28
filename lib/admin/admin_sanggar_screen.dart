import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'tambah_sanggar_screen.dart';
import 'edit_sanggar_screen.dart';
import 'kelola_prestasi_screen.dart';
import 'admin_upload_gambar_sanggar_screen.dart';

class AdminSanggarScreen extends StatefulWidget {
  const AdminSanggarScreen({super.key});

  @override
  State<AdminSanggarScreen> createState() => _AdminSanggarScreenState();
}

class _AdminSanggarScreenState extends State<AdminSanggarScreen> {
  static const orange = Color(0xFFFF6F00);
  static const background = Color(0xFFF7F7F7);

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
      final data = await supabase.from('sanggar').select().inFilter('grade', [
        'A',
        'B',
      ]);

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

      _message('Gagal mengambil data sanggar: $e', error: true);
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
          namaSanggar: item['nama_sanggar']?.toString() ?? 'Sanggar',
        ),
      ),
    );

    if (mounted) {
      await loadSanggar();
    }
  }

  Future<void> deleteSanggar(String id) async {
    try {
      await supabase.from('sanggar').delete().eq('id', id);

      await loadSanggar();

      if (mounted) {
        _message('Sanggar berhasil dihapus');
      }
    } catch (e) {
      _message('Gagal menghapus sanggar: $e', error: true);
    }
  }

  Future<void> confirmDelete(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Sanggar?'),
          content: Text('Data ${item['nama_sanggar'] ?? ''} akan dihapus.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Hapus', style: TextStyle(color: Colors.red)),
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

        title: const Text(
          'Kelola Sanggar',
          style: TextStyle(fontWeight: FontWeight.w700),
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
        label: const Text(
          'Tambah Sanggar',
          style: TextStyle(color: Colors.white),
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
                      hintText: 'Cari nama sanggar, grade, atau alamat',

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
                              child: const Text('Hapus'),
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
                                      ? 'Belum ada data sanggar'
                                      : 'Sanggar tidak ditemukan',

                                  style: TextStyle(color: Colors.grey.shade600),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),

                            itemCount: filtered.length,

                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),

                            itemBuilder: (context, index) {
                              final item = filtered[index];

                              return _buildSanggarItem(item);
                            },
                          ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSanggarItem(Map<String, dynamic> item) {
    final grup = item['foto_grup_url']?.toString() ?? '';

    final fallback = item['foto_url']?.toString() ?? '';

    final foto = grup.trim().isNotEmpty ? grup : fallback;

    return Container(
      color: Colors.white,

      padding: const EdgeInsets.all(12),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),

                child: Container(
                  width: 64,
                  height: 64,
                  color: const Color(0xFFF0F0F0),

                  child: foto.trim().isNotEmpty
                      ? Image.network(
                          foto,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) {
                            return const Center(
                              child: Text(
                                'Foto',
                                style: TextStyle(fontSize: 10),
                              ),
                            );
                          },
                        )
                      : const Center(
                          child: Text('Foto', style: TextStyle(fontSize: 10)),
                        ),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      item['nama_sanggar']?.toString() ?? '-',

                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,

                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      'Grade ${item['grade'] ?? '-'}',

                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'edit') {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EditSanggarScreen(sanggar: item),
                      ),
                    );

                    if (mounted) {
                      await loadSanggar();
                    }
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
                    if (!context.mounted) return;
                    await confirmDelete(item);
                  }
                },

                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit Data')),

                  PopupMenuItem(
                    value: 'prestasi',
                    child: Text('Kelola Prestasi'),
                  ),

                  PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                ],
              ),
            ],
          ),

          const Divider(height: 24),

          SizedBox(
            width: double.infinity,
            height: 44,

            child: OutlinedButton(
              onPressed: () => _openFoto(item),

              style: OutlinedButton.styleFrom(
                foregroundColor: orange,

                side: const BorderSide(color: orange),

                shape: const RoundedRectangleBorder(),
              ),

              child: const Text('Kelola Foto Sanggar'),
            ),
          ),
        ],
      ),
    );
  }
}
