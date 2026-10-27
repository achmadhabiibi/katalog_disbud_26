import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/etalase_pemusik.dart';
import '../utils/harga.dart';
import '../utils/image_compress_helper.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/pemilik_controller.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// KARYA & JASA PEMUSIK (CRUD pemusik_karya)
// ============================================================
//
// Dipakai Admin Pusat (Admin > Pemusik) dan pengelola pemusik
// (Dashboard Pemusik). [KaryaPemusikPanel] juga ditanam di
// edit_pemusik_screen.dart, jadi profil dan karya bisa diatur di satu
// layar. Foto sampul diunggah ke bucket pemusik-media; RLS membatasi
// pengelola ke pemusiknya sendiri (migrasi 20261016000500).
// ============================================================

class KelolaProdukPemusikScreen extends StatelessWidget {
  final String pemusikId;
  final String namaPemusik;
  final bool komunitas;

  const KelolaProdukPemusikScreen({
    super.key,
    required this.pemusikId,
    required this.namaPemusik,
    this.komunitas = false,
  });

  static const background = Color(0xFFFFFAF4);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        title: Text(
          tr('Karya & Jasa Musik', 'Music Works & Services'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: KaryaPemusikPanel(
        pemusikId: pemusikId,
        namaPemusik: namaPemusik,
        komunitas: komunitas,
      ),
    );
  }
}

class KaryaPemusikPanel extends StatefulWidget {
  const KaryaPemusikPanel({
    super.key,
    required this.pemusikId,
    required this.namaPemusik,
    this.tertanam = false,
    this.komunitas = false,
  });

  final String pemusikId;
  final String namaPemusik;
  final bool komunitas;

  /// true: bagian dari layar lain yang sudah bisa digulir (tanpa
  /// ListView / RefreshIndicator sendiri).
  final bool tertanam;

  @override
  State<KaryaPemusikPanel> createState() => _KaryaPemusikPanelState();
}

class _KaryaPemusikPanelState extends State<KaryaPemusikPanel> {
  final supabase = Supabase.instance.client;
  static const orange = Color(0xFFFF7A00);
  static const textDark = Color(0xFF2D2925);

  /// Kategori (pemusik_karya.jenis_karya) -> jenis_karya_en.
  static const _kategori = {'jasa': 'Service', 'musik': 'Music'};

  static String _labelKategori(String jenis) => switch (jenis) {
    'jasa' => tr('Jasa Musik', 'Music Service'),
    'musik' => tr('Karya Musik', 'Music Work'),
    _ => jenis,
  };

  bool loading = true;
  bool saving = false;
  List<Map<String, dynamic>> produk = [];
  List<String> alatMusik = [];

  @override
  void initState() {
    super.initState();
    loadData();
  }

