import 'package:flutter/material.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/wilayah_filter.dart';

class TambahPemusikScreen extends StatefulWidget {
  const TambahPemusikScreen({super.key});

  @override
  State<TambahPemusikScreen> createState() => _TambahPemusikScreenState();
}

class _TambahPemusikScreenState extends State<TambahPemusikScreen> {
  final namaController = TextEditingController();
  final panggungController = TextEditingController();
  final namaEnController = TextEditingController();
  final panggungEnController = TextEditingController();
  final genreEnController = TextEditingController();
  final alatEnController = TextEditingController();
  final layananEnController = TextEditingController();
  final alamatEnController = TextEditingController();
  final bioEnController = TextEditingController();
  final prestasiEnController = TextEditingController();
  final jenisController = TextEditingController();
  final genreController = TextEditingController();
  final alatController = TextEditingController();
  final layananController = TextEditingController();
  final alamatController = TextEditingController();
  final kontakController = TextEditingController();
  final emailController = TextEditingController();
  final bioController = TextEditingController();
  final prestasiController = TextEditingController();
  final instagramController = TextEditingController();
  final youtubeController = TextEditingController();
  final tiktokController = TextEditingController();
  // Pemusik baru: teks harga diisi awal dengan harga bawaan, tetap bisa diubah.
  final hargaLabelController = TextEditingController(text: HargaBawaan.label);

  bool loading = false;
  String? wilayah;

  List<String> _splitCsv(String text) {
    return text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> _simpan() async {
    if (namaController.text.trim().isEmpty) {
      _showMessage('Nama musisi wajib diisi', error: true);
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      await Supabase.instance.client.from('pemusik').insert({
        'nama_musisi': namaController.text.trim(),
        'nama_musisi_en': namaEnController.text.trim(),
        'nama_panggung': panggungController.text.trim(),
        'nama_panggung_en': panggungEnController.text.trim(),
        'jenis_pemusik': jenisController.text.trim(),
        'genre_musik': _splitCsv(genreController.text),
        'genre_musik_en': _splitCsv(genreEnController.text),
        'alat_musik': _splitCsv(alatController.text),
        'alat_musik_en': _splitCsv(alatEnController.text),
        'layanan': _splitCsv(layananController.text),
        'layanan_en': _splitCsv(layananEnController.text),
        'alamat_lengkap': alamatController.text.trim(),
        // Belum dipilih -> tebak dari alamat (null bila tak menyebut wilayah).
        'wilayah': wilayah ?? wilayahAwal(null, alamatController.text),
        'alamat_lengkap_en': alamatEnController.text.trim(),
        'kontak_wa': kontakController.text.trim(),
        'email': emailController.text.trim(),
        'deskripsi_biografi': bioController.text.trim(),
        'deskripsi_biografi_en': bioEnController.text.trim(),
        'prestasi_penghargaan': prestasiController.text.trim(),
        'prestasi_penghargaan_en': prestasiEnController.text.trim(),
        'link_instagram': instagramController.text.trim(),
        'link_youtube': youtubeController.text.trim(),
        'link_tiktok': tiktokController.text.trim(),
        'harga_label': hargaLabelController.text.trim().isEmpty
            ? null
            : hargaLabelController.text.trim(),
      });

      if (!mounted) return;

      _showMessage(
        'Pemusik berhasil ditambahkan. Tambahkan foto lewat menu '
        'Upload Gambar.',
      );

      Navigator.pop(context);
    } catch (e) {
      _showMessage('Gagal menyimpan: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  @override
  void dispose() {
    namaController.dispose();
    panggungController.dispose();
    hargaLabelController.dispose();
    namaEnController.dispose();
    panggungEnController.dispose();
    genreEnController.dispose();
    alatEnController.dispose();
    layananEnController.dispose();
    alamatEnController.dispose();
    bioEnController.dispose();
    prestasiEnController.dispose();
    jenisController.dispose();
    genreController.dispose();
    alatController.dispose();
    layananController.dispose();
    alamatController.dispose();
    kontakController.dispose();
    emailController.dispose();
    bioController.dispose();
    prestasiController.dispose();
    instagramController.dispose();
    youtubeController.dispose();
    tiktokController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        foregroundColor: Colors.black87,
        title: const Text('Tambah Pemusik'),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Informasi Pemusik',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            TextField(
              controller: namaController,
              decoration: const InputDecoration(
                labelText: 'Nama Musisi',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: panggungController,
              decoration: const InputDecoration(
                labelText: 'Nama Panggung (opsional)',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: hargaLabelController,
              decoration: const InputDecoration(
                labelText: 'Harga (teks tampilan)',
                hintText: HargaBawaan.label,
                helperText:
                    'Teks harga di kartu & detail bila belum ada harga paket. Bisa diubah bebas.',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: namaEnController,
              decoration: const InputDecoration(
                labelText: 'Nama Musisi — English',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: panggungEnController,
              decoration: const InputDecoration(
                labelText: 'Nama Panggung — English',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: jenisController,
              decoration: const InputDecoration(
                labelText: 'Jenis Pemusik',
                hintText: 'Contoh: solo, duo, band, orkes',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: genreController,
              decoration: const InputDecoration(
                labelText: 'Genre Musik',
                hintText:
                    'Pisahkan dengan koma, contoh: Keroncong, Gambang Kromong',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: alatController,
              decoration: const InputDecoration(
                labelText: 'Alat Musik',
                hintText: 'Pisahkan dengan koma, contoh: Tehyan, Gambang',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: layananController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Layanan',
                hintText:
                    'Pisahkan dengan koma, contoh: Pernikahan, Acara Kantor',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: alamatController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat Lengkap',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            WilayahDropdownField(
              nilai: wilayah,
              onChanged: (v) => setState(() => wilayah = v),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: kontakController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Kontak WhatsApp',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: bioController,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Deskripsi / Biografi',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bioEnController,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Description / Biography — English',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: prestasiController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Prestasi / Penghargaan',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: instagramController,
              decoration: const InputDecoration(
                labelText: 'Link Instagram',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: youtubeController,
              decoration: const InputDecoration(
                labelText: 'Link YouTube',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: tiktokController,
              decoration: const InputDecoration(
                labelText: 'Link TikTok',
                border: OutlineInputBorder(),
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
                      'Foto pemusik belum bisa diunggah di sini. Setelah data '
                      'disimpan, tambahkan fotonya lewat menu "Upload Gambar" '
                      'di halaman admin (pilih jenis "Logo/Foto Pemusik").',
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
              child: TombolGradien(
                onPressed: _simpan,
                memuat: loading,
                height: 52,
                child: const Text(
                  'Simpan Pemusik',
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
