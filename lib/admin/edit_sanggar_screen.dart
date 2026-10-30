import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:katalog_disbud/utils/image_compress_helper.dart';
import '../widgets/gambar_jaringan.dart';
import '../pengelola/kelola_kursus_screen.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/wilayah_filter.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';
import '../services/whatsapp_helper.dart';
import 'isian_sosial_sanggar.dart';

class EditSanggarScreen extends StatefulWidget {
  final Map<String, dynamic> sanggar;
  final bool bolehUbahGrade;

  const EditSanggarScreen({
    super.key,
    required this.sanggar,
    this.bolehUbahGrade = true,
  });

  @override
  State<EditSanggarScreen> createState() => _EditSanggarScreenState();
}

class _EditSanggarScreenState extends State<EditSanggarScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();

  static const Color orange = Color(0xFFE87519);
  static const Color background = Color(0xFFFAF8F6);
  static const String bucketName = 'galeri_sanggar';

  late final TextEditingController _namaController;
  late final TextEditingController _taglineController;
  late final TextEditingController _ketuaController;
  late final TextEditingController _alamatSanggarController;
  late final TextEditingController _alamatLatihanController;
  late final TextEditingController _namaPicController;
  late final TextEditingController _nomorPicController;
  late final TextEditingController _noWa2Controller;
  late final TextEditingController _deskripsiController;
  late final TextEditingController _layananController;
  late final TextEditingController _hargaLabelController;

  /// Email & media sosial, per kolom -- lihat [isianSosialSanggar].
  late final Map<String, TextEditingController> _sosial;

  late String _selectedGrade;
  String? _wilayah;
  bool _isLoading = false;

  Uint8List? _fotoUtamaBytes;
  String? _fotoUtamaFileName;
  String? _existingFotoUtamaUrl;

  Uint8List? _fotoKetuaBytes;
  String? _fotoKetuaFileName;
  String? _existingFotoKetuaUrl;

  @override
  void initState() {
    super.initState();
    final data = widget.sanggar;

    _namaController = TextEditingController(
      text: data['nama_sanggar']?.toString() ?? '',
    );
    _taglineController = TextEditingController(
      text: data['tagline']?.toString() ?? '',
    );
    // Kosong -> diisi awal harga bawaan; teks tersimpan tampil apa adanya.
    final hargaLabel = data['harga_label']?.toString().trim() ?? '';
    _hargaLabelController = TextEditingController(
      text: hargaLabel.isEmpty ? HargaBawaan.label : hargaLabel,
    );
    _ketuaController = TextEditingController(
      text: data['ketua_sanggar']?.toString() ?? '',
    );
    _alamatSanggarController = TextEditingController(
      text: (data['alamat_sanggar'] ?? data['alamat'])?.toString() ?? '',
    );
    _alamatLatihanController = TextEditingController(
      text:
          (data['alamat_latihan'] ?? data['tempat_latihan'])?.toString() ?? '',
    );
    _namaPicController = TextEditingController(
      text: data['nama_pic']?.toString() ?? '',
    );
    final rawNumbers = WhatsAppHelper.parseRawNumbers(
      data['nomor_pic'] ??
          data['no_wa'] ??
          data['whatsapp'] ??
          data['no_telepon'],
      data['nomor_pic_2'] ?? data['no_wa_2'],
    );
    _nomorPicController = TextEditingController(text: rawNumbers.primary);
    _noWa2Controller = TextEditingController(text: rawNumbers.secondary);
    _deskripsiController = TextEditingController(
      text: data['deskripsi']?.toString() ?? '',
    );
    final rawLayanan = data['layanan'] ?? data['jasa_seni'];
    String initialLayanan = '';
    if (rawLayanan is List) {
      initialLayanan = rawLayanan
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .join(', ');
    } else if (rawLayanan != null) {
      String str = rawLayanan.toString().trim();
      if (str.startsWith('{') && str.endsWith('}')) {
        str = str.substring(1, str.length - 1);
      } else if (str.startsWith('[') && str.endsWith(']')) {
        str = str.substring(1, str.length - 1);
      }
      initialLayanan = str;
    }
    _layananController = TextEditingController(text: initialLayanan);

    _sosial = {
      for (final isian in isianSosialSanggar())
        isian.kolom: TextEditingController(
          text: data[isian.kolom]?.toString() ?? '',
        ),
    };

    final grade = data['grade']?.toString().toUpperCase() ?? 'A';
    _selectedGrade = (grade == 'A' || grade == 'B' || grade == 'C')
        ? grade
        : 'A';

    _wilayah = wilayahAwal(
      data['wilayah'],
      data['alamat_sanggar'] ?? data['alamat'],
    );

    _existingFotoUtamaUrl = data['foto_url']?.toString();
    _existingFotoKetuaUrl = data['foto_ketua_url']?.toString();
  }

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
    final sanggarId = widget.sanggar['id']?.toString() ?? 'unknown';
    final fileName = '$prefix-${DateTime.now().microsecondsSinceEpoch}.$ext';
    final path = 'sanggar/$sanggarId/$folder/$fileName';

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
      final sanggarId = widget.sanggar['id'];
      if (sanggarId == null) {
        throw Exception(
          tr('ID Sanggar tidak ditemukan', 'Studio ID not found'),
        );
      }

      String? fotoUtamaUrl = _existingFotoUtamaUrl;
      if (_fotoUtamaBytes != null) {
        fotoUtamaUrl = await _uploadImage(_fotoUtamaBytes!, 'utama', 'utama');
      }

      String? fotoKetuaUrl = _existingFotoKetuaUrl;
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
        'tagline': _taglineController.text.trim(),
        'harga_label': _hargaLabelController.text.trim().isEmpty
            ? null
            : _hargaLabelController.text.trim(),
        'ketua_sanggar': _ketuaController.text.trim(),
        'alamat_sanggar': _alamatSanggarController.text.trim(),
        'wilayah': _wilayah,
        'alamat_latihan': _alamatLatihanController.text.trim(),
        'nama_pic': _namaPicController.text.trim(),
        'nomor_pic': primaryWa,
        'nomor_pic_2': secondaryWa.isEmpty ? null : secondaryWa,
        'deskripsi': _deskripsiController.text.trim(),
        'layanan': layananList,
        for (final MapEntry(:key, :value) in _sosial.entries)
          key: value.text.trim(),
      };

      if (widget.bolehUbahGrade) {
        payload['grade'] = _selectedGrade;
      }

      if (fotoUtamaUrl != null) {
        payload['foto_url'] = fotoUtamaUrl;
      }
      if (fotoKetuaUrl != null) {
        payload['foto_ketua_url'] = fotoKetuaUrl;
      }

      await supabase.from('sanggar').update(payload).eq('id', sanggarId);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Perubahan data sanggar berhasil disimpan!',
              'Studio data changes saved successfully!',
            ),
          ),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error updating sanggar: ${e.toString()}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menyimpan perubahan: ${e.toString()}',
              'Failed to save changes: ${e.toString()}',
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
          tr('Edit Data Sanggar', 'Edit Studio Data'),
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
                if (widget.bolehUbahGrade)
                  _buildGradeDropdown()
                else
                  _buildReadOnlyGrade(),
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
                const SizedBox(height: 14),
                // Kelas kursus = baris paket_kursus (jadwal, harga, kuota),
                // dikelola di layar kursus yang sama dengan pengelola.
                OutlinedButton.icon(
                  onPressed: _bukaKelolaKursus,
                  icon: const Icon(Icons.school_outlined),
                  label: Text(tr('Kelola Daftar Kursus', 'Manage Course List')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: orange,
                    side: const BorderSide(color: orange),
                    minimumSize: const Size.fromHeight(44),
                  ),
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
                  existingUrl: _existingFotoUtamaUrl,
                  onPick: _pilihFotoUtama,
                ),
                const Divider(height: 28),
                _buildImagePickerRow(
                  label: tr('Foto Ketua / Pimpinan', 'Leader Photo'),
                  fileName: _fotoKetuaFileName,
                  bytes: _fotoKetuaBytes,
                  existingUrl: _existingFotoKetuaUrl,
                  onPick: _pilihFotoKetua,
                ),
              ],
            ),
            const SizedBox(height: 28),
            TombolGradien(
              memuat: _isLoading,
              onPressed: _simpan,
              child: Text(
                tr('Simpan Perubahan', 'Save Changes'),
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

  void _bukaKelolaKursus() {
    final id = widget.sanggar['id']?.toString();
    if (id == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KelolaKursusScreen(
          sanggarId: id,
          namaSanggar: _namaController.text.trim(),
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

  Widget _buildReadOnlyGrade() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Grade Sanggar', 'Studio Grade'),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF4B423B),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFFAF8F6),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFEAD7C2)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Grade $_selectedGrade',
                  style: const TextStyle(
                    color: orange,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                tr(
                  '(Ditetapkan oleh Dinas Kebudayaan)',
                  '(Set by the Culture Office)',
                ),
                style: const TextStyle(fontSize: 12, color: Color(0xFFA39A92)),
              ),
            ],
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
    String? existingUrl,
    required VoidCallback onPick,
  }) {
    Widget imagePreview;
    if (bytes != null) {
      imagePreview = GambarMemori(bytes);
    } else if (existingUrl != null && existingUrl.trim().isNotEmpty) {
      imagePreview = GambarJaringan(
        existingUrl,
        fit: BoxFit.cover,
        saatGagal: const Icon(
          Icons.broken_image_outlined,
          color: Color(0xFFA39A92),
          size: 30,
        ),
      );
    } else {
      imagePreview = const Icon(
        Icons.image_outlined,
        color: Color(0xFFA39A92),
        size: 30,
      );
    }

    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 70,
            height: 70,
            color: const Color(0xFFF3ECE6),
            child: imagePreview,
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
                    (existingUrl != null && existingUrl.isNotEmpty
                        ? tr('Foto saat ini tersimpan', 'Current photo saved')
                        : tr('Belum ada foto', 'No photo yet')),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFFA39A92)),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.photo_library_outlined, size: 16),
                label: Text(
                  existingUrl != null
                      ? tr('Ganti Foto', 'Change Photo')
                      : tr('Pilih Foto', 'Select Photo'),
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
