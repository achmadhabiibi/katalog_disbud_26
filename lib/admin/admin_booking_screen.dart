 import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/catatan_pesanan.dart';
import '../models/status_pesanan.dart';
import '../services/booking_events.dart';
import '../services/bukti_transfer.dart';
import '../services/keranjang_service.dart';
import '../services/whatsapp_helper.dart';
import '../utils/pesan_galat.dart';
import '../widgets/dashboard_ui.dart' show LencanaLive;
import '../widgets/gambar_jaringan.dart';
import '../widgets/media_ulasan_viewer.dart';

/// Screen for administrators to manage dance performance bookings ("Pemesanan Tarian").
/// Completely replaces legacy booking and kursus logic with the Order Confirmation workflow.
class AdminBookingScreen extends StatefulWidget {
  const AdminBookingScreen({
    super.key,
    this.statusAwal = 'menunggu',
  });

  /// Initial tab to open: 'menunggu', 'disetujui', 'selesai', or 'ditolak'.
  final String statusAwal;

  @override
  State<AdminBookingScreen> createState() => _AdminBookingScreenState();
}

class _AdminBookingScreenState extends State<AdminBookingScreen>
    with SingleTickerProviderStateMixin {
  final SupabaseClient supabase = Supabase.instance.client;
  final KeranjangService _keranjangService = KeranjangService();

  static const Color orange = Color(0xFFFF7A00);
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF1F2937);
  static const Color textGrey = Color(0xFF6B7280);
  static const Color borderLine = Color(0xFFE5E7EB);
  static const Color greenSuccess = Color(0xFF16A34A);
  static const Color redDanger = Color(0xFFDC2626);
  static const Color blueInfo = Color(0xFF2563EB);

  late TabController _tabController;

  static const List<String> tabKeys = [
    'menunggu',
    'disetujui',
    'selesai',
    'ditolak',
  ];

  bool isLoading = true;
  bool isUpdating = false;
  List<Map<String, dynamic>> allOrders = [];

  RealtimeChannel? _realtimeChannel;
  Timer? _debounceTimer;
  bool _isRealtimeConnected = false;

  @override
  void initState() {
    super.initState();
    final initialIndex = tabKeys.indexOf(widget.statusAwal);
    _tabController = TabController(
      length: tabKeys.length,
      initialIndex: initialIndex >= 0 ? initialIndex : 0,
      vsync: this,
    );

    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() {});
      }
    });

    BookingEvents.bookingChanged.addListener(_onBookingChanged);
    loadOrders();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    BookingEvents.bookingChanged.removeListener(_onBookingChanged);
    _debounceTimer?.cancel();
    if (_realtimeChannel != null) {
      supabase.removeChannel(_realtimeChannel!);
    }
    _tabController.dispose();
    super.dispose();
  }

  void _onBookingChanged() {
    if (mounted) {
      loadOrders(quiet: true);
    }
  }

  // ============================================================
  // REALTIME
  // ============================================================

  void _subscribeRealtime() {
    _realtimeChannel = supabase
        .channel('admin-dance-orders-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_group',
          callback: (_) => _scheduleReload(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_item',
          callback: (_) => _scheduleReload(),
        )
        .subscribe((status, error) {
          if (error != null) {
            debugPrint('[AdminBooking] realtime error: $error');
          }
          final connected = status == RealtimeSubscribeStatus.subscribed;
          if (mounted && _isRealtimeConnected != connected) {
            setState(() => _isRealtimeConnected = connected);
          }
        });
  }

  void _scheduleReload() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) loadOrders(quiet: true);
    });
  }

  // ============================================================
  // LOAD ORDERS
  // ============================================================

  Future<void> loadOrders({bool quiet = false}) async {
    if (!mounted) return;

    if (!quiet) {
      setState(() => isLoading = true);
    }

    try {
      final data = await supabase
          .from('pesanan_group')
          .select('''
            id,
            order_code,
            total_harga,
            status,
            catatan_admin,
            bukti_transfer_url,
            created_at,
            confirmed_at,
            lunas_at,
            pesanan_item (
              id,
              pesanan_group_id,
              sanggar_id,
              paket_id,
              jumlah_tarian,
              harga,
              nama_pemesan,
              nomor_telepon,
              tanggal_acara,
              waktu_acara,
              lokasi_acara,
              catatan,
              status,
              catatan_sanggar,
              diputuskan_at,
              created_at,
              sanggar:sanggar_id (
                id,
                nama_sanggar,
                alamat_sanggar,
                nama_pic,
                nomor_pic
              ),
              pesanan_item_tarian (
                id,
                nama_tarian
              )
            )
          ''')
          .order('created_at', ascending: false);

      final rawList = List<Map<String, dynamic>>.from(data);

      // Filter only orders that contain dance packages (sanggar_id != null)
      final danceOrders = rawList.where((group) {
        final items = List<dynamic>.from(group['pesanan_item'] ?? []);
        return items.any((i) => i is Map && i['sanggar_id'] != null);
      }).toList();

      // Sign private transfer receipts for previewing
      await BuktiTransfer.tandatangani(danceOrders, 'bukti_transfer_url');

      // Evaluasi lazy auto-expiration (Rule A & Rule B)
      try {
        await StatusPesanan.prosesAutoExpiration(danceOrders);
      } catch (e) {
        debugPrint('[AdminBooking] Auto-expiration evaluation (non-blocking): $e');
      }

      if (!mounted) return;

      setState(() {
        allOrders = danceOrders;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('[AdminBooking] Error loading orders: $e');
      if (!mounted) return;

      setState(() => isLoading = false);
      if (!quiet) {
        _showSnackBar(
          tr(
            'Gagal memuat pesanan: ${pesanGalatUmum(e)}',
            'Failed to load orders: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    }
  }

  // ============================================================
  // STATUS FILTERING LOGIC
  // ============================================================

  String _tabForStatus(String? rawStatus) {
    final s = rawStatus?.trim().toLowerCase() ?? '';
    switch (s) {
      case 'menunggu_konfirmasi':
      case 'waiting_confirmation':
      case 'waiting-confirmation':
      case 'waitingconfirmation':
      case 'menunggu_pembayaran':
      case 'waiting_payment':
      case 'waiting-payment':
      case 'unpaid':
      case 'pending':
      case 'menunggu':
      case 'waiting':
      case '':
        return 'menunggu';
      case 'dibayar':
      case 'paid':
      case 'diterima':
      case 'disetujui':
      case 'dikonfirmasi':
      case 'confirmed':
      case 'approved':
      case 'accepted':
      case 'proses':
      case 'diproses':
      case 'in_progress':
      case 'in-progress':
      case 'ongoing':
        return 'disetujui';
      case 'selesai':
      case 'completed':
      case 'finished':
      case 'done':
        return 'selesai';
      case 'ditolak':
      case 'rejected':
      case 'declined':
      case 'dibatalkan':
      case 'cancelled':
      case 'canceled':
      case 'expired':
        return 'ditolak';
      default:
        return 'menunggu';
    }
  }

  List<Map<String, dynamic>> get ordersForCurrentTab {
    final currentKey = tabKeys[_tabController.index];
    return allOrders.where((g) {
      final status = g['status']?.toString();
      return _tabForStatus(status) == currentKey;
    }).toList();
  }

  int _countForTab(String tabKey) {
    return allOrders.where((g) {
      final status = g['status']?.toString();
      return _tabForStatus(status) == tabKey;
    }).length;
  }

  // ============================================================
  // ACTIONS: APPROVE / REJECT / MARK AS COMPLETED
  // ============================================================

  Future<void> _approveOrder(Map<String, dynamic> group) async {
    final orderId = group['id']?.toString() ?? '';
    final orderCode = group['order_code']?.toString() ?? '-';

    final eventDate = StatusPesanan.waktuMulaiAcara(group);
    final isPast = eventDate != null && eventDate.isBefore(DateTime.now());
    final isExpired = StatusPesanan.isExpired(group) ||
        (group['status']?.toString().toLowerCase().trim() == 'expired');
    if (isPast || isExpired) {
      _showSnackBar(
        tr(
          'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
          'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
        ),
        error: true,
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          tr('Setujui Pesanan?', 'Approve Order?'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          tr(
            'Pesanan $orderCode akan disetujui dan statusnya diubah menjadi Disetujui.',
            'Order $orderCode will be approved and its status changed to Approved.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(dialogCtx, true),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(tr('Setujui Pesanan', 'Approve Order')),
            style: ElevatedButton.styleFrom(
              backgroundColor: greenSuccess,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => isUpdating = true);

    try {
      final now = DateTime.now().toIso8601String();

      await supabase.from('pesanan_group').update({
        'status': 'dibayar',
        'confirmed_at': now,
      }).eq('id', orderId);

      await supabase.from('pesanan_item').update({
        'status': 'diterima',
        'diputuskan_at': now,
      }).eq('pesanan_group_id', orderId);

      BookingEvents.notifyStatusPesanan(orderId, 'dibayar');

      if (!mounted) return;
      _showSnackBar(
        tr(
          'Pesanan $orderCode berhasil disetujui.',
          'Order $orderCode approved successfully.',
        ),
      );

      await loadOrders();
    } catch (e) {
      debugPrint('[AdminBooking] Error approving order: $e');
      if (!mounted) return;
      _showSnackBar(
        tr(
          'Gagal menyetujui pesanan: ${pesanGalatUmum(e)}',
          'Failed to approve order: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    } finally {
      if (mounted) setState(() => isUpdating = false);
    }
  }

  Future<void> _rejectOrder(Map<String, dynamic> group) async {
    final orderId = group['id']?.toString() ?? '';
    final orderCode = group['order_code']?.toString() ?? '-';
    final reasonController = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          tr('Tolak Pesanan', 'Reject Order'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Masukkan alasan penolakan pesanan $orderCode:',
                'Enter the reason for rejecting order $orderCode:',
              ),
              style: const TextStyle(fontSize: 13, color: textGrey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              minLines: 3,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: tr(
                  'Misal: Jadwal penari tidak tersedia, lokasi di luar jangkauan...',
                  'e.g. Dancers unavailable, location out of service range...',
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: borderLine),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: orange, width: 1.5),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(tr('Batal', 'Cancel')),
          ),
          ElevatedButton.icon(
            onPressed: () {
              final text = reasonController.text.trim();
              Navigator.pop(dialogCtx, text.isEmpty ? '-' : text);
            },
            icon: const Icon(Icons.close_rounded, size: 18),
            label: Text(tr('Tolak Pesanan', 'Reject Order')),
            style: ElevatedButton.styleFrom(
              backgroundColor: redDanger,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
        ],
      ),
    );

    if (result == null || !mounted) return;

    setState(() => isUpdating = true);

    try {
      final now = DateTime.now().toIso8601String();

      await supabase.from('pesanan_group').update({
        'status': 'ditolak',
        'catatan_admin': result,
      }).eq('id', orderId);

      await supabase.from('pesanan_item').update({
        'status': 'ditolak',
        'catatan_sanggar': result,
        'diputuskan_at': now,
      }).eq('pesanan_group_id', orderId);

      BookingEvents.notifyStatusPesanan(orderId, 'ditolak');

      if (!mounted) return;
      _showSnackBar(
        tr(
          'Pesanan $orderCode berhasil ditolak.',
          'Order $orderCode rejected successfully.',
        ),
      );

      await loadOrders();
    } catch (e) {
      debugPrint('[AdminBooking] Error rejecting order: $e');
      if (!mounted) return;
      _showSnackBar(
        tr(
          'Gagal menolak pesanan: ${pesanGalatUmum(e)}',
          'Failed to reject order: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    } finally {
      if (mounted) setState(() => isUpdating = false);
    }
  }

  Future<void> _markOrderCompleted(Map<String, dynamic> group) async {
    final orderId = group['id']?.toString() ?? '';
    final orderCode = group['order_code']?.toString() ?? '-';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          tr('Tandai Selesai?', 'Mark Completed?'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          tr(
            'Pesanan $orderCode akan ditandai selesai dan pelanggan dapat memberikan ulasan.',
            'Order $orderCode will be marked as completed and the customer can leave a review.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(dialogCtx, true),
            icon: const Icon(Icons.task_alt_rounded, size: 18),
            label: Text(tr('Tandai Selesai', 'Mark Completed')),
            style: ElevatedButton.styleFrom(
              backgroundColor: orange,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => isUpdating = true);

    try {
      await _keranjangService.selesaikanPesanan(orderId);

      if (!mounted) return;
      _showSnackBar(
        tr(
          'Pesanan $orderCode berhasil diselesaikan.',
          'Order $orderCode marked as completed.',
        ),
      );

      await loadOrders();
    } catch (e) {
      debugPrint('[AdminBooking] Error completing order: $e');
      if (!mounted) return;
      _showSnackBar(
        tr(
          'Gagal menandai selesai: ${pesanGalatUmum(e)}',
          'Failed to mark as completed: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    } finally {
      if (mounted) setState(() => isUpdating = false);
    }
  }

  // ============================================================
  // WHATSAPP HELPER
  // ============================================================

  void _openWhatsApp(String phone, String name, String orderCode) {
    final message = tr(
      'Halo $name, kami dari Admin Dinas Kebudayaan terkait pesanan tarian Anda ($orderCode).',
      'Hello $name, this is the Culture Office Admin regarding your dance order ($orderCode).',
    );
    WhatsAppHelper.launchWhatsApp(phone, message: message);
  }

  // ============================================================
  // FULLSCREEN RECEIPT VIEWER
  // ============================================================

  void _viewReceipt(String url) {
    if (url.trim().isEmpty) return;
    lihatFotoLayarPenuh(context, fotoLayarPenuh(context, url));
  }

  // ============================================================
  // FORMATTING HELPERS
  // ============================================================

  String _formatTimestampWib(Object? rawValue) {
    final dt = DateTime.tryParse(rawValue?.toString() ?? '');
    if (dt == null) return '-';
    final wib = dt.toUtc().add(const Duration(hours: 7));
    return '${DateFormat('d MMM yyyy, HH:mm', lokalTanggal).format(wib)} WIB';
  }

  String _formatDate(Object? rawValue) {
    final dt = DateTime.tryParse(rawValue?.toString() ?? '');
    if (dt == null) return '-';
    return DateFormat('EEEE, d MMMM yyyy', lokalTanggal).format(dt);
  }

  String _formatRupiah(dynamic value) {
    if (value == null) return 'Rp 0';
    final num numValue = value is num
        ? value
        : (num.tryParse(value.toString()) ?? 0);
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(numValue);
  }

  /// Package Name (e.g. "Paket 1 Tarian (Tari Jari Manis)")
  String _buildPackageDisplayName(Map<String, dynamic> item) {
    final rawPackage = item['paket'] is Map ? item['paket']['nama_paket'] : null;
    final jumlah = item['jumlah_tarian'];

    final tarianList = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
        .map((t) => (t is Map ? t['nama_tarian'] : null)?.toString().trim() ?? '')
        .where((t) => t.isNotEmpty)
        .toList();
    final tarianStr = tarianList.join(', ');

    String basePackage;
    if (rawPackage != null && rawPackage.toString().trim().isNotEmpty) {
      basePackage = rawPackage.toString().trim();
    } else if (jumlah != null) {
      basePackage = tr('Paket $jumlah Tarian', '$jumlah-Dance Package');
    } else {
      basePackage = tr('Paket Tarian', 'Dance Package');
    }

    if (tarianStr.isNotEmpty) {
      return '$basePackage ($tarianStr)';
    }
    return basePackage;
  }

  String _extractEventTime(Map<String, dynamic> item) {
    final CatatanPesanan catatan = CatatanPesanan.urai(item['catatan']?.toString());
    if (catatan.jamTarian.isNotEmpty) {
      final formatted = catatan.jamTarian
          .map((j) => j.split('·').last.trim())
          .where((j) => j.isNotEmpty)
          .join(' · ');
      if (formatted.isNotEmpty) return '$formatted WIB';
    }

    final waktu = item['waktu_acara']?.toString().trim() ?? '';
    if (waktu.length >= 5) {
      return '${waktu.substring(0, 5)} WIB';
    }
    return waktu.isNotEmpty ? waktu : tr('Jam belum diatur', 'Time not set');
  }

  (String, Color, Color) _statusBadgeInfo(String? rawStatus) {
    final s = rawStatus?.trim().toLowerCase() ?? '';
    switch (s) {
      case 'menunggu_konfirmasi':
      case 'waiting_confirmation':
      case 'waiting-confirmation':
      case 'waitingconfirmation':
        return (
          tr('Menunggu Konfirmasi', 'Awaiting Confirmation'),
          orange,
          const Color(0xFFFFF4E5),
        );
      case 'menunggu_pembayaran':
      case 'waiting_payment':
      case 'waiting-payment':
      case 'unpaid':
        return (
          tr('Menunggu Pembayaran', 'Awaiting Payment'),
          orange,
          const Color(0xFFFFF4E5),
        );
      case 'pending':
      case 'menunggu':
      case 'waiting':
      case '':
        return (
          tr('Menunggu', 'Pending'),
          orange,
          const Color(0xFFFFF4E5),
        );
      case 'dibayar':
      case 'paid':
        return (
          tr('Dibayar', 'Paid'),
          greenSuccess,
          const Color(0xFFE8F5EE),
        );
      case 'diterima':
      case 'disetujui':
      case 'dikonfirmasi':
      case 'confirmed':
      case 'approved':
      case 'accepted':
        return (
          tr('Disetujui', 'Approved'),
          greenSuccess,
          const Color(0xFFE8F5EE),
        );
      case 'proses':
      case 'diproses':
      case 'in_progress':
      case 'in-progress':
      case 'ongoing':
        return (
          tr('Diproses', 'In Progress'),
          blueInfo,
          const Color(0xFFEAF1FB),
        );
      case 'selesai':
      case 'completed':
      case 'finished':
      case 'done':
        return (
          tr('Selesai', 'Completed'),
          blueInfo,
          const Color(0xFFEAF1FB),
        );
      case 'ditolak':
      case 'rejected':
      case 'declined':
        return (
          tr('Ditolak', 'Rejected'),
          redDanger,
          const Color(0xFFFDECEC),
        );
      case 'dibatalkan':
      case 'cancelled':
      case 'canceled':
        return (
          tr('Dibatalkan', 'Cancelled'),
          textGrey,
          const Color(0xFFF3F4F6),
        );
      case 'expired':
        return (
          tr('Kedaluwarsa', 'Expired'),
          textGrey,
          const Color(0xFFF3F4F6),
        );
      default:
        // Format snake_case / kebab-case enum strings to Human-Readable Title Case
        final formatted = s.isNotEmpty
            ? s
                .replaceAll('_', ' ')
                .replaceAll('-', ' ')
                .split(' ')
                .where((w) => w.isNotEmpty)
                .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
                .join(' ')
            : '-';
        return (
          formatted,
          textGrey,
          const Color(0xFFF3F4F6),
        );
    }
  }

  // ============================================================
  // UI BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final currentOrders = ordersForCurrentTab;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        titleSpacing: Navigator.canPop(context) ? 0 : 16,
        foregroundColor: textDark,
        title: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr('Kelola Pesanan Tarian', 'Manage Dance Orders'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr(
                      'Daftar pemesanan jasa sewa penari dan pertunjukan tarian',
                      'Dance performer rental and performance bookings',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: textGrey,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(
              width: 76,
              child: Center(
                child: LencanaLive(aktif: _isRealtimeConnected),
              ),
            ),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: tr('Muat Ulang', 'Reload'),
              onPressed: isLoading ? null : () => loadOrders(),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: borderLine)),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: orange,
              unselectedLabelColor: textGrey,
              indicatorColor: orange,
              indicatorWeight: 3,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
              tabs: [
                _buildTab(tr('Menunggu', 'Pending'), 'menunggu'),
                _buildTab(tr('Disetujui', 'Approved'), 'disetujui'),
                _buildTab(tr('Selesai', 'Completed'), 'selesai'),
                _buildTab(tr('Ditolak', 'Rejected'), 'ditolak'),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Quick overview counts header
          _buildSummaryBar(),

          // Main list or states
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator(color: orange))
                : currentOrders.isEmpty
                ? _buildEmptyState()
                : RefreshIndicator(
                    color: orange,
                    onRefresh: () => loadOrders(),
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                      itemCount: currentOrders.length,
                      itemBuilder: (context, index) {
                        return _buildOrderCard(currentOrders[index]);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Tab _buildTab(String label, String key) {
    final count = _countForTab(key);
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: _tabController.index == tabKeys.indexOf(key)
                        ? orange.withValues(alpha: 0.15)
                        : Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    count.toString(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _tabController.index == tabKeys.indexOf(key)
                          ? orange
                          : textGrey,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Colors.white,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.inventory_2_outlined, size: 16, color: orange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(
                      'Total ${allOrders.length} Pesanan Tarian',
                      'Total ${allOrders.length} Dance Orders',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              tr(
                '${ordersForCurrentTab.length} di tab ini',
                '${ordersForCurrentTab.length} in this tab',
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12, color: textGrey),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ORDER CARD STRUCTURE (Matching Image 2)
  // ============================================================

  Widget _buildOrderCard(Map<String, dynamic> group) {
    final orderCode = group['order_code']?.toString() ??
        'ORD-${group['id'].toString().substring(0, 8).toUpperCase()}';
    final timestamp = _formatTimestampWib(group['created_at']);
    final rawStatus = group['status']?.toString() ?? '';
    final (statusLabel, statusColor, statusBg) = _statusBadgeInfo(rawStatus);

    final items = List<Map<String, dynamic>>.from(group['pesanan_item'] ?? []);
    final danceItems = items.where((i) => i['sanggar_id'] != null).toList();
    final primaryItem = danceItems.isNotEmpty ? danceItems.first : <String, dynamic>{};

    final sanggar = primaryItem['sanggar'] is Map
        ? primaryItem['sanggar'] as Map<String, dynamic>
        : <String, dynamic>{};
    final namaSanggar = sanggar['nama_sanggar']?.toString().trim().isNotEmpty == true
        ? sanggar['nama_sanggar'].toString().trim()
        : tr('Sanggar Seni', 'Art Studio');

    final customerName = primaryItem['nama_pemesan']?.toString().trim().isNotEmpty == true
        ? primaryItem['nama_pemesan'].toString().trim()
        : tr('Pelanggan', 'Customer');
    final customerPhone = primaryItem['nomor_telepon']?.toString().trim() ?? '-';

    final packageTitle = _buildPackageDisplayName(primaryItem);
    final eventDate = _formatDate(primaryItem['tanggal_acara']);
    final eventTime = _extractEventTime(primaryItem);
    final location = primaryItem['lokasi_acara']?.toString().trim().isNotEmpty == true
        ? primaryItem['lokasi_acara'].toString().trim()
        : tr('Lokasi belum diisi', 'Location not specified');

    final catatanObj = CatatanPesanan.urai(primaryItem['catatan']?.toString());
    final receiptUrl = group['bukti_transfer_url']?.toString().trim() ?? '';
    final paymentMethod = CatatanPesanan.labelMetode(
      catatanObj.metodePembayaran,
      adaBukti: receiptUrl.isNotEmpty,
    ) ?? (receiptUrl.isNotEmpty
        ? tr('Transfer Bank', 'Bank Transfer')
        : tr('Bayar di Tempat', 'Pay on Site'));

    final totalAmount = (group['total_harga'] as num?) ??
        (primaryItem['harga'] as num?) ?? 0;

    final currentTabKey = tabKeys[_tabController.index];
    final rejectionReason = (group['catatan_admin'] ?? primaryItem['catatan_sanggar'])
        ?.toString()
        .trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderLine),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showOrderDetailSheet(group, primaryItem),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ----------------------------------------------------
            // 1. ORDER ID, TIMESTAMP & STATUS BADGE
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          orderCode,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            statusLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: textGrey,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        tr('Dipesan $timestamp', 'Ordered $timestamp'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: textGrey,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: borderLine),

            // ----------------------------------------------------
            // 2. CUSTOMER DETAILS (Pemesan & Telepon)
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderLine.withValues(alpha: 0.6)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          size: 16,
                          color: orange,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tr('Pemesan:', 'Booker:'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.phone_outlined,
                          size: 16,
                          color: orange,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tr('Telepon:', 'Phone:'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            customerPhone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textDark,
                            ),
                          ),
                        ),
                        if (customerPhone.isNotEmpty && customerPhone != '-')
                          InkWell(
                            onTap: () => _openWhatsApp(
                              customerPhone,
                              customerName,
                              orderCode,
                            ),
                            borderRadius: BorderRadius.circular(6),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.chat_outlined,
                                    size: 14,
                                    color: greenSuccess,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'WhatsApp',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: greenSuccess,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ----------------------------------------------------
            // 3. SANGGAR & PACKAGE DETAILS
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sanggar Name with Studio Icon
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: orange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.theater_comedy_rounded,
                          size: 18,
                          color: orange,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              namaSanggar,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: textDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              packageTitle,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: orange,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Event Schedule & Location Grid
                  _buildDetailRow(
                    Icons.calendar_today_outlined,
                    tr('Tanggal Acara', 'Event Date'),
                    eventDate,
                    isBold: true,
                  ),
                  _buildDetailRow(
                    Icons.access_time_rounded,
                    tr('Jam Acara', 'Event Time'),
                    eventTime,
                  ),
                  _buildDetailRow(
                    Icons.place_outlined,
                    tr('Lokasi', 'Location'),
                    location,
                  ),
                ],
              ),
            ),

            // ----------------------------------------------------
            // 4. PAYMENT METHOD BADGE & TOTAL
            // ----------------------------------------------------
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFEDD5)),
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
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: textGrey,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              receiptUrl.isNotEmpty
                                  ? Icons.account_balance_outlined
                                  : Icons.payments_outlined,
                              size: 14,
                              color: orange,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                paymentMethod,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: orange,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _formatRupiah(totalAmount),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: orange,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Rejection reason display if rejected
            if (currentTabKey == 'ditolak' &&
                rejectionReason != null &&
                rejectionReason.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: redDanger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr(
                            'Alasan Penolakan: $rejectionReason',
                            'Rejection Reason: $rejectionReason',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: redDanger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // ----------------------------------------------------
            // 5. ACTION BUTTONS BASED ON STATUS TABS
            // ----------------------------------------------------
            _buildActionButtons(group, currentTabKey),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    IconData icon,
    String label,
    String value, {
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: textGrey),
          const SizedBox(width: 8),
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: textGrey),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
                color: textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(Map<String, dynamic> group, String tabKey) {
    if (isUpdating) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(
          child: SizedBox(
            height: 24,
            width: 24,
            child: CircularProgressIndicator(strokeWidth: 2, color: orange),
          ),
        ),
      );
    }

    // Pending Tab: "Setujui Pesanan" and "Tolak Pesanan"
    if (tabKey == 'menunggu') {
      final eventDateTime = StatusPesanan.waktuMulaiAcara(group);
      final isPastEvent =
          eventDateTime != null && eventDateTime.isBefore(DateTime.now());
      final isOrderExpired = StatusPesanan.isExpired(group) ||
          (group['status']?.toString().toLowerCase().trim() == 'expired');

      if (isPastEvent || isOrderExpired) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade200, width: 1),
            ),
            child: Text(
              tr(
                'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
                'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: textGrey,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: () => _rejectOrder(group),
                icon: const Icon(Icons.close_rounded, size: 17),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(tr('Tolak Pesanan', 'Reject Order')),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: redDanger,
                  side: const BorderSide(color: redDanger, width: 1.2),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: ElevatedButton.icon(
                onPressed: () => _approveOrder(group),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(tr('Setujui Pesanan', 'Approve Order')),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: greenSuccess,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Approved Tab: "Tandai Selesai" button (Orange primary style)
    if (tabKey == 'disetujui') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: ElevatedButton.icon(
          onPressed: () => _markOrderCompleted(group),
          icon: const Icon(Icons.done_all_rounded, size: 18),
          label: Text(
            tr('Tandai Selesai', 'Mark Completed'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: orange,
            foregroundColor: Colors.white,
            elevation: 0,
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );
    }

    // Completed or Rejected Tab: Tap for details hint
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Center(
        child: Text(
          tr('Ketuk untuk melihat rincian lengkap ›', 'Tap to view full details ›'),
          style: const TextStyle(
            fontSize: 12,
            color: textGrey,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // ORDER DETAIL BOTTOM SHEET
  // ============================================================

  void _showOrderDetailSheet(
    Map<String, dynamic> group,
    Map<String, dynamic> item,
  ) {
    final orderCode = group['order_code']?.toString() ?? '-';
    final timestamp = _formatTimestampWib(group['created_at']);
    final rawStatus = group['status']?.toString() ?? '';
    final (statusLabel, statusColor, statusBg) = _statusBadgeInfo(rawStatus);

    final sanggar = item['sanggar'] is Map
        ? item['sanggar'] as Map<String, dynamic>
        : <String, dynamic>{};
    final namaSanggar = sanggar['nama_sanggar']?.toString() ?? '-';
    final picSanggar = sanggar['nama_pic']?.toString() ?? '-';
    final kontakSanggar = sanggar['nomor_pic']?.toString() ?? '-';
    final alamatSanggar = sanggar['alamat_sanggar']?.toString() ?? '-';

    final customerName = item['nama_pemesan']?.toString() ?? '-';
    final customerPhone = item['nomor_telepon']?.toString() ?? '-';

    final packageTitle = _buildPackageDisplayName(item);
    final eventDate = _formatDate(item['tanggal_acara']);
    final eventTime = _extractEventTime(item);
    final location = item['lokasi_acara']?.toString() ?? '-';

    final CatatanPesanan catatan = CatatanPesanan.urai(item['catatan']?.toString());
    final receiptUrl = group['bukti_transfer_url']?.toString().trim() ?? '';
    final totalAmount = (group['total_harga'] as num?) ??
        (item['harga'] as num?) ?? 0;

    final currentTabKey = _tabForStatus(rawStatus);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.90,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: borderLine,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 10, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            orderCode,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: textDark,
                            ),
                          ),
                          Text(
                            tr('Dipesan $timestamp', 'Ordered $timestamp'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: textGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          statusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Tutup', 'Close'),
                      onPressed: () => Navigator.pop(sheetCtx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: borderLine),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    // --- Customer Section ---
                    _buildSheetSectionTitle(tr('Data Pemesan', 'Customer Information')),
                    _buildSheetRow(
                      Icons.person_outline,
                      tr('Nama Pemesan', 'Customer Name'),
                      customerName,
                    ),
                    _buildSheetRow(
                      Icons.phone_outlined,
                      tr('Nomor Telepon', 'Phone Number'),
                      customerPhone,
                      actionWidget: (customerPhone.isNotEmpty && customerPhone != '-')
                          ? TextButton.icon(
                              onPressed: () => _openWhatsApp(
                                customerPhone,
                                customerName,
                                orderCode,
                              ),
                              icon: const Icon(
                                Icons.chat_outlined,
                                size: 14,
                                color: greenSuccess,
                              ),
                              label: const Text(
                                'WhatsApp',
                                style: TextStyle(
                                  color: greenSuccess,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            )
                          : null,
                    ),

                    const SizedBox(height: 14),

                    // --- Sanggar Section ---
                    _buildSheetSectionTitle(tr('Data Sanggar Seni', 'Art Studio Information')),
                    _buildSheetRow(
                      Icons.theater_comedy_outlined,
                      tr('Nama Sanggar', 'Studio Name'),
                      namaSanggar,
                    ),
                    _buildSheetRow(
                      Icons.badge_outlined,
                      tr('Nama PIC', 'PIC Name'),
                      picSanggar,
                    ),
                    _buildSheetRow(
                      Icons.phone_android_outlined,
                      tr('Kontak PIC', 'PIC Contact'),
                      kontakSanggar,
                    ),
                    _buildSheetRow(
                      Icons.location_city_outlined,
                      tr('Alamat Sanggar', 'Studio Address'),
                      alamatSanggar,
                    ),

                    const SizedBox(height: 14),

                    // --- Package & Event Section ---
                    _buildSheetSectionTitle(tr('Rincian Tarian & Acara', 'Dance & Event Details')),
                    _buildSheetRow(
                      Icons.inventory_2_outlined,
                      tr('Paket Tarian', 'Dance Package'),
                      packageTitle,
                      isBold: true,
                    ),
                    _buildSheetRow(
                      Icons.calendar_today_outlined,
                      tr('Tanggal Acara', 'Event Date'),
                      eventDate,
                      isBold: true,
                    ),
                    _buildSheetRow(
                      Icons.access_time_rounded,
                      tr('Jam Acara', 'Event Time'),
                      eventTime,
                    ),
                    _buildSheetRow(
                      Icons.place_outlined,
                      tr('Lokasi Acara', 'Event Location'),
                      location,
                    ),
                    if (catatan.patokanLokasi != null)
                      _buildSheetRow(
                        Icons.pin_drop_outlined,
                        tr('Patokan Lokasi', 'Landmark'),
                        catatan.patokanLokasi!,
                      ),
                    if (catatan.catatan != null && catatan.catatan!.isNotEmpty)
                      _buildSheetRow(
                        Icons.notes_rounded,
                        tr('Catatan Acara', 'Event Notes'),
                        catatan.catatan!,
                      ),

                    const SizedBox(height: 14),

                    // --- Payment & Receipt Section ---
                    _buildSheetSectionTitle(tr('Pembayaran', 'Payment')),
                    _buildSheetRow(
                      Icons.payments_outlined,
                      tr('Total Pembayaran', 'Total Payment'),
                      _formatRupiah(totalAmount),
                      isBold: true,
                      valueColor: orange,
                    ),
                    if (group['confirmed_at'] != null)
                      _buildSheetRow(
                        Icons.check_circle_outline,
                        tr('Dikonfirmasi Pada', 'Confirmed At'),
                        _formatTimestampWib(group['confirmed_at']),
                      ),
                    if (receiptUrl.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        tr('Bukti Transfer Pembayaran:', 'Payment Transfer Receipt:'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _viewReceipt(receiptUrl),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            height: 180,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                GambarJaringan(
                                  receiptUrl,
                                  fit: BoxFit.cover,
                                  latar: const Color(0xFFF3F4F6),
                                  saatGagal: const Center(
                                    child: Icon(
                                      Icons.broken_image_outlined,
                                      color: textGrey,
                                      size: 36,
                                    ),
                                  ),
                                ),
                                Container(
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        Colors.black54,
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 10,
                                  left: 12,
                                  right: 12,
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.fullscreen_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        tr(
                                          'Ketuk untuk perbesar foto',
                                          'Tap to expand photo',
                                        ),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Actions inside modal sheet
                    () {
                      final eventDateTime =
                          StatusPesanan.waktuMulaiAcara(group) ??
                              StatusPesanan.waktuMulaiAcara(item);
                      final isPastEvent = eventDateTime != null &&
                          eventDateTime.isBefore(DateTime.now());
                      final isOrderExpired = StatusPesanan.isExpired(group) ||
                          rawStatus.toLowerCase() == 'expired';

                      if (isOrderExpired || isPastEvent) {
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.grey.shade200,
                              width: 1,
                            ),
                          ),
                          child: Text(
                            tr(
                              'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
                              'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: textGrey,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                        );
                      }

                      if (currentTabKey == 'menunggu') {
                        return Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  Navigator.pop(sheetCtx);
                                  _rejectOrder(group);
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: redDanger,
                                  side: const BorderSide(color: redDanger),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child:
                                    Text(tr('Tolak Pesanan', 'Reject Order')),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () {
                                  Navigator.pop(sheetCtx);
                                  _approveOrder(group);
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: greenSuccess,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  tr('Setujui Pesanan', 'Approve Order'),
                                ),
                              ),
                            ),
                          ],
                        );
                      }

                      if (currentTabKey == 'disetujui') {
                        return ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _markOrderCompleted(group);
                          },
                          icon: const Icon(Icons.done_all_rounded, size: 18),
                          label: Text(tr('Tandai Selesai', 'Mark Completed')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: orange,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        );
                      }

                      return const SizedBox.shrink();
                    }(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSheetSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: textDark,
        ),
      ),
    );
  }

  Widget _buildSheetRow(
    IconData icon,
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
    Widget? actionWidget,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: textGrey),
          const SizedBox(width: 8),
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: textGrey),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
                color: valueColor ?? textDark,
              ),
            ),
          ),
          ?actionWidget,
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

  Widget _buildEmptyState() {
    final tabName = _tabController.index == 0
        ? tr('Menunggu', 'Pending')
        : _tabController.index == 1
        ? tr('Disetujui', 'Approved')
        : _tabController.index == 2
        ? tr('Selesai', 'Completed')
        : tr('Ditolak', 'Rejected');

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: orange.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                size: 34,
                color: orange,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr(
                'Tidak ada pesanan $tabName',
                'No $tabName orders',
              ),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'Pesanan jasa sewa penari dalam status ini akan tampil di sini.',
                'Dance performer bookings in this status will appear here.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: textGrey),
            ),
          ],
        ),
      ),
    );
  }

  void _showSnackBar(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? redDanger : greenSuccess,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
