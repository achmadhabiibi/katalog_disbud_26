import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import '../services/navigasi_tab.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../utils/foto_sanggar.dart';
import '../widgets/katalog_card.dart';
import '../widgets/pemusik_card.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/sanggar_card.dart';
import '../widgets/tombol_gradien.dart';
import 'detail_pemusik_screen.dart';
import 'detail_sanggar_screen.dart';
import 'riwayat_pesanan_screen.dart';

// ============================================================
// PESANAN BERHASIL (BAYAR DI TEMPAT)
// ============================================================
//
// Tampil setelah Checkout dengan metode "Bayar di Tempat":
//
//   1. Kartu sukses: judul + Total Tagihan.
//   2. Instruksi: siapkan uang tunai, bayar langsung ke penyedia,
//      lalu beri ulasan di aplikasi.
//   3. Aksi: "Daftar Transaksi" (Riwayat Pesanan, pesanan baru di
//      urutan teratas) dan "Cari Paket Lain" (tab Sanggar).
//   4. "Lengkapi Acaramu": rekomendasi sanggar / pemusik lain.
//      Pesan sanggar -> pemusik didahulukan, dan sebaliknya; penyedia
//      yang baru dipesan tidak ditampilkan.
//
// Transfer Bank tetap langsung ke Riwayat Pesanan (perlu unggah
// bukti transfer di sana).
// ============================================================

class PesananBerhasilScreen extends StatefulWidget {
  const PesananBerhasilScreen({
    super.key,
    required this.pesananGroupId,
    required this.totalTagihan,
    this.adaHargaMenyusul = false,
    this.sanggarDipesan = const {},
    this.pemusikDipesan = const {},
  });

  final String? pesananGroupId;
  final num totalTagihan;

  /// Ada paket yang harganya masih ditentukan penyedia (harga 0).
  final bool adaHargaMenyusul;

  /// Id penyedia di pesanan ini: tidak direkomendasikan lagi.
  final Set<String> sanggarDipesan;
  final Set<String> pemusikDipesan;

  @override
  State<PesananBerhasilScreen> createState() => _PesananBerhasilScreenState();
}

/// Satu kartu rekomendasi: sanggar atau pemusik.
typedef _Rekomendasi = ({bool sanggar, Map<String, dynamic> data});

class _PesananBerhasilScreenState extends State<PesananBerhasilScreen> {
  static const _lebarKartu = 170.0;
  static const _rasioFoto = 1.25;
  static const _maksRekomendasi = 8;

  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  late final Future<List<_Rekomendasi>> _rekomendasi = _muatRekomendasi();

  Future<List<_Rekomendasi>> _muatRekomendasi() async {
    // Satu daftar gagal dimuat tidak menghilangkan daftar lainnya.
    Future<List<Map<String, dynamic>>> aman(
      Future<List<Map<String, dynamic>>> Function() muat,
    ) async {
      try {
        return await muat();
      } catch (e) {
        debugPrint('[PesananBerhasil] rekomendasi gagal dimuat: $e');
        return [];
      }
    }

    final (sanggarSemua, pemusikSemua) = await (
      aman(() => SupabaseService.getSanggar().then(urutkanSanggarUnggulan)),
      aman(SupabaseService.getPemusik),
    ).wait;

    final sanggar = [
      for (final s in sanggarSemua)
        if (!widget.sanggarDipesan.contains(s['id']?.toString()))
          (sanggar: true, data: s),
    ];
    final pemusik = [
      for (final p in pemusikSemua)
        if (!widget.pemusikDipesan.contains(p['id']?.toString()))
          (sanggar: false, data: p),
    ];

    // "Lengkapi acara": pesan tari -> tawarkan musik, dan sebaliknya.
    final (
      utama,
      pelengkap,
    ) = widget.sanggarDipesan.isNotEmpty && widget.pemusikDipesan.isEmpty
        ? (pemusik, sanggar)
        : (sanggar, pemusik);

    // Selang-seling, kategori utama lebih dulu.
    final hasil = <_Rekomendasi>[];
    for (var i = 0; hasil.length < _maksRekomendasi; i++) {
      if (i >= utama.length && i >= pelengkap.length) break;
      if (i < utama.length) hasil.add(utama[i]);
      if (i < pelengkap.length && hasil.length < _maksRekomendasi) {
        hasil.add(pelengkap[i]);
      }
    }
    return hasil;
  }

