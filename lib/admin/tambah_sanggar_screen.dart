import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TambahSanggarScreen extends StatefulWidget {
  const TambahSanggarScreen({super.key});

  @override
  State<TambahSanggarScreen> createState() => _TambahSanggarScreenState();
}

class _TambahSanggarScreenState extends State<TambahSanggarScreen> {
  final namaController = TextEditingController();
  final taglineController = TextEditingController();
  final namaEnController = TextEditingController();
  final taglineEnController = TextEditingController();
  final alamatController = TextEditingController();
  final alamatEnController = TextEditingController();
  final waController = TextEditingController();
  final deskripsiController = TextEditingController();
  final deskripsiEnController = TextEditingController();
  final layananController = TextEditingController();
  final layananEnController = TextEditingController();
  final ketuaController = TextEditingController();
  final ketuaEnController = TextEditingController();

  String grade = 'A';

  bool loading = false;

  List<String> _splitCsv(String value) =>
      value.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  Future<void> simpan() async {
    if (namaController.text.trim().isEmpty) {
      _showMessage('Nama sanggar wajib diisi');
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      await Supabase.instance.client.from('sanggar').insert({
        'nama_sanggar': namaController.text.trim(),
        'nama_sanggar_en': namaEnController.text.trim(),
        'grade': grade,
        'tagline': taglineController.text.trim(),
        'tagline_en': taglineEnController.text.trim(),
        'alamat_sanggar': alamatController.text.trim(),
        'alamat_sanggar_en': alamatEnController.text.trim(),
        'nomor_pic': waController.text.trim(),
        'deskripsi': deskripsiController.text.trim(),
        'deskripsi_en': deskripsiEnController.text.trim(),
        'layanan': _splitCsv(layananController.text),
        'layanan_en': _splitCsv(layananEnController.text),
        'ketua_sanggar': ketuaController.text.trim(),
        'ketua_sanggar_en': ketuaEnController.text.trim(),
      });

      if (!mounted) return;

      _showMessage(
        'Sanggar berhasil ditambahkan. Tambahkan foto lewat menu '
        'Kelola Foto Sanggar.',
      );

      Navigator.pop(context, true);
    } catch (e) {
      _showMessage('Gagal menyimpan: $e');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    namaController.dispose();
    taglineController.dispose();
    namaEnController.dispose();
    taglineEnController.dispose();
    alamatController.dispose();
    alamatEnController.dispose();
    waController.dispose();
    deskripsiController.dispose();
    deskripsiEnController.dispose();
    layananController.dispose();
    layananEnController.dispose();
    ketuaController.dispose();
    ketuaEnController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tambah Sanggar')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Informasi Sanggar',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            TextField(
              controller: namaController,
              decoration: const InputDecoration(
                labelText: 'Nama Sanggar',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: namaEnController,
              decoration: const InputDecoration(
                labelText: 'Nama Sanggar — English',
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
              ],
              onChanged: loading
                  ? null
                  : (value) {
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

            const SizedBox(height: 10),
            TextField(
              controller: taglineEnController,
              decoration: const InputDecoration(
                labelText: 'Tagline — English',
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

            const SizedBox(height: 10),
            TextField(
              controller: alamatEnController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat — English',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: waController,
              keyboardType: TextInputType.phone,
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
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: deskripsiEnController,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Description — English',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: layananController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Layanan',
                hintText: 'Pisahkan dengan koma',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: layananEnController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Services — English',
                hintText: 'Separate with commas',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),
            TextField(
              controller: ketuaController,
              decoration: const InputDecoration(
                labelText: 'Ketua Sanggar',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: ketuaEnController,
              decoration: const InputDecoration(
                labelText: 'Head of Studio — English',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: loading ? null : simpan,
                child: loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan Sanggar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
