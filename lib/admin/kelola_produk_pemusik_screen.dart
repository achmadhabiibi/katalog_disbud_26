import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// ADMIN: KELOLA PRODUK PEMUSIK (ETALASE)
// ============================================================
//
// Satu produk = satu alat musik yang bisa dipesan dari seorang
// pemusik (tabel pemusik_karya). Tiap produk punya foto sendiri
// -- ini yang muncul di etalase saat pelanggan geser-geser di
// halaman detail pemusik.
// ============================================================

class KelolaProdukPemusikScreen extends StatefulWidget {
  final String pemusikId;
  final String namaPemusik;

  const KelolaProdukPemusikScreen({
    super.key,
    required this.pemusikId,
    required this.namaPemusik,
  });

  @override
  State<KelolaProdukPemusikScreen> createState() =>
      _KelolaProdukPemusikScreenState();
}

class _KelolaProdukPemusikScreenState extends State<KelolaProdukPemusikScreen> {
  static const Color orange = Color(0xFFF57C00);
  static const bucket = 'galeri_sanggar';

  final supabase = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> produkList = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);

    try {
      final data = await supabase
          .from('pemusik_karya')
          .select()
          .eq('pemusik_id', widget.pemusikId)
          .order('urutan');

      if (!mounted) return;

      setState(() {
        produkList = List<Map<String, dynamic>>.from(data);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat produk: $e')));
    }
  }

  Future<void> _bukaForm({Map<String, dynamic>? existing}) async {
    final judulController = TextEditingController(
      text: existing?['judul_karya']?.toString() ?? '',
    );
    final instrumenController = TextEditingController(
      text: existing?['instrumen'] is List
          ? (existing!['instrumen'] as List).join(', ')
          : '',
    );
    final deskripsiController = TextEditingController(
      text: existing?['deskripsi']?.toString() ?? '',
    );

    final hargaController = TextEditingController(
      text: existing?['harga']?.toString().replaceAll('.0', '') ?? '',
    );

    Uint8List? newFotoBytes;
    String? currentFotoUrl = existing?['foto_url']?.toString();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Tambah Produk' : 'Edit Produk'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () async {
                    final picker = ImagePicker();
                    final file = await picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 85,
                    );
                    if (file == null) return;
                    final bytes = await file.readAsBytes();
                    setDialogState(() => newFotoBytes = bytes);
                  },
                  child: Container(
                    height: 140,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF7F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: newFotoBytes != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              newFotoBytes!,
                              fit: BoxFit.cover,
                            ),
                          )
                        : (currentFotoUrl != null &&
                              currentFotoUrl.trim().isNotEmpty)
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              currentFotoUrl,
                              fit: BoxFit.cover,
                            ),
                          )
                        : const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.add_a_photo_outlined,
                                  color: Colors.grey,
                                ),
                                SizedBox(height: 6),
                                Text('Foto produk (mis. sedang main tehyan)'),
                              ],
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: judulController,
                  decoration: const InputDecoration(
                    labelText: 'Judul Produk',
                    hintText: 'Contoh: Main Tehyan untuk Acara',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: instrumenController,
                  decoration: const InputDecoration(
                    labelText: 'Alat Musik',
                    hintText: 'Contoh: Tehyan',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: hargaController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Harga (Rp)',
                    hintText: 'Contoh: 350000',
                    prefixText: 'Rp ',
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
              child: const Text(
                'Simpan',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;

    final harga =
        double.tryParse(
          hargaController.text.replaceAll('.', '').replaceAll(',', '').trim(),
        ) ??
        0;

    if (judulController.text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Judul produk wajib diisi')));
      return;
    }

    if (harga <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Harga produk harus lebih dari Rp 0')),
      );
      return;
    }

    try {
      String? fotoUrl = currentFotoUrl;

      if (newFotoBytes != null) {
        final path =
            'produk_pemusik/${widget.pemusikId}_${DateTime.now().microsecondsSinceEpoch}.jpg';

        await supabase.storage
            .from(bucket)
            .uploadBinary(
              path,
              newFotoBytes!,
              fileOptions: const FileOptions(
                contentType: 'image/jpeg',
                upsert: false,
              ),
            );

        fotoUrl = supabase.storage.from(bucket).getPublicUrl(path);
      }

      final instrumenList = instrumenController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      if (existing == null) {
        await supabase.from('pemusik_karya').insert({
          'pemusik_id': widget.pemusikId,
          'judul_karya': judulController.text.trim(),
          'instrumen': instrumenList,
          'deskripsi': deskripsiController.text.trim(),
          'harga': harga,
          'foto_url': fotoUrl,
          'urutan': produkList.length + 1,
        });
      } else {
        await supabase
            .from('pemusik_karya')
            .update({
              'judul_karya': judulController.text.trim(),
              'instrumen': instrumenList,
              'deskripsi': deskripsiController.text.trim(),
              'harga': harga,
              'foto_url': fotoUrl,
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
        title: const Text('Hapus produk?'),
        content: Text(item['judul_karya'] ?? ''),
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
      await supabase.from('pemusik_karya').delete().eq('id', item['id']);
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
        title: Text('Produk - ${widget.namaPemusik}'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _bukaForm(),
        backgroundColor: orange,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Tambah Produk',
          style: TextStyle(color: Colors.white),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : produkList.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Belum ada produk. Tekan "Tambah Produk" untuk menambahkan '
                  'alat musik yang bisa dipesan dari pemusik ini -- lengkap '
                  'dengan fotonya.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              itemCount: produkList.length,
              itemBuilder: (context, index) {
                final item = produkList[index];
                final fotoUrl = item['foto_url']?.toString();
                final instrumen = item['instrumen'] is List
                    ? (item['instrumen'] as List).join(', ')
                    : '';
                final hargaItem = item['harga'] is num
                    ? (item['harga'] as num).toDouble()
                    : double.tryParse(item['harga']?.toString() ?? '') ?? 0;

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: fotoUrl != null && fotoUrl.trim().isNotEmpty
                            ? Image.network(fotoUrl, fit: BoxFit.cover)
                            : Container(
                                color: Colors.orange.shade50,
                                child: const Icon(
                                  Icons.music_note,
                                  color: Colors.orange,
                                ),
                              ),
                      ),
                    ),
                    title: Text(
                      item['judul_karya'] ?? '-',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${instrumen.isEmpty ? 'Belum ada alat musik' : instrumen} • ${hargaItem > 0 ? 'Rp ${hargaItem.round()}' : 'Harga belum diatur'}',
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
