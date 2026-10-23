import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import '../services/navigasi_tab.dart';
import '../theme/app_theme.dart';
import '../widgets/rekomendasi_katalog.dart';
import '../widgets/tombol_gradien.dart';
import 'riwayat_pesanan_screen.dart';

// ============================================================
// PESANAN BERHASIL
// ============================================================
//
// Tampil setelah Checkout, dua varian sesuai metode pembayaran:
//
//   Bayar di Tempat            Transfer Bank (via Chat)
//   ------------------------   ------------------------------------
//   Instruksi: siapkan uang    Instruksi: tanya nomor rekening via
//   tunai, bayar ke penyedia   chat, kirim bukti transfer
//   [Daftar Transaksi]         [Chat Sanggar / Pemusik]  (utama)
//   [Cari Paket Lain]          [Daftar Transaksi]
//
// Keduanya: kartu sukses + Total Tagihan, lalu "Lengkapi Acaramu"
// (rekomendasi sanggar / pemusik lain). Pesan sanggar -> pemusik
// didahulukan, dan sebaliknya; penyedia yang baru dipesan tidak
// ditampilkan.
// ============================================================

class PesananBerhasilScreen extends StatefulWidget {
  const PesananBerhasilScreen({
    super.key,
    required this.pesananGroupId,
    required this.totalTagihan,
    this.bayarDiTempat = true,
    this.kodePesanan,
    this.adaHargaMenyusul = false,
    this.sanggarDipesan = const {},
    this.pemusikDipesan = const {},
  });

  final String? pesananGroupId;
  final num totalTagihan;

  /// false = Transfer Bank: pembayaran diatur lewat chat penyedia.
  final bool bayarDiTempat;

  /// Disebut di draf chat ("pesanan ORD-...").
  final String? kodePesanan;

  /// Ada paket yang harganya masih ditentukan penyedia (harga 0).
  final bool adaHargaMenyusul;

  /// Id penyedia di pesanan ini: tidak direkomendasikan lagi.
  final Set<String> sanggarDipesan;
  final Set<String> pemusikDipesan;

  @override
  State<PesananBerhasilScreen> createState() => _PesananBerhasilScreenState();
}

class _PesananBerhasilScreenState extends State<PesananBerhasilScreen> {
  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  // "Lengkapi acara": pesan tari -> tawarkan musik dulu, dan sebaliknya.
  late final Future<List<Rekomendasi>> _rekomendasi = muatRekomendasi(
    utamakanPemusik:
        widget.sanggarDipesan.isNotEmpty && widget.pemusikDipesan.isEmpty,
    sanggarDikecualikan: widget.sanggarDipesan,
    pemusikDikecualikan: widget.pemusikDipesan,
  );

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

  bool _membukaChat = false;

  /// Transfer Bank: chat penyedia pesanan ini dengan draf menanyakan
  /// nomor rekening (nomor rekening belum tersimpan di aplikasi).
  Future<void> _chatPenyedia() async {
    final id = widget.pesananGroupId;
    if (id == null || _membukaChat) return;

    final kode = widget.kodePesanan == null ? '' : ' ${widget.kodePesanan}';
    setState(() => _membukaChat = true);
    try {
      await chatPenyediaPesanan(
        context,
        id,
        pesan:
            'Halo Kak, saya baru membuat pesanan$kode dengan pembayaran '
            'transfer. Boleh info nomor rekening untuk pembayarannya?',
      );
    } finally {
      if (mounted) setState(() => _membukaChat = false);
    }
  }

  Widget _tombolDaftarTransaksi() {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: _bukaDaftarTransaksi,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.orangeDeep,
          side: const BorderSide(color: AppColors.orange, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        child: Text(
          tr('Daftar Transaksi', 'My Transactions'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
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
          BagianRekomendasi(
            data: _rekomendasi,
            judul: tr('Lengkapi Acaramu', 'Complete Your Event'),
            subjudul: tr(
              'Mungkin kamu suka sanggar tari dan pemusik ini',
              'You might like these dance studios and musicians',
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // KARTU SUKSES
  // ============================================================

  Widget _kartuSukses() {
    final total = widget.totalTagihan;
    final tunai = widget.bayarDiTempat;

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
            tunai
                ? tr(
                    'Sip, pesananmu berhasil dibuat!',
                    'Your order has been placed!',
                  )
                : tr('Pesanan berhasil dibuat!', 'Order placed!'),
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
                Icon(
                  tunai
                      ? Icons.payments_outlined
                      : Icons.account_balance_outlined,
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
                Icon(
                  tunai
                      ? Icons.account_balance_wallet_outlined
                      : Icons.chat_bubble_outline,
                  color: AppColors.inkSoft,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tunai
                        ? tr(
                            'Siapkan uang tunai pas acara ya! Jangan lupa bayar '
                                'langsung ke pihak sanggar/pemusik, terus kasih '
                                'ulasan terbaikmu di aplikasi biar acara '
                                'selanjutnya makin seru!',
                            'Have cash ready on the event day! Pay the studio/'
                                'musician directly, then leave your best review in '
                                'the app to make the next event even better!',
                          )
                        : tr(
                            'Hubungi sanggar/pemusik via Chat untuk konfirmasi '
                                'nomor rekening dan kirim bukti transfer ya. '
                                'Jangan lupa beri ulasan setelah acara selesai '
                                'biar seniman lokal makin berkembang!',
                            'Chat the studio/musician to confirm their bank '
                                'account and send your transfer receipt. Don\'t '
                                'forget to leave a review after the event so local '
                                'artists keep growing!',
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
          if (tunai)
            Row(
              children: [
                Expanded(child: _tombolDaftarTransaksi()),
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
            )
          else ...[
            TombolGradien.ikon(
              onPressed: widget.pesananGroupId == null ? null : _chatPenyedia,
              memuat: _membukaChat,
              height: 50,
              icon: const Icon(Icons.chat_bubble_outline, size: 20),
              label: Text(
                tr('Chat Sanggar / Pemusik', 'Chat Studio / Musician'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14.5),
              ),
            ),
            const SizedBox(height: 10),
            _tombolDaftarTransaksi(),
          ],
        ],
      ),
    );
  }
}
