import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import '../l10n/app_localizations.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/rute_ringan.dart';
import 'detail_pemusik_screen.dart';

class PemusikScreen extends StatefulWidget {
  final String initialJenis;

  const PemusikScreen({super.key, this.initialJenis = 'solo'});

  @override
  State<PemusikScreen> createState() => _PemusikScreenState();
}

class _PemusikScreenState extends State<PemusikScreen> {
  String jenis = 'solo';
  String searchQuery = '';

  bool isGridView = true;

  // Future disimpan per kata kunci: setState lain (ganti grid/list,
  // rebuild saat kembali dari detail) tidak memicu query & spinner ulang.
  Future<List<Map<String, dynamic>>>? _dataPemusik;
  String? _kunciPemusik;
  Future<List<Map<String, dynamic>>>? _dataKomunitas;
  String? _kunciKomunitas;

  Future<List<Map<String, dynamic>>> get _futurePemusik {
    if (_dataPemusik == null || _kunciPemusik != searchQuery) {
      _kunciPemusik = searchQuery;
      _dataPemusik = SupabaseService.getPemusik(
        jenis: 'solo',
        search: searchQuery,
      );
    }
    return _dataPemusik!;
  }

  Future<List<Map<String, dynamic>>> get _futureKomunitas {
    if (_dataKomunitas == null || _kunciKomunitas != searchQuery) {
      _kunciKomunitas = searchQuery;
      _dataKomunitas = SupabaseService.getKomunitas(search: searchQuery);
    }
    return _dataKomunitas!;
  }

  @override
  void initState() {
    super.initState();
    jenis = widget.initialJenis;
  }

  /// Rute ringan (geser tanpa fade halaman penuh), lihat rute_ringan.dart.
  void bukaDetail(Map<String, dynamic> data) {
    Navigator.push(context, ruteRingan((_) => DetailPemusikScreen(data: data)));
  }

