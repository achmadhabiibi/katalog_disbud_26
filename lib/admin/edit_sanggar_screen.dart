import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'admin_upload_gambar_sanggar_screen.dart';

class EditSanggarScreen extends StatefulWidget {
  final Map<String, dynamic> sanggar;

  /// false untuk pengelola sanggar: grade adalah kurasi admin.
  final bool bolehUbahGrade;

  const EditSanggarScreen({
    super.key,
    required this.sanggar,
    this.bolehUbahGrade = true,
  });

  @override
  State<EditSanggarScreen> createState() => _EditSanggarScreenState();
}

class _EditSanggarScreenState extends State<EditSanggarScreen> {
  final supabase = Supabase.instance.client;

  late final TextEditingController namaController;
  late final TextEditingController namaEnController;
  late final TextEditingController taglineController;
  late final TextEditingController taglineEnController;
  late final TextEditingController alamatController;
  late final TextEditingController alamatEnController;
  late final TextEditingController waController;
  late final TextEditingController deskripsiController;
  late final TextEditingController deskripsiEnController;
  late final TextEditingController layananController;
  late final TextEditingController layananEnController;
  late final TextEditingController ketuaController;
  late final TextEditingController ketuaEnController;

  String grade = 'A';
  bool loading = false;

  @override
  void initState() {
    super.initState();

    final data = widget.sanggar;

    namaController = TextEditingController(
      text: data['nama_sanggar']?.toString() ?? '',
    );
    namaEnController = TextEditingController(
      text: data['nama_sanggar_en']?.toString() ?? '',
    );

    taglineController = TextEditingController(
      text: data['tagline']?.toString() ?? '',
    );
    taglineEnController = TextEditingController(
      text: data['tagline_en']?.toString() ?? '',
    );

    alamatController = TextEditingController(
      text: data['alamat_sanggar']?.toString() ?? '',
    );
    alamatEnController = TextEditingController(
      text: data['alamat_sanggar_en']?.toString() ?? '',
    );

    waController = TextEditingController(
      text: data['nomor_pic']?.toString() ?? '',
    );

    deskripsiController = TextEditingController(
      text: data['deskripsi']?.toString() ?? '',
    );
    deskripsiEnController = TextEditingController(
      text: data['deskripsi_en']?.toString() ?? '',
    );
    layananController = TextEditingController(text: _joinList(data['layanan']));
    layananEnController = TextEditingController(
      text: _joinList(data['layanan_en']),
    );
    ketuaController = TextEditingController(
      text: data['ketua_sanggar']?.toString() ?? '',
    );
    ketuaEnController = TextEditingController(
      text: data['ketua_sanggar_en']?.toString() ?? '',
    );

    final gradeData = data['grade']?.toString().trim().toUpperCase();

    // Hanya Grade A dan B.
    // Jika data lama bukan A/B, otomatis diarahkan ke Grade A.
    grade = gradeData == 'B' ? 'B' : 'A';
  }

  List<String> _splitCsv(String value) =>
      value.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  String _joinList(dynamic value) {
    if (value is List) return value.map((e) => e.toString()).join(', ');
    return value?.toString() ?? '';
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
            if (widget.bolehUbahGrade) 'grade': grade,
            'tagline': taglineController.text.trim(),
            'nama_sanggar_en': namaEnController.text.trim(),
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
    namaEnController.dispose();
    taglineController.dispose();
    taglineEnController.dispose();
    alamatController.dispose();
    alamatEnController.dispose();
    waController.dispose();
    deskripsiController.dispose();
    deskripsiEnController.dispose();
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

            const SizedBox(height: 10),
            TextField(
              controller: namaEnController,
              decoration: const InputDecoration(
                labelText: 'Nama Sanggar — English',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            if (widget.bolehUbahGrade) ...[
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
            ],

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
                labelText: 'Ketua Sanggar — English',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: loading
                    ? null
                    : () async {
                        final sanggarId = widget.sanggar['id']?.toString();
                        if (sanggarId == null || sanggarId.isEmpty) {
                          _showMessage('ID sanggar tidak ditemukan');
                          return;
                        }

                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AdminUploadGambarSanggarScreen(
                              sanggarId: sanggarId,
                              namaSanggar: namaController.text.trim(),
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Kelola Foto Sanggar'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF6F00),
                  side: const BorderSide(color: Color(0xFFFF6F00)),
                  minimumSize: const Size.fromHeight(52),
                  shape: const RoundedRectangleBorder(),
                ),
              ),
            ),

            const SizedBox(height: 12),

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