  Future<void> loadData() async {
    if (!mounted) return;
    setState(() => loading = true);
    try {
      final results = await Future.wait([
        supabase
            .from('pemusik_karya')
            .select()
            .eq(
              widget.komunitas ? 'komunitas_id' : 'pemusik_id',
              widget.pemusikId,
            )
            .order('urutan', ascending: true),
        supabase
            .from(widget.komunitas ? 'komunitas_pemusik' : 'pemusik')
            .select('alat_musik')
            .eq('id', widget.pemusikId)
            .maybeSingle(),
      ]);

      final alat = _arrayToList((results[1] as Map?)?['alat_musik']);
      if (!mounted) return;
      setState(() {
        produk = List<Map<String, dynamic>>.from(results[0] as List);
        alatMusik = _unique(alat);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      _snack(
        tr(
          'Gagal memuat etalase: ${pesanGalatUmum(e)}',
          'Failed to load showcase: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  /// [existing] jasa otomatis (lihat jasaOtomatisPemusik) = isian awal
  /// form tambah; disimpan sebagai baris pemusik_karya baru.
  Future<void> showForm({Map<String, dynamic>? existing}) async {
    final tersimpan = existing != null && !jasaOtomatis(existing)
        ? existing
        : null;
    final title = TextEditingController(
      text: existing?['judul_karya']?.toString() ?? '',
    );
    final price = TextEditingController(
      // Harga 0 = belum diisi: tampil kosong, bukan "0".
      text: existing == null || _toDouble(existing['harga']) <= 0
          ? ''
          : _toDouble(existing['harga']).round().toString(),
    );
    final description = TextEditingController(
      text: existing?['deskripsi']?.toString() ?? '',
    );
    final titleEn = TextEditingController(
      text: existing?['judul_karya_en']?.toString() ?? '',
    );
    final instrumentEn = TextEditingController(
      text: _arrayToList(existing?['instrumen_en']).join(', '),
    );
    final descriptionEn = TextEditingController(
      text: existing?['deskripsi_en']?.toString() ?? '',
    );
    final photo = TextEditingController(
      text: existing?['foto_url']?.toString() ?? '',
    );
    final duration = TextEditingController(
      text: existing?['durasi']?.toString() ?? '',
    );
    final durationEn = TextEditingController(
      text: existing?['durasi_en']?.toString() ?? '',
    );
    final year = TextEditingController(
      text: existing?['tahun_karya']?.toString() ?? '',
    );

    // Foto sampul: foto baru dipilih di dialog, diunggah saat Simpan.
    Uint8List? fotoBaru;
    var hapusFoto = false;

    // '' = tanpa alat musik (mis. karya musik utuh).
    final instrumenLama = _arrayToList(existing?['instrumen']);
    String selectedInstrument = instrumenLama.isNotEmpty
        ? instrumenLama.first
        : existing == null && alatMusik.isNotEmpty
        ? alatMusik.first
        : '';
    // Instrumen lama yang tidak ada di alat_musik tetap bisa dipilih.
    final pilihanAlat = _unique([
      if (selectedInstrument.isNotEmpty) selectedInstrument,
      ...alatMusik,
    ]);

    // Kategori = jenis_karya; nilai lain dari data lama dipertahankan.
    final jenisLama = existing?['jenis_karya']?.toString().trim() ?? '';
    String selectedKategori = jenisLama.isEmpty ? 'jasa' : jenisLama;
    final pilihanKategori = _unique([..._kategori.keys, selectedKategori]);
    var isFeatured = existing?['is_unggulan'] == true;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return PemilikController(
          controllers: [
            title,
            price,
            description,
            titleEn,
            instrumentEn,
            descriptionEn,
            photo,
            duration,
            durationEn,
            year,
          ],
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: Text(
                  tersimpan == null
                      ? tr('Tambah Karya / Jasa', 'Add Work / Service')
                      : tr('Edit Karya / Jasa', 'Edit Work / Service'),
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: selectedKategori,
                        decoration: InputDecoration(
                          labelText: tr('Kategori', 'Category'),
                          prefixIcon: const Icon(Icons.sell_outlined),
                        ),
                        items: pilihanKategori
                            .map(
                              (k) => DropdownMenuItem(
                                value: k,
                                child: Text(_labelKategori(k)),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => selectedKategori = value);
                          }
                        },
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: isFeatured,
                        activeColor: orange,
                        title: Text(
                          tr('Karya musik unggulan', 'Featured music work'),
                        ),
                        onChanged: (value) => setDialogState(
                          () => isFeatured = value ?? false,
                        ),
                      ),
                      if (pilihanAlat.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: selectedInstrument,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: tr('Alat musik', 'Musical instrument'),
                            prefixIcon: const Icon(Icons.music_note_outlined),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text(
                                tr('Tanpa alat musik', 'No instrument'),
                              ),
                            ),
                            for (final alat in pilihanAlat)
                              DropdownMenuItem(value: alat, child: Text(alat)),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => selectedInstrument = value);
                            }
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: title,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Judul karya / nama jasa',
                            'Work title / service name',
                          ),
                          hintText: tr(
                            'Contoh: Jawara Ngotek',
                            'Example: Jawara Ngotek',
                          ),
                          prefixIcon: const Icon(Icons.title_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: year,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: tr('Tahun karya', 'Year'),
                          hintText: tr('Contoh: 2019', 'Example: 2019'),
                          helperText: tr('Opsional', 'Optional'),
                          prefixIcon: const Icon(Icons.event_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: price,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: tr('Harga (Rp)', 'Price (Rp)'),
                          hintText: tr('Contoh: 750000', 'Example: 750000'),
                          helperText: tr(
                            'Kosongkan untuk memakai teks harga pemusik',
                            'Leave empty to use the musician\'s price text',
                          ),
                          prefixText: 'Rp ',
                          prefixIcon: const Icon(Icons.payments_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: duration,
                        decoration: InputDecoration(
                          labelText: tr('Durasi', 'Duration'),
                          hintText: tr(
                            'Contoh: 2 jam / 7 menit',
                            'Example: 2 jam / 7 menit',
                          ),
                          prefixIcon: const Icon(Icons.schedule_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: description,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: tr('Deskripsi', 'Description'),
                          prefixIcon: const Icon(Icons.description_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: titleEn,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Judul / Nama (Bahasa Inggris)',
                            'Title / Name (English)',
                          ),
                          prefixIcon: const Icon(Icons.translate_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: instrumentEn,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Instrumen (Bahasa Inggris)',
                            'Instrument (English)',
                          ),
                          prefixIcon: const Icon(Icons.translate_outlined),
                          hintText: tr(
                            'Contoh: Gambang, Kromong',
                            'Example: Gambang, Kromong',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: durationEn,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Durasi (Bahasa Inggris)',
                            'Duration (English)',
                          ),
                          hintText: tr('Contoh: 2 hours', 'Example: 2 hours'),
                          prefixIcon: const Icon(Icons.translate_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descriptionEn,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: tr(
                            'Deskripsi (Bahasa Inggris)',
                            'Description (English)',
                          ),
                          prefixIcon: const Icon(Icons.translate_outlined),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _FotoJasaPicker(
                        fotoUrl: hapusFoto ? '' : photo.text.trim(),
                        fotoBaru: fotoBaru,
                        alat: selectedInstrument,
                        onPilih: () async {
                          final bytes = await _pilihFoto();
                          if (bytes == null) return;
                          setDialogState(() {
                            fotoBaru = bytes;
                            hapusFoto = false;
                          });
                        },
                        onHapus: () => setDialogState(() {
                          fotoBaru = null;
                          hapusFoto = true;
                        }),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(tr('Batal', 'Cancel')),
                  ),
                  TombolGradien(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    onPressed: () {
                      if (title.text.trim().isEmpty ||
                          _hargaForm(price.text) == null ||
                          _tahunForm(year.text) == null) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'Judul wajib diisi; harga berupa angka atau '
                                    'dikosongkan; tahun 4 digit atau '
                                    'dikosongkan.',
                                'The title is required; the price must be a number or left empty; the year must be 4 digits or left empty.',
                              ),
                            ),
                          ),
                        );
                        return;
                      }

                      Navigator.pop(dialogContext, true);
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

    if (result != true || !mounted) return;

    // Ambil nilai sekarang: controller di-dispose saat dialog selesai
    // animasi tutup (lihat PemilikController). saveProduct langsung
    // memasukkan baris tersimpan ke daftar.
    await saveProduct(
      existing: tersimpan,
      nama: title.text.trim(),
      kategori: selectedKategori,
      // Alat utama sama: instrumen tambahan dari data lama tidak hilang.
      instrumen: selectedInstrument.isEmpty
          ? const []
          : instrumenLama.isNotEmpty &&
                instrumenLama.first == selectedInstrument
          ? instrumenLama
          : [selectedInstrument],
      tahun: _tahunForm(year.text)!,
      durasi: duration.text.trim(),
      durasiEn: durationEn.text.trim(),
      harga: _hargaForm(price.text)!,
      deskripsi: description.text.trim(),
      judulEn: titleEn.text.trim(),
      instrumenEn: _splitCsv(instrumentEn.text),
      deskripsiEn: descriptionEn.text.trim(),
      fotoUrl: hapusFoto ? '' : photo.text.trim(),
      fotoBaru: fotoBaru,
      isFeatured: isFeatured,
    );
  }

  double? _parseHarga(String text) {
    final harga = double.tryParse(
      text.trim().replaceAll('.', '').replaceAll(',', ''),
    );
    return harga == null || harga <= 0 ? null : harga;
  }

  /// Harga dari form: kosong -> 0 (katalog menampilkan harga awal bawaan,
  /// pesanan "menunggu konfirmasi"); bukan angka/<= 0 -> null (ditolak).
  double? _hargaForm(String text) =>
      text.trim().isEmpty ? 0 : _parseHarga(text);

  /// Tahun dari form: kosong -> 0 (disimpan null); di luar 1900-2100 ->
  /// null (ditolak). Kolom tahun_karya bertipe smallint.
  int? _tahunForm(String text) {
    if (text.trim().isEmpty) return 0;
    final tahun = int.tryParse(text.trim());
    return tahun == null || tahun < 1900 || tahun > 2100 ? null : tahun;
  }

  Future<void> saveProduct({
    required Map<String, dynamic>? existing,
    required String nama,
    required String kategori,
    required List<String> instrumen,
    required int tahun,
    required String durasi,
    required String durasiEn,
    required double harga,
    required String deskripsi,
    required String judulEn,
    required List<String> instrumenEn,
    required String deskripsiEn,
    required String fotoUrl,
    required bool isFeatured,
    Uint8List? fotoBaru,
  }) async {
    setState(() => saving = true);
    try {
      if (fotoBaru != null) fotoUrl = await _unggahFoto(fotoBaru);

      final payload = <String, dynamic>{
        if (widget.komunitas)
          'komunitas_id': widget.pemusikId
        else
          'pemusik_id': widget.pemusikId,
        'judul_karya': nama,
        'judul_karya_en': judulEn,
        'jenis_karya': kategori,
        'jenis_karya_en': ?_kategori[kategori],
        'instrumen': instrumen,
        'instrumen_en': instrumenEn,
        'tahun_karya': tahun == 0 ? null : tahun,
        'durasi': durasi.isEmpty ? null : durasi,
        'durasi_en': durasiEn.isEmpty ? null : durasiEn,
        'deskripsi': deskripsi,
        'deskripsi_en': deskripsiEn,
        'harga': harga,
        'foto_url': fotoUrl.isNotEmpty ? fotoUrl : null,
        'is_unggulan': isFeatured,
      };

      // Baris tersimpan (beserta foto barunya) langsung masuk ke daftar,
      // tanpa memuat ulang seluruh etalase.
      final Map<String, dynamic> row;
      if (existing == null) {
        payload['urutan'] = _nextUrutan();
        row = await supabase
            .from('pemusik_karya')
            .insert(payload)
            .select()
            .single();
      } else {
        row = await supabase
            .from('pemusik_karya')
            .update(payload)
            .eq('id', existing['id'])
            .select()
            .single();
      }

      if (!mounted) return;
      setState(() {
        final i = produk.indexWhere((p) => p['id'] == row['id']);
        produk = [...produk];
        if (i < 0) {
          produk.add(row);
        } else {
          produk[i] = row;
        }
      });
      _snack(
        existing == null
            ? tr('Karya / jasa berhasil ditambahkan.', 'Work / service added.')
            : tr('Karya / jasa berhasil diubah.', 'Work / service updated.'),
      );
    } catch (e) {
      if (!mounted) return;
      _snack(
        tr(
          'Gagal menyimpan karya / jasa: ${pesanGalatUmum(e)}',
          'Failed to save work / service: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<Uint8List?> _pilihFoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      return await file?.readAsBytes();
    } catch (e) {
      _snack(
        tr(
          'Gagal memilih foto: ${pesanGalatUmum(e)}',
          'Failed to select photo: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
      return null;
    }
  }

  /// Kompres (maks. 1080 px, < 1 MB) lalu unggah ke bucket pemusik-media
  /// (migrasi 20261016000000). Path unik per unggahan, jadi upsert tidak
  /// diperlukan.
  Future<String> _unggahFoto(Uint8List bytes) async {
    final bucket = widget.komunitas ? 'galeri_sanggar' : 'pemusik-media';
    final terkompres = await ImageCompressHelper.compressImage(bytes);
    final path = widget.komunitas
        ? 'komunitas/${widget.pemusikId}/karya/'
              '${DateTime.now().microsecondsSinceEpoch}.jpg'
        : '${widget.pemusikId}/karya/'
              '${DateTime.now().microsecondsSinceEpoch}.jpg';
    await supabase.storage
        .from(bucket)
        .uploadBinary(
          path,
          terkompres,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return supabase.storage.from(bucket).getPublicUrl(path);
  }

  int _nextUrutan() {
    if (produk.isEmpty) return 1;
    final values = produk.map((e) => int.tryParse('${e['urutan']}') ?? 0);
    return values.reduce((a, b) => a > b ? a : b) + 1;
  }

  Future<void> deleteProduct(Map<String, dynamic> item) async {
    final nama =
        item['judul_karya']?.toString() ?? tr('karya ini', 'this item');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Hapus karya / jasa?', 'Delete work / service?')),
        content: Text(
          tr(
            '"$nama" akan dihapus dari etalase.',
            '"$nama" will be removed from the showcase.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await supabase.from('pemusik_karya').delete().eq('id', item['id']);
      if (!mounted) return;
      _snack(tr('Karya / jasa berhasil dihapus.', 'Work / service deleted.'));
      await loadData();
    } catch (e) {
      if (!mounted) return;
      _snack(
        tr(
          'Gagal menghapus karya / jasa: ${pesanGalatUmum(e)}',
          'Failed to delete work / service: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tertanam) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(color: orange)),
            )
          else if (produk.isEmpty)
            _empty()
          else
            for (final item in produk) _productCard(item),
        ],
      );
    }

    if (loading) {
      return const Center(child: CircularProgressIndicator(color: orange));
    }
    return RefreshIndicator(
      onRefresh: loadData,
      // Item 0 = judul; sisanya kartu karya dibangun lazily (atau satu
      // kartu kosong bila belum ada karya).
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
        itemCount: 1 + (produk.isEmpty ? 1 : produk.length),
        itemBuilder: (context, index) {
          if (index == 0) return _header();
          if (produk.isEmpty) return _empty();
          return _productCard(produk[index - 1]);
        },
      ),
    );
  }

  Widget _header() {
    final tombolTambah = TombolGradien.ikon(
      onPressed: saving ? null : () => showForm(),
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      icon: const Icon(Icons.add_rounded, size: 20),
      label: Text(tr('Tambah Karya / Jasa', 'Add Work / Service')),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.tertanam
                ? tr('Karya & Jasa Musik', 'Music Works & Services')
                : widget.namaPemusik,
            style: TextStyle(
              fontSize: widget.tertanam ? 17 : 21,
              fontWeight: widget.tertanam ? FontWeight.w800 : FontWeight.w900,
              color: textDark,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            tr(
              'Atur kategori, judul, tahun, harga, durasi, deskripsi, dan foto sampul karya & jasa musik.',
              'Manage the category, title, year, price, duration, description and cover photo of music works & services.',
            ),
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          tombolTambah,
        ],
      ),
    );
  }

  Widget _productCard(Map<String, dynamic> item) {
    final harga = _toDouble(item['harga']);
    final instrument = _arrayToString(item['instrumen']);
    final durasi = item['durasi']?.toString().trim() ?? '';
    final tahun = item['tahun_karya']?.toString() ?? '';
    final jenis = item['jenis_karya']?.toString().trim() ?? '';
    final foto = item['foto_url']?.toString().trim() ?? '';
    final info = [
      tahun,
      instrument,
      durasi,
    ].where((e) => e.isNotEmpty).join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 82,
                height: 82,
                child: foto.isNotEmpty
                    ? GambarJaringan(
                        foto,
                        saatGagal: _imagePlaceholder(instrument),
                      )
                    : _imagePlaceholder(instrument),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _labelKategori(
                      jenis.isEmpty ? 'jasa' : jenis,
                    ).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: orange,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item['judul_karya']?.toString() ?? '-',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                  if (info.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(info, style: TextStyle(color: Colors.grey.shade600)),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    harga > 0
                        ? _formatRupiah(harga)
                        : tr(
                            'Harga bawaan: ${HargaBawaan.label}',
                            'Default price: ${HargaBawaan.label}',
                          ),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: orange,
                    ),
                  ),
                  if ((item['deskripsi']?.toString() ?? '')
                      .trim()
                      .isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item['deskripsi'].toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (jasaOtomatis(item))
              IconButton(
                tooltip: tr('Simpan ke etalase', 'Save to showcase'),
                onPressed: saving ? null : () => showForm(existing: item),
                icon: const Icon(Icons.add_circle_outline_rounded),
                color: orange,
              )
            else
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') showForm(existing: item);
                  if (value == 'delete') deleteProduct(item);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(tr('Ubah', 'Edit'))),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(tr('Hapus', 'Delete')),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Belum ada karya: halaman publik menampilkan jasa otomatis dari alat
  /// musik, jadi daftar yang sama ditampilkan di sini beserta tombol untuk
  /// menyimpannya (lalu harga & deskripsinya bisa diubah).
  Widget _empty() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFFD9B8)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline_rounded, color: orange, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr(
                  'Belum ada karya atau jasa tersimpan. Halaman publik '
                      'sementara menampilkan jasa otomatis dari alat musik '
                      'di bawah ini. Tekan + untuk menyimpannya ke etalase, '
                      'lalu atur harga dan deskripsinya.',
                  'No works or services saved yet. The public page '
                      'temporarily shows the automatic services below, based '
                      'on your instruments. Press + to save one to the '
                      'showcase, then set its price and description.',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: textDark,
                ),
              ),
            ),
          ],
        ),
      ),
      for (final item in jasaOtomatisPemusik({'alat_musik': alatMusik}))
        _productCard(item),
    ],
  );

  Widget _imagePlaceholder(String alat) => _PlaceholderJasa(alat: alat);

  List<String> _splitCsv(String text) {
    return text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  List<String> _arrayToList(dynamic value) {
    if (value == null) return [];
    if (value is List) {
      return value
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
    }
    return value
        .toString()
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  List<String> _unique(List<String> values) {
    final result = <String>[];
    for (final value in values) {
      if (!result.any((e) => e.toLowerCase() == value.toLowerCase())) {
        result.add(value);
      }
    }
    return result;
  }

  String _arrayToString(dynamic value) => _arrayToList(value).join(', ');

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '.')) ?? 0;
  }

