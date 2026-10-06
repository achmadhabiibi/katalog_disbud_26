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

  Future<void> _load() async {
    if (mounted) setState(() => loading = true);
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
      _message('Gagal memuat tarian: $e', error: true);
    }
  }

  Future<List<Uint8List>> _pickPhotos({int max = 10}) async {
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
        controllers: [nama, deskripsi, namaEn, deskripsiEn, youtube],
        child: StatefulBuilder(
          builder: (context, setDialogState) {
            final existingPhotos = existing == null
                ? <Map<String, dynamic>>[]
                : (photosByKarya[existing['id'].toString()] ?? []);
            final total = existingPhotos.length + newPhotos.length;

            return AlertDialog(
              title: Text(existing == null ? 'Tambah Tarian' : 'Edit Tarian'),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: nama,
                        decoration: const InputDecoration(
                          labelText: 'Nama Tarian',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: deskripsi,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Deskripsi Tarian',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: namaEn,
                        decoration: const InputDecoration(
                          labelText: 'Dance Name (English)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: deskripsiEn,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Description (English)',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: youtube,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Tautan Video YouTube (opsional)',
                          hintText: 'https://youtu.be/xxxxxxx',
                          prefixIcon: Icon(
                            Icons.video_library_outlined,
                            color: orange,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: hargaLabel,
                        decoration: const InputDecoration(
                          labelText: 'Harga (teks tampilan)',
                          hintText: HargaBawaan.label,
                          helperText:
                              'Teks harga di kartu & detail bila belum ada harga paket. Bisa diubah bebas.',
                          helperMaxLines: 2,
                          prefixIcon: Icon(
                            Icons.payments_outlined,
                            color: orange,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        value: unggulan,
                        onChanged: (value) =>
                            setDialogState(() => unggulan = value),
                        activeThumbColor: orange,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Tarian Unggulan'),
                        subtitle: const Text(
                          'Tampil sebagai tarian unggulan di halaman sanggar.',
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Foto Tarian',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Maksimal 10 foto per tarian. Foto diperkecil otomatis saat dipilih.',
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
                          total >= 10 ? 'Maksimal 10 Foto' : 'Tambah Foto',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Batal'),
                ),
                TombolGradien(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: const Text('Simpan'),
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
      _message('Nama tarian wajib diisi.', error: true);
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

      await _load();
      _message('Tarian berhasil disimpan.');
    } catch (e) {
      _message('Gagal menyimpan tarian: $e', error: true);
    }
  }

  Future<void> _deletePhoto(Map<String, dynamic> photo) async {
    try {
      await supabase.from('sanggar_karya_foto').delete().eq('id', photo['id']);
      await _load();
    } catch (e) {
      _message('Gagal menghapus foto: $e', error: true);
    }
  }

  Future<void> _hapus(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus tarian?'),
        content: Text(item['nama_karya']?.toString() ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await supabase.from('sanggar_karya').delete().eq('id', item['id']);
      await _load();
    } catch (e) {
      _message('Gagal menghapus tarian: $e', error: true);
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
          'Tarian — ${widget.namaSanggar}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButton: TombolGradien.ikon(
        onPressed: () => _bukaForm(),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        icon: const Icon(Icons.add_rounded, size: 22),
        label: const Text('Tambah Tarian', style: TextStyle(fontSize: 15)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : karyaList.isEmpty
          ? const Center(child: Text('Belum ada tarian.'))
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
                                  : const Center(
                                      child: Text(
                                        'Foto',
                                        style: TextStyle(fontSize: 11),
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
                                  const Text(
                                    'Tarian Unggulan',
                                    style: TextStyle(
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
                                      ? 'Belum ada deskripsi.'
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
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          Text(
                            '${photos.length} foto',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => _bukaForm(existing: item),
                            child: const Text(
                              'Kelola Foto',
                              style: TextStyle(color: orange),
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
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Hapus',
                  style: TextStyle(color: Colors.white, fontSize: 8),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
