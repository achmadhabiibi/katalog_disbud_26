import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import '../l10n/app_localizations.dart';
import '../utils/foto_sanggar.dart';
import '../utils/harga.dart';
import '../widgets/harga_teks.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/pemusik_card.dart';
import '../widgets/wilayah_filter.dart';
import '../widgets/rute_ringan.dart';
import 'detail_pemusik_screen.dart';
import '../l10n/localized_text.dart';

class PemusikScreen extends StatefulWidget {
  final String initialJenis;

  const PemusikScreen({super.key, this.initialJenis = 'solo'});

  @override
  State<PemusikScreen> createState() => _PemusikScreenState();
}

class _PemusikScreenState extends State<PemusikScreen> {
  String jenis = 'solo';
  String searchQuery = '';
  String? selectedWilayah;

  /// Kunci cache Future: kata kunci + wilayah.
  String get _kunci => '$searchQuery|${selectedWilayah ?? ''}';

  bool isGridView = true;

  // Future disimpan per kata kunci: setState lain (ganti grid/list,
  // rebuild saat kembali dari detail) tidak memicu query & spinner ulang.
  Future<List<Map<String, dynamic>>>? _dataPemusik;
  String? _kunciPemusik;
  Future<List<Map<String, dynamic>>>? _dataKomunitas;
  String? _kunciKomunitas;

  Future<List<Map<String, dynamic>>> get _futurePemusik {
    if (_dataPemusik == null || _kunciPemusik != _kunci) {
      _kunciPemusik = _kunci;
      _dataPemusik = SupabaseService.getPemusik(
        jenis: 'solo',
        search: searchQuery,
        wilayah: selectedWilayah,
      );
    }
    return _dataPemusik!;
  }

  Future<List<Map<String, dynamic>>> get _futureKomunitas {
    if (_dataKomunitas == null || _kunciKomunitas != _kunci) {
      _kunciKomunitas = _kunci;
      _dataKomunitas = SupabaseService.getKomunitas(
        search: searchQuery,
        wilayah: selectedWilayah,
      );
    }
    return _dataKomunitas!;
  }

  /// Pencarian baru dikirim 300 ms setelah berhenti mengetik: tiap query
  /// pemusik = 3-4 request (data, rating, harga), terlalu berat per huruf.
  Timer? _jedaCari;

  @override
  void initState() {
    super.initState();
    jenis = widget.initialJenis;
  }

  @override
  void dispose() {
    _jedaCari?.cancel();
    super.dispose();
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
                          tooltip: tr('Tampilan kisi', 'Grid view'),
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
                          tooltip: tr('Tampilan daftar', 'List view'),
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
                  _jedaCari?.cancel();
                  _jedaCari = Timer(const Duration(milliseconds: 300), () {
                    if (mounted) setState(() => searchQuery = value.trim());
                  });
                },
              ),
            ),

            const SizedBox(height: 6),

            // ====================================================
            // FILTER WILAYAH (berlaku untuk tab solo & komunitas)
            // ====================================================
            WilayahFilterBar(
              terpilih: selectedWilayah,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              onPilih: (wilayah) => setState(() => selectedWilayah = wilayah),
            ),

            const SizedBox(height: 8),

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
        _jedaCari?.cancel();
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
    return LayoutBuilder(
      builder: (context, constraints) {
        const padding = 8.0;
        const jarak = 12.0;
        final lebar = (constraints.maxWidth - padding * 2 - jarak) / 2;

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(padding, 0, padding, 30),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: jarak,
            mainAxisSpacing: 14,
            mainAxisExtent: PemusikCard.gridExtent(context, lebar),
          ),
          itemCount: data.length,
          itemBuilder: (context, index) {
            return PemusikCard(
              pemusik: data[index],
              onTap: () => bukaDetail(data[index]),
            );
          },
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
        childAspectRatio: 0.44, // + ruang harga 2 baris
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
                ? tr('Gagal mengambil data', 'Failed to load data')
                : komunitas
                ? tr('Belum ada data komunitas', 'No community data yet')
                : tr('Belum ada data pemusik', 'No musician data yet'),
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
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
                        nama.isEmpty ? tr('Pemusik', 'Musician') : nama,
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
                      _HargaDanUlasan(data: pemusik),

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

    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      width: 125,
      height: 180,
      memCacheWidth: 300,
      memCacheHeight: 300,
      placeholder: (_, _) => _placeholder(),
      errorWidget: (_, _, _) => _placeholder(),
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

    final coverUrl = fotoKomunitas(komunitas);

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
              child: coverUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: coverUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: 300,
                      memCacheHeight: 300,
                      placeholder: (_, _) => const ColoredBox(
                        color: Color(0xFFE8F0FF),
                        child: Center(
                          child: Icon(Icons.groups, size: 50, color: Colors.blue),
                        ),
                      ),
                      errorWidget: (_, _, _) => const ColoredBox(
                        color: Color(0xFFE8F0FF),
                        child: Center(
                          child: Icon(Icons.groups, size: 50, color: Colors.blue),
                        ),
                      ),
                    )
                  : const ColoredBox(
                      color: Color(0xFFE8F0FF),
                      child: Center(
                        child: Icon(Icons.groups, size: 50, color: Colors.blue),
                      ),
                    ),
            ),

            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nama.isEmpty
                        ? tr('Komunitas Musik', 'Music Community')
                        : nama,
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
                      tr('Ketua: $ketua', 'Leader: $ketua'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 11,
                      ),
                    ),
                  ],

                  const SizedBox(height: 6),
                  _HargaDanUlasan(data: komunitas),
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
                      nama.isEmpty
                          ? tr('Komunitas Musik', 'Music Community')
                          : nama,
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
                        tr('Ketua: $ketua', 'Leader: $ketua'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                    ],

                    const SizedBox(height: 6),
                    _HargaDanUlasan(data: komunitas),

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

/// Harga (asli, harga_label, atau bawaan) dan ulasan asli untuk kartu
/// daftar pemusik/komunitas. Pengganti angka karangan dari hashCode nama.
class _HargaDanUlasan extends StatelessWidget {
  const _HargaDanUlasan({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final rating = (data['rating_average'] as num?)?.toDouble() ?? 0;
    final jumlah = (data['rating_count'] as num?)?.toInt() ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HargaTeks(
          teksHarga(
            min: hargaValid(data['harga_min']),
            max: hargaValid(data['harga_max']),
            label: [data['harga_label']],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          jumlah > 0 && rating >= 1
              ? tr(
                  '★ ${rating.toStringAsFixed(1)} | $jumlah ulasan',
                  '★ ${rating.toStringAsFixed(1)} | $jumlah reviews',
                )
              : tr('Belum ada ulasan', 'No reviews yet'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
        ),
      ],
    );
  }
}
