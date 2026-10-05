import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/pemilik_controller.dart';
import '../widgets/tombol_gradien.dart';

// ============================================================
// ADMIN: KELOLA PRESTASI SANGGAR (sanggar_prestasi)
// ============================================================
//
// Sama seperti kasus kelola_karya_screen.dart: sebelumnya ada
// tambah_prestasi_screen.dart di kode tapi tidak pernah bisa
// dibuka dari layar manapun. Layar ini menggantikannya dengan
// alur lengkap: lihat daftar, tambah, edit, hapus.
// ============================================================

class KelolaPrestasiScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  const KelolaPrestasiScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
  });

  @override
  State<KelolaPrestasiScreen> createState() => _KelolaPrestasiScreenState();
}

class _KelolaPrestasiScreenState extends State<KelolaPrestasiScreen> {
  static const Color orange = Color(0xFFF57C00);

  final supabase = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> prestasiList = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => loading = true);

    try {
      final data = await supabase
          .from('sanggar_prestasi')
          .select()
          .eq('sanggar_id', widget.sanggarId)
          .order('urutan');

      if (!mounted) return;

      setState(() {
        prestasiList = List<Map<String, dynamic>>.from(data);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat prestasi: $e')));
    }
  }

  Future<void> _bukaForm({Map<String, dynamic>? existing}) async {
    final judulController = TextEditingController(
      text: existing?['judul']?.toString() ?? '',
    );
    final deskripsiController = TextEditingController(
      text: existing?['deskripsi']?.toString() ?? '',
    );
    final judulEnController = TextEditingController(
      text: existing?['judul_en']?.toString() ?? '',
    );
    final deskripsiEnController = TextEditingController(
      text: existing?['deskripsi_en']?.toString() ?? '',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => PemilikController(
        controllers: [
          judulController,
          deskripsiController,
          judulEnController,
          deskripsiEnController,
        ],
        child: AlertDialog(
          title: Text(existing == null ? 'Tambah Prestasi' : 'Edit Prestasi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: judulController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Judul Prestasi',
                    hintText: 'Contoh: Juara 1 Asia Arts Festival 2024',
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
                const SizedBox(height: 12),
                TextField(
                  controller: judulEnController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Achievement Title (English)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: deskripsiEnController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description (English)',
                    border: OutlineInputBorder(),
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
            TombolGradien(
              onPressed: () => Navigator.pop(context, true),
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    // Ambil nilai sekarang: controller di-dispose saat dialog selesai
    // animasi tutup (lihat PemilikController).
    final payload = {
      'judul': judulController.text.trim(),
      'judul_en': judulEnController.text.trim(),
      'deskripsi': deskripsiController.text.trim(),
      'deskripsi_en': deskripsiEnController.text.trim(),
    };

    if (saved != true) return;

    if (payload['judul']!.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul prestasi wajib diisi')),
      );
      return;
    }

    try {
      if (existing == null) {
        await supabase.from('sanggar_prestasi').insert({
          'sanggar_id': widget.sanggarId,
          ...payload,
          'urutan': prestasiList.length + 1,
        });
      } else {
        await supabase
            .from('sanggar_prestasi')
            .update(payload)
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
        title: const Text('Hapus prestasi?'),
        content: Text(item['judul'] ?? ''),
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
      await supabase.from('sanggar_prestasi').delete().eq('id', item['id']);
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
        title: Text('Prestasi - ${widget.namaSanggar}'),
      ),
      floatingActionButton: TombolGradien.ikon(
        onPressed: () => _bukaForm(),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        icon: const Icon(Icons.add_rounded, size: 22),
        label: const Text('Tambah Prestasi', style: TextStyle(fontSize: 15)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : prestasiList.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Belum ada prestasi. Tekan "Tambah Prestasi" untuk '
                  'menambahkan penghargaan/pencapaian sanggar ini.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              itemCount: prestasiList.length,
              itemBuilder: (context, index) {
                final item = prestasiList[index];

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: ListTile(
                    title: Text(
                      item['judul'] ?? '-',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: (item['deskripsi'] ?? '').toString().isNotEmpty
                        ? Text(
                            item['deskripsi'],
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    leading: CircleAvatar(
                      backgroundColor: Colors.amber.shade50,
                      child: const Icon(
                        Icons.emoji_events_outlined,
                        color: Colors.orange,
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
