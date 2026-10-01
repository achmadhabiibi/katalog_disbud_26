import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/tombol_gradien.dart';

class TambahPrestasiScreen extends StatefulWidget {
  final String sanggarId;

  const TambahPrestasiScreen({super.key, required this.sanggarId});

  @override
  State<TambahPrestasiScreen> createState() => _TambahPrestasiScreenState();
}

class _TambahPrestasiScreenState extends State<TambahPrestasiScreen> {
  final judulController = TextEditingController();
  final deskripsiController = TextEditingController();
  final judulEnController = TextEditingController();
  final deskripsiEnController = TextEditingController();

  bool loading = false;

  Future<void> simpan() async {
    if (judulController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul prestasi wajib diisi')),
      );
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      await Supabase.instance.client.from('sanggar_prestasi').insert({
        'sanggar_id': widget.sanggarId,
        'judul': judulController.text.trim(),
        'judul_en': judulEnController.text.trim(),
        'deskripsi': deskripsiController.text.trim(),
        'deskripsi_en': deskripsiEnController.text.trim(),
        'urutan': 1,
      });

      if (!mounted) return;

      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan prestasi: $e')));
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    judulController.dispose();
    deskripsiController.dispose();
    judulEnController.dispose();
    deskripsiEnController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tambah Prestasi')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: judulController,
              decoration: const InputDecoration(
                labelText: 'Judul Prestasi',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: judulEnController,
              decoration: const InputDecoration(
                labelText: 'Achievement Title — English',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: deskripsiController,
              maxLines: 7,
              decoration: const InputDecoration(
                labelText: 'Deskripsi Prestasi',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: deskripsiEnController,
              maxLines: 7,
              decoration: const InputDecoration(
                labelText: 'Achievement Description — English',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: TombolGradien(
                onPressed: simpan,
                memuat: loading,
                height: 52,
                child: const Text(
                  'Simpan Prestasi',
                  style: TextStyle(fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
