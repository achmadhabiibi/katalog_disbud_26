import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n/localized_text.dart';
import '../models/komunitas.dart';
import '../screens/location_picker_screen.dart';
import '../services/komunitas_service.dart';
import '../utils/pesan_galat.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/wilayah_filter.dart';

// ============================================================
// FORM KOMUNITAS (tambah & ubah)
// ============================================================
//
// [komunitas] null = tambah baru. Kembali (pop) dengan pesan sukses
// (String) bila tersimpan, supaya daftar memuat ulang & menampilkannya.
// ============================================================

class FormKomunitasScreen extends StatefulWidget {
  const FormKomunitasScreen({super.key, this.komunitas});

  final Komunitas? komunitas;

  @override
  State<FormKomunitasScreen> createState() => _FormKomunitasScreenState();
}

class _FormKomunitasScreenState extends State<FormKomunitasScreen> {
  static const Color orange = Color(0xFFFF7A00);
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  final _formKey = GlobalKey<FormState>();
  final _service = KomunitasService();

  late final TextEditingController _nama;
  late final TextEditingController _namaEn;
  late final TextEditingController _kategori;
  late final TextEditingController _kategoriEn;
  late final TextEditingController _ketua;
  late final TextEditingController _tahun;
  late final TextEditingController _anggota;
  late final TextEditingController _whatsapp;
  late final TextEditingController _email;
  late final TextEditingController _instagram;
  late final TextEditingController _alamat;
  late final TextEditingController _deskripsi;
  late final TextEditingController _deskripsiEn;

  String? _wilayah;
  double? _latitude;
  double? _longitude;
  bool _unggulan = false;

  Uint8List? _fotoBaru;
  bool _hapusFoto = false;
  bool _menyimpan = false;

  bool get _modeUbah => widget.komunitas != null;

  @override
  void initState() {
    super.initState();
    final k = widget.komunitas;
    _nama = TextEditingController(text: k?.namaKomunitas ?? '');
    _namaEn = TextEditingController(text: k?.namaKomunitasEn ?? '');
    _kategori = TextEditingController(text: k?.kategori.join(', ') ?? '');
    _kategoriEn = TextEditingController(text: k?.kategoriEn.join(', ') ?? '');
    _ketua = TextEditingController(text: k?.ketuaKomunitas ?? '');
    _tahun = TextEditingController(text: k?.tahunBerdiri?.toString() ?? '');
    _anggota = TextEditingController(text: k?.jumlahAnggota?.toString() ?? '');
    _whatsapp = TextEditingController(text: k?.nomorWhatsapp ?? '');
    _email = TextEditingController(text: k?.email ?? '');
    _instagram = TextEditingController(text: k?.instagram ?? '');
    _alamat = TextEditingController(text: k?.alamat ?? '');
    _deskripsi = TextEditingController(text: k?.deskripsi ?? '');
    _deskripsiEn = TextEditingController(text: k?.deskripsiEn ?? '');
    _wilayah = wilayahAwal(k?.wilayah, k?.alamat);
    _latitude = k?.latitude;
    _longitude = k?.longitude;
    _unggulan = k?.isUnggulan ?? false;
  }

