import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../l10n/localized_text.dart';
import '../models/keranjang_item.dart';
import '../services/keranjang_service.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/ubah_item_keranjang_sheet.dart';
import 'checkout_screen.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// KERANJANG SCREEN
// ============================================================
//
// Menampilkan semua item keranjang pelanggan, bisa dari
// beberapa sanggar berbeda sekaligus (mirip keranjang belanja
// di marketplace).
//
// Seperti Tokopedia, item dipilih dengan centang: "Pilih Semua",
// per sanggar, atau per item. Total & tombol "Lanjut Pembayaran"
// hanya menghitung item terpilih, dan hanya item itu yang dibawa ke
// checkout; sisanya tetap di keranjang. Saat dibuka semua item
// tercentang, begitu juga item baru yang masuk setelahnya.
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

  /// id item yang dicentang.
  final Set<String> _dipilih = {};

  /// id item yang sudah pernah tampil; item di luar ini dianggap baru
  /// dan langsung dicentang.
  final Set<String> _dikenal = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [diam]: muat ulang di latar tanpa mengganti daftar dengan spinner
  /// (mis. sekembali dari checkout), supaya layar tidak berkedip.
  Future<void> _load({bool diam = false}) async {
    // Bisa terpanggil setelah checkout menghapus layar ini dari stack
    // (redirect ke Riwayat Pesanan).
    if (!mounted) return;
    if (!diam) setState(() => isLoading = true);

    try {
      final data = await _service.getKeranjang();
      if (!mounted) return;
      setState(() {
        items = data;
        final ids = {for (final item in data) item.id};
        _dipilih
          ..retainAll(ids)
          ..addAll(ids.difference(_dikenal));
        _dikenal.addAll(ids);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal memuat keranjang:', 'Failed to load cart:')} ${pesanGalatUmum(e)}',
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

  // ============================================================
  // PILIHAN
  // ============================================================

  List<KeranjangItem> get _terpilih =>
      items.where((item) => _dipilih.contains(item.id)).toList();

  double get _totalTerpilih =>
      _terpilih.fold(0, (sum, item) => sum + item.harga);

  /// true semua tercentang, false tidak ada, null sebagian.
  bool? _status(List<KeranjangItem> daftar) {
    final n = daftar.where((item) => _dipilih.contains(item.id)).length;
    if (n == 0) return false;
    return n == daftar.length ? true : null;
  }

  /// Centang semua [daftar]; bila sudah semua, lepas semua.
  void _alihkan(List<KeranjangItem> daftar) {
    final ids = daftar.map((item) => item.id);
    setState(() {
      if (_status(daftar) == true) {
        _dipilih.removeAll(ids);
      } else {
        _dipilih.addAll(ids);
      }
    });
  }

  void _alihkanItem(KeranjangItem item) {
    setState(() {
      if (!_dipilih.remove(item.id)) _dipilih.add(item.id);
    });
  }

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

    if (konfirmasi != true || !mounted) return;

    // Optimistis: kartu langsung hilang, badge langsung turun; server
    // menyusul. Bila gagal, item dikembalikan ke posisinya.
    final posisi = items.indexWhere((i) => i.id == item.id);
    if (posisi < 0) return;
    final masihDipilih = _dipilih.contains(item.id);
    setState(() {
      items = List.of(items)..removeAt(posisi);
      _dipilih.remove(item.id);
    });
    if (KeranjangService.jumlahItem.value > 0) {
      KeranjangService.jumlahItem.value--;
    }

    try {
      await _service.hapusDariKeranjang(item.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        items = List.of(items)..insert(posisi.clamp(0, items.length), item);
        if (masihDipilih) _dipilih.add(item.id);
      });
      unawaited(KeranjangService.segarkanJumlahKeranjang());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal menghapus:', 'Failed to remove:')} ${pesanGalatUmum(e)}',
          ),
        ),
      );
    }
  }

  Future<void> _ubahItem(KeranjangItem item) async {
    final tersimpan = await tampilkanUbahItemKeranjang(context, item);
    if (!tersimpan || !mounted) return;

    // Muat ulang di latar: kartu diperbarui tanpa spinner/kedip, dan
    // centang item tetap seperti sebelumnya.
    await _load(diam: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t(context, 'Pesanan diperbarui', 'Order updated')),
      ),
    );
  }

  void _lanjutCheckout() {
    if (_dipilih.isEmpty) return;

    Navigator.push(
      context,
      ruteRingan((_) => CheckoutScreen(itemIds: Set.of(_dipilih))),
    ).then((_) => _load(diam: true));
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    // Dikelompokkan per penyedia (sanggar/pemusik/komunitas).
    final groups = <String, List<KeranjangItem>>{};
    for (final item in items) {
      final kunci =
          item.sanggarId ??
          item.pemusikId ??
          item.komunitasId ??
          item.namaSanggar;
      groups.putIfAbsent(kunci, () => []).add(item);
    }
    final kunciGrup = groups.keys.toList();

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
              onRefresh: () => _load(diam: true),
              child: KembaliKeAtas(
                // Item 0 = "Pilih semua"; sisanya satu kartu per penyedia,
                // dibangun saat tampil. Key per penyedia menjaga state kartu
                // tetap di tempatnya saat item dihapus.
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: 1 + kunciGrup.length,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildPilihSemua(),
                      );
                    }
                    final kunci = kunciGrup[index - 1];
                    return KeyedSubtree(
                      key: ValueKey(kunci),
                      child: _buildGrup(groups[kunci]!),
                    );
                  },
                ),
              ),
            ),
      bottomNavigationBar: items.isEmpty ? null : _buildBottomBar(),
    );
  }

  BoxDecoration get _kartu => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    boxShadow: [
      BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10),
    ],
  );

  String _jumlahItem(int n) =>
      '$n ${t(context, 'item', n == 1 ? 'item' : 'items')}';

  Widget _buildPilihSemua() {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: _kartu,
        child: InkWell(
          onTap: () => _alihkan(items),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
            child: Row(
              children: [
                _Centang(value: _status(items), onTap: () => _alihkan(items)),
                const SizedBox(width: 4),
                Text(
                  '${t(context, 'Pilih Semua', 'Select All')} (${_jumlahItem(items.length)})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // GRUP PER SANGGAR
  // ============================================================
  //
  // Satu kartu putih per penyedia: centang grup + nama + lencana
  // terverifikasi di atas, item di bawahnya dipisah garis tipis.

  Widget _buildGrup(List<KeranjangItem> grup) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: _kartu,
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => _alihkan(grup),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 16, 8),
                child: Row(
                  children: [
                    _Centang(value: _status(grup), onTap: () => _alihkan(grup)),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        _namaSanggar(grup.first),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: _ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Tooltip(
                      message: t(
                        context,
                        'Terverifikasi Dinas Kebudayaan',
                        'Verified by the Culture Office',
                      ),
                      child: Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: _orange.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final item in grup) ...[
              const Divider(height: 1, thickness: 1, color: _garis),
              _buildItem(item),
            ],
          ],
        ),
      ),
    );
  }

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
        'EEE, d MMM y',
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
  // Centang + gambar mini 60x60 di kiri; di kanannya nama item, paket,
  // tanggal · jam, lokasi, lalu harga rata kanan dan tombol hapus di
  // pojok kanan bawah. Ketuk baris untuk mencentang/melepas.

  Widget _buildItem(KeranjangItem item) {
    final isMusic = item.pemusikId != null || item.komunitasId != null;
    final dipilih = _dipilih.contains(item.id);

    try {
      final l10n = AppLocalizations.of(context);
      final isEnglish = Localizations.localeOf(context).languageCode == 'en';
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

      return InkWell(
        onTap: () => _alihkanItem(item),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _Centang(
                  value: dipilih,
                  onTap: () => _alihkanItem(item),
                ),
              ),
              const SizedBox(width: 4),
              _Thumbnail(url: item.fotoThumbnail, musik: isMusic),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        height: 1.35,
                        color: _ink,
                      ),
                    ),
                    if (subjudul != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subjudul,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: _muted),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(child: Text(waktu, style: _gayaDetail)),
                        _TombolUbah(onTap: () => _ubahItem(item)),
                      ],
                    ),
                    if (lokasi.isNotEmpty)
                      Text(
                        lokasi,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _gayaDetail,
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.harga > 0
                                ? formatRupiah(item.harga)
                                : t(
                                    context,
                                    'Harga dikonfirmasi',
                                    'Price on request',
                                  ),
                            textAlign: TextAlign.right,
                            style: item.harga > 0
                                ? const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: _orange,
                                  )
                                : const TextStyle(
                                    fontSize: 12.5,
                                    color: _muted,
                                  ),
                          ),
                        ),
                        _TombolHapus(onTap: () => _hapusItem(item)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      debugPrint('Gagal render item keranjang ${item.id}: $e');

      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
        child: Row(
          children: [
            _Centang(value: dipilih, onTap: () => _alihkanItem(item)),
            const SizedBox(width: 4),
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
            _TombolHapus(onTap: () => _hapusItem(item)),
          ],
        ),
      );
    }
  }

  static const _gayaDetail = TextStyle(
    fontSize: 12.5,
    height: 1.45,
    color: _muted,
  );

  // ============================================================
  // BILAH BAWAH
  // ============================================================

  Widget _buildBottomBar() {
    final terpilih = _terpilih.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _garis)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            _Centang(
              value: _status(items),
              onTap: () => _alihkan(items),
              label: t(context, 'Pilih semua', 'Select all'),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      t(
                        context,
                        'Total ($terpilih item terpilih)',
                        'Total ($terpilih selected)',
                      ),
                      maxLines: 1,
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatRupiah(_totalTerpilih),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            TombolGradien(
              onPressed: terpilih == 0 ? null : _lanjutCheckout,
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                t(
                  context,
                  'Lanjut Pembayaran ($terpilih)',
                  'Checkout ($terpilih)',
                ),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

/// Kotak centang oranye. [value] null = sebagian terpilih (garis).
class _Centang extends StatelessWidget {
  const _Centang({required this.value, required this.onTap, this.label});

  final bool? value;
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Checkbox(
      value: value,
      tristate: true,
      // Nilai berikutnya dihitung pemanggil (centang semua/lepas semua).
      onChanged: (_) => onTap(),
      activeColor: _KeranjangScreenState._orange,
      checkColor: Colors.white,
      side: const BorderSide(color: Color(0xFFD1D5DB), width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      visualDensity: VisualDensity.compact,
      semanticLabel: label,
    );
  }
}

/// Gambar mini 60x60 bersudut membulat; ikon tari/musik bila tidak
/// ada foto atau foto gagal dimuat.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.url, required this.musik});

  final String? url;
  final bool musik;

  @override
  Widget build(BuildContext context) {
    final cadangan = Container(
      color: const Color(0xFFF3F4F6),
      alignment: Alignment.center,
      child: Icon(
        musik ? Icons.music_note_outlined : Icons.theater_comedy_outlined,
        size: 24,
        color: const Color(0xFFB0B5BD),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 60,
        height: 60,
        child: url == null
            ? cadangan
            : GambarJaringan(url!, saatGagal: cadangan),
      ),
    );
  }
}

/// Tautan teks "Ubah" oranye tanpa latar/bingkai, sejajar baris tanggal.
class _TombolUbah extends StatelessWidget {
  const _TombolUbah({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: _KeranjangScreenState._orange,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      child: Text(t(context, 'Ubah', 'Edit')),
    );
  }
}

class _TombolHapus extends StatelessWidget {
  const _TombolHapus({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: t(context, 'Hapus dari keranjang', 'Remove from cart'),
      icon: const Icon(
        Icons.delete_outline_rounded,
        size: 20,
        color: _KeranjangScreenState._merah,
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}
