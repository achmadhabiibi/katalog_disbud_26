import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// ADMIN: KELOLA TARIAN UNGGULAN (sanggar_karya)
// ============================================================
//
// Sebelumnya fitur tambah karya (tambah_karya_screen.dart) ada
// di kode tapi tidak pernah bisa dibuka dari layar manapun,
// jadi tabel sanggar_karya selalu kosong. Layar ini menggantikan
// itu dengan alur lengkap: lihat daftar, tambah, edit, hapus.
// ============================================================

class KelolaKaryaScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  const KelolaKaryaScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
  });

  @override
  State<KelolaKaryaScreen> createState() => _KelolaKaryaScreenState();
}

class _KelolaKaryaScreenState extends State<KelolaKaryaScreen> {
  static const Color orange = Color(0xFFF57C00);

  final supabase = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> karyaList = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);

    try {
      final data = await supabase
          .from('sanggar_karya')
          .select()
          .eq('sanggar_id', widget.sanggarId)
          .order('urutan');

      if (!mounted) return;

      setState(() {
        karyaList = List<Map<String, dynamic>>.from(data);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat tarian: $e')));
    }
  }

  Future<void> _bukaForm({Map<String, dynamic>? existing}) async {
    final namaController = TextEditingController(
      text: existing?['nama_karya']?.toString() ?? '',
    );
    final deskripsiController = TextEditingController(
      text: existing?['deskripsi']?.toString() ?? '',
    );
    bool isUnggulan = existing?['is_unggulan'] == true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Tambah Tarian' : 'Edit Tarian'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: namaController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Tarian',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: deskripsiController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi (opsional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  value: isUnggulan,
                  onChanged: (v) => setDialogState(() => isUnggulan = v),
                  activeThumbColor: orange,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tarian Unggulan'),
                  subtitle: const Text(
                    'Muncul di halaman sanggar & pilihan paket',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(backgroundColor: orange),
              child: const Text('Simpan', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;

    if (namaController.text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Nama tarian wajib diisi')));
      return;
    }

    try {
      if (existing == null) {
        await supabase.from('sanggar_karya').insert({
          'sanggar_id': widget.sanggarId,
          'nama_karya': namaController.text.trim(),
          'deskripsi': deskripsiController.text.trim(),
          'urutan': karyaList.length + 1,
          'is_unggulan': isUnggulan,
        });
      } else {
        await supabase
            .from('sanggar_karya')
            .update({
              'nama_karya': namaController.text.trim(),
              'deskripsi': deskripsiController.text.trim(),
              'is_unggulan': isUnggulan,
            })
            .eq('id', existing['id']);
      }

      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
    }
  }

  Future<void> _hapus(Map<String, dynamic> item) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus tarian?'),
        content: Text(item['nama_karya'] ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (konfirmasi != true) return;

    try {
      await supabase.from('sanggar_karya').delete().eq('id', item['id']);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menghapus: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        foregroundColor: Colors.black87,
        title: Text('Tarian - ${widget.namaSanggar}'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _bukaForm(),
        backgroundColor: orange,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Tambah Tarian', style: TextStyle(color: Colors.white)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : karyaList.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Belum ada tarian. Tekan "Tambah Tarian" untuk menambahkan '
                  'tarian unggulan sanggar ini -- ini yang akan dipilih '
                  'pelanggan saat memesan paket.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              itemCount: karyaList.length,
              itemBuilder: (context, index) {
                final item = karyaList[index];
                final isUnggulan = item['is_unggulan'] == true;

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: ListTile(
                    title: Text(
                      item['nama_karya'] ?? '-',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: (item['deskripsi'] ?? '').toString().isNotEmpty
                        ? Text(
                            item['deskripsi'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    leading: CircleAvatar(
                      backgroundColor: isUnggulan
                          ? orange.withValues(alpha: 0.15)
                          : Colors.grey.shade200,
                      child: Icon(
                        Icons.theater_comedy,
                        color: isUnggulan ? orange : Colors.grey,
                        size: 20,
                      ),
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') _bukaForm(existing: item);
                        if (value == 'delete') _hapus(item);
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Hapus')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
