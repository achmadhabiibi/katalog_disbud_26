import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:katalog_disbud/utils/image_compress_helper.dart';
import '../services/auth_service.dart' show masalahKoneksi;
import '../widgets/gambar_jaringan.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminUploadGambarSanggarScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  const AdminUploadGambarSanggarScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
  });

  @override
  State<AdminUploadGambarSanggarScreen> createState() =>
      _AdminUploadGambarSanggarScreenState();
}

class _AdminUploadGambarSanggarScreenState
    extends State<AdminUploadGambarSanggarScreen> {
  static const orange = Color(0xFFFF6F00);
  static const background = Color(0xFFF7F7F7);
  static const bucketName = 'galeri_sanggar';
  static const maxPhotos = 10;

  final supabase = Supabase.instance.client;
  final picker = ImagePicker();

  // Foto tunggal per kolom tabel sanggar: logo_url, foto_url (utama),
  // foto_ketua_url, foto_grup_url.
  static const _kolomLogo = 'logo_url';
  static const _kolomUtama = 'foto_url';
  static const _kolomKetua = 'foto_ketua_url';
  static const _kolomGrup = 'foto_grup_url';

  final Map<String, String?> fotoTunggal = {};

  // Foto yang sedang diunggah (pratinjau + indikator). Tidak ada antrean
  // "Simpan": setiap foto langsung diunggah, dicatat di database, lalu
  // pindah ke daftar tersimpan dan tampil di galeri publik.
  final Map<String, Uint8List> tunggalDiunggah = {};
  final List<Uint8List> berandaBytes = [];
  final Map<String, List<Uint8List>> pendingTarianPhotos = {};

  List<Map<String, dynamic>> beranda = [];
  List<Map<String, dynamic>> tarian = [];
  final Map<String, List<Map<String, dynamic>>> fotoTarian = {};

  bool loading = true;
  bool uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final sanggar = await supabase
          .from('sanggar')
          .select('$_kolomLogo, $_kolomUtama, $_kolomKetua, $_kolomGrup')
          .eq('id', widget.sanggarId)
          .single();

      final berandaRows = await supabase
          .from('sanggar_foto')
          .select('id, foto_url, keterangan, urutan')
          .eq('sanggar_id', widget.sanggarId)
          .eq('jenis_foto', 'beranda')
          .order('urutan');

      final karyaRows = await supabase
          .from('sanggar_karya')
          .select('id, nama_karya, is_unggulan, urutan, foto_url')
          .eq('sanggar_id', widget.sanggarId)
          .order('urutan');

      final karyaList = List<Map<String, dynamic>>.from(karyaRows);
      final photoMap = <String, List<Map<String, dynamic>>>{};

      if (karyaList.isNotEmpty) {
        final ids = karyaList.map((e) => e['id'].toString()).toList();

        final photoRows = await supabase
            .from('sanggar_karya_foto')
            .select('id, sanggar_karya_id, foto_url, urutan')
            .inFilter('sanggar_karya_id', ids)
            .order('urutan');

        for (final row in List<Map<String, dynamic>>.from(photoRows)) {
          final karyaId = row['sanggar_karya_id'].toString();
          photoMap.putIfAbsent(karyaId, () => []).add(row);
        }
      }

      if (!mounted) return;

      setState(() {
        for (final kolom in [
          _kolomLogo,
          _kolomUtama,
          _kolomKetua,
          _kolomGrup,
        ]) {
          fotoTunggal[kolom] = _cleanUrl(sanggar[kolom]);
        }

        beranda = _deduplicateRows(
          List<Map<String, dynamic>>.from(berandaRows),
        );

        tarian = karyaList;

        fotoTarian
          ..clear()
          ..addAll(
            photoMap.map(
              (key, value) => MapEntry(key, _deduplicateRows(value)),
            ),
          );

        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      _message(
        tr(
          'Gagal memuat foto sanggar: ${pesanGalatUmum(e)}',
          'Failed to load studio photos: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  String? _cleanUrl(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  List<Map<String, dynamic>> _deduplicateRows(List<Map<String, dynamic>> rows) {
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];

    for (final row in rows) {
      final url = _cleanUrl(row['foto_url']);
      if (url == null) continue;
      if (!seen.add(url)) continue;

      result.add(row);
    }

    return result;
  }

  Future<Uint8List?> _pickSingle() async {
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1080,
      maxHeight: 1080,
    );

    return file?.readAsBytes();
  }

  /// Pilih beberapa foto, maksimal [tersedia]; kosong bila batal/gagal.
  Future<List<Uint8List>> _pickMulti(
    int tersedia, {
    required String penuh,
  }) async {
    if (tersedia <= 0) {
      _message(penuh);
      return const [];
    }

    try {
      final files = await picker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1080,
        maxHeight: 1080,
      );

      final bytes = <Uint8List>[];
      for (final file in files.take(tersedia)) {
        bytes.add(await file.readAsBytes());
      }

      if (files.length > tersedia) {
        _message(
          tr(
            'Hanya $tersedia foto yang ditambahkan karena batas 10 foto.',
            'Only $tersedia photos were added because of the 10-photo limit.',
          ),
        );
      }
      return bytes;
    } catch (e) {
      _message(
        tr(
          'Gagal memilih foto: ${pesanGalatUmum(e)}',
          'Failed to select photos: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
      return const [];
    }
  }

  Future<String> _uploadBytes(Uint8List bytes, String folder) async {
    // Kompresi ke max 1080px, quality 80%, memastikan < 1MB untuk mencegah HTTP 413
    final compressedBytes = await ImageCompressHelper.compressImage(bytes);

    final path =
        'sanggar/${widget.sanggarId}/$folder-${DateTime.now().microsecondsSinceEpoch}.jpg';

    try {
      // upsert tetap false: bucket galeri_sanggar tidak punya policy UPDATE.
      await supabase.storage
          .from(bucketName)
          .uploadBinary(
            path,
            compressedBytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );
    } on StorageException catch (e) {
      // Path ini unik per unggahan, jadi 409 berarti percobaan sebelumnya
      // (yang balasannya hilang lalu diulang storage_client) sudah masuk.
      if (e.statusCode != '409') rethrow;
    }

    return supabase.storage.from(bucketName).getPublicUrl(path);
  }

  Future<String> _uploadTarian(Uint8List bytes, String karyaId) =>
      _uploadBytes(bytes, 'tarian/$karyaId');

  void _galatUnggah(Object e) {
    _message(
      masalahKoneksi(e)
          ? tr(
              'Koneksi terputus saat mengunggah foto. Foto yang sudah '
                  'tampil tetap tersimpan; pilih lagi foto yang belum masuk.',
              'The connection dropped while uploading. Photos already shown '
                  'are saved; select the missing photos again.',
            )
          : tr(
              'Gagal mengunggah foto: ${pesanGalatUmum(e)}',
              'Failed to upload photo: ${pesanGalatUmum(e)}',
            ),
      error: true,
    );
  }

  // ------------------------------------------------------------
  // UNGGAH LANGSUNG
  // ------------------------------------------------------------

  /// Logo / foto utama / ketua / grup: pilih -> unggah -> kolom sanggar
  /// diperbarui -> tampil. Tanpa tombol Simpan.
  Future<void> _replaceSingle(String kolom, String folder) async {
    final Uint8List? bytes;
    try {
      bytes = await _pickSingle();
    } catch (e) {
      _message(
        tr(
          'Gagal memilih foto: ${pesanGalatUmum(e)}',
          'Failed to select photo: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
      return;
    }
    if (bytes == null || !mounted) return;

    setState(() {
      tunggalDiunggah[kolom] = bytes!;
      uploading = true;
    });

    try {
      final url = await _uploadBytes(bytes, folder);

      // select() agar update yang diblokir RLS (0 baris) tidak lolos diam-diam.
      final updated = await supabase
          .from('sanggar')
          .update({kolom: url})
          .eq('id', widget.sanggarId)
          .select(kolom);

      if (updated.isEmpty) {
        throw Exception(
          tr(
            'Data sanggar tidak berubah. Periksa izin akun untuk mengubah sanggar ini.',
            'The studio data did not change. Check the account permissions to edit this studio.',
          ),
        );
      }

      fotoTunggal[kolom] = _cleanUrl(updated.first[kolom]);
      _message(tr('Foto berhasil diperbarui.', 'Photo updated.'));
    } catch (e) {
      _galatUnggah(e);
    } finally {
      tunggalDiunggah.remove(kolom);
      if (mounted) setState(() => uploading = false);
    }
  }

  /// Galeri halaman utama: setiap foto yang dipilih langsung diunggah
  /// dan dicatat satu per satu, lalu langsung tampil di daftar.
  Future<void> _pickBeranda() async {
    final bytes = await _pickMulti(
      maxPhotos - beranda.length - berandaBytes.length,
      penuh: tr(
        'Foto halaman utama sudah mencapai maksimal 10 foto.',
        'Home page photos have reached the maximum of 10 photos.',
      ),
    );
    if (bytes.isEmpty || !mounted) return;

    setState(() {
      berandaBytes.addAll(bytes);
      uploading = true;
    });

    try {
      while (berandaBytes.isNotEmpty) {
        final url = await _uploadBytes(berandaBytes.first, 'beranda');

        final row = await supabase
            .from('sanggar_foto')
            .insert({
              'sanggar_id': widget.sanggarId,
              'jenis_foto': 'beranda',
              'foto_url': url,
              'keterangan': 'Foto Halaman Utama',
              'urutan': beranda.length + 1,
            })
            .select('id, foto_url, keterangan, urutan')
            .single();

        berandaBytes.removeAt(0);
        beranda.add(row);
        if (mounted) setState(() {});
      }
      _message(
        tr('Foto halaman utama ditambahkan.', 'Home page photos added.'),
      );
    } catch (e) {
      _galatUnggah(e);
    } finally {
      berandaBytes.clear();
      if (mounted) setState(() => uploading = false);
    }
  }

  /// Galeri tarian: sama dengan galeri halaman utama, lalu sampul tarian
  /// (sanggar_karya.foto_url) diselaraskan dengan foto pertamanya.
  Future<void> _pickTarian(String karyaId) async {
    final bytes = await _pickMulti(
      maxPhotos -
          (fotoTarian[karyaId]?.length ?? 0) -
          (pendingTarianPhotos[karyaId]?.length ?? 0),
      penuh: tr(
        'Foto tarian ini sudah mencapai maksimal 10 foto.',
        'This dance\'s photos have reached the maximum of 10 photos.',
      ),
    );
    if (bytes.isEmpty || !mounted) return;

    final antrean = pendingTarianPhotos.putIfAbsent(karyaId, () => []);
    final tersimpan = fotoTarian.putIfAbsent(karyaId, () => []);
    setState(() {
      antrean.addAll(bytes);
      uploading = true;
    });

    var ditambah = 0;
    try {
      while (antrean.isNotEmpty) {
        final url = await _uploadTarian(antrean.first, karyaId);

        final row = await supabase
            .from('sanggar_karya_foto')
            .insert({
              'sanggar_karya_id': karyaId,
              'foto_url': url,
              'urutan': tersimpan.length + 1,
            })
            .select('id, sanggar_karya_id, foto_url, urutan')
            .single();

        antrean.removeAt(0);
        tersimpan.add(row);
        ditambah++;
        if (mounted) setState(() {});
      }
      _message(tr('Foto tarian ditambahkan.', 'Dance photos added.'));
    } catch (e) {
      _galatUnggah(e);
    } finally {
      pendingTarianPhotos.remove(karyaId);
      if (mounted) setState(() => uploading = false);
    }

    if (ditambah > 0) await _selaraskanSampulTarian(karyaId);
  }

  /// Sampul tarian = foto tarian pertama (null bila tidak ada lagi).
  Future<void> _selaraskanSampulTarian(String karyaId) async {
    try {
      final after = await supabase
          .from('sanggar_karya_foto')
          .select('foto_url, urutan')
          .eq('sanggar_karya_id', karyaId)
          .order('urutan');

      await supabase
          .from('sanggar_karya')
          .update({'foto_url': after.isEmpty ? null : after.first['foto_url']})
          .eq('id', karyaId);
    } catch (e) {
      debugPrint('[FotoSanggar] sampul tarian $karyaId tidak diperbarui: $e');
    }
  }

  Future<void> _deleteBeranda(Map<String, dynamic> item) async {
    try {
      await supabase.from('sanggar_foto').delete().eq('id', item['id']);

      await _load();
      _message(tr('Foto halaman utama dihapus.', 'Home page photo deleted.'));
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

  Future<void> _deleteTarianPhoto(
    String karyaId,
    Map<String, dynamic> photo,
  ) async {
    try {
      await supabase.from('sanggar_karya_foto').delete().eq('id', photo['id']);
      await _selaraskanSampulTarian(karyaId);

      await _load();
      _message(tr('Foto tarian dihapus.', 'Dance photo deleted.'));
    } catch (e) {
      _message(
        tr(
          'Gagal menghapus foto tarian: ${pesanGalatUmum(e)}',
          'Failed to delete dance photo: ${pesanGalatUmum(e)}',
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
          tr('Kelola Foto Sanggar', 'Manage Studio Photos'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
              children: [
                Text(
                  widget.namaSanggar,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  tr(
                    'Kelola logo, foto utama, foto ketua, foto grup, galeri sanggar, dan foto setiap tarian dari satu halaman.',
                    'Manage the logo, main photo, leader photo, group photo, studio gallery and each dance\'s photos from one page.',
                  ),
                  style: TextStyle(color: Colors.grey.shade600, height: 1.45),
                ),
                const SizedBox(height: 24),

                _singleSection(
                  title: tr('Logo Sanggar', 'Studio Logo'),
                  subtitle: tr(
                    '1 foto. Disarankan gambar persegi.',
                    '1 photo. A square image is recommended.',
                  ),
                  kolom: _kolomLogo,
                  folder: 'logo',
                ),

                const SizedBox(height: 16),

                _singleSection(
                  title: tr('Foto Utama Sanggar', 'Studio Main Photo'),
                  subtitle: tr(
                    'Foto cover/utama sanggar. Tidak otomatis masuk ke galeri.',
                    'The studio\'s cover/main photo. Not automatically added to the gallery.',
                  ),
                  kolom: _kolomUtama,
                  folder: 'foto-utama',
                ),

                const SizedBox(height: 16),

                _singleSection(
                  title: tr('Foto Ketua Sanggar', 'Studio Leader Photo'),
                  subtitle: tr('1 foto.', '1 photo.'),
                  kolom: _kolomKetua,
                  folder: 'ketua',
                ),

                const SizedBox(height: 16),

                _singleSection(
                  title: tr('Foto Grup Tari', 'Dance Group Photo'),
                  subtitle: tr(
                    '1 foto grup yang mewakili sanggar. Tidak mengganti foto utama.',
                    '1 group photo representing the studio. Does not replace the main photo.',
                  ),
                  kolom: _kolomGrup,
                  folder: 'grup',
                ),

                const SizedBox(height: 16),

                _berandaSection(),

                const SizedBox(height: 16),

                _tarianSection(),
              ],
            ),
    );
  }

  Widget _singleSection({
    required String title,
    required String subtitle,
    required String kolom,
    required String folder,
  }) {
    final url = fotoTunggal[kolom];
    final diunggah = tunggalDiunggah[kolom];

    return _section(
      title: title,
      subtitle: subtitle,
      child: Row(
        children: [
          diunggah != null
              ? _uploadingPreview(diunggah, size: 96)
              : _imagePreview(url: url, size: 96),
          const SizedBox(width: 14),
          Expanded(
            child: OutlinedButton(
              onPressed: uploading ? null : () => _replaceSingle(kolom, folder),
              style: OutlinedButton.styleFrom(
                foregroundColor: orange,
                side: const BorderSide(color: orange),
                minimumSize: const Size.fromHeight(44),
                shape: const RoundedRectangleBorder(),
              ),
              child: Text(
                url == null
                    ? tr('Pilih Foto', 'Select Photo')
                    : tr('Ganti Foto', 'Change Photo'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _berandaSection() {
    final total = beranda.length + berandaBytes.length;

    return _section(
      title: tr('Foto Halaman Utama', 'Home Page Photos'),
      subtitle: tr(
        'Galeri foto sanggar yang tampil untuk pengguna. Maksimal 10 foto. Foto yang sama tidak ditampilkan dua kali.',
        'The studio photo gallery shown to users. Maximum 10 photos. The same photo is not shown twice.',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _photoWrap(
            existing: beranda
                .map(
                  (item) => _ExistingPhoto(
                    url: item['foto_url']?.toString(),
                    onDelete: () => _deleteBeranda(item),
                  ),
                )
                .toList(),
            pending: berandaBytes,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: uploading || total >= maxPhotos ? null : _pickBeranda,
            style: OutlinedButton.styleFrom(
              foregroundColor: orange,
              side: const BorderSide(color: orange),
              minimumSize: const Size.fromHeight(44),
              shape: const RoundedRectangleBorder(),
            ),
            child: Text(
              total >= maxPhotos
                  ? tr('Maksimal 10 Foto', 'Maximum 10 Photos')
                  : tr('Tambah Foto Halaman Utama', 'Add Home Page Photo'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('$total/10 foto', '$total/10 photos'),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _tarianSection() {
    return _section(
      title: tr('Foto Tarian', 'Dance Photos'),
      subtitle: tr(
        'Setiap tarian punya galeri sendiri. Foto tarian tidak dicampur dengan galeri sanggar. Maksimal 10 foto untuk setiap tarian.',
        'Each dance has its own gallery. Dance photos are not mixed with the studio gallery. Maximum 10 photos per dance.',
      ),
      child: tarian.isEmpty
          ? Text(tr('Belum ada data tarian.', 'No dance data yet.'))
          : Column(
              children: [
                for (var i = 0; i < tarian.length; i++) ...[
                  _tarianItem(tarian[i]),
                  if (i != tarian.length - 1) const Divider(height: 28),
                ],
              ],
            ),
    );
  }

  Widget _tarianItem(Map<String, dynamic> item) {
    final karyaId = item['id'].toString();
    final existing = fotoTarian[karyaId] ?? [];
    final pending = pendingTarianPhotos[karyaId] ?? [];
    final total = existing.length + pending.length;
    final unggulan = item['is_unggulan'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['nama_karya']?.toString() ?? tr('Tarian', 'Dance'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    unggulan
                        ? tr('Tarian Unggulan', 'Featured Dance')
                        : tr('Tarian', 'Dance'),
                    style: TextStyle(
                      fontSize: 12,
                      color: unggulan ? orange : Colors.grey.shade600,
                      fontWeight: unggulan ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '$total/10',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _photoWrap(
          existing: existing
              .map(
                (photo) => _ExistingPhoto(
                  url: photo['foto_url']?.toString(),
                  onDelete: () => _deleteTarianPhoto(karyaId, photo),
                ),
              )
              .toList(),
          pending: pending,
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: uploading || total >= maxPhotos
              ? null
              : () => _pickTarian(karyaId),
          style: OutlinedButton.styleFrom(
            foregroundColor: orange,
            side: const BorderSide(color: orange),
            minimumSize: const Size.fromHeight(42),
            shape: const RoundedRectangleBorder(),
          ),
          child: Text(
            total >= maxPhotos
                ? tr('Maksimal 10 Foto', 'Maximum 10 Photos')
                : tr('Tambah Foto Tarian', 'Add Dance Photo'),
          ),
        ),
      ],
    );
  }

  Widget _photoWrap({
    required List<_ExistingPhoto> existing,
    required List<Uint8List> pending,
  }) {
    if (existing.isEmpty && pending.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 24),
        alignment: Alignment.center,
        color: const Color(0xFFF4F4F4),
        child: Text(
          tr('Belum ada foto', 'No photos yet'),
          style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ...existing.map(
          (photo) => _galleryItem(url: photo.url, onDelete: photo.onDelete),
        ),
        ...pending.map((bytes) => _uploadingPreview(bytes, size: 82)),
      ],
    );
  }

  Widget _section({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _imagePreview({Uint8List? pending, String? url, double size = 90}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFFF0F0F0),
        child: pending != null
            ? Image.memory(
                pending,
                fit: BoxFit.cover,
                // Decode seukuran kotak pratinjau, bukan 1080 px penuh.
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .ceil(),
              )
            : url != null && url.trim().isNotEmpty
            ? GambarJaringan(
                url,
                latar: const Color(0xFFF0F0F0),
                saatGagal: Center(
                  child: Text(
                    tr('Gagal', 'Failed'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              )
            : Center(
                child: Text(
                  tr('Belum ada', 'None yet'),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
      ),
    );
  }

  Widget _galleryItem({required String? url, required VoidCallback onDelete}) {
    return Stack(
      children: [
        _imagePreview(url: url, size: 82),
        Positioned(
          right: 2,
          top: 2,
          child: Material(
            color: Colors.black54,
            child: InkWell(
              onTap: uploading ? null : onDelete,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                child: Text(
                  tr('Hapus', 'Delete'),
                  style: const TextStyle(color: Colors.white, fontSize: 9),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Foto yang sedang diunggah: pratinjau lokal + indikator. Begitu
  /// tersimpan, foto ini diganti versi tersimpannya.
  Widget _uploadingPreview(Uint8List bytes, {required double size}) {
    return Stack(
      children: [
        _imagePreview(pending: bytes, size: size),
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: const ColoredBox(
              color: Colors.black38,
              child: Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.4,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ExistingPhoto {
  final String? url;
  final VoidCallback onDelete;

  const _ExistingPhoto({required this.url, required this.onDelete});
}
