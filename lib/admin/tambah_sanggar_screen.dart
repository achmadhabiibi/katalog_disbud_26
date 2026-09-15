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
  final alamatController = TextEditingController();
  final waController = TextEditingController();
  final deskripsiController = TextEditingController();

  String grade = 'A';

  bool loading = false;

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
        'grade': grade,
        'tagline': taglineController.text.trim(),
        'alamat_sanggar': alamatController.text.trim(),
        'nomor_pic': waController.text.trim(),
        'deskripsi': deskripsiController.text.trim(),
      });

      if (!mounted) return;

      _showMessage(
        'Sanggar berhasil ditambahkan. Tambahkan foto lewat menu '
        'Upload Gambar.',
      );

      Navigator.pop(context);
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
    alamatController.dispose();
    waController.dispose();
    deskripsiController.dispose();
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

            const SizedBox(height: 16),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.blue.shade100),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Colors.blue.shade700,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Foto sanggar belum bisa diunggah di sini. Setelah '
                      'sanggar disimpan, tambahkan fotonya lewat menu '
                      '"Upload Gambar" di halaman admin.',
                      style: TextStyle(
                        color: Colors.blue.shade900,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: loading ? null : simpan,
                child: loading
                    ? const CircularProgressIndicator()
                    : const Text('Simpan Sanggar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
