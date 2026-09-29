import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../l10n/localized_text.dart';
import '../models/keranjang_item.dart';
import '../services/keranjang_service.dart';
import 'checkout_screen.dart';

// ============================================================
// KERANJANG SCREEN
// ============================================================
//
// Menampilkan semua item keranjang pelanggan, bisa dari
// beberapa sanggar berbeda sekaligus (mirip keranjang belanja
// di marketplace). Dari sini pelanggan lanjut ke satu kali
// checkout untuk semua item.
// ============================================================

class KeranjangScreen extends StatefulWidget {
  const KeranjangScreen({super.key});

  @override
  State<KeranjangScreen> createState() => _KeranjangScreenState();
}

class _KeranjangScreenState extends State<KeranjangScreen> {
  static const Color _orange = Color(0xFFF57C00);
  static const Color _background = Color(0xFFFFFAF4);

  final _service = KeranjangService();

  bool isLoading = true;
  List<KeranjangItem> items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Bisa terpanggil setelah checkout menghapus layar ini dari stack
    // (redirect ke Riwayat Pesanan).
    if (!mounted) return;
    setState(() => isLoading = true);

    try {
      final data = await _service.getKeranjang();
      if (!mounted) return;
      setState(() {
        items = data;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal memuat keranjang:', 'Failed to load cart:')} $e',
          ),
        ),
      );
    }
  }

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  double get totalHarga => items.fold(0, (sum, item) => sum + item.harga);

  String _namaSanggar(KeranjangItem item) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    if (isEnglish && item.namaSanggarEn?.trim().isNotEmpty == true) {
      return item.namaSanggarEn!;
    }
    return item.namaSanggar;
  }

  Future<void> _hapusItem(KeranjangItem item) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t(context, 'Hapus dari keranjang?', 'Remove from cart?')),
        content: Text(
          '${item.namaSanggar} - ${item.jumlahTarian} ${t(context, 'Tarian', 'Dances')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t(context, 'Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              t(context, 'Hapus', 'Remove'),
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (konfirmasi != true) return;

    try {
      await _service.hapusDariKeranjang(item.id);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal menghapus:', 'Failed to remove:')} $e',
          ),
        ),
      );
    }
  }

  void _lanjutCheckout() {
    if (items.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CheckoutScreen()),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final groups = <String, List<KeranjangItem>>{};
    for (final item in items) {
      groups.putIfAbsent(_namaSanggar(item), () => []).add(item);
    }

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        foregroundColor: const Color(0xFF1F2937),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: t(context, 'Kembali', 'Back'),
        ),
        title: Text(
          l10n.translate('cartTitle'),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: Color(0xFF1F2937),
          ),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : items.isEmpty
          ? _buildKosong()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
                children: [
                  _buildCartHeader(),
                  const SizedBox(height: 12),
                  ...groups.entries.map((entry) {
                    final groupItems = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFEFE7DE)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.storefront_rounded,
                                size: 16,
                                color: _orange,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: Color(0xFF1F2937),
                                  ),
                                ),
                              ),
                              Text(
                                '${groupItems.length} ${groupItems.length == 1 ? t(context, 'item', 'item') : l10n.translate('items')}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ...groupItems.map((item) => _buildItemCard(item)),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
      bottomNavigationBar: items.isEmpty ? null : _buildBottomBar(),
    );
  }

  Widget _buildCartHeader() {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEFE1D2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.shopping_bag_outlined, color: _orange),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate('cartSummaryLabel'),
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                Text(
                  '${items.length} ${items.length == 1 ? t(context, 'pesanan', 'order') : t(context, 'pesanan', 'orders')} • ${formatRupiah(totalHarga)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: Color(0xFF1F2937),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKosong() {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shopping_cart_outlined, color: Colors.grey, size: 48),
          SizedBox(height: 12),
          Text(l10n.translate('cartEmpty')),
          SizedBox(height: 4),
          Text(
            l10n.translate('cartEmptyHint'),
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  String _formatTanggalAman(DateTime tanggal) {
    try {
      return DateFormat(
        'EEEE, d MMMM y',
        Localizations.localeOf(context).languageCode == 'en'
            ? 'en_US'
            : 'id_ID',
      ).format(tanggal);
    } catch (_) {
      try {
        return DateFormat(
          'EEEE, d MMMM y',
          Localizations.localeOf(context).languageCode == 'en'
              ? 'en_US'
              : 'id_ID',
        ).format(tanggal);
      } catch (_) {
        return '${tanggal.day}/${tanggal.month}/${tanggal.year}';
      }
    }
  }

  String _formatJamAman(String? waktu) {
    if (waktu == null || waktu.isEmpty) return '';
    return waktu.length >= 5 ? waktu.substring(0, 5) : waktu;
  }

  Widget _buildItemCard(KeranjangItem item) {
    try {
      final l10n = AppLocalizations.of(context);
      final isEnglish = Localizations.localeOf(context).languageCode == 'en';
      final isMusic = item.pemusikId != null || item.komunitasId != null;
      final namaProduk = item.tarian.isNotEmpty
          ? item.tarian
                .map(
                  (t) => isEnglish && t.namaTarianEn?.trim().isNotEmpty == true
                      ? t.namaTarianEn!
                      : t.namaTarian,
                )
                .join(', ')
          : isMusic
          ? (item.namaProduk?.trim().isNotEmpty == true
                ? item.namaProduk!
                : t(context, 'Pemesanan musik', 'Music booking'))
          : '${l10n.translate('packageLabel')} ${item.jumlahTarian} ${l10n.translate('danceLabel')}';

      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF9F4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.orange.shade100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isMusic
                            ? t(context, 'Pemusik', 'Musician')
                            : l10n.translate('danceLabel'),
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        namaProduk,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      const SizedBox(height: 5),
                      if (!isMusic)
                        Text(
                          '${l10n.translate('packageLabel')} ${item.jumlahTarian} ${l10n.translate('danceLabel')}',
                          style: const TextStyle(
                            color: _orange,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        )
                      else
                        Text(
                          item.instrumenProduk?.trim().isNotEmpty == true
                              ? item.instrumenProduk!
                              : t(
                                  context,
                                  'Satu alat musik dari pemusik ini',
                                  'One musical instrument from this musician',
                                ),
                          style: TextStyle(
                            color: _orange,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _hapusItem(item),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                    size: 20,
                  ),
                  visualDensity: VisualDensity.compact,
                  splashRadius: 18,
                ),
              ],
            ),
            const Divider(height: 18),
            _infoRow(
              Icons.calendar_month,
              _formatTanggalAman(item.tanggalAcara),
            ),
            if (item.waktuAcara != null && item.waktuAcara!.isNotEmpty)
              _infoRow(Icons.access_time, _formatJamAman(item.waktuAcara)),
            _infoRow(Icons.location_on_outlined, item.lokasiAcara),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    item.harga > 0
                        ? Icons.verified_outlined
                        : Icons.info_outline_rounded,
                    size: 16,
                    color: item.harga > 0 ? Colors.green : _orange,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      item.harga > 0
                          ? (isMusic
                                ? t(
                                    context,
                                    'Harga produk musik sudah tersedia',
                                    'Music service price is available',
                                  )
                                : t(
                                    context,
                                    'Harga paket sudah tersedia',
                                    'Package price is available',
                                  ))
                          : t(
                              context,
                              'Harga akan dikonfirmasi penyedia jasa',
                              'The price will be confirmed by the service provider',
                            ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF4B5563),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.translate('subtotalLabel'),
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                Text(
                  item.harga > 0
                      ? formatRupiah(item.harga)
                      : t(
                          context,
                          'Harga dikonfirmasi',
                          'Price to be confirmed',
                        ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: _orange,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('Gagal render item keranjang ${item.id}: $e');

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.red.shade100),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.namaSanggar,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t(
                      context,
                      'Ada data yang tidak lengkap untuk item ini.',
                      'Some data for this item is incomplete.',
                    ),
                    style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _hapusItem(item),
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      );
    }
  }

  Widget _infoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.grey),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.translate('totalLabel'),
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  Text(
                    formatRupiah(totalHarga),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _orange,
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: _lanjutCheckout,
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: Text(
                l10n.translate('checkout'),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
