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
  late final TextEditingController _deskripsiController;
  late final TextEditingController _layananController;
  late final TextEditingController _hargaLabelController;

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
    _nomorPicController = TextEditingController(
      text:
          (data['nomor_pic'] ?? data['whatsapp'] ?? data['no_telepon'])
              ?.toString() ??
          '',
    );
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
    _deskripsiController.dispose();
    _layananController.dispose();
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memilih foto: $e')));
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
        SnackBar(content: Text('Gagal memilih foto pimpinan: $e')),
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
      if (sanggarId == null) throw Exception('ID Sanggar tidak ditemukan');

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
        'nomor_pic': _nomorPicController.text.trim(),
        'deskripsi': _deskripsiController.text.trim(),
        'layanan': layananList,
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
        const SnackBar(
          content: Text('Perubahan data sanggar berhasil disimpan!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan perubahan: $e'),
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
        title: const Text(
          'Edit Data Sanggar',
          style: TextStyle(fontWeight: FontWeight.w700),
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
              title: 'Informasi Utama',
              children: [
                _buildTextField(
                  controller: _namaController,
                  label: 'Nama Sanggar *',
                  hintText: 'Contoh: Sanggar Ayodya Pala',
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Nama sanggar wajib diisi'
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
                  label: 'Tagline / Slogan',
                  hintText:
                      'Contoh: Melestarikan Budaya dan Seni Tari Nusantara',
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _hargaLabelController,
                  label: 'Harga (teks tampilan)',
                  hintText: HargaBawaan.label,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: 'Pimpinan & Kontak PIC',
              children: [
                _buildTextField(
                  controller: _ketuaController,
                  label: 'Nama Ketua / Pimpinan Sanggar',
                  hintText: 'Contoh: Hj. Budi Hartati',
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _namaPicController,
                  label: 'Nama PIC / Admin',
                  hintText: 'Contoh: Rina Kusuma',
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _nomorPicController,
                  label: 'Nomor WhatsApp / Kontak',
                  hintText: 'Contoh: 081234567890',
                  keyboardType: TextInputType.phone,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: 'Alamat & Lokasi',
              children: [
                _buildTextField(
                  controller: _alamatSanggarController,
                  label: 'Alamat Sanggar / Sekretariat',
                  hintText: 'Alamat lengkap kantor sanggar...',
                  maxLines: 2,
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _alamatLatihanController,
                  label: 'Alamat Tempat Latihan',
                  hintText: 'Alamat studio / gedung tempat latihan...',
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
              title: 'Deskripsi & Layanan',
              children: [
                _buildTextField(
                  controller: _deskripsiController,
                  label: 'Deskripsi / Profil Sanggar',
                  hintText: 'Profil singkat, visi misi, sejarah sanggar...',
                  maxLines: 4,
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _layananController,
                  label: 'Daftar Layanan / Jasa Seni',
                  hintText:
                      'Contoh: Pentas Tari Tradisional, Tari Kreasi, Sewa Kostum, Pelatihan Tari',
                  maxLines: 2,
                ),
                const SizedBox(height: 14),
                // Kelas kursus = baris paket_kursus (jadwal, harga, kuota),
                // dikelola di layar kursus yang sama dengan pengelola.
                OutlinedButton.icon(
                  onPressed: _bukaKelolaKursus,
                  icon: const Icon(Icons.school_outlined),
                  label: const Text('Kelola Daftar Kursus'),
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
              title: 'Foto & Gambar',
              children: [
                _buildImagePickerRow(
                  label: 'Foto Utama / Banner',
                  fileName: _fotoUtamaFileName,
                  bytes: _fotoUtamaBytes,
                  existingUrl: _existingFotoUtamaUrl,
                  onPick: _pilihFotoUtama,
                ),
                const Divider(height: 28),
                _buildImagePickerRow(
                  label: 'Foto Ketua / Pimpinan',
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
              child: const Text(
                'Simpan Perubahan',
                style: TextStyle(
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
        const Text(
          'Grade Sanggar',
          style: TextStyle(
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
              const Text(
                '(Ditetapkan oleh Dinas Kebudayaan)',
                style: TextStyle(fontSize: 12, color: Color(0xFFA39A92)),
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
        const Text(
          'Grade Sanggar *',
          style: TextStyle(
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
          items: const [
            DropdownMenuItem(
              value: 'A',
              child: Text('Grade A (Tingkat Utama)'),
            ),
            DropdownMenuItem(
              value: 'B',
              child: Text('Grade B (Tingkat Menengah)'),
            ),
            DropdownMenuItem(
              value: 'C',
              child: Text('Grade C (Tingkat Dasar)'),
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
      imagePreview = Image.memory(bytes, fit: BoxFit.cover);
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
                        ? 'Foto saat ini tersimpan'
                        : 'Belum ada foto'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFFA39A92)),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.photo_library_outlined, size: 16),
                label: Text(
                  existingUrl != null ? 'Ganti Foto' : 'Pilih Foto',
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
