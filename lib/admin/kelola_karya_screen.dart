import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:katalog_disbud/utils/image_compress_helper.dart';
import 'package:katalog_disbud/utils/youtube_link.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/pemilik_controller.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class KelolaKaryaScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  const KelolaKaryaScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
  });

  @override
  State<KelolaKaryaScreen> createState() => _KelolaKaryaScreenState();
}

class _KelolaKaryaScreenState extends State<KelolaKaryaScreen> {
  static const orange = Color(0xFFFF6F00);
  static const background = Color(0xFFF7F7F7);

  final supabase = Supabase.instance.client;
  final picker = ImagePicker();

  bool loading = true;
  List<Map<String, dynamic>> karyaList = [];
  Map<String, List<Map<String, dynamic>>> photosByKarya = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [diam]: muat ulang tanpa spinner (setelah simpan / hapus), jadi
  /// tarian & foto barunya langsung menggantikan daftar lama.
  Future<void> _load({bool diam = false}) async {
    if (mounted && !diam) setState(() => loading = true);
    try {
      final karya = await supabase
          .from('sanggar_karya')
          .select()
          .eq('sanggar_id', widget.sanggarId)
          .order('urutan');

      final ids = List<Map<String, dynamic>>.from(
        karya,
      ).map((e) => e['id'].toString()).toList();

      final grouped = <String, List<Map<String, dynamic>>>{};
      if (ids.isNotEmpty) {
        final photos = await supabase
            .from('sanggar_karya_foto')
            .select('id, sanggar_karya_id, foto_url, urutan')
            .inFilter('sanggar_karya_id', ids)
            .order('urutan');

        for (final row in List<Map<String, dynamic>>.from(photos)) {
          final id = row['sanggar_karya_id'].toString();
          grouped.putIfAbsent(id, () => []).add(row);
        }
      }

      if (!mounted) return;
      setState(() {
        karyaList = List<Map<String, dynamic>>.from(karya);
        photosByKarya = grouped;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      _message(
        tr(
          'Gagal memuat tarian: ${pesanGalatUmum(e)}',
          'Failed to load dances: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<List<Uint8List>> _pickPhotos({int max = 10}) async {
    try {
      final files = await picker.pickMultiImage(
        imageQuality: 78,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (files.isEmpty) return [];

      final bytes = <Uint8List>[];
      for (final file in files.take(max)) {
        bytes.add(await file.readAsBytes());
      }
      return bytes;
    } catch (e) {
      // Mis. izin galeri ditolak: beri tahu, bukan gagal diam-diam.
      debugPrint('[KelolaKarya] Gagal memilih foto: $e');
      _message(
        tr(
          'Foto tidak dapat dibuka. Periksa izin galeri lalu coba lagi.',
          'Photos could not be opened. Check gallery permission and try again.',
        ),
        error: true,
      );
      return [];
    }
  }

  Future<String> _upload(Uint8List bytes, String karyaId) async {
    // Kompresi ke max 1080px, quality 80%, memastikan < 1MB untuk mencegah HTTP 413
    final compressedBytes = await ImageCompressHelper.compressImage(bytes);

    final path =
        'sanggar/${widget.sanggarId}/tarian/$karyaId/${DateTime.now().microsecondsSinceEpoch}.jpg';

    await supabase.storage
        .from('galeri_sanggar')
        .uploadBinary(
          path,
          compressedBytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );

    return supabase.storage.from('galeri_sanggar').getPublicUrl(path);
  }

  Future<void> _bukaForm({Map<String, dynamic>? existing}) async {
    final nama = TextEditingController(
      text: existing?['nama_karya']?.toString() ?? '',
    );
    final deskripsi = TextEditingController(
      text: existing?['deskripsi']?.toString() ?? '',
    );
    final namaEn = TextEditingController(
      text: existing?['nama_karya_en']?.toString() ?? '',
    );
    final deskripsiEn = TextEditingController(
      text: existing?['deskripsi_en']?.toString() ?? '',
    );
    final youtube = TextEditingController(
      text: existing?['youtube_url']?.toString() ?? '',
    );
    // Kosong (tarian baru / belum diisi) -> diisi awal harga bawaan.
    final hargaLabelAwal = existing?['harga_label']?.toString().trim() ?? '';
    final hargaLabel = TextEditingController(
      text: hargaLabelAwal.isEmpty ? HargaBawaan.label : hargaLabelAwal,
    );
    bool unggulan = existing?['is_unggulan'] == true;
    List<Uint8List> newPhotos = [];

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => PemilikController(
        controllers: [
          nama,
          deskripsi,
          namaEn,
          deskripsiEn,
          youtube,
          hargaLabel,
        ],
        child: StatefulBuilder(
          builder: (context, setDialogState) {
            final existingPhotos = existing == null
                ? <Map<String, dynamic>>[]
                : (photosByKarya[existing['id'].toString()] ?? []);
            final total = existingPhotos.length + newPhotos.length;

            return AlertDialog(
              title: Text(
                existing == null
                    ? tr('Tambah Tarian', 'Add Dance')
                    : tr('Edit Tarian', 'Edit Dance'),
              ),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: nama,
                        decoration: InputDecoration(
                          labelText: tr('Nama Tarian', 'Dance Name'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: deskripsi,
                        maxLines: 5,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Deskripsi Tarian',
                            'Dance Description',
                          ),
                          alignLabelWithHint: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: namaEn,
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
                        controller: deskripsiEn,
                        maxLines: 5,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Deskripsi (Bahasa Inggris)',
                            'Description (English)',
                          ),
                          alignLabelWithHint: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: youtube,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Tautan Video YouTube (opsional)',
                            'YouTube Video Link (optional)',
                          ),
                          hintText: 'https://youtu.be/xxxxxxx',
                          prefixIcon: const Icon(
                            Icons.video_library_outlined,
                            color: orange,
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: hargaLabel,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Harga (teks tampilan)',
                            'Price (display text)',
                          ),
                          hintText: HargaBawaan.label,
                          helperText: tr(
                            'Teks harga di kartu & detail bila belum ada harga paket. Bisa diubah bebas.',
                            'Price text on cards & details when there is no package price yet. Can be changed freely.',
                          ),
                          helperMaxLines: 2,
                          prefixIcon: const Icon(
                            Icons.payments_outlined,
                            color: orange,
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        value: unggulan,
                        onChanged: (value) =>
                            setDialogState(() => unggulan = value),
                        activeThumbColor: orange,
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('Tarian Unggulan', 'Featured Dance')),
                        subtitle: Text(
                          tr(
                            'Tampil sebagai tarian unggulan di halaman sanggar.',
                            'Shown as a featured dance on the studio page.',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr('Foto Tarian', 'Dance Photos'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr(
                          'Maksimal 10 foto per tarian. Foto diperkecil otomatis saat dipilih.',
                          'Maximum 10 photos per dance. Photos are resized automatically when selected.',
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (existingPhotos.isNotEmpty)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: existingPhotos
                              .map(
                                (photo) => _dialogPhoto(
                                  photo['foto_url']?.toString(),
                                  onDelete: () async {
                                    await _deletePhoto(photo);
                                    if (!context.mounted) return;
                                    setDialogState(() {});
                                  },
                                ),
                              )
                              .toList(),
                        ),
                      if (newPhotos.isNotEmpty) ...[
                        if (existingPhotos.isNotEmpty)
                          const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: newPhotos
                              .map(
                                (bytes) => ClipRRect(
                                  borderRadius: BorderRadius.circular(5),
                                  child: Image.memory(
                                    bytes,
                                    width: 72,
                                    height: 72,
                                    cacheWidth:
                                        (72 *
                                                MediaQuery.devicePixelRatioOf(
                                                  context,
                                                ))
                                            .ceil(),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: total >= 10
                            ? null
                            : () async {
                                final selected = await _pickPhotos(
                                  max: 10 - total,
                                );
                                if (selected.isEmpty || !context.mounted) {
                                  return;
                                }
                                setDialogState(
                                  () => newPhotos.addAll(selected),
                                );
                              },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: orange,
                          side: const BorderSide(color: orange),
                          minimumSize: const Size.fromHeight(44),
                          shape: const RoundedRectangleBorder(),
                        ),
                        child: Text(
                          total >= 10
                              ? tr('Maksimal 10 Foto', 'Maximum 10 Photos')
                              : tr('Tambah Foto', 'Add Photo'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(tr('Batal', 'Cancel')),
                ),
                TombolGradien(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(tr('Simpan', 'Save')),
                ),
              ],
            );
          },
        ),
      ),
    );

    // Ambil nilai sekarang: controller di-dispose saat dialog selesai
    // animasi tutup (lihat PemilikController).
    final namaValue = nama.text.trim();
    final deskripsiValue = deskripsi.text.trim();
    final hargaLabelValue = hargaLabel.text.trim();
    final namaEnValue = namaEn.text.trim();
    final deskripsiEnValue = deskripsiEn.text.trim();
    final youtubeText = youtube.text;
    if (saved != true) return;
    if (!mounted) return;

    if (namaValue.isEmpty) {
      _message(
        tr('Nama tarian wajib diisi.', 'Dance name is required.'),
        error: true,
      );
      return;
    }

    final String? youtubeValue;
    try {
      youtubeValue = normalizeYoutubeUrl(youtubeText);
    } on FormatException catch (e) {
      _message(e.message, error: true);
      return;
    }

    try {
      String karyaId;
      if (existing == null) {
        final row = await supabase
            .from('sanggar_karya')
            .insert({
              'sanggar_id': widget.sanggarId,
              'nama_karya': namaValue,
              'nama_karya_en': namaEnValue,
              'deskripsi': deskripsiValue,
              'deskripsi_en': deskripsiEnValue,
              'urutan': karyaList.length + 1,
              'is_unggulan': unggulan,
              'youtube_url': youtubeValue,
              'harga_label': hargaLabelValue.isEmpty ? null : hargaLabelValue,
            })
            .select('id')
            .single();
        karyaId = row['id'].toString();
      } else {
        karyaId = existing['id'].toString();
        await supabase
            .from('sanggar_karya')
            .update({
              'nama_karya': namaValue,
              'nama_karya_en': namaEnValue,
              'deskripsi': deskripsiValue,
              'deskripsi_en': deskripsiEnValue,
              'is_unggulan': unggulan,
              'youtube_url': youtubeValue,
              'harga_label': hargaLabelValue.isEmpty ? null : hargaLabelValue,
            })
            .eq('id', karyaId);
      }

      final current = photosByKarya[karyaId] ?? [];
      for (var i = 0; i < newPhotos.length; i++) {
        final url = await _upload(newPhotos[i], karyaId);
        await supabase.from('sanggar_karya_foto').insert({
          'sanggar_karya_id': karyaId,
          'foto_url': url,
          'urutan': current.length + i + 1,
        });
      }

      final after = await supabase
          .from('sanggar_karya_foto')
          .select('foto_url, urutan')
          .eq('sanggar_karya_id', karyaId)
          .order('urutan');

      if (after.isNotEmpty) {
        await supabase
            .from('sanggar_karya')
            .update({'foto_url': after.first['foto_url']})
            .eq('id', karyaId);
      }

      await _load(diam: true);
      _message(tr('Tarian berhasil disimpan.', 'Dance saved successfully.'));
    } catch (e) {
      _message(
        tr(
          'Gagal menyimpan tarian: ${pesanGalatUmum(e)}',
          'Failed to save dance: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<void> _deletePhoto(Map<String, dynamic> photo) async {
    try {
      await supabase.from('sanggar_karya_foto').delete().eq('id', photo['id']);
      await _load(diam: true);
    } catch (e) {
      _message(
        tr(
          'Gagal menghapus foto: ${pesanGalatUmum(e)}',
          'Failed to delete photo: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<void> _hapus(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Hapus tarian?', 'Delete dance?')),
        content: Text(item['nama_karya']?.toString() ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tr('Hapus', 'Delete'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await supabase.from('sanggar_karya').delete().eq('id', item['id']);
      await _load(diam: true);
    } catch (e) {
      _message(
        tr(
          'Gagal menghapus tarian: ${pesanGalatUmum(e)}',
          'Failed to delete dance: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red.shade700 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          tr(
            'Tarian — ${widget.namaSanggar}',
            'Dances — ${widget.namaSanggar}',
          ),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButton: TombolGradien.ikon(
        onPressed: () => _bukaForm(),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        icon: const Icon(Icons.add_rounded, size: 22),
        label: Text(
          tr('Tambah Tarian', 'Add Dance'),
          style: const TextStyle(fontSize: 15),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : karyaList.isEmpty
          ? Center(child: Text(tr('Belum ada tarian.', 'No dances yet.')))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              itemCount: karyaList.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = karyaList[index];
                final photos = photosByKarya[item['id'].toString()] ?? [];
                final cover = photos.isNotEmpty
                    ? photos.first['foto_url']?.toString()
                    : item['foto_url']?.toString();

                return Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: Container(
                              width: 82,
                              height: 82,
                              color: const Color(0xFFF0F0F0),
                              child: cover != null && cover.isNotEmpty
                                  ? GambarJaringan(
                                      cover,
                                      latar: const Color(0xFFF0F0F0),
                                    )
                                  : Center(
                                      child: Text(
                                        tr('Foto', 'Photo'),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item['nama_karya']?.toString() ?? '-',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (item['is_unggulan'] == true) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    tr('Tarian Unggulan', 'Featured Dance'),
                                    style: const TextStyle(
                                      color: orange,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Text(
                                  (item['deskripsi']?.toString() ?? '')
                                          .trim()
                                          .isEmpty
                                      ? tr(
                                          'Belum ada deskripsi.',
                                          'No description yet.',
                                        )
                                      : item['deskripsi'].toString(),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.grey.shade600,
                                    height: 1.35,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') _bukaForm(existing: item);
                              if (value == 'delete') _hapus(item);
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text(tr('Ubah', 'Edit')),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(tr('Hapus', 'Delete')),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          Text(
                            tr(
                              '${photos.length} foto',
                              '${photos.length} photos',
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => _bukaForm(existing: item),
                            child: Text(
                              tr('Kelola Foto', 'Manage Photos'),
                              style: const TextStyle(color: orange),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _dialogPhoto(String? url, {required VoidCallback onDelete}) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Container(
            width: 72,
            height: 72,
            color: const Color(0xFFF0F0F0),
            child: url != null && url.isNotEmpty
                ? GambarJaringan(url, latar: const Color(0xFFF0F0F0))
                : const SizedBox.shrink(),
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: Material(
            color: Colors.black54,
            child: InkWell(
              onTap: onDelete,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  tr('Hapus', 'Delete'),
                  style: const TextStyle(color: Colors.white, fontSize: 8),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
