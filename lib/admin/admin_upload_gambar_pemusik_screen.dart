import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:katalog_disbud/utils/image_compress_helper.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/pemilik_controller.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminUploadGambarPemusikScreen extends StatefulWidget {
  final String pemusikId;
  final String namaPemusik;

  const AdminUploadGambarPemusikScreen({
    super.key,
    required this.pemusikId,
    required this.namaPemusik,
  });

  @override
  State<AdminUploadGambarPemusikScreen> createState() =>
      _AdminUploadGambarPemusikScreenState();
}

class _AdminUploadGambarPemusikScreenState
    extends State<AdminUploadGambarPemusikScreen> {
  static const Color orange = Color(0xFFD9531E);
  static const Color orangeDark = Color(0xFFD9531E);
  static const Color background = Color(0xFFFFFAF7);
  static const String bucketName = 'pemusik-media';

  final SupabaseClient supabase = Supabase.instance.client;
  final ImagePicker picker = ImagePicker();

  String? fotoUtamaUrl;
  String? fotoProfilUrl;
  List<Map<String, dynamic>> fotoAlatMusikList = [];
  List<Map<String, dynamic>> fotoPenampilanList = [];

  bool isLoading = true;
  bool isUploading = false;
  String? uploadMessage;

  @override
  void initState() {
    super.initState();
    _loadAllPhotos();
  }

  Future<void> _loadAllPhotos() async {
    try {
      final pemusikData = await supabase
          .from('pemusik')
          .select('foto_url, foto_profil_url')
          .eq('id', widget.pemusikId)
          .maybeSingle();

      final results = await Future.wait([
        supabase
            .from('pemusik_foto')
            .select('id, foto_url, keterangan, urutan')
            .eq('pemusik_id', widget.pemusikId)
            .eq('jenis_foto', 'alat_musik')
            .order('urutan', ascending: true),
        supabase
            .from('pemusik_foto')
            .select('id, foto_url, keterangan, urutan')
            .eq('pemusik_id', widget.pemusikId)
            .eq('jenis_foto', 'penampilan')
            .order('urutan', ascending: true),
      ]);

      if (!mounted) return;
      setState(() {
        fotoUtamaUrl = pemusikData?['foto_url']?.toString();
        fotoProfilUrl = pemusikData?['foto_profil_url']?.toString();
        fotoAlatMusikList = List<Map<String, dynamic>>.from(results[0] as List);
        fotoPenampilanList = List<Map<String, dynamic>>.from(
          results[1] as List,
        );
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);

      _showMessage(
        tr(
          'Gagal memuat foto: ${pesanGalatUmum(e)}',
          'Failed to load photos: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<String> _uploadBinary(Uint8List bytes, String folder) async {
    // Kompresi ke max 1080px, quality 80%, memastikan < 1MB untuk mencegah HTTP 413
    final compressedBytes = await ImageCompressHelper.compressImage(bytes);

    final fileName =
        '${widget.pemusikId}/$folder/${DateTime.now().microsecondsSinceEpoch}_${compressedBytes.lengthInBytes}.jpg';

    await supabase.storage
        .from(bucketName)
        .uploadBinary(
          fileName,
          compressedBytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );

    return supabase.storage.from(bucketName).getPublicUrl(fileName);
  }

  // ============================================================
  // FOTO UTAMA PROFIL
  // ============================================================

  Future<void> _pilihFotoUtama() async {
    try {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (!mounted) return;

      setState(() {
        isUploading = true;
        uploadMessage = tr(
          'Mengupload foto utama...',
          'Uploading main photo...',
        );
      });

      final url = await _uploadBinary(bytes, 'utama');
      // Sinkronisasi: foto utama juga mengisi foto_profil_url bila kosong,
      // supaya kartu katalog langsung menampilkan gambar.
      final updateMap = <String, dynamic>{'foto_url': url};
      if (fotoProfilUrl == null || fotoProfilUrl!.trim().isEmpty) {
        updateMap['foto_profil_url'] = url;
      }
      // select() agar update yang diblokir RLS (0 baris) tidak lolos diam-diam.
      final updated = await supabase
          .from('pemusik')
          .update(updateMap)
          .eq('id', widget.pemusikId)
          .select('id');
      if (updated.isEmpty) {
        throw Exception(
          tr(
            'Foto utama tidak tersimpan. Periksa izin akun untuk mengubah pemusik ini.',
            'The main photo was not saved. Check the account permissions to edit this musician.',
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        fotoUtamaUrl = url;
        // Sinkronisasi lokal agar UI konsisten.
        if (fotoProfilUrl == null || fotoProfilUrl!.trim().isEmpty) {
          fotoProfilUrl = url;
        }
      });
      _showMessage(
        tr(
          'Foto utama berhasil diperbarui.',
          'Main photo updated successfully.',
        ),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal upload foto utama: ${pesanGalatUmum(e)}',
            'Failed to upload main photo: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
          uploadMessage = null;
        });
      }
    }
  }

  Future<void> _hapusFotoUtama() async {
    final confirmed = await _confirmDialog(
      tr('Hapus Foto Utama', 'Delete Main Photo'),
      tr(
        'Apakah Anda yakin ingin menghapus foto utama ini?',
        'Are you sure you want to delete this main photo?',
      ),
    );
    if (!confirmed) return;

    try {
      // Bila foto_profil_url menunjuk ke URL yang sama, hapus juga.
      final updateMap = <String, dynamic>{'foto_url': null};
      if (fotoProfilUrl != null && fotoProfilUrl == fotoUtamaUrl) {
        updateMap['foto_profil_url'] = null;
      }
      final updated = await supabase
          .from('pemusik')
          .update(updateMap)
          .eq('id', widget.pemusikId)
          .select('id');
      if (updated.isEmpty) {
        throw Exception(
          tr(
            'Foto tidak dapat dihapus. Periksa izin akun.',
            'The photo could not be removed. Check account permissions.',
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        if (fotoProfilUrl == fotoUtamaUrl) fotoProfilUrl = null;
        fotoUtamaUrl = null;
      });
      _showMessage(
        tr('Foto utama berhasil dihapus.', 'Main photo deleted successfully.'),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal menghapus foto utama: ${pesanGalatUmum(e)}',
            'Failed to delete main photo: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    }
  }

  Future<void> _pilihFotoProfil() async {
    try {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        isUploading = true;
        uploadMessage = tr(
          'Mengunggah foto profil...',
          'Uploading profile photo...',
        );
      });
      final url = await _uploadBinary(bytes, 'profil');
      // Sinkronisasi: foto profil juga mengisi foto_url bila kosong.
      final updateMap = <String, dynamic>{'foto_profil_url': url};
      if (fotoUtamaUrl == null || fotoUtamaUrl!.trim().isEmpty) {
        updateMap['foto_url'] = url;
      }
      final updated = await supabase
          .from('pemusik')
          .update(updateMap)
          .eq('id', widget.pemusikId)
          .select('id');
      if (updated.isEmpty) {
        throw Exception(
          tr(
            'Foto profil tidak tersimpan. Periksa izin akun.',
            'The profile photo was not saved. Check account permissions.',
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        fotoProfilUrl = url;
        if (fotoUtamaUrl == null || fotoUtamaUrl!.trim().isEmpty) {
          fotoUtamaUrl = url;
        }
      });
      _showMessage(
        tr('Foto profil berhasil diperbarui.', 'Profile photo updated.'),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal mengunggah foto profil: ${pesanGalatUmum(e)}',
            'Failed to upload profile photo: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
          uploadMessage = null;
        });
      }
    }
  }

  Future<void> _hapusFotoProfil() async {
    final confirmed = await _confirmDialog(
      tr('Hapus Foto Profil', 'Delete Profile Photo'),
      tr(
        'Hapus foto profil Pemusik ini?',
        'Delete this musician profile photo?',
      ),
    );
    if (!confirmed) return;
    try {
      final updateMap = <String, dynamic>{'foto_profil_url': null};
      if (fotoUtamaUrl != null && fotoUtamaUrl == fotoProfilUrl) {
        updateMap['foto_url'] = null;
      }
      final updated = await supabase
          .from('pemusik')
          .update(updateMap)
          .eq('id', widget.pemusikId)
          .select('id');
      if (updated.isEmpty) {
        throw Exception(
          tr(
            'Foto profil tidak dapat dihapus. Periksa izin akun.',
            'The profile photo could not be removed. Check account permissions.',
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        if (fotoUtamaUrl == fotoProfilUrl) fotoUtamaUrl = null;
        fotoProfilUrl = null;
      });
      _showMessage(
        tr('Foto profil berhasil dihapus.', 'Profile photo removed.'),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal menghapus foto profil: ${pesanGalatUmum(e)}',
            'Failed to remove profile photo: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    }
  }

  // ============================================================
  // FOTO ALAT MUSIK
  // ============================================================

  Future<void> _tambahFotoAlatMusik() async {
    try {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (!mounted) return;

      final alatData = await _dialogInputAlatMusik();
      if (alatData == null || !mounted) return;

      setState(() {
        isUploading = true;
        uploadMessage = tr(
          'Mengupload foto alat musik...',
          'Uploading instrument photo...',
        );
      });

      final url = await _uploadBinary(bytes, 'alat_musik');
      final newUrutan = fotoAlatMusikList.length + 1;

      final inserted = await supabase
          .from('pemusik_foto')
          .insert({
            'pemusik_id': widget.pemusikId,
            'jenis_foto': 'alat_musik',
            'keterangan': alatData['keterangan']?.isNotEmpty == true
                ? '${alatData['nama']} | ${alatData['keterangan']}'
                : alatData['nama'],
            'foto_url': url,
            'urutan': newUrutan,
          })
          .select()
          .single();

      if (!mounted) return;
      setState(() {
        fotoAlatMusikList.add(Map<String, dynamic>.from(inserted));
      });
      _showMessage(
        tr(
          'Foto alat musik berhasil ditambahkan.',
          'Instrument photo added successfully.',
        ),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal upload foto alat musik: ${pesanGalatUmum(e)}',
            'Failed to upload instrument photo: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
          uploadMessage = null;
        });
      }
    }
  }

  Future<Map<String, String>?> _dialogInputAlatMusik() async {
    final namaController = TextEditingController();
    final ketController = TextEditingController();

    final instrumenPilihan = [
      'Gitar',
      'Tehyan',
      'Kongahyan',
      'Sukong',
      'Gambang',
      'Kromong',
      'Gendang',
      'Terompet',
      'Kecrek',
      'Gong',
      'Keyboard',
      'Vokal',
    ];

    return showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) {
        return PemilikController(
          controllers: [namaController, ketController],
          child: StatefulBuilder(
            builder: (dialogCtx, setDialogState) {
              return AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: Text(
                  tr('Detail Alat Musik', 'Instrument Details'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          'Nama Instrumen / Alat Musik:',
                          'Instrument / Musical Instrument Name:',
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: namaController,
                        decoration: InputDecoration(
                          hintText: tr(
                            'Contoh: Tehyan, Gambang, Gitar',
                            'Example: Tehyan, Gambang, Guitar',
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('Pilih Cepat:', 'Quick Pick:'),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: instrumenPilihan.map((item) {
                          return ActionChip(
                            label: Text(
                              item,
                              style: const TextStyle(fontSize: 11),
                            ),
                            onPressed: () {
                              setDialogState(() {
                                namaController.text = item;
                              });
                            },
                            backgroundColor: Colors.orange.shade50,
                            side: BorderSide(color: Colors.orange.shade200),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        tr('Keterangan (Opsional):', 'Notes (Optional):'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: ketController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: tr(
                            'Contoh: Tehyan kayu jati buatan tahun 2018',
                            'Example: Teak wood Tehyan made in 2018',
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, null),
                    child: Text(tr('Batal', 'Cancel')),
                  ),
                  TombolGradien(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    onPressed: () {
                      final nama = namaController.text.trim();
                      if (nama.isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'Nama alat musik wajib diisi.',
                                'Instrument name is required.',
                              ),
                            ),
                          ),
                        );
                        return;
                      }
                      Navigator.pop(ctx, {
                        'nama': nama,
                        'keterangan': ketController.text.trim(),
                      });
                    },
                    child: Text(tr('Simpan', 'Save')),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _hapusFotoAlatMusik(Map<String, dynamic> item) async {
    final confirmed = await _confirmDialog(
      tr('Hapus Foto Alat Musik', 'Delete Instrument Photo'),
      tr(
        'Hapus foto ${item['keterangan']?.toString().split(' | ').first ?? 'alat musik'} ini?',
        'Delete the photo of ${item['keterangan']?.toString().split(' | ').first ?? 'this instrument'}?',
      ),
    );
    if (!confirmed) return;

    try {
      await supabase.from('pemusik_foto').delete().eq('id', item['id']);

      if (!mounted) return;
      setState(() {
        fotoAlatMusikList.removeWhere((e) => e['id'] == item['id']);
      });
      _showMessage(
        tr(
          'Foto alat musik berhasil dihapus.',
          'Instrument photo deleted successfully.',
        ),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal menghapus foto alat musik: ${pesanGalatUmum(e)}',
            'Failed to delete instrument photo: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    }
  }

  // ============================================================
  // FOTO PENAMPILAN
  // ============================================================

  Future<void> _tambahFotoPenampilan() async {
    try {
      final files = await picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (files.isEmpty || !mounted) return;

      setState(() {
        isUploading = true;
        uploadMessage = tr(
          'Mengupload ${files.length} foto penampilan...',
          'Uploading ${files.length} performance photos...',
        );
      });

      // Setiap foto langsung tampil begitu tersimpan, jadi bila unggahan
      // berikutnya gagal, foto yang sudah masuk tetap terlihat.
      for (final file in files) {
        final bytes = await file.readAsBytes();
        final url = await _uploadBinary(bytes, 'penampilan');

        final inserted = await supabase
            .from('pemusik_foto')
            .insert({
              'pemusik_id': widget.pemusikId,
              'jenis_foto': 'penampilan',
              'foto_url': url,
              'keterangan': 'Foto Penampilan / Panggung',
              'urutan': fotoPenampilanList.length + 1,
            })
            .select()
            .single();

        fotoPenampilanList.add(Map<String, dynamic>.from(inserted));
        if (mounted) setState(() {});
      }

      if (!mounted) return;
      _showMessage(
        tr(
          '${files.length} foto penampilan berhasil ditambahkan.',
          '${files.length} performance photos added successfully.',
        ),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal upload foto penampilan: ${pesanGalatUmum(e)}',
            'Failed to upload performance photos: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
          uploadMessage = null;
        });
      }
    }
  }

  Future<void> _hapusFotoPenampilan(Map<String, dynamic> item) async {
    final confirmed = await _confirmDialog(
      tr('Hapus Foto Penampilan', 'Delete Performance Photo'),
      tr('Hapus foto penampilan ini?', 'Delete this performance photo?'),
    );
    if (!confirmed) return;

    try {
      await supabase.from('pemusik_foto').delete().eq('id', item['id']);

      if (!mounted) return;
      setState(() {
        fotoPenampilanList.removeWhere((e) => e['id'] == item['id']);
      });
      _showMessage(
        tr(
          'Foto penampilan berhasil dihapus.',
          'Performance photo deleted successfully.',
        ),
      );
    } catch (e) {
      if (mounted) {
        _showMessage(
          tr(
            'Gagal menghapus foto penampilan: ${pesanGalatUmum(e)}',
            'Failed to delete performance photo: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    }
  }

  // ============================================================
  // DIALOGS & NOTIFICATION
  // ============================================================

  Future<bool> _confirmDialog(String title, String content) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showMessage(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          tr('Kelola Foto Pemusik', 'Manage Musician Photos'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
                  children: [
                    Text(
                      widget.namaPemusik,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1C1917),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr(
                        'Kelola Foto Profil Pemusik, foto utama, galeri instrumen, dan foto penampilan.',
                        'Manage the musician profile photo, main photo, instrument gallery and performance photos.',
                      ),
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Profil untuk avatar, dan foto utama/cover untuk katalog.
                    _buildSectionCard(
                      title: tr('Foto Profil Pemusik', 'Musician Profile Photo'),
                      subtitle: tr(
                        'Dipakai sebagai avatar profil. Jika kosong, katalog memakai foto utama.',
                        'Used as the profile avatar. The catalogue falls back to the main photo when empty.',
                      ),
                      child: _buildFotoTunggalContent(
                        url: fotoProfilUrl,
                        onPilih: _pilihFotoProfil,
                        onHapus: _hapusFotoProfil,
                        labelPilih: tr('Pilih Foto Profil', 'Choose Profile Photo'),
                        labelGanti: tr('Ganti Foto Profil', 'Change Profile Photo'),
                      ),
                    ),

                    const SizedBox(height: 20),

                    _buildSectionCard(
                      title: tr('Foto Utama & Galeri', 'Main Photo & Gallery'),
                      subtitle: tr(
                        'Foto utama tampil di kartu dan header. Tambahkan foto instrumen dan penampilan ke galeri.',
                        'The main photo appears on catalogue cards and headers. Add instrument and performance photos to the gallery.',
                      ),
                      child: _buildFotoTunggalContent(
                        url: fotoUtamaUrl,
                        onPilih: _pilihFotoUtama,
                        onHapus: _hapusFotoUtama,
                        labelPilih: tr('Pilih Foto Utama', 'Choose Main Photo'),
                        labelGanti: tr('Ganti Foto Utama', 'Change Main Photo'),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // 2. FOTO ALAT MUSIK
                    _buildSectionCard(
                      title: tr(
                        'Foto Alat Musik / Instrumen',
                        'Musical Instrument Photos',
                      ),
                      subtitle: tr(
                        'Foto instrumen yang dimainkan (misal: Tehyan, Gambang, Gitar).',
                        'Photos of the instruments played (e.g. Tehyan, Gambang, Guitar).',
                      ),
                      action: OutlinedButton.icon(
                        onPressed: isUploading ? null : _tambahFotoAlatMusik,
                        icon: const Icon(Icons.add_photo_alternate, size: 16),
                        label: Text(
                          tr('Tambah Foto Alat', 'Add Instrument Photo'),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: orangeDark,
                          side: const BorderSide(color: orangeDark),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      child: _buildFotoAlatMusikContent(),
                    ),

                    const SizedBox(height: 20),

                    // 3. FOTO PENAMPILAN
                    _buildSectionCard(
                      title: tr(
                        'Foto Penampilan / Aksi Panggung',
                        'Performance / Stage Photos',
                      ),
                      subtitle: tr(
                        'Galeri pertunjukan langsung atau panggung untuk memperkuat portofolio.',
                        'Gallery of live or stage performances to strengthen the portfolio.',
                      ),
                      action: OutlinedButton.icon(
                        onPressed: isUploading ? null : _tambahFotoPenampilan,
                        icon: const Icon(Icons.add_photo_alternate, size: 16),
                        label: Text(
                          tr('Tambah Foto Penampilan', 'Add Performance Photo'),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: orangeDark,
                          side: const BorderSide(color: orangeDark),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      child: _buildFotoPenampilanContent(),
                    ),
                  ],
                ),

                if (isUploading)
                  Container(
                    color: Colors.black45,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 18,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: orange,
                                strokeWidth: 3,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Flexible(
                              child: Text(
                                uploadMessage ??
                                    tr('Mengupload...', 'Uploading...'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required String subtitle,
    Widget? action,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE8E2D9), width: 1),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1C1917),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          if (action != null) ...[const SizedBox(height: 12), action],
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _fotoRusak() {
    return ColoredBox(
      color: Colors.grey.shade200,
      child: const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
    );
  }

  Widget _buildFotoTunggalContent({
    required String? url,
    required VoidCallback onPilih,
    required VoidCallback onHapus,
    required String labelPilih,
    required String labelGanti,
  }) {
    if (url != null && url.isNotEmpty) {
      return Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 110,
              height: 110,
              child: GambarJaringan(
                url,
                lebarTampil: 110,
                tinggiTampil: 110,
                saatGagal: _fotoRusak(),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OutlinedButton.icon(
                  onPressed: isUploading ? null : onPilih,
                  icon: const Icon(Icons.edit, size: 16),
                  label: Text(labelGanti),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: orangeDark,
                    side: const BorderSide(color: orangeDark),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: isUploading ? null : onHapus,
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: Text(tr('Hapus', 'Delete')),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return OutlinedButton.icon(
      onPressed: isUploading ? null : onPilih,
      icon: const Icon(Icons.add_a_photo_outlined),
      label: Text(labelPilih),
      style: OutlinedButton.styleFrom(
        foregroundColor: orangeDark,
        side: const BorderSide(color: orangeDark),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _buildFotoAlatMusikContent() {
    if (fotoAlatMusikList.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Text(
          tr(
            'Belum ada foto alat musik yang ditambahkan.',
            'No instrument photos have been added yet.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey, fontSize: 13),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.85,
      ),
      itemCount: fotoAlatMusikList.length,
      itemBuilder: (context, index) {
        final item = fotoAlatMusikList[index];
        final url = item['foto_url']?.toString() ?? '';
        final namaAlat =
            item['keterangan']?.toString().split(' | ').first ??
            tr('Alat Musik', 'Musical Instrument');
        final keterangan =
            item['keterangan']?.toString().contains(' | ') == true
            ? item['keterangan']!.toString().split(' | ').skip(1).join(' | ')
            : '';

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade200),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GambarJaringan(url, saatGagal: _fotoRusak()),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Material(
                        color: Colors.black54,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => _hapusFotoAlatMusik(item),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.delete,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      namaAlat,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    if (keterangan.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        keterangan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFotoPenampilanContent() {
    if (fotoPenampilanList.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Text(
          tr(
            'Belum ada foto penampilan panggung yang ditambahkan.',
            'No stage performance photos have been added yet.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey, fontSize: 13),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1,
      ),
      itemCount: fotoPenampilanList.length,
      itemBuilder: (context, index) {
        final item = fotoPenampilanList[index];
        final url = item['foto_url']?.toString() ?? '';

        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: GambarJaringan(url, saatGagal: _fotoRusak()),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _hapusFotoPenampilan(item),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.delete, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
