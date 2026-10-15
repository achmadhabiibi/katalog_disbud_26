import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../widgets/pemilik_controller.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:intl/intl.dart';

import '../services/keranjang_service.dart';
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

  @override
  State<AdminKonfirmasiPembayaranScreen> createState() =>
      _AdminKonfirmasiPembayaranScreenState();
}

class _AdminKonfirmasiPembayaranScreenState
    extends State<AdminKonfirmasiPembayaranScreen>
    with SingleTickerProviderStateMixin {
  static const Color orange = Color(0xFFF57C00);

  final _service = KeranjangService();
  late TabController _tabController;

  static const statuses = AdminKonfirmasiPembayaranScreen.statuses;

  bool loading = true;
  List<Map<String, dynamic>> items = [];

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
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => loading = true);

    try {
      final data = await _service.getPesananGroupAdmin(
        status: statuses[_tabController.index],
      );

      if (!mounted) return;

      setState(() {
        items = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);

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

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  Future<void> _konfirmasi(Map<String, dynamic> group) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Konfirmasi pembayaran?', 'Confirm payment?')),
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
              tr('Konfirmasi', 'Confirm'),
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

  void _lihatBukti(String? url) {
    if (url == null || url.isEmpty) return;

    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(
          // Decode 2x lebar dialog (tetap terbaca saat diperbesar).
          child: GambarJaringan(
            url,
            fit: BoxFit.contain,
            latar: Colors.white,
            skalaDecode: 2,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        foregroundColor: Colors.black87,
        title: Text(tr('Konfirmasi Pembayaran', 'Payment Confirmation')),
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

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                group['order_code'] ?? '-',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                formatRupiah((group['total_harga'] as num?) ?? 0),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...itemList.map((item) {
            final tarianList = List<Map<String, dynamic>>.from(
              item['pesanan_item_tarian'] ?? [],
            );

            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                tr(
                  '${item['sanggar']?['nama_sanggar'] ?? '-'} - '
                      'Paket ${item['jumlah_tarian']} Tarian '
                      '(${tarianList.map((t) => t['nama_tarian']).join(', ')})',
                  '${item['sanggar']?['nama_sanggar'] ?? '-'} - ${item['jumlah_tarian']}-Dance Package (${tarianList.map((t) => t['nama_tarian']).join(', ')})',
                ),
                style: const TextStyle(fontSize: 12),
              ),
            );
          }),
          const SizedBox(height: 8),
          if (group['bukti_transfer_url'] != null)
            TextButton.icon(
              onPressed: () => _lihatBukti(group['bukti_transfer_url']),
              icon: const Icon(Icons.image_outlined, size: 18),
              label: Text(tr('Lihat Bukti Transfer', 'View Transfer Receipt')),
            ),
          if (status == 'menunggu_konfirmasi')
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _tolak(group),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                    ),
                    child: Text(tr('Tolak', 'Reject')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _konfirmasi(group),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(tr('Konfirmasi', 'Confirm')),
                  ),
                ),
              ],
            ),
          if (status == 'dibayar')
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _tandaiSelesai(group),
                icon: const Icon(Icons.task_alt_rounded, size: 18),
                label: Text(tr('Tandai Selesai', 'Mark Completed')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: orange,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