  @override
  void dispose() {
    for (final c in [
      _nama,
      _namaEn,
      _kategori,
      _kategoriEn,
      _ketua,
      _tahun,
      _anggota,
      _whatsapp,
      _email,
      _instagram,
      _alamat,
      _deskripsi,
      _deskripsiEn,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ============================================================
  // FOTO
  // ============================================================

  Future<void> _pilihFoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (file == null) return;
      // readAsBytes (bukan path berkas): sama di web & mobile.
      final bytes = await file.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      setState(() {
        _fotoBaru = bytes;
        _hapusFoto = false;
      });
    } catch (e) {
      _pesan(
        '${tr('Foto tidak dapat dibuka', 'Photo could not be opened')}: '
        '${pesanGalatUmum(e)}',
        galat: true,
      );
    }
  }

  void _buangFoto() {
    setState(() {
      _fotoBaru = null;
      _hapusFoto = widget.komunitas?.fotoUrl != null;
    });
  }

  // ============================================================
  // LOKASI
  // ============================================================

  Future<void> _pilihLokasi() async {
    final alamat = _alamat.text.trim();
    final hasil = await Navigator.push<PickedLocation>(
      context,
      ruteRingan(
        (_) => LocationPickerScreen(
          initialAddress: alamat.isEmpty ? null : alamat,
          initialLatitude: _latitude,
          initialLongitude: _longitude,
        ),
      ),
    );
    if (hasil == null || !mounted) return;
    setState(() {
      _alamat.text = hasil.address;
      _latitude = hasil.latitude;
      _longitude = hasil.longitude;
      _wilayah ??= wilayahAwal(null, hasil.address);
    });
  }

  // ============================================================
  // SIMPAN
  // ============================================================

  static List<String> _pisahKoma(String teks) =>
      teks.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  /// "@akun", "instagram.com/akun/", "https://www.instagram.com/akun?x" -> "akun".
  static String _akunInstagram(String teks) {
    var t = teks.trim();
    final i = t.toLowerCase().indexOf('instagram.com/');
    if (i >= 0) t = t.substring(i + 'instagram.com/'.length);
    t = t.split(RegExp(r'[/?#]')).first;
    return t.startsWith('@') ? t.substring(1) : t;
  }

  Future<void> _simpan() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      _pesan(
        tr(
          'Periksa kembali isian yang ditandai merah.',
          'Please check the fields marked in red.',
        ),
        galat: true,
      );
      return;
    }

    final lama = widget.komunitas;
    final data = Komunitas(
      id: lama?.id,
      namaKomunitas: _nama.text.trim(),
      namaKomunitasEn: _namaEn.text,
      kategori: _pisahKoma(_kategori.text),
      kategoriEn: _pisahKoma(_kategoriEn.text),
      deskripsi: _deskripsi.text,
      deskripsiEn: _deskripsiEn.text,
      ketuaKomunitas: _ketua.text,
      tahunBerdiri: int.tryParse(_tahun.text.trim()),
      jumlahAnggota: int.tryParse(_anggota.text.trim()),
      nomorWhatsapp: _whatsapp.text,
      email: _email.text,
      instagram: _akunInstagram(_instagram.text),
      mediaSosial: lama?.mediaSosial ?? const {},
      alamat: _alamat.text,
      wilayah: _wilayah ?? wilayahAwal(null, _alamat.text),
      latitude: _latitude,
      longitude: _longitude,
      fotoUrl: lama?.fotoUrl,
      isUnggulan: _unggulan,
      createdAt: lama?.createdAt,
    );

