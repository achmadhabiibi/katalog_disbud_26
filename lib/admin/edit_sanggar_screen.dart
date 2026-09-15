import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_upload_gambar_screen.dart';

class EditSanggarScreen extends StatefulWidget {
  final Map<String, dynamic> sanggar;

  const EditSanggarScreen({super.key, required this.sanggar});

  @override
  State<EditSanggarScreen> createState() => _EditSanggarScreenState();
}

class _EditSanggarScreenState extends State<EditSanggarScreen> {
  static const bucket = 'galeri_sanggar';

  late final TextEditingController namaController;
  late final TextEditingController taglineController;
  late final TextEditingController alamatController;
  late final TextEditingController waController;
  late final TextEditingController deskripsiController;

  late String grade;
  String? fotoUrl;

  bool loading = false;
  bool deletingFoto = false;

  @override
  void initState() {
    super.initState();

    final data = widget.sanggar;

    namaController = TextEditingController(text: data['nama_sanggar'] ?? '');

    taglineController = TextEditingController(text: data['tagline'] ?? '');

    alamatController = TextEditingController(
      text: data['alamat_sanggar'] ?? '',
    );

    waController = TextEditingController(text: data['nomor_pic'] ?? '');

    deskripsiController = TextEditingController(text: data['deskripsi'] ?? '');

    grade = data['grade'] ?? 'A';
    fotoUrl = (data['foto_url'] as String?)?.trim().isNotEmpty == true
        ? data['foto_url'] as String
        : null;
  }

  Future<void> updateSanggar() async {
    setState(() {
      loading = true;
    });

    try {
      await Supabase.instance.client
          .from('sanggar')
          .update({
            'nama_sanggar': namaController.text.trim(),
            'grade': grade,
            'tagline': taglineController.text.trim(),
            'alamat_sanggar': alamatController.text.trim(),
            'nomor_pic': waController.text.trim(),
            'deskripsi': deskripsiController.text.trim(),
          })
          .eq('id', widget.sanggar['id']);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data sanggar berhasil diperbarui')),
      );

      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memperbarui: $e')));
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  String? _storagePathFromUrl(String url) {
    final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    final bucketIndex = segments.indexOf(bucket);
    if (bucketIndex == -1 || bucketIndex + 1 >= segments.length) return null;
    return segments.sublist(bucketIndex + 1).join('/');
  }

  Future<void> _hapusFoto() async {
    final url = fotoUrl;
    if (url == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus foto sanggar?'),
        content: const Text(
          'Foto utama sanggar ini akan dihapus dari penyimpanan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => deletingFoto = true);
    try {
      final storagePath = _storagePathFromUrl(url);
      if (storagePath != null) {
        await Supabase.instance.client.storage.from(bucket).remove([
          storagePath,
        ]);
      }

      await Supabase.instance.client
          .from('sanggar')
          .update({'foto_url': null})
          .eq('id', widget.sanggar['id']);

      if (!mounted) return;
      setState(() {
        fotoUrl = null;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Foto berhasil dihapus')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menghapus foto: $e')));
    } finally {
      if (mounted) setState(() => deletingFoto = false);
    }
  }

  @override
  void dispose() {
    namaController.dispose();
    taglineController.dispose();
    alamatController.dispose();
    waController.dispose();
    deskripsiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Sanggar')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              'Foto Sanggar',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade800,
              ),
            ),

            const SizedBox(height: 10),

            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: fotoUrl != null
                  ? Image.network(
                      fotoUrl!,
                      width: double.infinity,
                      height: 160,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: double.infinity,
                        height: 160,
                        color: Colors.grey.shade200,
                        child: const Icon(Icons.broken_image_outlined),
                      ),
                    )
                  : Container(
                      width: double.infinity,
                      height: 160,
                      color: Colors.grey.shade200,
                      child: Icon(
                        Icons.storefront_outlined,
                        size: 40,
                        color: Colors.grey.shade500,
                      ),
                    ),
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AdminUploadGambarScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: Text(fotoUrl == null ? 'Upload Foto' : 'Ganti Foto'),
                  ),
                ),
                if (fotoUrl != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: deletingFoto ? null : _hapusFoto,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                      ),
                      icon: deletingFoto
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Hapus Foto'),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 20),

            TextField(
              controller: namaController,
              decoration: const InputDecoration(
                labelText: 'Nama Sanggar',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: grade,
              decoration: const InputDecoration(
                labelText: 'Grade',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'A', child: Text('Grade A')),
                DropdownMenuItem(value: 'B', child: Text('Grade B')),
                DropdownMenuItem(value: 'C', child: Text('Grade C')),
              ],
              onChanged: (value) {
                setState(() {
                  grade = value ?? 'A';
                });
              },
            ),

            const SizedBox(height: 16),

            TextField(
              controller: taglineController,
              decoration: const InputDecoration(
                labelText: 'Tagline',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: alamatController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: waController,
              decoration: const InputDecoration(
                labelText: 'WhatsApp',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: deskripsiController,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Deskripsi',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: loading ? null : updateSanggar,
                child: loading
                    ? const CircularProgressIndicator()
                    : const Text('Simpan Perubahan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
