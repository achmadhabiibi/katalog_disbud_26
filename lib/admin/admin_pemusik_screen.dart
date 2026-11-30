import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/detail_pemusik_screen.dart';
import '../screens/edit_pemusik_screen.dart';
import 'admin_upload_gambar_pemusik_screen.dart';
import 'kelola_produk_pemusik_screen.dart';
import '../l10n/localized_text.dart';

class AdminPemusikScreen extends StatefulWidget {
  const AdminPemusikScreen({super.key});

  @override
  State<AdminPemusikScreen> createState() => _AdminPemusikScreenState();
}

class _AdminPemusikScreenState extends State<AdminPemusikScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  static const Color orange = Color(0xFFFF7A00);
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  bool isLoading = true;

  String search = '';

  List<Map<String, dynamic>> pemusik = [];

  @override
  void initState() {
    super.initState();
    loadPemusik();
  }

  // ============================================================
  // LOAD DATA PEMUSIK
  // ============================================================

  Future<void> loadPemusik() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final response = await supabase
          .from('pemusik')
          .select('*')
          .order('created_at', ascending: false);

      if (!mounted) return;

      // Type-safe conversion
      final List<Map<String, dynamic>> result = List<Map<String, dynamic>>.from(
        response as List,
      );

      setState(() {
        pemusik = result;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('LOAD PEMUSIK ERROR: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      _showMessage(
        tr('Gagal mengambil data pemusik.', 'Failed to fetch musician data.'),
        error: true,
      );
    }
  }

  // ============================================================
  // SEARCH
  // ============================================================

  List<Map<String, dynamic>> get filteredPemusik {
    final query = search.trim().toLowerCase();

    if (query.isEmpty) {
      return pemusik;
    }

    return pemusik.where((item) {
      final nama = item['nama_musisi']?.toString().toLowerCase() ?? '';

      final panggung = item['nama_panggung']?.toString().toLowerCase() ?? '';

      final genre = _PemusikCard._arrayToString(item['genre_musik']).toLowerCase();

      return nama.contains(query) ||
          panggung.contains(query) ||
          genre.contains(query);
    }).toList();
  }

  // ============================================================
  // NAVIGASI
  // ============================================================

  Future<void> _bukaTambah() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EditPemusikScreen()),
    );

    loadPemusik();
  }

  Future<void> _bukaDetail(Map<String, dynamic> item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DetailPemusikScreen(pemusik: item)),
    );

    // Data mungkin berubah (diedit/dihapus) saat berada di halaman detail.
    loadPemusik();
  }

  Future<void> _bukaEdit(Map<String, dynamic> item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditPemusikScreen(pemusik: item)),
    );

    if (mounted) await loadPemusik();
  }

  Future<void> _openFoto(Map<String, dynamic> item) async {
    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : tr('Pemusik', 'Musician');

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminUploadGambarPemusikScreen(
          pemusikId: item['id'].toString(),
          namaPemusik: nama,
        ),
      ),
    );

    if (mounted) {
      await loadPemusik();
    }
  }

  Future<void> _openKarya(Map<String, dynamic> item) async {
    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : tr('Pemusik', 'Musician');

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KelolaProdukPemusikScreen(
          pemusikId: item['id'].toString(),
          namaPemusik: nama,
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final data = filteredPemusik;

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Pemusik', 'Musicians'),
              style: const TextStyle(
                color: textDark,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              tr('Data seniman dan pemusik', 'Artist and musician data'),
              style: const TextStyle(color: textGrey, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('Muat ulang', 'Reload'),
            onPressed: isLoading ? null : () => loadPemusik(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _bukaTambah,
        backgroundColor: orange,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          tr('Tambah Pemusik', 'Add Musician'),
          style: const TextStyle(color: Colors.white),
        ),
      ),

      body: Column(
        children: [
          // ======================================================
          // SEARCH
          // ======================================================
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 5, 18, 14),
            child: TextField(
              onChanged: (value) {
                setState(() {
                  search = value;
                });
              },

              decoration: InputDecoration(
                hintText: tr('Cari nama pemusik...', 'Search musician name...'),
                hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),

                prefixIcon: const Icon(Icons.search_rounded, color: orange),

                suffixIcon: search.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          setState(() {
                            search = '';
                          });
                        },
                        icon: const Icon(Icons.clear_rounded),
                      )
                    : null,

                filled: true,
                fillColor: Colors.white,

                contentPadding: const EdgeInsets.symmetric(vertical: 15),

                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),

                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),

                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: orange, width: 1.5),
                ),
              ),
            ),
          ),

          // ======================================================
          // HEADER JUMLAH
          // ======================================================
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text(
                  tr('${data.length} pemusik', '${data.length} musicians'),
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const Spacer(),

                if (search.isNotEmpty)
                  Text(
                    tr('Hasil pencarian', 'Search results'),
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // ======================================================
          // CONTENT
          // ======================================================
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator(color: orange))
                : data.isEmpty
                ? _emptyState()
                : RefreshIndicator(
                    color: orange,
                    onRefresh: loadPemusik,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                      itemCount: data.length,
                      itemBuilder: (context, index) {
                        return _PemusikCard(
                          item: data[index],
                          onDetail: () => _bukaDetail(data[index]),
                          onEdit: () => _bukaEdit(data[index]),
                          onFoto: () => _openFoto(data[index]),
                          onKarya: () => _openKarya(data[index]),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: [
            Container(
              width: 80,
              height: 80,

              decoration: BoxDecoration(
                color: orange.withValues(alpha: 0.09),
                shape: BoxShape.circle,
              ),

              child: const Icon(
                Icons.music_off_rounded,
                size: 40,
                color: orange,
              ),
            ),

            const SizedBox(height: 18),

            Text(
              tr('Belum ada data pemusik', 'No musician data yet'),
              style: const TextStyle(
                color: textDark,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 7),

            Text(
              search.isEmpty
                  ? tr(
                      'Tekan tombol "Tambah Pemusik" untuk menambahkan data baru.',
                      'Press the "Add Musician" button to add new data.',
                    )
                  : tr(
                      'Tidak ada pemusik yang cocok dengan pencarian.',
                      'No musicians match the search.',
                    ),

              textAlign: TextAlign.center,

              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 13,
                height: 1.5,
              ),
            ),

            const SizedBox(height: 18),

            OutlinedButton.icon(
              onPressed: loadPemusik,

              icon: const Icon(Icons.refresh_rounded),

              label: Text(tr('Muat ulang', 'Reload')),
            ),
          ],
        ),
      ),
    );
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
}