  @override
  Widget build(BuildContext context) {
    final bool canPop = Navigator.canPop(context);

    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      body: SafeArea(
        child: Column(
          children: [
            // ====================================================
            // HEADER
            // ====================================================
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Row(
                children: [
                  if (canPop)
                    IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () {
                        Navigator.pop(context);
                      },
                    ),

                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).translate('pemusikTitle'),
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),

                  Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Grid',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.grid_view_rounded,
                            size: 21,
                            color: isGridView ? Colors.orange : Colors.grey,
                          ),
                          onPressed: () {
                            setState(() {
                              isGridView = true;
                            });
                          },
                        ),
                        IconButton(
                          tooltip: 'List',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.view_list_rounded,
                            size: 23,
                            color: !isGridView ? Colors.orange : Colors.grey,
                          ),
                          onPressed: () {
                            setState(() {
                              isGridView = false;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ====================================================
            // TAB
            // ====================================================
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: _tab(
                      title: AppLocalizations.of(context).translate('tabSolo'),
                      value: 'solo',
                    ),
                  ),

                  const SizedBox(width: 10),

                  Expanded(
                    child: _tab(
                      title: AppLocalizations.of(
                        context,
                      ).translate('tabCommunity'),
                      value: 'komunitas',
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // ====================================================
            // SEARCH
            // ====================================================
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextField(
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(
                    context,
                  ).translate('searchHintPemusik'),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                    borderSide: BorderSide(color: Colors.orange, width: 1.5),
                  ),
                ),
                onChanged: (value) {
                  setState(() {
                    searchQuery = value.trim();
                  });
                },
              ),
            ),

            const SizedBox(height: 14),

            // ====================================================
            // DATA
            // ====================================================
            Expanded(
              child: KembaliKeAtas(
                child: jenis == 'komunitas'
                    ? _buildKomunitas()
                    : _buildPemusik(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TAB
  // ============================================================

  Widget _tab({required String title, required String value}) {
    final selected = jenis == value;

    return GestureDetector(
      onTap: () {
        setState(() {
          jenis = value;
          searchQuery = '';
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? Colors.orange : const Color(0xFFF2E8DA),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // PEMUSIK
  // ============================================================

  Widget _buildPemusik() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _futurePemusik,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.orange),
          );
        }

        if (snapshot.hasError) {
          debugPrint('ERROR GET PEMUSIK: ${snapshot.error}');

          return _emptyState(error: true);
        }

        final data = snapshot.data ?? [];

        if (data.isEmpty) {
          return _emptyState();
        }

        return isGridView ? _buildPemusikGrid(data) : _buildPemusikList(data);
      },
    );
  }

  // ============================================================
  // KOMUNITAS
  // ============================================================

  Widget _buildKomunitas() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _futureKomunitas,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.orange),
          );
        }

        if (snapshot.hasError) {
          debugPrint('ERROR GET KOMUNITAS: ${snapshot.error}');

          return _emptyState(error: true);
        }

        final data = snapshot.data ?? [];

        if (data.isEmpty) {
          return _emptyState(komunitas: true);
        }

        return isGridView
            ? _buildKomunitasGrid(data)
            : _buildKomunitasList(data);
      },
    );
  }

  // ============================================================
  // PEMUSIK GRID
  // ============================================================

  Widget _buildPemusikGrid(List<Map<String, dynamic>> data) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 30),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 14,

        // Lebih tinggi supaya tidak overflow
        childAspectRatio: 0.52,
      ),
      itemCount: data.length,
      itemBuilder: (context, index) {
        return _PemusikCard(
          pemusik: data[index],
          onTap: () => bukaDetail(data[index]),
        );
      },
    );
  }

  // ============================================================
  // PEMUSIK LIST
  // ============================================================

  Widget _buildPemusikList(List<Map<String, dynamic>> data) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 30),
      itemCount: data.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _PemusikListCard(
            pemusik: data[index],
            onTap: () => bukaDetail(data[index]),
          ),
        );
      },
    );
  }

  // ============================================================
  // KOMUNITAS GRID
  // ============================================================

  Widget _buildKomunitasGrid(List<Map<String, dynamic>> data) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 30),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 14,
        childAspectRatio: 0.48,
      ),
      itemCount: data.length,
      itemBuilder: (context, index) {
        return _KomunitasCard(
          komunitas: data[index],
          onTap: () => bukaDetail(data[index]),
        );
      },
    );
  }

  // ============================================================
  // KOMUNITAS LIST
  // ============================================================

  Widget _buildKomunitasList(List<Map<String, dynamic>> data) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 30),
      itemCount: data.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _KomunitasListCard(
            komunitas: data[index],
            onTap: () => bukaDetail(data[index]),
          ),
        );
      },
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  Widget _emptyState({bool error = false, bool komunitas = false}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            error
                ? Icons.error_outline
                : komunitas
                ? Icons.groups_outlined
                : Icons.music_off,
            size: 52,
            color: Colors.grey,
          ),
          const SizedBox(height: 12),
          Text(
            error
                ? 'Gagal mengambil data'
                : komunitas
                ? 'Belum ada data komunitas'
                : 'Belum ada data pemusik',
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

// ================================================================
// PEMUSIK CARD GRID
// ================================================================

class _PemusikCard extends StatelessWidget {
  final Map<String, dynamic> pemusik;
  final VoidCallback onTap;

  const _PemusikCard({required this.pemusik, required this.onTap});

  String _value(List<String> keys) {
    for (final key in keys) {
      final value = pemusik[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return '';
  }

  List<String> _arrayValue(String key) {
    final value = pemusik[key];

    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }

    return [];
  }

  @override
  Widget build(BuildContext context) {
    final nama = _value([
      'nama_musisi',
      'nama_pemusik',
      'nama_lengkap',
      'nama',
    ]);

    final namaPanggung = _value(['nama_panggung']);

    final fotoUrl = _value(['foto_url']);

    final genre = _arrayValue('genre_musik');

    final displayNama = nama.isEmpty ? 'Pemusik' : nama;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // FOTO
            AspectRatio(
              aspectRatio: 1.05,
              child: Stack(fit: StackFit.expand, children: [_foto(fotoUrl)]),
            ),

            // INFO
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayNama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  if (namaPanggung.isNotEmpty &&
                      namaPanggung != displayNama) ...[
                    const SizedBox(height: 4),
                    Text(
                      namaPanggung,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ],

                  const SizedBox(height: 6),
                  Text(
                    'Rp ${((displayNama.hashCode.abs() % 10) + 1) * 150}.000',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.orange, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '4.${displayNama.hashCode.abs() % 9} | Terjual ${(displayNama.hashCode.abs() % 900) + 10}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  if (genre.isNotEmpty)
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: genre
                          .take(2)
                          .map(
                            (item) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.deepPurple.withValues(
                                  alpha: 0.10,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.deepPurple,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _foto(String url) {
    if (url.trim().isEmpty) {
      return _placeholder();
    }

    return GambarJaringan(
      url,
      latar: const Color(0xFFF2E8DA),
      saatGagal: _placeholder(),
    );
  }

  Widget _placeholder() => Container(color: const Color(0xFFF2E8DA));
}

// ================================================================
// PEMUSIK LIST CARD
// ================================================================

class _PemusikListCard extends StatelessWidget {
  final Map<String, dynamic> pemusik;
  final VoidCallback onTap;

  const _PemusikListCard({required this.pemusik, required this.onTap});

  String _value(List<String> keys) {
    for (final key in keys) {
      final value = pemusik[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return '';
  }

  List<String> _arrayValue(String key) {
    final value = pemusik[key];

    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }

    return [];
  }

  @override
  Widget build(BuildContext context) {
    final nama = _value(['nama_musisi', 'nama_pemusik', 'nama_lengkap']);

    final namaPanggung = _value(['nama_panggung']);

    final foto = _value(['foto_url']);

    final genre = _arrayValue('genre_musik');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 125, child: _foto(foto)),

              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama.isEmpty ? 'Pemusik' : nama,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      if (namaPanggung.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          namaPanggung,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.black54),
                        ),
                      ],

                      const SizedBox(height: 6),
                      Text(
                        'Rp ${((nama.hashCode.abs() % 10) + 1) * 150}.000',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.star,
                            color: Colors.orange,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '4.${nama.hashCode.abs() % 9} | Terjual ${(nama.hashCode.abs() % 900) + 10}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),

                      if (genre.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 5,
                          runSpacing: 5,
                          children: genre
                              .take(3)
                              .map(
                                (item) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.deepPurple.withValues(
                                      alpha: 0.10,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    item,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.deepPurple,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _foto(String url) {
    if (url.isEmpty) {
      return _placeholder();
    }

    // Foto di dalam IntrinsicHeight: ukuran tampil diberikan langsung
    // (lebar 125, tinggi kartu ±180) karena LayoutBuilder tidak
    // mendukung pengukuran intrinsik.
    return GambarJaringan(
      url,
      latar: const Color(0xFFF2E8DA),
      saatGagal: _placeholder(),
      lebarTampil: 125,
      tinggiTampil: 180,
    );
  }

  Widget _placeholder() => Container(color: const Color(0xFFF2E8DA));
}

// ================================================================
// KOMUNITAS GRID CARD
// ================================================================

class _KomunitasCard extends StatelessWidget {
  final Map<String, dynamic> komunitas;
  final VoidCallback onTap;

  const _KomunitasCard({required this.komunitas, required this.onTap});

  String _value(List<String> keys) {
    for (final key in keys) {
      final value = komunitas[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return '';
  }

  List<String> _arrayValue(String key) {
    final value = komunitas[key];

    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }

    return [];
  }

  @override
  Widget build(BuildContext context) {
    final nama = _value(['nama_komunitas']);

    final ketua = _value(['ketua_komunitas']);

    final deskripsi = _value(['deskripsi']);

    final jenis = _arrayValue('jenis_musik');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1.05,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: const Color(0xFFE8F0FF),
                    child: const Center(
                      child: Icon(Icons.groups, size: 50, color: Colors.blue),
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nama.isEmpty ? 'Komunitas Musik' : nama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  if (ketua.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      'Ketua: $ketua',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 11,
                      ),
                    ),
                  ],

                  const SizedBox(height: 6),
                  Text(
                    'Rp ${((nama.hashCode.abs() % 10) + 5) * 100}.000',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.orange, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '4.${nama.hashCode.abs() % 9} | Terjual ${(nama.hashCode.abs() % 500) + 10}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  if (jenis.isNotEmpty)
                    Text(
                      jenis.take(2).join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.blue,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else if (deskripsi.isNotEmpty)
                    Text(
                      deskripsi,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================
// KOMUNITAS LIST CARD
// ================================================================

class _KomunitasListCard extends StatelessWidget {
  final Map<String, dynamic> komunitas;
  final VoidCallback onTap;

  const _KomunitasListCard({required this.komunitas, required this.onTap});

  String _value(List<String> keys) {
    for (final key in keys) {
      final value = komunitas[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return '';
  }

  List<String> _arrayValue(String key) {
    final value = komunitas[key];

    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }

    return [];
  }

  @override
  Widget build(BuildContext context) {
    final nama = _value(['nama_komunitas']);

    final ketua = _value(['ketua_komunitas']);

    final jenis = _arrayValue('jenis_musik');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 95,
                height: 95,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.groups, size: 42, color: Colors.blue),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nama.isEmpty ? 'Komunitas Musik' : nama,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    if (ketua.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        'Ketua: $ketua',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                    ],

                    const SizedBox(height: 6),
                    Text(
                      'Rp ${((nama.hashCode.abs() % 10) + 5) * 100}.000',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.star, color: Colors.orange, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          '4.${nama.hashCode.abs() % 9} | Terjual ${(nama.hashCode.abs() % 500) + 10}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),

                    if (jenis.isNotEmpty) ...[
                      const SizedBox(height: 9),
                      Text(
                        jenis.join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.blue,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
