import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/media_ulasan.dart';
import '../widgets/media_ulasan_viewer.dart';
import '../widgets/ulasan_publik_section.dart' show Bintang;

// ============================================================
// ULASAN SAYA
// ============================================================
//
// Riwayat ulasan milik akun yang sedang login, ala Tokopedia.
// Dibaca dari ulasan_pesanan (sanggar / pemusik / komunitas) dan
// ulasan_booking (sanggar), difilter user_id = akun ini.
//
// Nama penyedia diambil terpisah per tabel (sanggar, pemusik,
// komunitas_pemusik) dengan satu query batch masing-masing, supaya
// tidak bergantung pada foreign key yang mungkin belum ada di
// proyek Supabase lama.
// ============================================================

class UlasanSayaScreen extends StatefulWidget {
  const UlasanSayaScreen({super.key});

  @override
  State<UlasanSayaScreen> createState() => _UlasanSayaScreenState();
}

class _UlasanSayaScreenState extends State<UlasanSayaScreen> {
  static const _background = Color(0xFFFFFAF4);

  SupabaseClient get _db => Supabase.instance.client;

  List<Map<String, dynamic>> _ulasan = [];
  bool _memuat = true;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) {
      setState(() {
        _ulasan = [];
        _memuat = false;
      });
      return;
    }

    final semua = <Map<String, dynamic>>[];
    var adaGagal = false;

    for (final (tabel, sumber) in [
      ('ulasan_pesanan', 'pesanan'),
      ('ulasan_booking', 'booking'),
    ]) {
      try {
        final rows = await _db
            .from(tabel)
            .select()
            .eq('user_id', uid)
            .order('created_at', ascending: false);
        for (final row in rows) {
          semua.add({...row, '_sumber': sumber});
        }
      } catch (e) {
        // Tabel ulasan mungkin belum dibuat pada project Supabase lama.
        debugPrint('[UlasanSaya] $tabel tidak dimuat: $e');
        adaGagal = true;
      }
    }

    await _lengkapiNamaPenyedia(semua);

    semua.sort(
      (a, b) =>
          '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'),
    );

    if (!mounted) return;
    setState(() {
      _ulasan = semua;
      _memuat = false;
      _galat = semua.isEmpty && adaGagal
          ? tr('Gagal memuat ulasan.', 'Failed to load reviews.')
          : null;
    });
  }

  /// Isi `_nama_penyedia` & `_jenis_penyedia` pada tiap ulasan.
  Future<void> _lengkapiNamaPenyedia(List<Map<String, dynamic>> semua) async {
    const sumber = [
      ('sanggar_id', 'sanggar', 'nama_sanggar', 'Sanggar'),
      ('pemusik_id', 'pemusik', 'nama_musisi', 'Pemusik'),
      ('komunitas_id', 'komunitas_pemusik', 'nama_komunitas', 'Komunitas'),
    ];

    for (final (kolom, tabel, kolomNama, jenis) in sumber) {
      final ids = {
        for (final u in semua)
          if (u[kolom] != null) u[kolom].toString(),
      }.toList();
      if (ids.isEmpty) continue;

      try {
        final rows = await _db
            .from(tabel)
            .select('id, $kolomNama')
            .inFilter('id', ids);
        final nama = {
          for (final r in rows) r['id'].toString(): r[kolomNama]?.toString(),
        };
        for (final u in semua) {
          if (u['_nama_penyedia'] != null) continue;
          final id = u[kolom]?.toString();
          if (id == null) continue;
          u['_jenis_penyedia'] = jenis;
          u['_nama_penyedia'] = nama[id];
        }
      } catch (e) {
        debugPrint('[UlasanSaya] nama $tabel tidak dimuat: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        title: Text(
          t(context, 'Ulasan Saya', 'My Reviews'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: RefreshIndicator(
        color: Colors.deepOrange,
        onRefresh: _muat,
        child: _isi(),
      ),
    );
  }

  Widget _isi() {
    if (_memuat) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.deepOrange),
      );
    }

    if (_ulasan.isEmpty) {
      // ListView agar tetap bisa ditarik untuk memuat ulang.
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.22),
          Icon(
            _galat != null
                ? Icons.cloud_off_rounded
                : Icons.rate_review_outlined,
            size: 56,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 14),
          Text(
            _galat ??
                t(
                  context,
                  'Belum ada ulasan yang kamu berikan',
                  "You haven't written any reviews yet",
                ),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: Colors.grey.shade600),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _ulasan.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _KartuUlasanSaya(ulasan: _ulasan[i]),
    );
  }
}

// ============================================================
// KARTU ULASAN
// ============================================================

class _KartuUlasanSaya extends StatelessWidget {
  const _KartuUlasanSaya({required this.ulasan});

  final Map<String, dynamic> ulasan;

  String? _tanggal(BuildContext context) {
    final waktu = DateTime.tryParse('${ulasan['created_at'] ?? ''}');
    if (waktu == null) return null;
    final en = Localizations.localeOf(context).languageCode == 'en';
    try {
      return DateFormat(
        'd MMM y',
        en ? 'en_US' : 'id_ID',
      ).format(waktu.toLocal());
    } catch (_) {
      return '${waktu.day}/${waktu.month}/${waktu.year}';
    }
  }

  IconData get _ikonPenyedia => switch (ulasan['_jenis_penyedia']) {
    'Pemusik' => Icons.music_note_outlined,
    'Komunitas' => Icons.groups_outlined,
    _ => Icons.storefront_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final rating = ((ulasan['rating'] as num?)?.toDouble() ?? 0).clamp(0, 5);
    final teks = ulasan['ulasan']?.toString().trim() ?? '';
    final media = MediaUlasan.dariUlasan(ulasan);
    final tanggal = _tanggal(context);
    final jenis = switch (ulasan['_jenis_penyedia']) {
      'Pemusik' => t(context, 'Pemusik', 'Musician'),
      'Komunitas' => t(context, 'Komunitas', 'Community'),
      _ => t(context, 'Sanggar', 'Studio'),
    };
    final nama = ulasan['_nama_penyedia']?.toString().trim();
    final dariBooking = ulasan['_sumber'] == 'booking';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: tanggal & sumber ulasan
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Icon(
                  Icons.event_note_outlined,
                  size: 14,
                  color: Colors.grey.shade500,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    tanggal ?? '-',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
                _Lencana(
                  dariBooking
                      ? t(context, 'Booking', 'Booking')
                      : t(context, 'Pesanan', 'Order'),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: Colors.grey.shade200),

          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Penyedia yang diulas
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Colors.deepOrange.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        _ikonPenyedia,
                        size: 18,
                        color: Colors.deepOrange,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nama == null || nama.isEmpty ? jenis : nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            jenis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                Bintang(rating: rating.toDouble(), ukuran: 18),

                if (teks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    teks,
                    style: const TextStyle(fontSize: 13, height: 1.45),
                  ),
                ],

                if (media.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final m in media)
                        GestureDetector(
                          onTap: () => bukaMediaUlasan(context, m),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox.square(
                              dimension: 64,
                              child: mediaUlasanJaringan(
                                m,
                                onError: ColoredBox(
                                  color: Colors.grey.shade100,
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    size: 20,
                                    color: Colors.grey.shade400,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Lencana extends StatelessWidget {
  const _Lencana(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.deepOrange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: Colors.deepOrange,
        ),
      ),
    );
  }
}
