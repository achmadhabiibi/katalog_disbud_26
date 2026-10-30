import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:katalog_disbud/utils/image_compress_helper.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/wilayah_filter.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';
import 'isian_sosial_sanggar.dart';

class TambahSanggarScreen extends StatefulWidget {
  const TambahSanggarScreen({super.key});

  @override
  State<TambahSanggarScreen> createState() => _TambahSanggarScreenState();
}

class _TambahSanggarScreenState extends State<TambahSanggarScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();

  static const Color orange = Color(0xFFE87519);
  static const Color background = Color(0xFFFAF8F6);
  static const String bucketName = 'galeri_sanggar';

  final TextEditingController _namaController = TextEditingController();
  final TextEditingController _taglineController = TextEditingController();
  // Sanggar baru: teks harga diisi awal dengan harga bawaan, tetap bisa diubah.
  final TextEditingController _hargaLabelController = TextEditingController(
    text: HargaBawaan.label,
  );
  final TextEditingController _ketuaController = TextEditingController();
  final TextEditingController _alamatSanggarController =
      TextEditingController();
  final TextEditingController _alamatLatihanController =
      TextEditingController();
  final TextEditingController _namaPicController = TextEditingController();
  final TextEditingController _nomorPicController = TextEditingController();
  final TextEditingController _noWa2Controller = TextEditingController();
  final TextEditingController _deskripsiController = TextEditingController();
  final TextEditingController _layananController = TextEditingController();

  /// Email & media sosial, per kolom -- lihat [isianSosialSanggar].
  final Map<String, TextEditingController> _sosial = {
    for (final isian in isianSosialSanggar())
      isian.kolom: TextEditingController(),
  };

  String _selectedGrade = 'A';
  String? _wilayah;
  bool _isLoading = false;

  Uint8List? _fotoUtamaBytes;
  String? _fotoUtamaFileName;

  Uint8List? _fotoKetuaBytes;
  String? _fotoKetuaFileName;

  @override
  void dispose() {
    _namaController.dispose();
    _taglineController.dispose();
    _hargaLabelController.dispose();
    _ketuaController.dispose();
    _alamatSanggarController.dispose();
    _alamatLatihanController.dispose();
    _namaPicController.dispose();
    _nomorPicController.dispose();
    _noWa2Controller.dispose();
    _deskripsiController.dispose();
    _layananController.dispose();
    for (final c in _sosial.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pilihFotoUtama() async {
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
        _fotoUtamaBytes = bytes;
        _fotoUtamaFileName = file.name;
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

  Future<void> _pilihFotoKetua() async {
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
        _fotoKetuaBytes = bytes;
        _fotoKetuaFileName = file.name;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal memilih foto pimpinan: ${pesanGalatUmum(e)}',
              'Failed to select leader photo: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  Future<String> _uploadImage(
    Uint8List bytes,
    String folder,
    String prefix,
  ) async {
    // Error sengaja diteruskan ke _simpan agar admin melihat pesan gagal,
    // bukan data tersimpan diam-diam tanpa foto.
    // Kompresi ke max 1080px, quality 80%, memastikan < 1MB untuk mencegah HTTP 413
    final compressedBytes = await ImageCompressHelper.compressImage(bytes);

    const ext = 'jpg';
    final fileName = '$prefix-${DateTime.now().microsecondsSinceEpoch}.$ext';
    final path = 'sanggar_assets/$folder/$fileName';

    await supabase.storage
        .from(bucketName)
        .uploadBinary(
          path,
          compressedBytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );

    return supabase.storage.from(bucketName).getPublicUrl(path);
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      String? fotoUtamaUrl;
      if (_fotoUtamaBytes != null) {
        fotoUtamaUrl = await _uploadImage(_fotoUtamaBytes!, 'utama', 'utama');
      }

      String? fotoKetuaUrl;
      if (_fotoKetuaBytes != null) {
        fotoKetuaUrl = await _uploadImage(_fotoKetuaBytes!, 'ketua', 'ketua');
      }

      final layananList = _layananController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final primaryWa = _nomorPicController.text.trim();
      final secondaryWa = _noWa2Controller.text.trim();

      final payload = <String, dynamic>{
        'nama_sanggar': _namaController.text.trim(),
        'grade': _selectedGrade,
        'tagline': _taglineController.text.trim(),
        'harga_label': _hargaLabelController.text.trim().isEmpty
            ? null
            : _hargaLabelController.text.trim(),
        'ketua_sanggar': _ketuaController.text.trim(),
        'alamat_sanggar': _alamatSanggarController.text.trim(),
        // Belum dipilih -> tebak dari alamat (null bila tak menyebut wilayah).
        'wilayah': _wilayah ?? wilayahAwal(null, _alamatSanggarController.text),
        'alamat_latihan': _alamatLatihanController.text.trim(),
        'nama_pic': _namaPicController.text.trim(),
        'nomor_pic': primaryWa,
        'nomor_pic_2': secondaryWa.isEmpty ? null : secondaryWa,
        'deskripsi': _deskripsiController.text.trim(),
        'layanan': layananList,
        for (final MapEntry(:key, :value) in _sosial.entries)
          key: value.text.trim(),
      };

      if (fotoUtamaUrl != null && fotoUtamaUrl.isNotEmpty) {
        payload['foto_url'] = fotoUtamaUrl;
      }
      if (fotoKetuaUrl != null && fotoKetuaUrl.isNotEmpty) {
        payload['foto_ketua_url'] = fotoKetuaUrl;
      }

      await supabase.from('sanggar').insert(payload);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Sanggar berhasil ditambahkan!', 'Studio added successfully!'),
          ),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error inserting sanggar: ${e.toString()}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menambahkan sanggar: ${e.toString()}',
              'Failed to add studio: ${e.toString()}',
            ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: Text(
          tr('Tambah Sanggar', 'Add Studio'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F1A16),
        elevation: 0.5,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildSectionCard(
              title: tr('Informasi Utama', 'Main Information'),
              children: [
                _buildTextField(
                  controller: _namaController,
                  label: tr('Nama Sanggar *', 'Studio Name *'),
                  hintText: tr(
                    'Contoh: Sanggar Ayodya Pala',
                    'Example: Sanggar Ayodya Pala',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? tr(
                          'Nama sanggar wajib diisi',
                          'Studio name is required',
                        )
                      : null,
                ),
                const SizedBox(height: 14),
                _buildGradeDropdown(),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _taglineController,
                  label: tr('Tagline / Slogan', 'Tagline / Slogan'),
                  hintText: tr(
                    'Contoh: Melestarikan Budaya dan Seni Tari Nusantara',
                    'Example: Preserving Indonesian Culture and Dance',
                  ),
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _hargaLabelController,
                  label: tr('Harga (teks tampilan)', 'Price (display text)'),
                  hintText: HargaBawaan.label,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: tr('Pimpinan & Kontak PIC', 'Leader & PIC Contact'),
              children: [
                _buildTextField(
                  controller: _ketuaController,
                  label: tr(
                    'Nama Ketua / Pimpinan Sanggar',
                    'Studio Leader Name',
                  ),
                  hintText: tr(
                    'Contoh: Hj. Budi Hartati',
                    'Example: Hj. Budi Hartati',
                  ),
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _namaPicController,
                  label: tr('Nama PIC / Admin', 'PIC / Admin Name'),
                  hintText: tr('Contoh: Rina Kusuma', 'Example: Rina Kusuma'),
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _nomorPicController,
                  label: tr(
                    'Primary WhatsApp Number (PIC) *',
                    'Primary WhatsApp Number (PIC) *',
                  ),
                  hintText: tr('Contoh: 081234567890', 'Example: 081234567890'),
                  keyboardType: TextInputType.phone,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return tr(
                        'Nomor WhatsApp PIC wajib diisi',
                        'Primary WhatsApp number is required',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _noWa2Controller,
                  label: tr(
                    'Secondary WhatsApp Number',
                    'Secondary WhatsApp Number',
                  ),
                  hintText: tr(
                    'Contoh: 088905918253 (opsional)',
                    'Example: 088905918253 (optional)',
                  ),
                  keyboardType: TextInputType.phone,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: tr('Kontak & Media Sosial', 'Contact & Social Media'),
              children: [
                for (final (i, isian) in isianSosialSanggar().indexed) ...[
                  if (i > 0) const SizedBox(height: 14),
                  _buildTextField(
                    controller: _sosial[isian.kolom]!,
                    label: isian.label,
                    hintText: isian.hint,
                    keyboardType: isian.keyboard,
                    validator: isian.kolom == 'email'
                        ? validasiEmailSanggar
                        : null,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: tr('Alamat & Lokasi', 'Address & Location'),
              children: [
                _buildTextField(
                  controller: _alamatSanggarController,
                  label: tr(
                    'Alamat Sanggar / Sekretariat',
                    'Studio / Secretariat Address',
                  ),
                  hintText: tr(
                    'Alamat lengkap kantor sanggar...',
                    'Full address of the studio office...',
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _alamatLatihanController,
                  label: tr('Alamat Tempat Latihan', 'Rehearsal Venue Address'),
                  hintText: tr(
                    'Alamat studio / gedung tempat latihan...',
                    'Address of the studio / rehearsal building...',
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 14),
                WilayahDropdownField(
                  nilai: _wilayah,
                  onChanged: (v) => setState(() => _wilayah = v),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: tr('Deskripsi & Layanan', 'Description & Services'),
              children: [
                _buildTextField(
                  controller: _deskripsiController,
                  label: tr(
                    'Deskripsi / Profil Sanggar',
                    'Studio Description / Profile',
                  ),
                  hintText: tr(
                    'Profil singkat, visi misi, sejarah sanggar...',
                    'Short profile, vision & mission, studio history...',
                  ),
                  maxLines: 4,
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _layananController,
                  label: tr(
                    'Daftar Layanan / Jasa Seni',
                    'List of Services / Art Services',
                  ),
                  hintText: tr(
                    'Contoh: Pentas Tari Tradisional, Tari Kreasi, Sewa Kostum, Pelatihan Tari',
                    'Example: Traditional Dance Performances, Creative Dance, Costume Rental, Dance Training',
                  ),
                  maxLines: 2,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: tr('Foto & Gambar', 'Photos & Images'),
              children: [
                _buildImagePickerRow(
                  label: tr('Foto Utama / Banner', 'Main Photo / Banner'),
                  fileName: _fotoUtamaFileName,
                  bytes: _fotoUtamaBytes,
                  onPick: _pilihFotoUtama,
                ),
                const Divider(height: 28),
                _buildImagePickerRow(
                  label: tr('Foto Ketua / Pimpinan', 'Leader Photo'),
                  fileName: _fotoKetuaFileName,
                  bytes: _fotoKetuaBytes,
                  onPick: _pilihFotoKetua,
                ),
              ],
            ),
            const SizedBox(height: 28),
            TombolGradien(
              memuat: _isLoading,
              onPressed: _simpan,
              child: Text(
                tr('Simpan Sanggar', 'Save Studio'),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEAD7C2)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x081F1A16),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1F1A16),
            ),
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hintText,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF4B423B),
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          validator: validator,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFFA39A92),
            ),
            filled: true,
            fillColor: const Color(0xFFFAF8F6),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFEAD7C2)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFEAD7C2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: orange, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGradeDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Grade Sanggar *', 'Studio Grade *'),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF4B423B),
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _selectedGrade,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFFAF8F6),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFEAD7C2)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFEAD7C2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: orange, width: 1.5),
            ),
          ),
          items: [
            DropdownMenuItem(
              value: 'A',
              child: Text(tr('Grade A (Tingkat Utama)', 'Grade A (Top Level)')),
            ),
            DropdownMenuItem(
              value: 'B',
              child: Text(
                tr(
                  'Grade B (Tingkat Menengah)',
                  'Grade B (Intermediate Level)',
                ),
              ),
            ),
            DropdownMenuItem(
              value: 'C',
              child: Text(
                tr('Grade C (Tingkat Dasar)', 'Grade C (Basic Level)'),
              ),
            ),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _selectedGrade = val);
          },
        ),
      ],
    );
  }

  Widget _buildImagePickerRow({
    required String label,
    required String? fileName,
    required Uint8List? bytes,
    required VoidCallback onPick,
  }) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 70,
            height: 70,
            color: const Color(0xFFF3ECE6),
            child: bytes != null
                ? GambarMemori(bytes, lebarTampil: 70, tinggiTampil: 70)
                : const Icon(
                    Icons.image_outlined,
                    color: Color(0xFFA39A92),
                    size: 30,
                  ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1F1A16),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                fileName ??
                    tr('Belum ada foto dipilih', 'No photo selected yet'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFFA39A92)),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.photo_library_outlined, size: 16),
                label: Text(
                  tr('Pilih Foto', 'Select Photo'),
                  style: const TextStyle(fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: orange,
                  side: const BorderSide(color: orange),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