class _PemusikCard extends StatelessWidget {
  const _PemusikCard({
    required this.item,
    required this.onDetail,
    required this.onEdit,
    required this.onFoto,
    required this.onKarya,
  });

  final Map<String, dynamic> item;
  final VoidCallback onDetail;
  final VoidCallback onEdit;
  final VoidCallback onFoto;
  final VoidCallback onKarya;

  static const Color orange = Color(0xFFFF7A00);
  static const Color textDark = Color(0xFF2D2925);

  static const _bayangan = [
    BoxShadow(
      color: Color(0x06000000),
      blurRadius: 10,
      offset: Offset(0, 4),
    ),
  ];

  static List<String> _arrayToList(dynamic value) {
    if (value == null) {
      return [];
    }

    if (value is List) {
      return value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }

    final text = value.toString().trim();

    if (text.isEmpty) {
      return [];
    }

    return [text];
  }

  static String _arrayToString(dynamic value) {
    return _arrayToList(value).join(', ');
  }

  static Widget _fotoWidget(String url) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: Container(
        width: 82,
        height: 82,
        color: orange.withValues(alpha: 0.08),
        child: url.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                width: 82,
                height: 82,
                memCacheWidth: 300,
                memCacheHeight: 300,
                placeholder: (_, _) => Container(color: orange.withValues(alpha: 0.08)),
                errorWidget: (_, _, _) => _photoPlaceholder(),
              )
            : _photoPlaceholder(),
      ),
    );
  }

  static Widget _photoPlaceholder() {
    return const Center(
      child: Icon(Icons.music_note_rounded, color: orange, size: 28),
    );
  }

  static Widget _tag(String text, Color color) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 180),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  static Widget _tombolAksi(String label, IconData icon, VoidCallback onPressed) {
    return SizedBox(
      height: 40,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: orange,
          side: const BorderSide(color: orange),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nama = item['nama_musisi']?.toString().trim().isNotEmpty == true
        ? item['nama_musisi'].toString()
        : tr('Pemusik', 'Musician');

    final panggung = item['nama_panggung']?.toString().trim() ?? '';
    final jenis = item['jenis_pemusik']?.toString().trim() ?? '';
    final genre = _arrayToString(item['genre_musik']);
    final alat = _arrayToString(item['alat_musik']);
    final fotoProfil = item['foto_profil_url']?.toString().trim() ?? '';
    final foto = fotoProfil.isNotEmpty
        ? fotoProfil
        : (item['foto_url']?.toString().trim() ?? '');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFECE4DC)),
        boxShadow: _bayangan,
      ),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              onTap: onDetail,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fotoWidget(foto),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nama,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: textDark,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (panggung.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '“$panggung”',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (jenis.isNotEmpty)
                                _tag(jenis.toUpperCase(), orange),
                              if (genre.isNotEmpty) _tag(genre, Colors.blue),
                            ],
                          ),
                          if (alat.isNotEmpty) ...[
                            const SizedBox(height: 9),
                            Text(
                              alat,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 11,
                                height: 1.4,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            tr(
                              'Ketuk untuk melihat detail',
                              'Tap to see details',
                            ),
                            style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFECE4DC)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: _tombolAksi(
                    tr('Edit Profil', 'Edit Profile'),
                    Icons.edit_outlined,
                    onEdit,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _tombolAksi(
                    tr('Kelola Foto', 'Manage Photos'),
                    Icons.photo_library_outlined,
                    onFoto,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _tombolAksi(
                    tr('Karya & Jasa', 'Works & Services'),
                    Icons.library_music_outlined,
                    onKarya,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
