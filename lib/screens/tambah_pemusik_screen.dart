import 'package:flutter/material.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/wilayah_filter.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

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
      _showMessage(
        tr('Nama musisi wajib diisi', 'Musician name is required'),
        error: true,
      );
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
        tr(
          'Pemusik berhasil ditambahkan. Tambahkan foto lewat menu '
              'Upload Gambar.',
          'Musician added successfully. Add photos via the Upload Image menu.',
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      _showMessage(
        tr(
          'Gagal menyimpan: ${pesanGalatUmum(e)}',
          'Failed to save: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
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
        title: Text(tr('Tambah Pemusik', 'Add Musician')),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Informasi Pemusik', 'Musician Information'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            TextField(
              controller: namaController,
              decoration: InputDecoration(
                labelText: tr('Nama Musisi', 'Musician Name'),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: panggungController,
              decoration: InputDecoration(
                labelText: tr(
                  'Nama Panggung (opsional)',
                  'Stage Name (optional)',
                ),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: hargaLabelController,
              decoration: InputDecoration(
                labelText: tr('Harga (teks tampilan)', 'Price (display text)'),
                hintText: HargaBawaan.label,
                helperText: tr(
                  'Teks harga di kartu & detail bila belum ada harga paket. Bisa diubah bebas.',
                  'Price text on cards & details when there is no package price yet. Can be changed freely.',
                ),
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 10),
            TextField(
              controller: namaEnController,
              decoration: InputDecoration(
                labelText: tr(
                  'Nama Musisi — English',
                  'Musician Name — English',
                ),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: panggungEnController,
              decoration: InputDecoration(
                labelText: tr(
                  'Nama Panggung — English',
                  'Stage Name — English',
                ),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: jenisController,
              decoration: InputDecoration(
                labelText: tr('Jenis Pemusik', 'Musician Type'),
                hintText: tr(
                  'Contoh: solo, duo, band, orkes',
                  'Example: solo, duo, band, orchestra',
                ),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: genreController,
              decoration: InputDecoration(
                labelText: tr('Genre Musik', 'Music Genre'),
                hintText: tr(
                  'Pisahkan dengan koma, contoh: Keroncong, Gambang Kromong',
                  'Separate with commas, e.g.: Keroncong, Gambang Kromong',
                ),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: alatController,
              decoration: InputDecoration(
                labelText: tr('Alat Musik', 'Musical Instruments'),
                hintText: tr(
                  'Pisahkan dengan koma, contoh: Tehyan, Gambang',
                  'Separate with commas, e.g.: Tehyan, Gambang',
                ),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: layananController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: tr('Layanan', 'Services'),
                hintText: tr(
                  'Pisahkan dengan koma, contoh: Pernikahan, Acara Kantor',
                  'Separate with commas, e.g.: Weddings, Office Events',
                ),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: alamatController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: tr('Alamat Lengkap', 'Full Address'),
                border: const OutlineInputBorder(),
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
              decoration: InputDecoration(
                labelText: tr('Kontak WhatsApp', 'WhatsApp Contact'),
                border: const OutlineInputBorder(),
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
              decoration: InputDecoration(
                labelText: tr(
                  'Deskripsi / Biografi',
                  'Description / Biography',
                ),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bioEnController,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: tr(
                  'Deskripsi / Biografi — Bahasa Inggris',
                  'Description / Biography — English',
                ),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: prestasiController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: tr(
                  'Prestasi / Penghargaan',
                  'Achievements / Awards',
                ),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: instagramController,
              decoration: InputDecoration(
                labelText: tr('Link Instagram', 'Instagram Link'),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: youtubeController,
              decoration: InputDecoration(
                labelText: tr('Link YouTube', 'YouTube Link'),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: tiktokController,
              decoration: InputDecoration(
                labelText: tr('Link TikTok', 'TikTok Link'),
                border: const OutlineInputBorder(),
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
                      tr(
                        'Foto pemusik belum bisa diunggah di sini. Setelah data '
                            'disimpan, tambahkan fotonya lewat menu "Upload Gambar" '
                            'di halaman admin (pilih jenis "Logo/Foto Pemusik").',
                        'Musician photos cannot be uploaded here yet. After saving the data, add the photo via the "Upload Image" menu on the admin page (choose the "Musician Logo/Photo" type).',
                      ),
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
                child: Text(
                  tr('Simpan Pemusik', 'Save Musician'),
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
