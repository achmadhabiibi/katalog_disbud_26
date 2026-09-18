import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EditSanggarScreen extends StatefulWidget {
  final Map<String, dynamic> sanggar;

  const EditSanggarScreen({super.key, required this.sanggar});

  @override
  State<EditSanggarScreen> createState() => _EditSanggarScreenState();
}

class _EditSanggarScreenState extends State<EditSanggarScreen> {
  final supabase = Supabase.instance.client;

  late final TextEditingController namaController;
  late final TextEditingController taglineController;
  late final TextEditingController alamatController;
  late final TextEditingController waController;
  late final TextEditingController deskripsiController;

  String grade = 'A';
  bool loading = false;

  @override
  void initState() {
    super.initState();

    final data = widget.sanggar;

    namaController = TextEditingController(
      text: data['nama_sanggar']?.toString() ?? '',
    );

    taglineController = TextEditingController(
      text: data['tagline']?.toString() ?? '',
    );

    alamatController = TextEditingController(
      text: data['alamat_sanggar']?.toString() ?? '',
    );

    waController = TextEditingController(
      text: data['nomor_pic']?.toString() ?? '',
    );

    deskripsiController = TextEditingController(
      text: data['deskripsi']?.toString() ?? '',
    );

    final gradeData = data['grade']?.toString().trim().toUpperCase();

    // Hanya Grade A dan B.
    // Jika data lama bukan A/B, otomatis diarahkan ke Grade A.
    grade = gradeData == 'B' ? 'B' : 'A';
  }

  Future<void> updateSanggar() async {
    if (namaController.text.trim().isEmpty) {
      _showMessage('Nama sanggar wajib diisi');
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      await supabase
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

      _showMessage('Data sanggar berhasil diperbarui');

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      _showMessage('Gagal memperbarui sanggar: $e');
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
      appBar: AppBar(title: const Text('Edit Sanggar')),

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

              // HANYA A DAN B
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

            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              height: 52,

              child: ElevatedButton(
                onPressed: loading ? null : updateSanggar,

                child: loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan Perubahan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
