import 'package:flutter/widgets.dart';

// ============================================================
// SLIVER MASONRY (grid bertingkat, tanpa paket tambahan)
// ============================================================
//
// Kolom-kolom berdampingan (SliverCrossAxisGroup), masing-masing satu
// SliverList.builder: kartu tetap dibangun malas (hanya yang terlihat)
// seperti grid biasa.
//
// Item dibagi ke kolom di awal (selalu ke kolom terpendek) memakai
// [perkiraanTinggi], jadi tata letak stabil: kartu tidak berpindah kolom
// saat foto selesai dimuat. Tinggi asli tetap diukur SliverList, jadi
// perkiraan yang meleset hanya membuat ujung kolom sedikit tidak rata,
// tidak pernah overflow.
// ============================================================

class SliverMasonry extends StatelessWidget {
  const SliverMasonry({
    super.key,
    required this.itemCount,
    required this.perkiraanTinggi,
    required this.itemBuilder,
    this.jarak = 12,
    this.tepi = 16,
    this.jumlahKolom = kolomBawaan,
  });

  final int itemCount;

  /// Perkiraan tinggi item [index] bila kolom selebar [lebarKolom].
  final double Function(int index, double lebarKolom) perkiraanTinggi;
  final IndexedWidgetBuilder itemBuilder;

  /// Jarak antar-kolom dan antar-kartu.
  final double jarak;

  /// Jarak kiri & kanan grid.
  final double tepi;

  /// Jumlah kolom untuk lebar grid tertentu.
  final int Function(double lebar) jumlahKolom;

  /// 2 kolom di HP, 3 di tablet / jendela sedang, 4 di layar lebar.
  static int kolomBawaan(double lebar) => lebar >= 1000
      ? 4
      : lebar >= 680
      ? 3
      : 2;

  /// Indeks item per kolom: tiap item masuk ke kolom yang (perkiraan)
  /// tingginya paling kecil; seri -> kolom paling kiri.
  static List<List<int>> bagiKolom({
    required int itemCount,
    required int kolom,
    required double Function(int index) tinggi,
    double jarak = 0,
  }) {
    final isi = List.generate(kolom, (_) => <int>[]);
    final total = List.filled(kolom, 0.0);
    for (var i = 0; i < itemCount; i++) {
      var k = 0;
      for (var j = 1; j < kolom; j++) {
        if (total[j] < total[k]) k = j;
      }
      isi[k].add(i);
      total[k] += tinggi(i) + jarak;
    }
    return isi;
  }

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final lebar = constraints.crossAxisExtent;
        final kolom = jumlahKolom(lebar);
        final lebarKolom = (lebar - 2 * tepi - (kolom - 1) * jarak) / kolom;
        final isi = bagiKolom(
          itemCount: itemCount,
          kolom: kolom,
          tinggi: (i) => perkiraanTinggi(i, lebarKolom),
          jarak: jarak,
        );

        // Celah berupa kolom kosong selebar tetap, supaya semua kolom
        // isi (flex 1) persis sama lebar.
        Widget celah(double lebar) => SliverConstrainedCrossAxis(
          maxExtent: lebar,
          sliver: const SliverToBoxAdapter(child: SizedBox.shrink()),
        );

        return SliverCrossAxisGroup(
          slivers: [
            celah(tepi),
            for (var k = 0; k < kolom; k++) ...[
              if (k > 0) celah(jarak),
              SliverCrossAxisExpanded(
                flex: 1,
                sliver: SliverList.builder(
                  itemCount: isi[k].length,
                  addAutomaticKeepAlives: false,
                  itemBuilder: (context, n) => Padding(
                    padding: EdgeInsets.only(bottom: jarak),
                    child: itemBuilder(context, isi[k][n]),
                  ),
                ),
              ),
            ],
            celah(tepi),
          ],
        );
      },
    );
  }
}
