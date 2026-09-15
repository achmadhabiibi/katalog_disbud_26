import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'tambah_sanggar_screen.dart';
import 'edit_sanggar_screen.dart';
import 'kelola_karya_screen.dart';
import 'kelola_prestasi_screen.dart';

class AdminSanggarScreen extends StatefulWidget {
  const AdminSanggarScreen({super.key});

  @override
  State<AdminSanggarScreen> createState() => _AdminSanggarScreenState();
}

class _AdminSanggarScreenState extends State<AdminSanggarScreen> {
  List<Map<String, dynamic>> sanggar = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadSanggar();
  }

  Future<void> loadSanggar() async {
    setState(() {
      loading = true;
    });

    try {
      final data = await Supabase.instance.client
          .from('sanggar')
          .select()
          .order('nama_sanggar');

      setState(() {
        sanggar = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      _showMessage('Gagal mengambil data: $e');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  Future<void> deleteSanggar(String id) async {
    try {
      await Supabase.instance.client.from('sanggar').delete().eq('id', id);

      await loadSanggar();

      _showMessage('Sanggar berhasil dihapus');
    } catch (e) {
      _showMessage('Gagal menghapus sanggar: $e');
    }
  }

  void confirmDelete(Map<String, dynamic> item) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Hapus Sanggar?'),
          content: Text(
            'Apakah kamu yakin ingin menghapus '
            '${item['nama_sanggar']}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                deleteSanggar(item['id']);
              },
              child: const Text('Hapus', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Sanggar')),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TambahSanggarScreen()),
          );

          loadSanggar();
        },
        icon: const Icon(Icons.add),
        label: const Text('Tambah'),
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : sanggar.isEmpty
          ? const Center(child: Text('Belum ada data sanggar'))
          : RefreshIndicator(
              onRefresh: loadSanggar,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: sanggar.length,
                itemBuilder: (context, index) {
                  final item = sanggar[index];

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundImage:
                            item['foto_url'] != null &&
                                item['foto_url'].toString().isNotEmpty
                            ? NetworkImage(item['foto_url'].toString())
                            : null,
                        child: item['foto_url'] == null
                            ? const SizedBox.shrink()
                            : null,
                      ),

                      title: Text(
                        item['nama_sanggar'] ?? '',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),

                      subtitle: Text('Grade ${item['grade'] ?? '-'}'),

                      trailing: PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'edit') {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    EditSanggarScreen(sanggar: item),
                              ),
                            );

                            loadSanggar();
                          }

                          if (value == 'karya') {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => KelolaKaryaScreen(
                                  sanggarId: item['id'].toString(),
                                  namaSanggar: item['nama_sanggar'] ?? '-',
                                ),
                              ),
                            );
                          }

                          if (value == 'prestasi') {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => KelolaPrestasiScreen(
                                  sanggarId: item['id'].toString(),
                                  namaSanggar: item['nama_sanggar'] ?? '-',
                                ),
                              ),
                            );
                          }

                          if (value == 'delete') {
                            confirmDelete(item);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(
                            value: 'karya',
                            child: Text('Kelola Tarian'),
                          ),
                          PopupMenuItem(
                            value: 'prestasi',
                            child: Text('Kelola Prestasi'),
                          ),
                          PopupMenuItem(value: 'delete', child: Text('Hapus')),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
