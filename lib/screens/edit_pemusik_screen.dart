import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EditPemusikScreen extends StatefulWidget {
  final Map<String, dynamic> pemusik;

  const EditPemusikScreen({super.key, required this.pemusik});

  @override
  State<EditPemusikScreen> createState() => _EditPemusikScreenState();
}

class _EditPemusikScreenState extends State<EditPemusikScreen> {
  static const Color orange = Color(0xFFFF7A00);
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  final SupabaseClient supabase = Supabase.instance.client;

  late final TextEditingController namaController;
  late final TextEditingController panggungController;
  late final TextEditingController namaEnController;
  late final TextEditingController panggungEnController;
  late final TextEditingController genreEnController;
  late final TextEditingController alatEnController;
  late final TextEditingController layananEnController;
  late final TextEditingController alamatEnController;
  late final TextEditingController bioEnController;
  late final TextEditingController prestasiEnController;
  late final TextEditingController jenisController;
  late final TextEditingController genreController;
  late final TextEditingController alatController;
  late final TextEditingController layananController;
  late final TextEditingController alamatController;
  late final TextEditingController kontakController;
  late final TextEditingController emailController;
  late final TextEditingController bioController;
  late final TextEditingController prestasiController;
  late final TextEditingController instagramController;
  late final TextEditingController youtubeController;
  late final TextEditingController tiktokController;

  String? fotoUrl;

  bool loading = false;

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    final data = widget.pemusik;

    namaController = TextEditingController(
      text: _stringValue(data['nama_musisi']),
    );

    panggungController = TextEditingController(
      text: _stringValue(data['nama_panggung']),
    );
    namaEnController = TextEditingController(
      text: _stringValue(data['nama_musisi_en']),
    );
    panggungEnController = TextEditingController(
      text: _stringValue(data['nama_panggung_en']),
    );
    genreEnController = TextEditingController(
      text: _joinList(data['genre_musik_en']),
    );
    alatEnController = TextEditingController(
      text: _joinList(data['alat_musik_en']),
    );
    layananEnController = TextEditingController(
      text: _joinList(data['layanan_en']),
    );
    alamatEnController = TextEditingController(
      text: _stringValue(data['alamat_lengkap_en']),
    );
    bioEnController = TextEditingController(
      text: _stringValue(data['deskripsi_biografi_en']),
    );
    prestasiEnController = TextEditingController(
      text: _stringValue(data['prestasi_penghargaan_en']),
    );

    jenisController = TextEditingController(
      text: _stringValue(data['jenis_pemusik']),
    );

    genreController = TextEditingController(
      text: _joinList(data['genre_musik']),
    );

    alatController = TextEditingController(text: _joinList(data['alat_musik']));

    layananController = TextEditingController(text: _joinList(data['layanan']));

    alamatController = TextEditingController(
      text: _stringValue(data['alamat_lengkap']),
    );

    kontakController = TextEditingController(
      text: _stringValue(data['kontak_wa']),
    );

    emailController = TextEditingController(text: _stringValue(data['email']));

    bioController = TextEditingController(
      text: _stringValue(data['deskripsi_biografi']),
    );

    prestasiController = TextEditingController(
      text: _stringValue(data['prestasi_penghargaan']),
    );

    instagramController = TextEditingController(
      text: _stringValue(data['link_instagram']),
    );

    youtubeController = TextEditingController(
      text: _stringValue(data['link_youtube']),
    );

    tiktokController = TextEditingController(
      text: _stringValue(data['link_tiktok']),
    );

    final foto = _stringValue(data['foto_url']);

