import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../l10n/localized_text.dart';
import '../models/keranjang_item.dart';
import '../services/keranjang_service.dart';
import '../widgets/tombol_gradien.dart';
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
  static const Color _orange = Color(0xFFE0530A);
  static const Color _background = Color(0xFFF7F7F8);
  static const Color _ink = Color(0xFF1F2937);
  static const Color _muted = Color(0xFF6B7280);
  static const Color _garis = Color(0xFFF1F1F3);
  static const Color _merah = Color(0xFFDC2626);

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
              style: const TextStyle(color: _merah),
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
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: _ink,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: t(context, 'Kembali', 'Back'),
        ),
        title: Text(
          l10n.translate('cartTitle'),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: _ink,
          ),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : items.isEmpty
          ? _buildKosong()
          : RefreshIndicator(
              color: _orange,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  for (final entry in groups.entries)
                    _buildGrup(entry.key, entry.value),
                ],
              ),
            ),
      bottomNavigationBar: items.isEmpty ? null : _buildBottomBar(),
    );
  }

  // ============================================================
  // GRUP PER SANGGAR
  // ============================================================
  //
  // Satu kartu putih per sanggar: nama sanggar di atas, item di
  // bawahnya dipisah garis tipis -- tanpa kartu di dalam kartu.

  Widget _buildGrup(String namaSanggar, List<KeranjangItem> groupItems) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    namaSanggar,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: _ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  _jumlahItem(groupItems.length),
                  style: const TextStyle(fontSize: 12, color: _muted),
                ),
              ],
            ),
          ),
          for (final item in groupItems) ...[
            const Divider(height: 1, thickness: 1, color: _garis),
            _buildItem(item),
          ],
        ],
      ),
    );
  }

  String _jumlahItem(int n) =>
      '$n ${t(context, 'item', n == 1 ? 'item' : 'items')}';

  Widget _buildKosong() {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.shopping_cart_outlined,
              color: Color(0xFFD1D5DB),
              size: 44,
            ),
            const SizedBox(height: 14),
            Text(
              l10n.translate('cartEmpty'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.translate('cartEmptyHint'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _muted),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTanggalAman(DateTime tanggal) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    try {
      return DateFormat(
        'EEEE, d MMMM y',
        isEnglish ? 'en_US' : 'id_ID',
      ).format(tanggal);
    } catch (_) {
      return '${tanggal.day}/${tanggal.month}/${tanggal.year}';
    }
  }

  /// "19.00" (Indonesia) atau "19:00" (Inggris); kosong bila belum diisi.
  String _formatJamAman(String? waktu) {
    if (waktu == null || waktu.trim().isEmpty) return '';
    final jam = waktu.length >= 5 ? waktu.substring(0, 5) : waktu;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    return isEnglish ? jam : jam.replaceAll(':', '.');
  }

  // ============================================================
  // BARIS ITEM
  // ============================================================
  //
  // Nama item tebal + tombol hapus, nama paket abu-abu, lalu dua baris
  // teks polos (tanggal · jam, lokasi) dengan harga rata kanan.

  Widget _buildItem(KeranjangItem item) {
    try {
      final l10n = AppLocalizations.of(context);
      final isEnglish = Localizations.localeOf(context).languageCode == 'en';
      final isMusic = item.pemusikId != null || item.komunitasId != null;
      final namaPaket =
          '${l10n.translate('packageLabel')} ${item.jumlahTarian} ${l10n.translate('danceLabel')}';

      final String judul;
      final String? subjudul;
      if (isMusic) {
        judul = item.namaProduk?.trim().isNotEmpty == true
            ? item.namaProduk!
            : t(context, 'Pemesanan musik', 'Music booking');
        subjudul = item.instrumenProduk?.trim().isNotEmpty == true
            ? item.instrumenProduk!
            : null;
      } else if (item.tarian.isNotEmpty) {
        judul = item.tarian
            .map(
              (t) => isEnglish && t.namaTarianEn?.trim().isNotEmpty == true
                  ? t.namaTarianEn!
                  : t.namaTarian,
            )
            .join(', ');
        subjudul = namaPaket;
      } else {
        // Tanpa daftar tarian, nama paket sudah menjadi judulnya.
        judul = namaPaket;
        subjudul = null;
      }

      final jam = _formatJamAman(item.waktuAcara);
      final waktu = [
        _formatTanggalAman(item.tanggalAcara),
        if (jam.isNotEmpty) jam,
      ].join(' · ');
      final lokasi = item.lokasiAcara.trim();

      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      judul,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        height: 1.35,
                        color: _ink,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _hapusItem(item),
                  tooltip: t(context, 'Hapus dari keranjang', 'Remove'),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: _merah,
                    size: 20,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (subjudul != null)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  subjudul,
                  style: const TextStyle(fontSize: 12.5, color: _muted),
                ),
              ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(waktu, style: _gayaDetail),
                        if (lokasi.isNotEmpty)
                          Text(
                            lokasi,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _gayaDetail,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    item.harga > 0
                        ? formatRupiah(item.harga)
                        : t(context, 'Harga dikonfirmasi', 'Price on request'),
                    style: item.harga > 0
                        ? const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: _orange,
                          )
                        : const TextStyle(fontSize: 12.5, color: _muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('Gagal render item keranjang ${item.id}: $e');

      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                t(
                  context,
                  'Ada data yang tidak lengkap untuk item ini.',
                  'Some data for this item is incomplete.',
                ),
                style: const TextStyle(fontSize: 12.5, color: _muted),
              ),
            ),
            IconButton(
              onPressed: () => _hapusItem(item),
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: _merah,
                size: 20,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      );
    }
  }

  static const _gayaDetail = TextStyle(
    fontSize: 12.5,
    height: 1.5,
    color: Color(0xFF4B5563),
  );

  Widget _buildBottomBar() {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _garis)),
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
                    '${l10n.translate('totalLabel')} (${_jumlahItem(items.length)})',
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatRupiah(totalHarga),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            TombolGradien(
              onPressed: _lanjutCheckout,
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                t(context, 'Lanjut ke Pembayaran', 'Checkout'),
                style: const TextStyle(fontSize: 14.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