  String _formatRupiah(num value) => IndonesianCurrencyFormatter.format(value);

  void _snack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red : null,
      ),
    );
  }
}

/// Tempat foto kosong: ikon alat musik + nama alatnya (bukan kotak teks).
class _PlaceholderJasa extends StatelessWidget {
  const _PlaceholderJasa({required this.alat});

  final String alat;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFFFF3E8),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.music_note_rounded, color: Color(0xFFFF7A00)),
          if (alat.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              alat,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFFB94B0A),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pratinjau & pemilih foto sampul di dialog tambah/edit karya & jasa.
class _FotoJasaPicker extends StatelessWidget {
  const _FotoJasaPicker({
    required this.fotoUrl,
    required this.fotoBaru,
    required this.alat,
    required this.onPilih,
    required this.onHapus,
  });

  /// Foto tersimpan ('' bila belum ada / akan dihapus).
  final String fotoUrl;

  /// Foto baru yang dipilih, belum diunggah.
  final Uint8List? fotoBaru;
  final String alat;
  final VoidCallback onPilih;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    final adaFoto = fotoBaru != null || fotoUrl.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Foto Sampul', 'Cover Photo'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 150,
            width: double.infinity,
            child: fotoBaru != null
                ? GambarMemori(fotoBaru!)
                : fotoUrl.isNotEmpty
                ? GambarJaringan(
                    fotoUrl,
                    saatGagal: _PlaceholderJasa(alat: alat),
                  )
                : _PlaceholderJasa(alat: alat),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPilih,
                icon: const Icon(Icons.upload_rounded, size: 18),
                label: Text(
                  adaFoto
                      ? tr('Ganti Foto', 'Change Photo')
                      : tr('Unggah Foto Sampul', 'Upload Cover Photo'),
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF7A00),
                  side: const BorderSide(color: Color(0xFFFF7A00)),
                ),
              ),
            ),
            if (adaFoto) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: tr('Hapus foto', 'Remove photo'),
                onPressed: onHapus,
                icon: const Icon(Icons.delete_outline_rounded),
                color: Colors.red.shade700,
              ),
            ],
          ],
        ),
        if (fotoBaru != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              tr(
                'Foto diunggah saat Simpan ditekan.',
                'The photo is uploaded when Save is pressed.',
              ),
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
          ),
      ],
    );
  }
}
