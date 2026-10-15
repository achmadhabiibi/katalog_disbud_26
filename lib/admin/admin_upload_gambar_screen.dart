import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:katalog_disbud/utils/image_compress_helper.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminUploadGambarScreen extends StatefulWidget {
  final String? pemusikId;

  const AdminUploadGambarScreen({super.key, this.pemusikId});

  @override
  State<AdminUploadGambarScreen> createState() =>
      _AdminUploadGambarScreenState();
}

class _AdminUploadGambarScreenState extends State<AdminUploadGambarScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  static const String bucket = 'galeri_sanggar';

  static const Color orange = Color(0xFFFF7A00);

  Uint8List? imageBytes;

  bool loading = false;

  Future<void> _pilihFoto() async {
    try {
      final picker = ImagePicker();

      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1080,
        maxHeight: 1080,
      );

      if (file == null) return;

      final bytes = await file.readAsBytes();

      if (!mounted) return;

      setState(() {
        imageBytes = bytes;
      });
    } catch (e) {
      _showMessage(
        tr(
          'Gagal memilih gambar: ${pesanGalatUmum(e)}',
          'Failed to select image: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<void> _upload() async {
    if (widget.pemusikId == null || widget.pemusikId!.trim().isEmpty) {
      _showMessage(
        tr('ID pemusik tidak ditemukan.', 'Musician ID not found.'),
        error: true,
      );
      return;
    }

    if (imageBytes == null) {
      _showMessage(
        tr('Pilih gambar terlebih dahulu.', 'Select an image first.'),
        error: true,
      );
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      final id = widget.pemusikId!.trim();

      // Kompresi ke max 1080px, quality 80%, memastikan < 1MB untuk mencegah HTTP 413
      final compressedBytes = await ImageCompressHelper.compressImage(
        imageBytes!,
      );

      final filePath =
          'pemusik/$id/${DateTime.now().millisecondsSinceEpoch}.jpg';

      await supabase.storage
          .from(bucket)
          .uploadBinary(
            filePath,
            compressedBytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );

      final publicUrl = supabase.storage.from(bucket).getPublicUrl(filePath);

      await supabase
          .from('pemusik')
          .update({'foto_url': publicUrl})
          .eq('id', id);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Foto berhasil diupload.', 'Photo uploaded successfully.'),
          ),
        ),
      );

      Navigator.pop(context, publicUrl);
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        tr(
          'Gagal upload foto: ${pesanGalatUmum(e)}',
          'Failed to upload photo: ${pesanGalatUmum(e)}',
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),

      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        surfaceTintColor: Colors.transparent,
        elevation: 0,

        title: Text(
          tr('Upload Foto Pemusik', 'Upload Musician Photo'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.all(20),

        children: [
          Container(
            width: double.infinity,
            height: 300,

            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFECE4DC)),
            ),

            child: imageBytes == null
                ? InkWell(
                    borderRadius: BorderRadius.circular(20),

                    onTap: loading ? null : _pilihFoto,

                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,

                      children: [
                        Container(
                          width: 80,
                          height: 80,

                          decoration: BoxDecoration(
                            color: orange.withValues(alpha: 0.10),
                            shape: BoxShape.circle,
                          ),

                          child: const Icon(
                            Icons.cloud_upload_outlined,
                            color: orange,
                            size: 40,
                          ),
                        ),

                        const SizedBox(height: 16),

                        Text(
                          tr('Pilih Foto', 'Select Photo'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        const SizedBox(height: 6),

                        Text(
                          tr('JPG atau PNG', 'JPG or PNG'),
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(20),

                    child: GambarMemori(imageBytes!),
                  ),
          ),

          const SizedBox(height: 18),

          OutlinedButton.icon(
            onPressed: loading ? null : _pilihFoto,

            icon: const Icon(Icons.photo_library_outlined),

            label: Text(
              imageBytes == null
                  ? tr('Pilih Foto', 'Select Photo')
                  : tr('Ganti Foto', 'Change Photo'),
            ),

            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            height: 52,

            child: ElevatedButton.icon(
              onPressed: loading ? null : _upload,

              icon: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.cloud_upload_outlined,
                      color: Colors.white,
                    ),

              label: Text(
                loading
                    ? tr('Mengupload...', 'Uploading...')
                    : tr('Upload Foto', 'Upload Photo'),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),

              style: ElevatedButton.styleFrom(
                backgroundColor: orange,
                disabledBackgroundColor: Colors.grey.shade400,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }
}
