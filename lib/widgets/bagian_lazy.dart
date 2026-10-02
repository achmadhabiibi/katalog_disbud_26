import 'package:flutter/material.dart';

// ============================================================
// BAGIAN HALAMAN LAZY (halaman detail panjang)
// ============================================================
//
// Pengganti SingleChildScrollView(Column(children: [...])) untuk
// halaman detail yang panjang:
//
//   CustomScrollView(slivers: [
//     SliverBagianLazy([
//       (_) => _buildHero(),
//       (_) => _buildHarga(),
//       ...
//     ]),
//   ])
//
// - Bagian dibangun hanya saat masuk layar (plus cacheExtent), jadi
//   frame pertama (saat transisi halaman) tidak membangun, me-layout,
//   dan melukis seluruh halaman beserta semua fotonya.
// - Bagian yang sudah pernah tampil dipertahankan (keep-alive): status
//   seperti "Baca selengkapnya" & posisi carousel tidak hilang saat
//   digulir menjauh lalu kembali.
// - Align(start) meniru Column(crossAxisAlignment.start): tiap bagian
//   mendapat lebar longgar dan rata kiri, jadi tata letak tidak berubah.
// ============================================================

class SliverBagianLazy extends StatelessWidget {
  const SliverBagianLazy(this.bagian, {super.key});

  final List<WidgetBuilder> bagian;

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: bagian.length,
      itemBuilder: (context, i) => _TetapHidup(
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: bagian[i](context),
        ),
      ),
    );
  }
}

/// Mempertahankan bagian yang sudah pernah dibangun walau digulir
/// keluar layar (tidak dilukis/di-layout, tapi state-nya tetap).
class _TetapHidup extends StatefulWidget {
  const _TetapHidup({required this.child});

  final Widget child;

  @override
  State<_TetapHidup> createState() => _TetapHidupState();
}

class _TetapHidupState extends State<_TetapHidup>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
