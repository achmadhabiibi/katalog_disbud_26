import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:katalog_disbud/utils/image_compress_helper.dart';
import 'package:katalog_disbud/utils/youtube_link.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class TambahKaryaScreen extends StatefulWidget {
  final String sanggarId;

  const TambahKaryaScreen({super.key, required this.sanggarId});

  @override
  State<TambahKaryaScreen> createState() => _TambahKaryaScreenState();
}

class _TambahKaryaScreenState extends State<TambahKaryaScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  static const Color orange = Color(0xFFFF7A00);
  static const Color background = Color(0xFFFFFAF4);

  final TextEditingController namaController = TextEditingController();
  final TextEditingController deskripsiController = TextEditingController();
  final TextEditingController namaEnController = TextEditingController();
  final TextEditingController deskripsiEnController = TextEditingController();
  final TextEditingController youtubeController = TextEditingController();
  // Tarian baru: teks harga diisi awal dengan harga bawaan, tetap bisa diubah.
  final TextEditingController hargaLabelController = TextEditingController(
    text: HargaBawaan.label,
  );

  Uint8List? fotoBytes;
  String? namaFile;

  bool isUnggulan = true;
  bool isLoading = false;

  @override
  void dispose() {
    namaController.dispose();
    deskripsiController.dispose();
    namaEnController.dispose();
    deskripsiEnController.dispose();
    youtubeController.dispose();
    hargaLabelController.dispose();
    super.dispose();
  }

  // ============================================================
  // PILIH FOTO TARI
  // ============================================================

  Future<void> _pilihFoto() async {
    try {
      final picker = ImagePicker();

      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );

      if (file == null) return;

      final bytes = await file.readAsBytes();

      if (!mounted) return;

      setState(() {
        fotoBytes = bytes;
        namaFile = file.name;
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal memilih foto: ${pesanGalatUmum(e)}',
              'Failed to select photo: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  // ============================================================
  // SIMPAN DATA TARI
  // ============================================================

  Future<void> _simpan() async {
    final nama = namaController.text.trim();
    final deskripsi = deskripsiController.text.trim();

    if (nama.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Nama tari wajib diisi', 'Dance name is required')),
        ),
      );
      return;
    }

    if (fotoBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Foto tari wajib dipilih', 'Dance photo is required'),
          ),
        ),
      );
      return;
    }

    final String? youtubeUrl;
    try {
      youtubeUrl = normalizeYoutubeUrl(youtubeController.text);
    } on FormatException catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // ========================================================
      // UPLOAD FOTO
      // ========================================================

      // Kompresi ke max 1080px, quality 80%, memastikan < 1MB untuk mencegah HTTP 413
      final compressedBytes = await ImageCompressHelper.compressImage(
        fotoBytes!,
      );

      final filePath =
          'tari/${widget.sanggarId}_${DateTime.now().microsecondsSinceEpoch}.jpg';

      await supabase.storage
          .from('galeri_sanggar')
          .uploadBinary(
            filePath,
            compressedBytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );

      final fotoUrl = supabase.storage
          .from('galeri_sanggar')
          .getPublicUrl(filePath);

      // ========================================================
      // HITUNG URUTAN
      // ========================================================

      final existing = await supabase
          .from('sanggar_karya')
          .select('urutan')
          .eq('sanggar_id', widget.sanggarId)
          .order('urutan', ascending: false)
          .limit(1);

      int urutan = 1;

      if (existing.isNotEmpty) {
        final nilai = existing.first['urutan'];

        if (nilai is int) {
          urutan = nilai + 1;
        } else {
          urutan = (int.tryParse(nilai.toString()) ?? 0) + 1;
        }
      }

      // ========================================================
      // INSERT SANGGAR_KARYA
      // ========================================================

      await supabase.from('sanggar_karya').insert({
        'sanggar_id': widget.sanggarId,
        'nama_karya': nama,
        'nama_karya_en': namaEnController.text.trim(),
        'deskripsi': deskripsi,
        'deskripsi_en': deskripsiEnController.text.trim(),
        'urutan': urutan,
        'is_unggulan': isUnggulan,
        'foto_url': fotoUrl,
        'youtube_url': youtubeUrl,
        'harga_label': hargaLabelController.text.trim().isEmpty
            ? null
            : hargaLabelController.text.trim(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Tari berhasil ditambahkan', 'Dance added successfully'),
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menyimpan tari: ${pesanGalatUmum(e)}',
              'Failed to save dance: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: Colors.black87,
        elevation: 0,
        title: Text(
          tr('Tambah Tari', 'Add Dance'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ======================================================
            // FOTO
            // ======================================================
            Text(
              tr('Foto Tari', 'Dance Photo'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            InkWell(
              onTap: isLoading ? null : _pilihFoto,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                width: double.infinity,
                height: 230,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: fotoBytes != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: GambarMemori(fotoBytes!),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            size: 48,
                            color: orange.withValues(alpha: 0.75),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            tr('Pilih foto tari', 'Select dance photo'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            tr(
                              'Contoh: foto sedang menampilkan tarian',
                              'Example: a photo of the dance being performed',
                            ),
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
              ),
            ),

            if (namaFile != null) ...[
              const SizedBox(height: 8),
              Text(
                namaFile!,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ],

            const SizedBox(height: 20),

            // ======================================================
            // NAMA TARI
            // ======================================================
            Text(
              tr('Nama Tari', 'Dance Name'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            TextField(
              controller: namaController,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                hintText: tr('Contoh: Tari Yapong', 'Example: Yapong Dance'),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: orange, width: 1.5),
                ),
              ),
            ),

            const SizedBox(height: 18),

            // ======================================================
            // DESKRIPSI
            // ======================================================
            Text(
              tr('Deskripsi Tari', 'Dance Description'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            TextField(
              controller: deskripsiController,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: tr(
                  'Contoh: Tari tradisional Betawi yang dibawakan oleh anggota sanggar...',
                  'Example: A traditional Betawi dance performed by studio members...',
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: orange, width: 1.5),
                ),
              ),
            ),

            const SizedBox(height: 12),

            TextField(
              controller: namaEnController,
              decoration: InputDecoration(
                labelText: tr(
                  'Nama Tarian (Bahasa Inggris)',
                  'Dance Name (English)',
                ),
                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 12),

            TextField(
              controller: deskripsiEnController,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: tr(
                  'Deskripsi Tarian (Bahasa Inggris)',
                  'Dance Description (English)',
                ),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 18),

            // ======================================================
            // VIDEO YOUTUBE
            // ======================================================
            Text(
              tr('Tautan Video YouTube', 'YouTube Video Link'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            TextField(
              controller: youtubeController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: tr(
                  'Opsional, contoh: https://youtu.be/xxxxxxx',
                  'Optional, e.g.: https://youtu.be/xxxxxxx',
                ),
                prefixIcon: const Icon(
                  Icons.video_library_outlined,
                  color: orange,
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: orange, width: 1.5),
                ),
              ),
            ),

            const SizedBox(height: 18),

            // ======================================================
            // HARGA (TEKS TAMPILAN)
            // ======================================================
            Text(
              tr('Harga (teks tampilan)', 'Price (display text)'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: hargaLabelController,
              decoration: InputDecoration(
                hintText: HargaBawaan.label,
                helperText: tr(
                  'Tampil di kartu & detail tarian bila sanggar belum '
                      'punya harga paket. Bisa diubah bebas.',
                  'Shown on dance cards & details when the studio has no package price yet. Can be changed freely.',
                ),
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.payments_outlined, color: orange),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: orange, width: 1.5),
                ),
              ),
            ),

            const SizedBox(height: 18),

            // ======================================================
            // TARI UNGGULAN
            // ======================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr('Tari Unggulan', 'Featured Dance'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  tr(
                    'Tampilkan tari ini sebagai tari unggulan sanggar',
                    'Show this dance as the studio\'s featured dance',
                  ),
                  style: const TextStyle(fontSize: 11),
                ),
                value: isUnggulan,
                activeThumbColor: orange,
                onChanged: isLoading
                    ? null
                    : (value) {
                        setState(() {
                          isUnggulan = value;
                        });
                      },
              ),
            ),

            const SizedBox(height: 28),

            // ======================================================
            // TOMBOL SIMPAN
            // ======================================================
            SizedBox(
              width: double.infinity,
              height: 52,
              child: TombolGradien.ikon(
                onPressed: _simpan,
                memuat: isLoading,
                height: 52,
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  tr('Simpan Tari', 'Save Dance'),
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
