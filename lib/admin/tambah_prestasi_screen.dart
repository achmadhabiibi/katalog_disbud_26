import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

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
        SnackBar(
          content: Text(
            tr('Judul prestasi wajib diisi', 'Achievement title is required'),
          ),
        ),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menyimpan prestasi: ${pesanGalatUmum(e)}',
              'Failed to save achievement: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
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
      appBar: AppBar(title: Text(tr('Tambah Prestasi', 'Add Achievement'))),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: judulController,
              decoration: InputDecoration(
                labelText: tr('Judul Prestasi', 'Achievement Title'),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: judulEnController,
              decoration: InputDecoration(
                labelText: tr(
                  'Judul Prestasi — Bahasa Inggris',
                  'Achievement Title — English',
                ),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: deskripsiController,
              maxLines: 7,
              decoration: InputDecoration(
                labelText: tr('Deskripsi Prestasi', 'Achievement Description'),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: deskripsiEnController,
              maxLines: 7,
              decoration: InputDecoration(
                labelText: tr(
                  'Deskripsi Prestasi — Bahasa Inggris',
                  'Achievement Description — English',
                ),
                border: const OutlineInputBorder(),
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
                child: Text(
                  tr('Simpan Prestasi', 'Save Achievement'),
                  style: const TextStyle(fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