  void _bukaDaftarTransaksi() {
    // Menggantikan layar ini: "kembali" dari Riwayat Pesanan langsung
    // ke halaman utama, bukan ke layar sukses lagi.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            RiwayatPesananScreen(pesananBaruId: widget.pesananGroupId),
      ),
    );
  }

  void _cariPaketLain() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    NavigasiTab.buka(NavigasiTab.sanggar);
  }

  void _bukaRekomendasi(_Rekomendasi r) {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: tr('Tutup', 'Close'),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded, color: AppColors.ink),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _kartuSukses(),
          ),
          const SizedBox(height: 28),
          _bagianRekomendasi(),
        ],
      ),
    );
  }

  // ============================================================
  // KARTU SUKSES
  // ============================================================

  Widget _kartuSukses() {
    final total = widget.totalTagihan;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.orangeTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: AppColors.orange,
                size: 44,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            tr(
              'Sip, pesananmu berhasil dibuat!',
              'Your order has been placed!',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),

          // Total tagihan
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.orangeTint,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.payments_outlined,
                  color: AppColors.orangeDeep,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('Total Tagihan', 'Total Bill'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
                Text(
                  total > 0
                      ? _rupiah.format(total)
                      : tr('Menunggu konfirmasi', 'Awaiting confirmation'),
                  style: TextStyle(
                    fontSize: total > 0 ? 17 : 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.orangeDeep,
                  ),
                ),
              ],
            ),
          ),
          if (widget.adaHargaMenyusul && total > 0) ...[
            const SizedBox(height: 6),
            Text(
              tr(
                '+ harga sebagian paket menyusul dari penyedia',
                '+ some package prices will follow from the provider',
              ),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 14),

          // Instruksi (kotak netral)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.field,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: AppColors.inkSoft,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr(
                      'Siapkan uang tunai pas acara ya! Jangan lupa bayar '
                          'langsung ke pihak sanggar/pemusik, terus kasih '
                          'ulasan terbaikmu di aplikasi biar acara '
                          'selanjutnya makin seru!',
                      'Have cash ready on the event day! Pay the studio/'
                          'musician directly, then leave your best review in '
                          'the app to make the next event even better!',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Aksi
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _bukaDaftarTransaksi,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.orangeDeep,
                      side: const BorderSide(
                        color: AppColors.orange,
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(
                      tr('Daftar Transaksi', 'My Transactions'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TombolGradien(
                  onPressed: _cariPaketLain,
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    tr('Cari Paket Lain', 'Find More Packages'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // REKOMENDASI
  // ============================================================

  Widget _bagianRekomendasi() {
    final tinggiBaris =
        KatalogCard.tinggi(context, _lebarKartu, rasio: _rasioFoto) + 14;

    return FutureBuilder<List<_Rekomendasi>>(
      future: _rekomendasi,
      builder: (context, snapshot) {
        final memuat = snapshot.connectionState == ConnectionState.waiting;
        final data = snapshot.data ?? const <_Rekomendasi>[];
        // Tidak ada rekomendasi: bagian ini tidak ditampilkan sama sekali.
        if (!memuat && data.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Lengkapi Acaramu', 'Complete Your Event'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      'Mungkin kamu suka sanggar tari dan pemusik ini',
                      'You might like these dance studios and musicians',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: tinggiBaris,
              child: memuat
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.orange),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 0, 8, 14),
                      scrollDirection: Axis.horizontal,
                      addAutomaticKeepAlives: false,
                      itemCount: data.length,
                      itemExtent: _lebarKartu + 12,
                      itemBuilder: (context, index) {
                        final r = data[index];
                        return Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: r.sanggar
                              ? SanggarCard(
                                  sanggar: r.data,
                                  rasioFoto: _rasioFoto,
                                  onTap: () => _bukaRekomendasi(r),
                                )
                              : PemusikCard(
                                  pemusik: r.data,
                                  rasioFoto: _rasioFoto,
                                  onTap: () => _bukaRekomendasi(r),
                                ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