    setState(() => _menyimpan = true);
    try {
      final hasil = _modeUbah
          ? await _service.updateKomunitas(
              data,
              fotoBaru: _fotoBaru,
              hapusFoto: _hapusFoto,
            )
          : await _service.createKomunitas(data, foto: _fotoBaru);
      if (!mounted) return;

      final nama = hasil.komunitas.namaKomunitas;
      var pesan = _modeUbah
          ? tr(
              'Komunitas "$nama" berhasil diperbarui.',
              'Community "$nama" was updated.',
            )
          : tr(
              'Komunitas "$nama" berhasil ditambahkan.',
              'Community "$nama" was added.',
            );
      if (!hasil.koordinatTersimpan) {
        pesan +=
            ' ${tr('Titik peta belum tersimpan: jalankan migrasi 20261015000000_komunitas_admin.sql.', 'Map point not saved: run the 20261015000000_komunitas_admin.sql migration.')}';
      }
      Navigator.pop(context, pesan);
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      _pesan(
        '${tr('Gagal menyimpan komunitas', 'Failed to save community')}: '
        '${pesanGalatUmum(e)}',
        galat: true,
      );
    }
  }

  void _pesan(String teks, {bool galat = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(teks),
          backgroundColor: galat ? Colors.red.shade700 : Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  // ============================================================
  // VALIDASI
  // ============================================================

  String? _wajib(String? v) => (v ?? '').trim().isEmpty
      ? tr('Nama komunitas wajib diisi', 'Community name is required')
      : null;

  String? _cekTahun(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final tahun = int.tryParse(t);
    if (tahun == null || tahun < 1900 || tahun > DateTime.now().year) {
      return tr(
        'Tahun antara 1900 dan ${DateTime.now().year}',
        'Year between 1900 and ${DateTime.now().year}',
      );
    }
    return null;
  }

  String? _cekAnggota(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final n = int.tryParse(t);
    return n == null || n < 0 ? tr('Isi dengan angka', 'Enter a number') : null;
  }

  String? _cekWhatsapp(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    // Boleh lebih dari satu nomor ("0813... - 0859..."); minimal satu
    // nomor yang masuk akal.
    final digit = t.replaceAll(RegExp(r'\D'), '');
    return digit.length < 9
        ? tr(
            'Nomor WhatsApp belum valid (min. 9 angka)',
            'Enter a valid WhatsApp number (min. 9 digits)',
          )
        : null;
  }

  String? _cekEmail(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
        ? null
        : tr('Format email belum valid', 'Enter a valid email address');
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
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textDark,
        title: Text(
          _modeUbah
              ? tr('Ubah Komunitas', 'Edit Community')
              : tr('Tambah Komunitas', 'Add Community'),
          style: const TextStyle(
            color: textDark,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                _buildFoto(),
                const SizedBox(height: 18),
                _judul(tr('Informasi Utama', 'Main Information')),
                _field(
                  _nama,
                  tr('Nama Komunitas *', 'Community Name *'),
                  Icons.groups_2_outlined,
                  validator: _wajib,
                ),
                _field(
                  _namaEn,
                  tr(
                    'Nama Komunitas (Bahasa Inggris)',
                    'Community Name (English)',
                  ),
                  Icons.translate,
                ),
                _field(
                  _kategori,
                  tr('Kategori / Jenis Musik', 'Category / Music Genre'),
                  Icons.category_outlined,
                  hint: tr(
                    'Pisahkan dengan koma, mis. Tanjidor, Gambang Kromong',
                    'Separate with commas, e.g. Tanjidor, Gambang Kromong',
                  ),
                ),
                _field(
                  _kategoriEn,
                  tr('Kategori (Bahasa Inggris)', 'Category (English)'),
                  Icons.translate,
                  hint: tr('Pisahkan dengan koma', 'Separate with commas'),
                ),
                _field(
                  _ketua,
                  tr('Ketua Komunitas', 'Community Leader'),
                  Icons.person_outline,
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _field(
                        _tahun,
                        tr('Tahun Berdiri', 'Year Founded'),
                        Icons.event_outlined,
                        angka: true,
                        validator: _cekTahun,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _field(
                        _anggota,
                        tr('Jumlah Anggota', 'Members'),
                        Icons.people_outline,
                        angka: true,
                        validator: _cekAnggota,
                      ),
                    ),
                  ],
                ),
                _kartu(
                  child: SwitchListTile(
                    value: _unggulan,
                    onChanged: (v) => setState(() => _unggulan = v),
                    activeThumbColor: orange,
                    title: Text(
                      tr('Komunitas Unggulan', 'Featured Community'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    subtitle: Text(
                      tr(
                        'Ditampilkan lebih dulu di katalog.',
                        'Shown first in the catalog.',
                      ),
                      style: const TextStyle(fontSize: 12, color: textGrey),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _judul(tr('Kontak', 'Contact')),
                _field(
                  _whatsapp,
                  tr('Nomor WhatsApp', 'WhatsApp Number'),
                  Icons.chat_outlined,
                  hint: '08xxxxxxxxxx',
                  keyboardType: TextInputType.phone,
                  validator: _cekWhatsapp,
                ),
                _field(
                  _email,
                  tr('Email', 'Email'),
                  Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: _cekEmail,
                ),
                _field(
                  _instagram,
                  tr('Instagram', 'Instagram'),
                  Icons.alternate_email,
                  hint: tr(
                    'Nama akun atau tautan profil',
                    'Username or profile link',
                  ),
                ),
                const SizedBox(height: 18),
                _judul(tr('Lokasi', 'Location')),
                _field(
                  _alamat,
                  tr('Alamat', 'Address'),
                  Icons.location_on_outlined,
                  maxLines: 3,
                  suffix: IconButton(
                    tooltip: tr('Pilih di peta', 'Pick on map'),
                    onPressed: _pilihLokasi,
                    icon: const Icon(Icons.map_outlined, color: orange),
                  ),
                ),
                _buildKoordinat(),
                const SizedBox(height: 12),
                WilayahDropdownField(
                  nilai: _wilayah,
                  onChanged: (v) => setState(() => _wilayah = v),
                ),
                const SizedBox(height: 18),
                _judul(tr('Deskripsi', 'Description')),
                _field(
                  _deskripsi,
                  tr('Deskripsi', 'Description'),
                  Icons.notes_outlined,
                  maxLines: 6,
                ),
                _field(
                  _deskripsiEn,
                  tr('Deskripsi (Bahasa Inggris)', 'Description (English)'),
                  Icons.translate,
                  maxLines: 6,
                ),
                const SizedBox(height: 10),
                TombolGradien(
                  onPressed: _simpan,
                  memuat: _menyimpan,
                  height: 52,
                  child: Text(
                    _modeUbah
                        ? tr('Simpan Perubahan', 'Save Changes')
                        : tr('Tambah Komunitas', 'Add Community'),
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFoto() {
    final urlLama = _hapusFoto ? null : widget.komunitas?.fotoUrl;
    final adaFoto = _fotoBaru != null || urlLama != null;
    final kosong = Container(
      color: orange.withValues(alpha: 0.08),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.add_photo_alternate_outlined,
            color: orange,
            size: 34,
          ),
          const SizedBox(height: 6),
          Text(
            tr('Tambah foto komunitas', 'Add community photo'),
            style: const TextStyle(color: textGrey, fontSize: 12.5),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Material(
              color: Colors.white,
              child: InkWell(
                onTap: _menyimpan ? null : _pilihFoto,
                child: _fotoBaru != null
                    ? GambarMemori(_fotoBaru!)
                    : urlLama != null
                    ? GambarJaringan(urlLama, saatGagal: kosong)
                    : kosong,
              ),
            ),
          ),
        ),
        if (adaFoto)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _menyimpan ? null : _pilihFoto,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(tr('Ganti foto', 'Change photo')),
                style: TextButton.styleFrom(foregroundColor: orange),
              ),
              TextButton.icon(
                onPressed: _menyimpan ? null : _buangFoto,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(tr('Hapus foto', 'Remove photo')),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildKoordinat() {
    final ada = _latitude != null && _longitude != null;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Icon(
            ada ? Icons.pin_drop : Icons.pin_drop_outlined,
            size: 16,
            color: ada ? orange : textGrey,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              ada
                  ? '${_latitude!.toStringAsFixed(5)}, '
                        '${_longitude!.toStringAsFixed(5)}'
                  : tr(
                      'Titik peta belum dipilih (opsional)',
                      'No map point selected (optional)',
                    ),
              style: TextStyle(fontSize: 12, color: ada ? textDark : textGrey),
            ),
          ),
          if (ada)
            TextButton(
              onPressed: () => setState(() {
                _latitude = null;
                _longitude = null;
              }),
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              child: Text(tr('Hapus titik', 'Clear point')),
            )
          else
            TextButton(
              onPressed: _pilihLokasi,
              style: TextButton.styleFrom(foregroundColor: orange),
              child: Text(tr('Pilih di peta', 'Pick on map')),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // KOMPONEN
  // ============================================================

  Widget _judul(String teks) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 10),
      child: Text(
        teks,
        style: const TextStyle(
          color: textDark,
          fontSize: 15,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _kartu({required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    bool angka = false,
    FormFieldValidator<String>? validator,
    Widget? suffix,
  }) {
    OutlineInputBorder tepi(Color warna, [double tebal = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: warna, width: tebal),
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        enabled: !_menyimpan,
        keyboardType: angka ? TextInputType.number : keyboardType,
        inputFormatters: angka
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        textInputAction: maxLines > 1
            ? TextInputAction.newline
            : TextInputAction.next,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon, color: orange),
          suffixIcon: suffix,
          alignLabelWithHint: maxLines > 1,
          filled: true,
          fillColor: Colors.white,
          border: tepi(Colors.grey.shade200),
          enabledBorder: tepi(Colors.grey.shade200),
          disabledBorder: tepi(Colors.grey.shade200),
          focusedBorder: tepi(orange, 1.5),
          errorBorder: tepi(Colors.red.shade300),
          focusedErrorBorder: tepi(Colors.red.shade400, 1.5),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 15,
          ),
        ),
      ),
    );
  }
}
