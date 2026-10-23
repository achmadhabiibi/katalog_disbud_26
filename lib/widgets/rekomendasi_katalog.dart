import 'package:flutter/material.dart';

import '../screens/detail_pemusik_screen.dart';
import '../screens/detail_sanggar_screen.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../utils/foto_sanggar.dart';
import 'katalog_card.dart';
import 'pemusik_card.dart';
import 'rute_ringan.dart';
import 'sanggar_card.dart';

// ============================================================
// REKOMENDASI KATALOG (SANGGAR & PEMUSIK)
// ============================================================
//
// Dipakai bersama oleh Pesanan Berhasil ("Lengkapi Acaramu", baris
// horizontal) dan Profil tamu ("Mungkin kamu suka ini", grid 2 kolom).
// Kartu sama dengan Beranda (SanggarCard / PemusikCard); sanggar dan
// pemusik ditampilkan selang-seling.
// ============================================================

/// Satu kartu rekomendasi: sanggar atau pemusik.
typedef Rekomendasi = ({bool sanggar, Map<String, dynamic> data});

/// Muat paling banyak [maks] rekomendasi, sanggar & pemusik
/// selang-seling. [utamakanPemusik]: pemusik di urutan pertama (mis.
/// setelah memesan sanggar). Id di [sanggarDikecualikan] /
/// [pemusikDikecualikan] tidak ditampilkan. Tidak pernah melempar error:
/// daftar yang gagal dimuat dianggap kosong.
Future<List<Rekomendasi>> muatRekomendasi({
  int maks = 8,
  bool utamakanPemusik = false,
  Set<String> sanggarDikecualikan = const {},
  Set<String> pemusikDikecualikan = const {},
}) async {
  // Satu daftar gagal dimuat tidak menghilangkan daftar lainnya.
  Future<List<Map<String, dynamic>>> aman(
    Future<List<Map<String, dynamic>>> Function() muat,
  ) async {
    try {
      return await muat();
    } catch (e) {
      debugPrint('[Rekomendasi] gagal dimuat: $e');
      return [];
    }
  }

  final (sanggarSemua, pemusikSemua) = await (
    aman(() => SupabaseService.getSanggar().then(urutkanSanggarUnggulan)),
    aman(SupabaseService.getPemusik),
  ).wait;

  final List<Rekomendasi> sanggar = [
    for (final s in sanggarSemua)
      if (!sanggarDikecualikan.contains(s['id']?.toString()))
        (sanggar: true, data: s),
  ];
  final List<Rekomendasi> pemusik = [
    for (final p in pemusikSemua)
      if (!pemusikDikecualikan.contains(p['id']?.toString()))
        (sanggar: false, data: p),
  ];

  final (utama, pelengkap) = utamakanPemusik
      ? (pemusik, sanggar)
      : (sanggar, pemusik);

  // Selang-seling, kategori utama lebih dulu.
  final hasil = <Rekomendasi>[];
  for (var i = 0; hasil.length < maks; i++) {
    if (i >= utama.length && i >= pelengkap.length) break;
    if (i < utama.length) hasil.add(utama[i]);
    if (i < pelengkap.length && hasil.length < maks) hasil.add(pelengkap[i]);
  }
  return hasil;
}

/// Judul + kartu rekomendasi: baris horizontal, atau grid 2 kolom bila
/// [grid]. Tidak tampil sama sekali bila tidak ada rekomendasi.
class BagianRekomendasi extends StatelessWidget {
  const BagianRekomendasi({
    super.key,
    required this.data,
    required this.judul,
    this.subjudul,
    this.grid = false,
    this.jarakTepi = 20,
  });

  final Future<List<Rekomendasi>> data;
  final String judul;
  final String? subjudul;
  final bool grid;

  /// Jarak kiri-kanan judul dan kartu dari tepi layar.
  final double jarakTepi;

  static const _lebarKartu = 170.0;
  static const _rasioFoto = 1.25;
  static const _jarak = 12.0;

  void _buka(BuildContext context, Rekomendasi r) {
    Navigator.push(
      context,
      r.sanggar
          ? MaterialPageRoute<void>(
              builder: (_) =>
                  DetailSanggarScreen(sanggarId: r.data['id'].toString()),
            )
          : ruteRingan<void>((_) => DetailPemusikScreen(data: r.data)),
    );
  }

  Widget _kartu(BuildContext context, Rekomendasi r) => r.sanggar
      ? SanggarCard(
          sanggar: r.data,
          rasioFoto: _rasioFoto,
          onTap: () => _buka(context, r),
        )
      : PemusikCard(
          pemusik: r.data,
          rasioFoto: _rasioFoto,
          onTap: () => _buka(context, r),
        );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Rekomendasi>>(
      future: data,
      builder: (context, snapshot) {
        final memuat = snapshot.connectionState == ConnectionState.waiting;
        final daftar = snapshot.data ?? const <Rekomendasi>[];
        if (!memuat && daftar.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: jarakTepi),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (subjudul != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subjudul!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (memuat)
              const SizedBox(
                height: 120,
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.orange),
                ),
              )
            else if (grid)
              _grid(context, daftar)
            else
              _baris(context, daftar),
          ],
        );
      },
    );
  }

  Widget _baris(BuildContext context, List<Rekomendasi> daftar) {
    return SizedBox(
      height: KatalogCard.tinggi(context, _lebarKartu, rasio: _rasioFoto) + 14,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(jarakTepi, 0, jarakTepi - _jarak, 14),
        scrollDirection: Axis.horizontal,
        addAutomaticKeepAlives: false,
        itemCount: daftar.length,
        itemExtent: _lebarKartu + _jarak,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(right: _jarak),
          child: _kartu(context, daftar[index]),
        ),
      ),
    );
  }

  Widget _grid(BuildContext context, List<Rekomendasi> daftar) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: jarakTepi),
      child: LayoutBuilder(
        builder: (context, batas) {
          final lebar = (batas.maxWidth - _jarak) / 2;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: daftar.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: _jarak,
              mainAxisSpacing: _jarak,
              // Tinggi kartu mengikuti lebar & skala teks (sama dengan
              // grid katalog), jadi tidak ada teks yang terpotong.
              mainAxisExtent: KatalogCard.tinggi(
                context,
                lebar,
                rasio: _rasioFoto,
              ),
            ),
            itemBuilder: (context, index) => _kartu(context, daftar[index]),
          );
        },
      ),
    );
  }
}
