import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/dashboard_ui.dart' show LencanaLive;
import '../widgets/pemilik_controller.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/media_ulasan_viewer.dart';
import 'package:intl/intl.dart';

import '../models/catatan_pesanan.dart';
import '../services/keranjang_service.dart';
import '../services/laporan_pesanan_service.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// ADMIN: KONFIRMASI PEMBAYARAN
// ============================================================
//
// Admin memeriksa bukti transfer yang diupload pelanggan lalu
// mengonfirmasi (dibayar) atau menolak pesanan. Ini adalah
// tahap manual sesuai keputusan rapat: tidak pakai payment
// gateway, murni transfer manual + bukti.
//
// Daftar diperbarui real-time: setiap perubahan pesanan_group /
// pesanan_item (pesanan baru, bukti diunggah, status berubah)
// memuat ulang tab yang sedang dibuka tanpa spinner.
// ============================================================

class AdminKonfirmasiPembayaranScreen extends StatefulWidget {
  const AdminKonfirmasiPembayaranScreen({
    super.key,
    this.statusAwal = 'menunggu_konfirmasi',
  });

  /// Tab yang dibuka pertama: salah satu [statuses].
  final String statusAwal;

  static const statuses = [
    'menunggu_konfirmasi',
    'dibayar',
    'selesai',
    'ditolak',
  ];

  /// Isi tab Menunggu: semua pesanan baru. Checkout "Bayar di Tempat"
  /// langsung menunggu_konfirmasi; "Tanya Pembayaran" mulai di
  /// menunggu_pembayaran (pelanggan hanya boleh mengunggah bukti dari
  /// status itu, lihat jaga_pesanan_group) lalu menunggu_konfirmasi
  /// setelah bukti diunggah.
  static const statusMenunggu = ['menunggu_pembayaran', 'menunggu_konfirmasi'];

  /// Nilai pesanan_group.status untuk satu tab [statuses].
  static List<String> statusDb(String tab) =>
      tab == 'menunggu_konfirmasi' ? statusMenunggu : [tab];

  @override
  State<AdminKonfirmasiPembayaranScreen> createState() =>
      _AdminKonfirmasiPembayaranScreenState();
}

