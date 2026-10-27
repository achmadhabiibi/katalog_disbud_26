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

class FotoGaleriKomunitas {
  const FotoGaleriKomunitas({
    this.id,
    this.fotoUrl,
    this.bytes,
    required this.kategori,
    this.urutan = 0,
  });

  final String? id;
  final String? fotoUrl;
  final Uint8List? bytes;
  final String kategori;
  final int urutan;

  bool get isPersisted => id != null && fotoUrl != null;
}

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
  late final TextEditingController _facebook;
  late final TextEditingController _tiktok;
  late final TextEditingController _youtube;
  late final TextEditingController _contactPerson;
  late final TextEditingController _alatMusik;
  late final TextEditingController _alamat;
  late final TextEditingController _deskripsi;
  late final TextEditingController _deskripsiEn;
  late final TextEditingController _layanan;
  late final TextEditingController _pengalaman;
  late final TextEditingController _prestasi;

  String? _wilayah;
  double? _latitude;
  double? _longitude;
  bool _unggulan = false;
  bool _verified = false;
  final List<String> _genreTags = [];
  final List<String> _instrumentTags = [];
  static const List<String> _kategoriFoto = [
    'Foto Grup',
    'Penampilan',
    'Instrumen',
    'Latihan',
    'Ketua',
    'Logo',
  ];
  final Map<String, List<FotoGaleriKomunitas>> _fotoGaleri = {
    for (final k in _kategoriFoto) k: [],
  };
  String? _mengunggahKategori;
  bool _memuatGaleri = false;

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
    _kategori = TextEditingController();
    _kategoriEn = TextEditingController(text: k?.kategoriEn.join(', ') ?? '');
    _genreTags.addAll(k?.kategori ?? const []);
    _alatMusik = TextEditingController();
    _instrumentTags.addAll(k?.alatMusik ?? const []);
    _ketua = TextEditingController(text: k?.ketuaKomunitas ?? '');
    _tahun = TextEditingController(text: k?.tahunBerdiri?.toString() ?? '');
    _anggota = TextEditingController(text: k?.jumlahAnggota?.toString() ?? '');
    _whatsapp = TextEditingController(text: k?.nomorWhatsapp ?? '');
    _email = TextEditingController(text: k?.email ?? '');
    _instagram = TextEditingController(text: k?.instagram ?? '');
    _facebook = TextEditingController(
      text: k?.mediaSosial['facebook']?.toString() ?? '',
    );
    _tiktok = TextEditingController(
      text: k?.mediaSosial['tiktok']?.toString() ?? '',
    );
    _youtube = TextEditingController(
      text: k?.mediaSosial['youtube']?.toString() ?? '',
    );
    _contactPerson = TextEditingController(text: k?.namaKontakPic ?? '');
    _alamat = TextEditingController(text: k?.alamat ?? '');
    _deskripsi = TextEditingController(text: k?.deskripsi ?? '');
    _deskripsiEn = TextEditingController(text: k?.deskripsiEn ?? '');
    _layanan = TextEditingController(text: k?.layanan.join('\n') ?? '');
    _pengalaman = TextEditingController(
      text: k?.pengalamanBerkesenian.join('\n') ?? '',
    );
    _prestasi = TextEditingController(text: k?.prestasiPenghargaan ?? '');
    _wilayah = wilayahAwal(k?.wilayah, k?.alamat);
    _latitude = k?.latitude;
    _longitude = k?.longitude;
    _unggulan = k?.isUnggulan ?? false;
    _verified = k?.isVerified ?? false;

    if (_modeUbah) {
      _muatFotoGaleri();
    }
  }

  Future<void> _muatFotoGaleri() async {
    final id = widget.komunitas?.id;
    if (id == null) return;
    setState(() => _memuatGaleri = true);
    try {
      final rows = await _service.fetchCommunityPhotos(id);
      if (!mounted) return;
      setState(() {
        for (final k in _kategoriFoto) {
          _fotoGaleri[k] = [];
        }
        for (final row in rows) {
          final kat = _tentukanKategoriFoto(row);
          _fotoGaleri.putIfAbsent(kat, () => []).add(
            FotoGaleriKomunitas(
              id: row['id']?.toString(),
              fotoUrl: row['foto_url']?.toString(),
              kategori: kat,
              urutan: (row['urutan'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      });
    } catch (e) {
      debugPrint('[FormKomunitas] Gagal memuat foto galeri: $e');
    } finally {
      if (mounted) setState(() => _memuatGaleri = false);
    }
  }

  static String _tentukanKategoriFoto(Map<String, dynamic> row) {
    final kat = (row['kategori'] ?? row['keterangan'])?.toString().trim() ?? '';
    for (final k in _kategoriFoto) {
      if (k.toLowerCase() == kat.toLowerCase()) return k;
    }
    for (final k in _kategoriFoto) {
      if (kat.toLowerCase().contains(k.toLowerCase())) return k;
    }
    final jenis = row['jenis_foto']?.toString().toLowerCase() ?? '';
    if (jenis == 'alat_musik' ||
        jenis.contains('alat') ||
        jenis.contains('instrumen')) {
      return 'Instrumen';
    }
    return 'Foto Grup';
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
      _facebook,
      _tiktok,
      _youtube,
      _contactPerson,
      _alatMusik,
      _alamat,
      _deskripsi,
      _deskripsiEn,
      _layanan,
      _pengalaman,
      _prestasi,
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

  Future<void> _pilihFotoGaleri(String kategori) async {
    try {
      final files = await ImagePicker().pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (files.isEmpty) return;
      final bytesList = await Future.wait(files.map((file) => file.readAsBytes()));
      final validBytes = bytesList.where((value) => value.isNotEmpty).toList();
      if (validBytes.isEmpty || !mounted) return;

      if (_modeUbah && widget.komunitas?.id != null) {
        setState(() => _mengunggahKategori = kategori);
        try {
          final communityId = widget.komunitas!.id!;
          final photosToUpload = [
            for (final bytes in validBytes) (bytes: bytes, kategori: kategori),
          ];
          final insertedRows = await _service.uploadCommunityPhotos(
            communityId,
            photosToUpload,
          );
          if (!mounted) return;
          setState(() {
            for (final row in insertedRows) {
              final kat = _tentukanKategoriFoto(row);
              _fotoGaleri.putIfAbsent(kat, () => []).add(
                FotoGaleriKomunitas(
                  id: row['id']?.toString(),
                  fotoUrl: row['foto_url']?.toString(),
                  kategori: kat,
                  urutan: (row['urutan'] as num?)?.toInt() ?? 0,
                ),
              );
            }
          });
          _pesan(
            tr(
              '${insertedRows.length} foto berhasil diunggah.',
              '${insertedRows.length} photos uploaded successfully.',
            ),
          );
        } catch (e) {
          if (!mounted) return;
          _pesan(
            '${tr('Gagal mengunggah foto', 'Failed to upload photo')}: '
            '${pesanGalatUmum(e)}',
            galat: true,
          );
        } finally {
          if (mounted) setState(() => _mengunggahKategori = null);
        }
      } else {
        setState(() {
          for (final bytes in validBytes) {
            _fotoGaleri.putIfAbsent(kategori, () => []).add(
              FotoGaleriKomunitas(bytes: bytes, kategori: kategori),
            );
          }
        });
      }
    } catch (e) {
      _pesan(
        '${tr('Foto tidak dapat dibuka', 'Photo could not be opened')}: '
        '${pesanGalatUmum(e)}',
        galat: true,
      );
    }
  }

  Future<void> _hapusFotoGaleriItem(FotoGaleriKomunitas item) async {
    final photoId = item.id;
    final photoUrl = item.fotoUrl;
    if (photoId == null || photoUrl == null) {
      setState(() {
        _fotoGaleri[item.kategori]?.remove(item);
      });
      return;
    }

    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Hapus Foto?', 'Delete Photo?')),
        content: Text(
          tr(
            'Foto galeri ini akan dihapus secara permanen.',
            'This gallery photo will be permanently deleted.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;

    try {
      await _service.deleteCommunityPhoto(photoId, photoUrl);
      if (!mounted) return;
      setState(() {
        _fotoGaleri[item.kategori]?.remove(item);
      });
      _pesan(tr('Foto berhasil dihapus.', 'Photo deleted successfully.'));
    } catch (e) {
      if (!mounted) return;
      _pesan(
        '${tr('Gagal menghapus foto', 'Failed to delete photo')}: '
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

  static List<String> _pisahDaftar(String teks) => teks
      .split(RegExp(r'[,;\n]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  void _agregarTag(TextEditingController controller, List<String> tags) {
    final nuevos = _pisahKoma(controller.text);
    if (nuevos.isEmpty) return;
    setState(() {
      for (final tag in nuevos) {
        if (!tags.any((e) => e.toLowerCase() == tag.toLowerCase())) {
          tags.add(tag);
        }
      }
      controller.clear();
    });
  }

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
      kategori: List.of(_genreTags),
      kategoriEn: _pisahKoma(_kategoriEn.text),
      deskripsi: _deskripsi.text,
      deskripsiEn: _deskripsiEn.text,
      ketuaKomunitas: _ketua.text,
      tahunBerdiri: int.tryParse(_tahun.text.trim()),
      jumlahAnggota: int.tryParse(_anggota.text.trim()),
      nomorWhatsapp: _whatsapp.text,
      namaKontakPic: _contactPerson.text,
      email: _email.text,
      instagram: _akunInstagram(_instagram.text),
      mediaSosial: {
        ...?lama?.mediaSosial,
        'facebook': _facebook.text.trim(),
        'tiktok': _tiktok.text.trim(),
        'youtube': _youtube.text.trim(),
      }..removeWhere((_, value) => value.toString().trim().isEmpty),
      alamat: _alamat.text,
      wilayah: _wilayah ?? wilayahAwal(null, _alamat.text),
      latitude: _latitude,
      longitude: _longitude,
      fotoUrl: lama?.fotoUrl,
      alatMusik: List.of(_instrumentTags),
      layanan: _pisahDaftar(_layanan.text),
      pengalamanBerkesenian: _pisahDaftar(_pengalaman.text),
      prestasiPenghargaan: _prestasi.text,
      isUnggulan: _unggulan,
      isVerified: _verified,
      isPublished: true,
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

      String? gagalFoto;
      final fotoBelumTersimpan = [
        for (final entry in _fotoGaleri.entries)
          for (final item in entry.value)
            if (!item.isPersisted && item.bytes != null)
              (bytes: item.bytes!, kategori: item.kategori),
      ];
      if (fotoBelumTersimpan.isNotEmpty) {
        try {
          final communityId = hasil.komunitas.id;
          if (communityId == null) {
            throw StateError(
              tr(
                'ID komunitas tidak dikembalikan setelah disimpan.',
                'The saved community did not return an ID.',
              ),
            );
          }
          await _service.uploadCommunityPhotos(communityId, fotoBelumTersimpan);
        } catch (e) {
          gagalFoto = pesanGalatUmum(e);
        }
      }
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
      if (gagalFoto != null) {
        pesan +=
            ' ${tr('Profil tersimpan dan sudah dipublikasikan, tetapi foto tambahan gagal diunggah:', 'Profile saved and published, but additional photos failed to upload:')} $gagalFoto';
      }
      if (!mounted) return;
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
                const SizedBox(height: 8),
                _buildCommunityGallery(),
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
                _buildTagSelector(
                  _kategori,
                  _genreTags,
                  tr('Genre / Kategori Musik', 'Music Genres / Category'),
                  Icons.category_outlined,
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
                _buildTagSelector(
                  _alatMusik,
                  _instrumentTags,
                  tr('Instrumen yang Dikuasai', 'Instruments'),
                  Icons.music_note_outlined,
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final tahun = _field(
                      _tahun,
                      tr('Tahun Berdiri', 'Year Founded'),
                      Icons.event_outlined,
                      angka: true,
                      validator: _cekTahun,
                    );
                    final anggota = _field(
                      _anggota,
                      tr('Jumlah Anggota', 'Members'),
                      Icons.people_outline,
                      angka: true,
                      validator: _cekAnggota,
                    );
                    if (constraints.maxWidth < 440) {
                      return Column(children: [tahun, anggota]);
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: tahun),
                        const SizedBox(width: 12),
                        Expanded(child: anggota),
                      ],
                    );
                  },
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
                _kartu(
                  child: SwitchListTile(
                    value: _verified,
                    onChanged: (v) => setState(() => _verified = v),
                    activeThumbColor: orange,
                    title: Text(
                      tr('Terverifikasi', 'Verified'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _judul(tr('Kontak', 'Contact')),
                _field(
                  _contactPerson,
                  tr('Nama PIC / Kontak Person', 'Contact Person'),
                  Icons.person_pin_outlined,
                ),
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
                _field(
                  _tiktok,
                  tr('TikTok', 'TikTok'),
                  Icons.video_library_outlined,
                  keyboardType: TextInputType.url,
                ),
                _field(
                  _facebook,
                  tr('Facebook', 'Facebook'),
                  Icons.public,
                  keyboardType: TextInputType.url,
                ),
                _field(
                  _youtube,
                  tr('YouTube', 'YouTube'),
                  Icons.smart_display_outlined,
                  keyboardType: TextInputType.url,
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
                _field(
                  _layanan,
                  tr('Karya & Layanan Musik', 'Music Works & Services'),
                  Icons.library_music_outlined,
                  maxLines: 4,
                  hint: tr(
                    'Satu layanan per baris, mis. Pertunjukan, Workshop',
                    'One service per line, e.g. Performances, Workshops',
                  ),
                ),
                _field(
                  _pengalaman,
                  tr('Pengalaman Berkesenian', 'Artistic Experience'),
                  Icons.history_edu_outlined,
                  maxLines: 4,
                  hint: tr('Satu pengalaman per baris', 'One item per line'),
                ),
                _field(
                  _prestasi,
                  tr('Prestasi / Penghargaan', 'Achievements / Awards'),
                  Icons.emoji_events_outlined,
                  maxLines: 4,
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

  Widget _buildCommunityGallery() {
    return _kartu(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Karya & Foto Komunitas', 'Community Photos & Portfolio'),
                    style: const TextStyle(
                      color: textDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (_memuatGaleri)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: orange,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                'Pilih satu kategori untuk mengunggah beberapa foto sekaligus.',
                'Choose a category to upload multiple photos at once.',
              ),
              style: const TextStyle(color: textGrey, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kategori in _kategoriFoto)
                  OutlinedButton.icon(
                    onPressed: _menyimpan || _mengunggahKategori != null
                        ? null
                        : () => _pilihFotoGaleri(kategori),
                    icon: _mengunggahKategori == kategori
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: orange,
                            ),
                          )
                        : const Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 17,
                          ),
                    label: Text(
                      '$kategori (${_fotoGaleri[kategori]?.length ?? 0})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
            for (final entry in _fotoGaleri.entries)
              if (entry.value.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '${entry.key} (${entry.value.length})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in entry.value)
                      SizedBox(
                        width: 76,
                        height: 76,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: item.isPersisted && item.fotoUrl != null
                                  ? GambarJaringan(
                                      item.fotoUrl!,
                                      saatGagal: Container(
                                        color: orange.withValues(alpha: 0.1),
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.broken_image_outlined,
                                          color: textGrey,
                                          size: 20,
                                        ),
                                      ),
                                    )
                                  : item.bytes != null
                                  ? Image.memory(
                                      item.bytes!,
                                      fit: BoxFit.cover,
                                    )
                                  : Container(color: Colors.grey.shade200),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: InkWell(
                                onTap: _menyimpan || _mengunggahKategori != null
                                    ? null
                                    : () => _hapusFotoGaleriItem(item),
                                child: const CircleAvatar(
                                  radius: 11,
                                  backgroundColor: Colors.black54,
                                  child: Icon(
                                    Icons.close,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildTagSelector(
    TextEditingController controller,
    List<String> tags,
    String label,
    IconData icon,
  ) {
    return _kartu(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 0,
                  children: [
                    for (final tag in tags)
                      InputChip(
                        label: Text(tag, overflow: TextOverflow.ellipsis),
                        onDeleted: _menyimpan
                            ? null
                            : () => setState(() => tags.remove(tag)),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
            TextField(
              controller: controller,
              enabled: !_menyimpan,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _agregarTag(controller, tags),
              decoration: InputDecoration(
                labelText: label,
                prefixIcon: Icon(icon),
                hintText: tr(
                  'Ketik lalu tekan Enter untuk menambahkan',
                  'Type and press Enter to add',
                ),
                suffixIcon: IconButton(
                  tooltip: tr('Tambah', 'Add'),
                  onPressed: _menyimpan
                      ? null
                      : () => _agregarTag(controller, tags),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ),
            ),
          ],
        ),
      ),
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
