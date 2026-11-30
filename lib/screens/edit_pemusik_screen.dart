import 'package:flutter/material.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../admin/admin_upload_gambar_pemusik_screen.dart';
import '../admin/kelola_produk_pemusik_screen.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/input_daftar_chip.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/wilayah_filter.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// FORM PROFIL PEMUSIK (tambah & edit)
// ============================================================
//
// Satu form untuk Admin Pusat (Admin > Pemusik, semua pemusik) dan
// pengelola pemusik (Dashboard Pemusik, [modePengelola]: hanya
// pemusiknya sendiri, dibatasi RLS migrasi 20261016000500).
//
// [pemusik] null = tambah pemusik baru. Setelah tersimpan, layar
// berpindah ke mode edit supaya karya & jasa langsung bisa ditambah
// di bagian bawah (KaryaPemusikPanel).
// ============================================================

class EditPemusikScreen extends StatefulWidget {
  final Map<String, dynamic>? pemusik;

  /// true: dibuka pengelola pemusik dari Dashboard Pemusik.
  final bool modePengelola;

  const EditPemusikScreen({
    super.key,
    this.pemusik,
    this.modePengelola = false,
  });

  @override
  State<EditPemusikScreen> createState() => _EditPemusikScreenState();
}

class _EditPemusikScreenState extends State<EditPemusikScreen> {
  static const Color orange = Color(0xFFD9531E);
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  final SupabaseClient supabase = Supabase.instance.client;

  /// Kolom teks tabel pemusik yang diisi lewat TextField.
  static const _kolomTeks = [
    'nama_musisi',
    'nama_musisi_en',
    'nama_panggung',
    'nama_panggung_en',
    'harga_label',
    'jenis_pemusik',
    'organisasi',
    'alamat_lengkap',
    'alamat_lengkap_en',
    'kontak_wa',
    'email',
    'deskripsi_biografi',
    'deskripsi_biografi_en',
    'prestasi_penghargaan',
    'prestasi_penghargaan_en',
    'link_instagram',
    'link_facebook',
    'link_tiktok',
    'link_youtube',
    'link_dokumentasi',
  ];

  /// Kolom array (text[] / jsonb) -> true bila "a, b" dipecah per koma.
  static const _kolomDaftar = {
    'genre_musik': true,
    'genre_musik_en': true,
    'alat_musik': true,
    'alat_musik_en': true,
    'layanan': true,
    'layanan_en': true,
    'pengalaman_berkesenian': false,
    'pengalaman_berkesenian_en': false,
  };

  late final Map<String, TextEditingController> _teks;
  late final Map<String, DaftarChipController> _daftar;

  /// id pemusik; null selama pemusik baru belum tersimpan.
  String? _id;
  String? fotoUrl;
  String? wilayah;
  bool loading = false;

  bool get _modeTambah => _id == null;

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    final data = widget.pemusik ?? const <String, dynamic>{};
    _id = data['id']?.toString();
    wilayah = wilayahAwal(data['wilayah'], data['alamat_lengkap']);

    final foto = _stringValue(data['foto_profil_url']).trim();
    fotoUrl = foto.isEmpty ? null : foto;

    _teks = {
      for (final kolom in _kolomTeks)
        kolom: TextEditingController(text: _stringValue(data[kolom])),
    };
    // Kosong -> diisi awal harga bawaan; teks tersimpan tampil apa adanya.
    if (_teks['harga_label']!.text.trim().isEmpty) {
      _teks['harga_label']!.text = HargaBawaan.label;
    }

