import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/pemilik_controller.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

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

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal memuat prestasi: ${pesanGalatUmum(e)}',
              'Failed to load achievements: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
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
          title: Text(
            existing == null
                ? tr('Tambah Prestasi', 'Add Achievement')
                : tr('Edit Prestasi', 'Edit Achievement'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: judulController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: tr('Judul Prestasi', 'Achievement Title'),
                    hintText: tr(
                      'Contoh: Juara 1 Asia Arts Festival 2024',
                      'Example: 1st Place Asia Arts Festival 2024',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: deskripsiController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: tr(
                      'Deskripsi (opsional)',
                      'Description (optional)',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: judulEnController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: tr(
                      'Judul Prestasi (Bahasa Inggris)',
                      'Achievement Title (English)',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: deskripsiEnController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: tr(
                      'Deskripsi (Bahasa Inggris)',
                      'Description (English)',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Batal', 'Cancel')),
            ),
            TombolGradien(
              onPressed: () => Navigator.pop(context, true),
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(tr('Simpan', 'Save')),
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
        SnackBar(
          content: Text(
            tr('Judul prestasi wajib diisi', 'Achievement title is required'),
          ),
        ),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menyimpan: ${pesanGalatUmum(e)}',
              'Failed to save: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _hapus(Map<String, dynamic> item) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Hapus prestasi?', 'Delete achievement?')),
        content: Text(item['judul'] ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tr('Hapus', 'Delete'),
              style: const TextStyle(color: Colors.red),
            ),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menghapus: ${pesanGalatUmum(e)}',
              'Failed to delete: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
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
        title: Text(
          tr(
            'Prestasi - ${widget.namaSanggar}',
            'Achievements - ${widget.namaSanggar}',
          ),
        ),
      ),
      floatingActionButton: TombolGradien.ikon(
        onPressed: () => _bukaForm(),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        icon: const Icon(Icons.add_rounded, size: 22),
        label: Text(
          tr('Tambah Prestasi', 'Add Achievement'),
          style: const TextStyle(fontSize: 15),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : prestasiList.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  tr(
                    'Belum ada prestasi. Tekan "Tambah Prestasi" untuk '
                        'menambahkan penghargaan/pencapaian sanggar ini.',
                    'No achievements yet. Press "Add Achievement" to add this studio\'s awards/accomplishments.',
                  ),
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
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(tr('Ubah', 'Edit')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(tr('Hapus', 'Delete')),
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