class _AdminKonfirmasiPembayaranScreenState
    extends State<AdminKonfirmasiPembayaranScreen>
    with SingleTickerProviderStateMixin {
  static const Color orange = Color(0xFFF57C00);
  static const Color _hijau = Color(0xFF16A34A);
  static const Color _ink = Color(0xFF1F2937);
  static const Color _muted = Color(0xFF6B7280);
  static const Color _garis = Color(0xFFEDEDED);

  final _service = KeranjangService();
  late TabController _tabController;

  static const statuses = AdminKonfirmasiPembayaranScreen.statuses;

  bool loading = true;
  List<Map<String, dynamic>> items = [];

  RealtimeChannel? _channel;
  Timer? _tundaMuat;
  bool _tersambung = false;
  bool _pernahTersambung = false;

  /// Hanya hasil permintaan terakhir yang dipakai (ganti tab /
  /// realtime beruntun tidak saling menimpa).
  int _permintaan = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: statuses.length,
      initialIndex: math.max(0, statuses.indexOf(widget.statusAwal)),
      vsync: this,
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) _load();
    });
    _load();
    _dengarPesanan();
  }

  @override
  void dispose() {
    _tundaMuat?.cancel();
    if (_channel != null) Supabase.instance.client.removeChannel(_channel!);
    _tabController.dispose();
    super.dispose();
  }

  // ============================================================
  // REALTIME
  // ============================================================

  void _dengarPesanan() {
    _channel = Supabase.instance.client
        .channel('admin-konfirmasi-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_group',
          callback: (_) => _jadwalkanMuat(),
        )
        // Item & tarian disisipkan sesudah group-nya: tunggu yang
        // terakhir agar kartu baru langsung lengkap.
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_item',
          callback: (_) => _jadwalkanMuat(),
        )
        .subscribe((status, error) {
          if (error != null) debugPrint('[KonfirmasiAdmin] realtime: $error');
          final aktif = status == RealtimeSubscribeStatus.subscribed;
          if (!mounted) return;
          // Tersambung ulang: muat perubahan yang terlewat.
          if (aktif && _pernahTersambung) _jadwalkanMuat();
          if (aktif) _pernahTersambung = true;
          if (aktif != _tersambung) setState(() => _tersambung = aktif);
        });
  }

  void _jadwalkanMuat() {
    _tundaMuat?.cancel();
    _tundaMuat = Timer(const Duration(milliseconds: 600), () {
      if (mounted) _load(diam: true);
    });
  }

  // ============================================================
  // DATA
  // ============================================================

  /// [diam]: muat ulang di latar (realtime) tanpa spinner.
  Future<void> _load({bool diam = false}) async {
    if (!mounted) return;
    final nomor = ++_permintaan;
    final tab = _tabController.index;
    if (!diam) setState(() => loading = true);

    try {
      final data = await _service.getPesananGroupAdmin(
        status: AdminKonfirmasiPembayaranScreen.statusDb(statuses[tab]),
      );

      if (!mounted || nomor != _permintaan) return;

      final lama = {for (final g in items) g['id']};
      final baru = diam
          ? data.where((g) => !lama.contains(g['id'])).toList()
          : const <Map<String, dynamic>>[];

      setState(() {
        items = data;
        loading = false;
      });

      if (baru.isNotEmpty && statuses[tab] == 'menunggu_konfirmasi') {
        _umumkanPesananBaru(baru);
      }
    } catch (e) {
      if (!mounted || nomor != _permintaan) return;

      setState(() => loading = false);
      if (diam) {
        debugPrint('[KonfirmasiAdmin] muat ulang gagal: $e');
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal memuat pesanan: ${pesanGalatUmum(e)}',
              'Failed to load orders: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  void _umumkanPesananBaru(List<Map<String, dynamic>> baru) {
    final kode = baru.first['order_code']?.toString() ?? '';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _hijau,
          content: Text(
            baru.length == 1
                ? tr(
                    'Pesanan baru menunggu konfirmasi: $kode',
                    'New order awaiting confirmation: $kode',
                  )
                : tr(
                    '${baru.length} pesanan baru menunggu konfirmasi',
                    '${baru.length} new orders awaiting confirmation',
                  ),
          ),
        ),
      );
  }

  // ============================================================
  // FORMAT
  // ============================================================

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  /// "15 Okt 2026, 14:30 WIB". created_at disimpan UTC; dikonversi ke
  /// WIB (UTC+7) apa pun zona waktu perangkat admin.
  static String? _waktuWib(Object? nilai) {
    final waktu = DateTime.tryParse(nilai?.toString() ?? '');
    if (waktu == null) return null;
    final wib = waktu.toUtc().add(const Duration(hours: 7));
    return '${DateFormat('d MMM y, HH:mm', lokalTanggal).format(wib)} WIB';
  }

  /// "Sabtu, 18 Okt 2026" dari tanggal_acara (YYYY-MM-DD).
  static String? _tanggalAcara(Object? nilai) {
    final t = DateTime.tryParse(nilai?.toString() ?? '');
    if (t == null) return null;
    return DateFormat('EEEE, d MMM y', lokalTanggal).format(t);
  }

  /// Jam tampil per tarian ("Jam Tarian 1" -> "19:00 WIB"), atau satu
  /// jam acara bila paket hanya punya satu jam.
  static List<(String, String)> _jadwalJam(
    Map<String, dynamic> item,
    CatatanPesanan catatan,
  ) {
    final jam = <(String, String)>[
      for (final j in catatan.jamTarian)
        if (RegExp(r'\d+').firstMatch(j)?[0] case final n?)
          (
            tr('Jam Tarian $n', 'Dance $n Time'),
            '${j.split('·').last.trim()} WIB',
          ),
    ];
    if (jam.isNotEmpty) return jam;

    final waktu = item['waktu_acara']?.toString() ?? '';
    return [
      (
        tr('Jam Acara', 'Event Time'),
        waktu.length >= 5
            ? '${waktu.substring(0, 5)} WIB'
            : tr('Belum diatur', 'Not set'),
      ),
    ];
  }

  static (Color, Color) _warnaStatus(String status) => switch (status) {
    'menunggu_konfirmasi' ||
    'menunggu_pembayaran' => (const Color(0xFFFFF4E5), orange),
    'dibayar' => (const Color(0xFFE8F5EE), _hijau),
    'selesai' => (const Color(0xFFEAF1FB), const Color(0xFF2563EB)),
    'ditolak' => (const Color(0xFFFDECEC), const Color(0xFFDC2626)),
    _ => (const Color(0xFFF3F4F6), _muted),
  };

  // ============================================================
  // AKSI
  // ============================================================

  Future<void> _konfirmasi(Map<String, dynamic> group) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Setujui pembayaran?', 'Approve payment?')),
        content: Text(
          tr(
            'Pesanan ${group['order_code']} akan ditandai sebagai sudah '
                'dibayar dan diteruskan ke sanggar terkait.',
            'Order ${group['order_code']} will be marked as paid and forwarded to the related studio.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: Text(
              tr('Setujui', 'Approve'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (konfirmasi != true) return;

    try {
      await _service.konfirmasiPembayaran(group['id']);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal konfirmasi: ${pesanGalatUmum(e)}',
              'Confirmation failed: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _tolak(Map<String, dynamic> group) async {
    final alasanController = TextEditingController();

    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => PemilikController(
        controllers: [alasanController],
        child: AlertDialog(
          title: Text(tr('Tolak pembayaran?', 'Reject payment?')),
          content: TextField(
            controller: alasanController,
            decoration: InputDecoration(
              labelText: tr('Alasan penolakan', 'Rejection reason'),
              border: const OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Batal', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                tr('Tolak', 'Reject'),
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      ),
    );

    if (konfirmasi != true) return;

    try {
      await _service.tolakPembayaran(
        group['id'],
        alasan: alasanController.text.trim(),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menolak: ${pesanGalatUmum(e)}',
              'Failed to reject: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _tandaiSelesai(Map<String, dynamic> group) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Tandai pesanan selesai?', 'Mark order as completed?')),
        content: Text(
          tr(
            'Pesanan ${group['order_code']} akan ditandai selesai dan '
                'pelanggan dapat memberikan ulasan.',
            'Order ${group['order_code']} will be marked as completed and the customer can leave a review.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: orange),
            child: Text(
              tr('Tandai Selesai', 'Mark Completed'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (konfirmasi != true) return;

    try {
      await _service.selesaikanPesanan(group['id'].toString());
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menandai selesai: ${pesanGalatUmum(e)}',
              'Failed to mark as completed: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  /// Bukti transfer layar penuh (bisa diperbesar) untuk diverifikasi.
  void _lihatBukti(String url) {
    if (url.isEmpty) return;
    lihatFotoLayarPenuh(context, fotoLayarPenuh(context, url));
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        foregroundColor: Colors.black87,
        title: Text(tr('Konfirmasi Pembayaran', 'Payment Confirmation')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(child: LencanaLive(aktif: _tersambung)),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: orange,
          indicatorColor: orange,
          tabs: [
            Tab(text: tr('Menunggu', 'Pending')),
            Tab(text: tr('Disetujui', 'Approved')),
            Tab(text: tr('Selesai', 'Completed')),
            Tab(text: tr('Ditolak', 'Rejected')),
          ],
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : items.isEmpty
          ? Center(
              child: Text(
                tr(
                  'Belum ada pesanan di kategori ini',
                  'No orders in this category yet',
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (context, index) => _buildCard(items[index]),
              ),
            ),
    );
  }

  Widget _buildCard(Map<String, dynamic> group) {
    final itemList = List<Map<String, dynamic>>.from(
      group['pesanan_item'] ?? [],
    );
    final status = group['status']?.toString() ?? '';
    final (latarStatus, warnaStatus) = _warnaStatus(status);
    final dibuat = _waktuWib(group['created_at']);
    final bukti = group['bukti_transfer_url']?.toString() ?? '';
    final alasanTolak = group['catatan_admin']?.toString().trim() ?? '';

    // Pemesan sama untuk semua item satu checkout; ambil yang terisi.
    String? isianPertama(String kolom) {
      for (final i in itemList) {
        final v = i[kolom]?.toString().trim() ?? '';
        if (v.isNotEmpty) return v;
      }
      return null;
    }

    final namaPemesan = isianPertama('nama_pemesan');
    final telepon = isianPertama('nomor_telepon');
    final metodeMentah = itemList
        .map((i) => CatatanPesanan.urai(i['catatan']?.toString()))
        .map((c) => c.metodePembayaran)
        .whereType<String>()
        .firstOrNull;
    final metode = CatatanPesanan.labelMetode(
      metodeMentah,
      adaBukti: bukti.isNotEmpty,
    );
    final menunggu = AdminKonfirmasiPembayaranScreen.statusMenunggu.contains(
      status,
    );
    final bayarDiTempat = metodeMentah == CatatanPesanan.bayarDiTempat;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _garis),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---------- Kepala: kode, status, waktu pesan ----------
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        group['order_code']?.toString() ?? '-',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: _ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: latarStatus,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        LaporanPesananService.labelStatus(status),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: warnaStatus,
                        ),
                      ),
                    ),
                  ],
                ),
                if (dibuat != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: _muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        tr('Dipesan $dibuat', 'Ordered $dibuat'),
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: _garis),

          // ---------- Pemesan ----------
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Column(
              children: [
                _baris(
                  Icons.person_outline_rounded,
                  tr('Pemesan', 'Customer'),
                  namaPemesan ?? '-',
                  tebal: true,
                ),
                _baris(
                  Icons.phone_outlined,
                  tr('Telepon', 'Phone'),
                  telepon ?? '-',
                ),
              ],
            ),
          ),

          // ---------- Item: vendor, paket, jadwal ----------
          for (final item in itemList) _buildItem(item),

          // ---------- Total ----------
          Container(
            margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Total Pembayaran', 'Total Payment'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _muted,
                        ),
                      ),
                      if (metode != null) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              bukti.isNotEmpty
                                  ? Icons.account_balance_outlined
                                  : Icons.payments_outlined,
                              size: 13,
                              color: _muted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                metode,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  formatRupiah((group['total_harga'] as num?) ?? 0),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: orange,
                  ),
                ),
              ],
            ),
          ),

          if (status == 'ditolak' && alasanTolak.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Text(
                tr('Alasan ditolak: $alasanTolak', 'Rejected: $alasanTolak'),
                style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
              ),
            ),

          // ---------- Aksi ----------
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bukti.isNotEmpty)
                  _buildBukti(bukti)
                else if (menunggu)
                  Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: _muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          bayarDiTempat
                              ? tr(
                                  'Dibayar di tempat: tidak ada bukti transfer.',
                                  'Pay on site: no transfer receipt.',
                                )
                              : tr(
                                  'Pelanggan belum mengunggah bukti transfer.',
                                  'The customer has not uploaded a transfer receipt yet.',
                                ),
                          style: const TextStyle(fontSize: 12, color: _muted),
                        ),
                      ),
                    ],
                  ),
                if (menunggu) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _tolak(group),
                          icon: const Icon(Icons.close_rounded, size: 18),
                          label: Text(tr('Tolak', 'Reject')),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Color(0xFFFCA5A5)),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _konfirmasi(group),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(tr('Setujui', 'Approve')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _hijau,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (status == 'dibayar') ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () => _tandaiSelesai(group),
                    icon: const Icon(Icons.task_alt_rounded, size: 18),
                    label: Text(tr('Tandai Selesai', 'Mark Completed')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Thumbnail bukti transfer + "Lihat Bukti Transfer"; ketuk untuk
  /// membuka layar penuh.
  Widget _buildBukti(String url) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () => _lihatBukti(url),
        borderRadius: BorderRadius.circular(10),
        child: Ink(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFD1D5DB)),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: GambarJaringan(
                    url,
                    latar: const Color(0xFFF3F4F6),
                    saatGagal: const ColoredBox(
                      color: Color(0xFFF3F4F6),
                      child: Icon(
                        Icons.receipt_long_outlined,
                        size: 20,
                        color: _muted,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Lihat Bukti Transfer', 'View Transfer Receipt'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(
                        'Ketuk untuk memeriksa di layar penuh',
                        'Tap to verify in full screen',
                      ),
                      style: const TextStyle(fontSize: 11.5, color: _muted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.fullscreen_rounded, color: _muted),
            ],
          ),
        ),
      ),
    );
  }

  /// Satu vendor dalam pesanan: jenis & nama vendor, paket, harga,
  /// tanggal acara, jam tiap tarian, dan lokasi.
  Widget _buildItem(Map<String, dynamic> item) {
    final jenis = LaporanPesananService.jenisItem(item);
    final catatan = CatatanPesanan.urai(item['catatan']?.toString());
    final tanggal = _tanggalAcara(item['tanggal_acara']);
    final lokasi = item['lokasi_acara']?.toString().trim() ?? '';
    final harga = item['harga'] as num?;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _garis),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  LaporanPesanan.labelJenis(jenis),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: orange,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  LaporanPesananService.namaVendor(item),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
              if (harga != null) ...[
                const SizedBox(width: 8),
                Text(
                  formatRupiah(harga),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            LaporanPesananService.paketItem(item),
            style: const TextStyle(fontSize: 12, color: _muted, height: 1.35),
          ),
          const SizedBox(height: 8),
          _baris(
            Icons.event_outlined,
            tr('Tanggal Acara', 'Event Date'),
            tanggal ?? '-',
            tebal: true,
          ),
          for (final (label, jam) in _jadwalJam(item, catatan))
            _baris(Icons.access_time_rounded, label, jam),
          if (lokasi.isNotEmpty)
            _baris(Icons.place_outlined, tr('Lokasi', 'Location'), lokasi),
        ],
      ),
    );
  }

  /// Baris label-nilai rata: ikon, label abu-abu, nilai di kanan.
  Widget _baris(
    IconData ikon,
    String label,
    String nilai, {
    bool tebal = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 15, color: _muted),
          const SizedBox(width: 6),
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: _muted),
            ),
          ),
          Expanded(
            child: Text(
              nilai,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                color: _ink,
                fontWeight: tebal ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