    _daftar = {
      for (final MapEntry(key: kolom, value: pisahKoma) in _kolomDaftar.entries)
        kolom: DaftarChipController(data[kolom], pisahKoma: pisahKoma),
    };
  }

  // ============================================================
  // HELPER
  // ============================================================

  String _stringValue(dynamic value) => value?.toString() ?? '';

  String _nilai(String kolom) => _teks[kolom]!.text.trim();

  // ============================================================
  // SIMPAN DATA
  // ============================================================

  String? _validasi() {
    if (_nilai('nama_musisi').isEmpty) {
      return tr('Nama musisi wajib diisi.', 'Musician name is required.');
    }

    final email = _nilai('email');
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return tr('Format email tidak valid.', 'Invalid email format.');
    }

    final dokumentasi = _nilai('link_dokumentasi');
    if (dokumentasi.isNotEmpty && !dokumentasi.startsWith('http')) {
      return tr(
        'Link dokumentasi harus berupa URL (https://...).',
        'The documentation link must be a URL (https://...).',
      );
    }

    return null;
  }

  Map<String, dynamic> _payload() {
    final alamat = _nilai('alamat_lengkap');
    return {
      for (final kolom in _kolomTeks) kolom: _nilai(kolom),
      for (final kolom in _kolomDaftar.keys) kolom: _daftar[kolom]!.ambil(),
      'harga_label': _nilai('harga_label').isEmpty
          ? null
          : _nilai('harga_label'),
      // Belum dipilih -> tebak dari alamat (null bila tak menyebut wilayah).
      'wilayah': wilayah ?? wilayahAwal(null, alamat),
    };
  }

  Future<void> _simpan() async {
    final galat = _validasi();
    if (galat != null) {
      _showMessage(galat, error: true);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => loading = true);

    try {
      final payload = _payload();

      if (_modeTambah) {
        final baru = await supabase
            .from('pemusik')
            .insert(payload)
            .select('id')
            .single();

        if (!mounted) return;

        // Tetap di layar ini (mode edit) agar karya & jasa bisa langsung
        // ditambahkan di bagian bawah.
        setState(() => _id = baru['id'].toString());
        _showMessage(
          tr(
            'Pemusik berhasil ditambahkan. Lanjutkan dengan menambah karya '
                '& jasa di bawah.',
            'Musician added. Continue by adding works & services below.',
          ),
        );
        return;
      }

      final updated = await supabase
          .from('pemusik')
          .update(payload)
          .eq('id', _id!)
          .select('id');
      if (updated.isEmpty) {
        throw Exception(
          tr(
            'Data pemusik tidak tersimpan. Periksa izin akun.',
            'Musician data was not saved. Check account permissions.',
          ),
        );
      }

      final refreshed = await supabase
          .from('pemusik')
          .select('*')
          .eq('id', _id!)
          .single();

      if (!mounted) return;

      _showMessage(
        tr(
          'Data pemusik berhasil diperbarui.',
          'Musician data updated successfully.',
        ),
      );

      Navigator.pop(context, Map<String, dynamic>.from(refreshed));
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        tr(
          'Gagal menyimpan data pemusik:\n${pesanGalatUmum(e)}',
          'Failed to save musician data:\n${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _kelolaFoto() async {
    final id = _id;
    if (id == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminUploadGambarPemusikScreen(
          pemusikId: id,
          namaPemusik: _nilai('nama_musisi'),
        ),
      ),
    );

    try {
      final row = await supabase
          .from('pemusik')
          .select('foto_profil_url')
          .eq('id', id)
          .maybeSingle();
      final profil = row?['foto_profil_url']?.toString().trim() ?? '';
      final foto = profil;
      if (mounted) setState(() => fotoUrl = foto.isEmpty ? null : foto);
    } catch (_) {
      // Pratinjau foto saja; data form tidak terpengaruh.
    }
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    for (final c in _teks.values) {
      c.dispose();
    }
    for (final c in _daftar.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final judul = _modeTambah
        ? tr('Tambah Pemusik', 'Add Musician')
        : widget.modePengelola
        ? tr('Profil Saya', 'My Profile')
        : tr('Edit Pemusik', 'Edit Musician');

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textDark,
        title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),

      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: SizedBox(
            height: 54,
            child: TombolGradien.ikon(
              onPressed: _simpan,
              memuat: loading,
              height: 54,
              icon: const Icon(Icons.save_outlined),
              label: Text(
                _modeTambah
                    ? tr('Simpan Pemusik', 'Save Musician')
                    : tr('Simpan Profil', 'Save Profile'),
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ),
        ),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ======================================================
            // FOTO
            // ======================================================
            _sectionTitle(tr('Foto Profil Pemusik', 'Musician Profile Photo')),

            const SizedBox(height: 10),

            Row(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFECE4DC)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: fotoUrl != null
                      ? GambarJaringan(
                          fotoUrl!,
                          lebarTampil: 192,
                          tinggiTampil: 192,
                          saatGagal: _fotoPlaceholder(),
                        )
                      : _fotoPlaceholder(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(
                      'Foto persegi ini digunakan sebagai avatar profil pemusik. Foto utama & galeri dikelola terpisah.',
                      'This square photo is used as the musician profile avatar. Main photo & gallery are managed separately.',
                    ),
                    style: const TextStyle(color: textGrey, height: 1.4),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            if (!widget.modePengelola && !_modeTambah)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _kelolaFoto,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: Text(tr('Kelola Foto', 'Manage Photos')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: orange,
                    side: const BorderSide(color: orange),
                  ),
                ),
              )
            else
              _info(
                widget.modePengelola
                    ? tr(
                        'Foto profil diatur oleh Admin Dinas. Hubungi admin '
                            'untuk mengganti foto.',
                        'The profile photo is managed by the Culture Office admin. Contact the admin to change it.',
                      )
                    : tr(
                        'Foto dapat dikelola setelah pemusik disimpan.',
                        'Photos can be managed once the musician is saved.',
                      ),
              ),

            const SizedBox(height: 28),

            // ======================================================
            // INFORMASI DASAR
            // ======================================================
            _sectionTitle(tr('Informasi Dasar', 'Basic Information')),

            const SizedBox(height: 14),

            _field(
              'nama_musisi',
              label: tr('Nama Musisi *', 'Musician Name *'),
              icon: Icons.person_outline,
            ),
            const SizedBox(height: 10),
            _field(
              'nama_musisi_en',
              label: tr('Nama Musisi — English', 'Musician Name — English'),
              icon: Icons.translate,
            ),

            const SizedBox(height: 16),

            _field(
              'nama_panggung',
              label: tr('Nama Panggung', 'Stage Name'),
              icon: Icons.star_outline,
              hint: tr('Opsional', 'Optional'),
            ),
            const SizedBox(height: 10),
            _field(
              'nama_panggung_en',
              label: tr('Nama Panggung — English', 'Stage Name — English'),
              icon: Icons.translate,
              hint: tr('Opsional', 'Optional'),
            ),

            const SizedBox(height: 16),

            _field(
              'jenis_pemusik',
              label: tr('Jenis Pemusik', 'Musician Type'),
              icon: Icons.music_note_outlined,
              hint: tr(
                'Contoh: Solo, Duo, Band, Orkes',
                'Example: Solo, Duo, Band, Orchestra',
              ),
            ),

            const SizedBox(height: 16),

            _field(
              'organisasi',
              label: tr('Sanggar / Organisasi', 'Studio / Organization'),
              icon: Icons.groups_outlined,
              hint: tr(
                'Contoh: Sanggar Widya Pelangi',
                'Example: Sanggar Widya Pelangi',
              ),
            ),

            const SizedBox(height: 16),

            _field(
              'harga_label',
              label: tr('Harga (teks tampilan)', 'Price (display text)'),
              icon: Icons.payments_outlined,
              hint: HargaBawaan.label,
            ),

            const SizedBox(height: 25),

            // ======================================================
            // MUSIK
            // ======================================================
            _sectionTitle(tr('Informasi Musik', 'Music Information')),

            const SizedBox(height: 14),

            _daftarField(
              'genre_musik',
              label: tr('Genre Musik', 'Music Genre'),
              icon: Icons.library_music_outlined,
            ),
            const SizedBox(height: 10),
            _daftarField(
              'genre_musik_en',
              label: tr('Genre Musik — English', 'Music Genre — English'),
              icon: Icons.translate,
            ),

            const SizedBox(height: 16),

            _daftarField(
              'alat_musik',
              label: tr('Alat Musik', 'Musical Instruments'),
              icon: Icons.piano_outlined,
            ),
            const SizedBox(height: 10),
            _daftarField(
              'alat_musik_en',
              label: tr(
                'Alat Musik — English',
                'Musical Instruments — English',
              ),
              icon: Icons.translate,
            ),

            const SizedBox(height: 16),

            _daftarField(
              'layanan',
              label: tr('Layanan', 'Services'),
              icon: Icons.work_outline,
            ),
            const SizedBox(height: 10),
            _daftarField(
              'layanan_en',
              label: tr('Layanan — English', 'Services — English'),
              icon: Icons.translate,
            ),

            const SizedBox(height: 25),

            // ======================================================
            // KONTAK
            // ======================================================
            _sectionTitle(tr('Kontak & Lokasi', 'Contact & Location')),

            const SizedBox(height: 14),

            _field(
              'kontak_wa',
              label: tr('Kontak WhatsApp', 'WhatsApp Contact'),
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              hint: '08xxxxxxxxxx',
            ),

            const SizedBox(height: 16),

            _field(
              'email',
              label: 'Email',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),

            const SizedBox(height: 16),

            _field(
              'alamat_lengkap',
              label: tr('Alamat Lengkap', 'Full Address'),
              icon: Icons.location_on_outlined,
              maxLines: 2,
            ),
            const SizedBox(height: 10),
            _field(
              'alamat_lengkap_en',
              label: tr('Alamat Lengkap — English', 'Full Address — English'),
              icon: Icons.translate,
              maxLines: 2,
            ),

            const SizedBox(height: 16),

            WilayahDropdownField(
              nilai: wilayah,
              onChanged: (v) => setState(() => wilayah = v),
            ),

            const SizedBox(height: 25),

            // ======================================================
            // MEDIA SOSIAL & DOKUMENTASI
            // ======================================================
            _sectionTitle(
              tr('Media Sosial & Dokumentasi', 'Social Media & Documentation'),
            ),

            const SizedBox(height: 14),

            _field(
              'link_instagram',
              label: 'Instagram',
              icon: Icons.camera_alt_outlined,
              hint: tr('Username atau URL', 'Username or URL'),
            ),

            const SizedBox(height: 16),

            _field(
              'link_facebook',
              label: 'Facebook',
              icon: Icons.facebook_outlined,
              hint: tr('Nama halaman atau URL', 'Page name or URL'),
            ),

            const SizedBox(height: 16),

            _field(
              'link_tiktok',
              label: 'TikTok',
              icon: Icons.music_video_outlined,
              hint: tr('Username atau URL', 'Username or URL'),
            ),

            const SizedBox(height: 16),

            _field(
              'link_youtube',
              label: 'YouTube',
              icon: Icons.play_circle_outline,
              hint: tr('Channel atau URL', 'Channel or URL'),
            ),

            const SizedBox(height: 16),

            _field(
              'link_dokumentasi',
              label: tr(
                'Link Dokumentasi (Google Drive)',
                'Documentation Link (Google Drive)',
              ),
              icon: Icons.folder_shared_outlined,
              hint: 'https://drive.google.com/drive/folders/...',
              keyboardType: TextInputType.url,
            ),

            const SizedBox(height: 25),

            // ======================================================
            // PROFIL
            // ======================================================
            _sectionTitle(tr('Profil & Prestasi', 'Profile & Achievements')),

            const SizedBox(height: 14),

            _field(
              'deskripsi_biografi',
              label: tr('Deskripsi / Biografi', 'Description / Biography'),
              icon: Icons.description_outlined,
              maxLines: 6,
            ),
            const SizedBox(height: 10),
            _field(
              'deskripsi_biografi_en',
              label: tr(
                'Deskripsi / Biografi — English',
                'Description / Biography — English',
              ),
              icon: Icons.translate,
              maxLines: 6,
            ),

            const SizedBox(height: 16),

            _field(
              'prestasi_penghargaan',
              label: tr('Prestasi / Penghargaan', 'Achievements / Awards'),
              icon: Icons.emoji_events_outlined,
              hint: tr(
                'Satu prestasi per baris, mis. • Penata Musik Terbaik 2019',
                'One achievement per line, e.g. • Best Music Arranger 2019',
              ),
              maxLines: 5,
            ),
            const SizedBox(height: 10),
            _field(
              'prestasi_penghargaan_en',
              label: tr(
                'Prestasi / Penghargaan — English',
                'Achievements / Awards — English',
              ),
              icon: Icons.translate,
              maxLines: 5,
            ),

            const SizedBox(height: 16),

            _daftarField(
              'pengalaman_berkesenian',
              label: tr('Pengalaman Berkesenian', 'Artistic Experience'),
              icon: Icons.public_outlined,
              hint: tr(
                'Mis. Misi kebudayaan ke Jepang 2023, lalu Enter',
                'E.g. Cultural mission to Japan 2023, then Enter',
              ),
            ),
            const SizedBox(height: 10),
            _daftarField(
              'pengalaman_berkesenian_en',
              label: tr(
                'Pengalaman Berkesenian — English',
                'Artistic Experience — English',
              ),
              icon: Icons.translate,
            ),

            const SizedBox(height: 30),

            // ======================================================
            // KARYA & JASA
            // ======================================================
            const Divider(color: Color(0xFFECE4DC)),
            const SizedBox(height: 16),

            if (_modeTambah) ...[
              _sectionTitle(tr('Karya & Jasa Musik', 'Music Works & Services')),
              const SizedBox(height: 10),
              _info(
                tr(
                  'Simpan pemusik terlebih dahulu, lalu karya & jasa dapat '
                      'ditambahkan di sini.',
                  'Save the musician first, then works & services can be added here.',
                ),
              ),
            ] else
              KaryaPemusikPanel(
                key: ValueKey(_id),
                pemusikId: _id!,
                namaPemusik: _nilai('nama_musisi'),
                tertanam: true,
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget _sectionTitle(String title) {
    return Row(
      children: [
        Container(
          width: 5,
          height: 22,
          decoration: BoxDecoration(
            color: orange,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: textDark,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _info(String teks) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: orange.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: orange.withValues(alpha: 0.20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: orange, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              teks,
              style: TextStyle(
                color: Colors.grey.shade800,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // FIELD
  // ============================================================

  Widget _field(
    String kolom, {
    required String label,
    required IconData icon,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: _teks[kolom],
      maxLines: maxLines,
      keyboardType: maxLines > 1 ? TextInputType.multiline : keyboardType,
      textInputAction: maxLines > 1
          ? TextInputAction.newline
          : TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: orange),
        alignLabelWithHint: maxLines > 1,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: orange, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
      ),
    );
  }

  Widget _daftarField(
    String kolom, {
    required String label,
    required IconData icon,
    String? hint,
  }) {
    return InputDaftarChip(
      controller: _daftar[kolom]!,
      label: label,
      icon: icon,
      hint: hint,
      modeBaris: !_kolomDaftar[kolom]!,
      warna: orange,
    );
  }

  // ============================================================
  // FOTO PLACEHOLDER
  // ============================================================

  Widget _fotoPlaceholder() {
    return Container(
      color: orange.withValues(alpha: 0.06),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.music_note_rounded,
              size: 52,
              color: orange.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Belum ada foto', 'No photo yet'),
              style: const TextStyle(
                color: textGrey,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