    fotoUrl = foto.isEmpty ? null : foto;
  }

  // ============================================================
  // HELPER
  // ============================================================

  String _stringValue(dynamic value) {
    if (value == null) {
      return '';
    }

    return value.toString();
  }

  String _joinList(dynamic value) {
    if (value == null) {
      return '';
    }

    if (value is List) {
      return value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .join(', ');
    }

    return value.toString();
  }

  List<String> _splitCsv(String text) {
    return text
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  // ============================================================
  // SIMPAN DATA
  // ============================================================

  Future<void> _simpan() async {
    final nama = namaController.text.trim();

    if (nama.isEmpty) {
      _showMessage('Nama musisi wajib diisi.', error: true);
      return;
    }

    final id = widget.pemusik['id'];

    if (id == null) {
      _showMessage('ID pemusik tidak ditemukan.', error: true);
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      await supabase
          .from('pemusik')
          .update({
            'nama_musisi': nama,
            'nama_musisi_en': namaEnController.text.trim(),
            'nama_panggung': panggungController.text.trim(),
            'nama_panggung_en': panggungEnController.text.trim(),
            'jenis_pemusik': jenisController.text.trim(),
            'genre_musik': _splitCsv(genreController.text),
            'genre_musik_en': _splitCsv(genreEnController.text),
            'alat_musik': _splitCsv(alatController.text),
            'alat_musik_en': _splitCsv(alatEnController.text),
            'layanan': _splitCsv(layananController.text),
            'layanan_en': _splitCsv(layananEnController.text),
            'alamat_lengkap': alamatController.text.trim(),
            'alamat_lengkap_en': alamatEnController.text.trim(),
            'kontak_wa': kontakController.text.trim(),
            'email': emailController.text.trim(),
            'deskripsi_biografi': bioController.text.trim(),
            'deskripsi_biografi_en': bioEnController.text.trim(),
            'prestasi_penghargaan': prestasiController.text.trim(),
            'prestasi_penghargaan_en': prestasiEnController.text.trim(),
            'link_instagram': instagramController.text.trim(),
            'link_youtube': youtubeController.text.trim(),
            'link_tiktok': tiktokController.text.trim(),
          })
          .eq('id', id);

      final refreshed = await supabase
          .from('pemusik')
          .select('*')
          .eq('id', id)
          .single();

      if (!mounted) {
        return;
      }

      _showMessage('Data pemusik berhasil diperbarui.');

      Navigator.pop(context, Map<String, dynamic>.from(refreshed));
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showMessage('Gagal memperbarui data pemusik:\n$e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) {
      return;
    }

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
    namaController.dispose();
    panggungController.dispose();
    namaEnController.dispose();
    panggungEnController.dispose();
    genreEnController.dispose();
    alatEnController.dispose();
    layananEnController.dispose();
    alamatEnController.dispose();
    bioEnController.dispose();
    prestasiEnController.dispose();
    jenisController.dispose();
    genreController.dispose();
    alatController.dispose();
    layananController.dispose();
    alamatController.dispose();
    kontakController.dispose();
    emailController.dispose();
    bioController.dispose();
    prestasiController.dispose();
    instagramController.dispose();
    youtubeController.dispose();
    tiktokController.dispose();

    super.dispose();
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
        title: const Text(
          'Edit Pemusik',
          style: TextStyle(fontWeight: FontWeight.w800),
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
            const Text(
              'Foto Pemusik',
              style: TextStyle(
                color: textDark,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 10),

            Container(
              width: double.infinity,
              height: 190,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFECE4DC)),
              ),
              clipBehavior: Clip.antiAlias,
              child: fotoUrl != null
                  ? Image.network(
                      fotoUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return _fotoPlaceholder();
                      },
                    )
                  : _fotoPlaceholder(),
            ),

            const SizedBox(height: 10),

            Container(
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
                      'Untuk mengganti foto, gunakan menu '
                      '"Upload Gambar" pada halaman admin. '
                      'Halaman ini hanya digunakan untuk mengedit '
                      'data pemusik.',
                      style: TextStyle(
                        color: Colors.grey.shade800,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // ======================================================
            // INFORMASI DASAR
            // ======================================================
            _sectionTitle('Informasi Dasar'),

            const SizedBox(height: 14),

            _field(
              controller: namaController,
              label: 'Nama Musisi',
              icon: Icons.person_outline,
            ),

            const SizedBox(height: 16),

            _field(
              controller: panggungController,
              label: 'Nama Panggung',
              icon: Icons.star_outline,
              hint: 'Opsional',
            ),

            const SizedBox(height: 10),
            _field(
              controller: namaEnController,
              label: 'Nama Musisi — English',
              icon: Icons.translate,
            ),

            const SizedBox(height: 10),
            _field(
              controller: panggungEnController,
              label: 'Nama Panggung — English',
              icon: Icons.translate,
              hint: 'Optional',
            ),

            const SizedBox(height: 16),

            _field(
              controller: jenisController,
              label: 'Jenis Pemusik',
              icon: Icons.music_note_outlined,
              hint: 'Contoh: Solo, Duo, Band, Orkes',
            ),

            const SizedBox(height: 25),

            // ======================================================
            // MUSIK
            // ======================================================
            _sectionTitle('Informasi Musik'),

            const SizedBox(height: 14),

            _field(
              controller: genreController,
              label: 'Genre Musik',
              icon: Icons.library_music_outlined,
              hint: 'Pisahkan dengan koma',
            ),

            const SizedBox(height: 10),
            _field(
              controller: genreEnController,
              label: 'Music Genre — English',
              icon: Icons.translate,
              hint: 'Separate with commas',
            ),

            const SizedBox(height: 16),

            _field(
              controller: alatController,
              label: 'Alat Musik',
              icon: Icons.piano_outlined,
              hint: 'Pisahkan dengan koma',
            ),

            const SizedBox(height: 10),
            _field(
              controller: alatEnController,
              label: 'Musical Instruments — English',
              icon: Icons.translate,
              hint: 'Separate with commas',
            ),

            const SizedBox(height: 16),

            _field(
              controller: layananController,
              label: 'Layanan',
              icon: Icons.work_outline,
              hint: 'Pisahkan dengan koma',
              maxLines: 3,
            ),

            const SizedBox(height: 10),
            _field(
              controller: layananEnController,
              label: 'Services — English',
              icon: Icons.translate,
              hint: 'Separate with commas',
              maxLines: 3,
            ),

            const SizedBox(height: 25),

            // ======================================================
            // KONTAK
            // ======================================================
            _sectionTitle('Kontak & Lokasi'),

            const SizedBox(height: 14),

            _field(
              controller: alamatController,
              label: 'Alamat Lengkap',
              icon: Icons.location_on_outlined,
              maxLines: 2,
            ),

            const SizedBox(height: 10),
            _field(
              controller: alamatEnController,
              label: 'Full Address — English',
              icon: Icons.translate,
              maxLines: 2,
            ),

            const SizedBox(height: 16),

            _field(
              controller: kontakController,
              label: 'Kontak WhatsApp',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),

            const SizedBox(height: 16),

            _field(
              controller: emailController,
              label: 'Email',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),

            const SizedBox(height: 25),

            // ======================================================
            // PROFIL
            // ======================================================
            _sectionTitle('Profil & Prestasi'),

            const SizedBox(height: 14),

            _field(
              controller: bioController,
              label: 'Deskripsi / Biografi',
              icon: Icons.description_outlined,
              maxLines: 6,
            ),

            const SizedBox(height: 10),
            _field(
              controller: bioEnController,
              label: 'Description / Biography — English',
              icon: Icons.translate,
              maxLines: 6,
            ),

            const SizedBox(height: 16),

            _field(
              controller: prestasiController,
              label: 'Prestasi / Penghargaan',
              icon: Icons.emoji_events_outlined,
              maxLines: 4,
            ),

            const SizedBox(height: 10),
            _field(
              controller: prestasiEnController,
              label: 'Achievements / Awards — English',
              icon: Icons.translate,
              maxLines: 4,
            ),

            const SizedBox(height: 25),

            // ======================================================
            // MEDIA SOSIAL
            // ======================================================
            _sectionTitle('Media Sosial'),

            const SizedBox(height: 14),

            _field(
              controller: instagramController,
              label: 'Link Instagram',
              icon: Icons.camera_alt_outlined,
              hint: 'https://instagram.com/...',
            ),

            const SizedBox(height: 16),

            _field(
              controller: youtubeController,
              label: 'Link YouTube',
              icon: Icons.play_circle_outline,
              hint: 'https://youtube.com/...',
            ),

            const SizedBox(height: 16),

            _field(
              controller: tiktokController,
              label: 'Link TikTok',
              icon: Icons.music_video_outlined,
              hint: 'https://tiktok.com/...',
            ),

            const SizedBox(height: 30),

            // ======================================================
            // SIMPAN
            // ======================================================
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: loading ? null : _simpan,
                style: ElevatedButton.styleFrom(
                  backgroundColor: orange,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: orange.withValues(alpha: 0.45),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.save_outlined),
                          SizedBox(width: 8),
                          Text(
                            'Simpan Perubahan',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
              ),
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
        Text(
          title,
          style: const TextStyle(
            color: textDark,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // FIELD
  // ============================================================

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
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
              'Belum ada foto',
              style: TextStyle(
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
