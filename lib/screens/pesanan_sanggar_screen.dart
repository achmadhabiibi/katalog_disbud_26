import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/booking_events.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class PesananSanggarScreen extends StatefulWidget {
  const PesananSanggarScreen({super.key});

  @override
  State<PesananSanggarScreen> createState() => _PesananSanggarScreenState();
}

class _PesananSanggarScreenState extends State<PesananSanggarScreen> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  String? errorMessage;

  List<Map<String, dynamic>> bookings = [];

  @override
  void initState() {
    super.initState();
    loadBookings();

    // Auto-refresh daftar pesanan kapan pun ada booking baru
    // dibuat dari layar mana pun (mis. jadwal sanggar).
    BookingEvents.bookingChanged.addListener(loadBookings);
  }

  @override
  void dispose() {
    BookingEvents.bookingChanged.removeListener(loadBookings);
    super.dispose();
  }

  // =========================================================
  // LOAD BOOKING MILIK USER
  // =========================================================

  Future<void> loadBookings() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      setState(() {
        isLoading = false;
        errorMessage = tr(
          'Silakan login terlebih dahulu.',
          'Please sign in first.',
        );
      });
      return;
    }

    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });

      final result = await supabase
          .from('booking_sanggar')
          .select('''
            id,
            user_id,
            sanggar_id,
            jadwal_id,
            nama_pemesan,
            nomor_telepon,
            catatan,
            total_harga,
            status,
            payment_status,
            payment_reference,
            created_at,
            updated_at
          ''')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final data = List<Map<String, dynamic>>.from(result);

      // =====================================================
      // AMBIL DATA SANGGAR
      // =====================================================

      final sanggarIds = data
          .map((item) => item['sanggar_id'])
          .where((id) => id != null)
          .toSet()
          .toList();

      Map<String, Map<String, dynamic>> sanggarMap = {};

      if (sanggarIds.isNotEmpty) {
        final sanggarResult = await supabase
            .from('sanggar')
            .select('id, nama_sanggar, alamat_sanggar')
            .inFilter('id', sanggarIds);

        for (final item in sanggarResult) {
          sanggarMap[item['id'].toString()] = Map<String, dynamic>.from(item);
        }
      }

      // =====================================================
      // GABUNGKAN DATA
      // =====================================================

      for (final booking in data) {
        final sanggarId = booking['sanggar_id']?.toString();

        booking['sanggar'] = sanggarMap[sanggarId];
      }

      if (!mounted) return;

      setState(() {
        bookings = data;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = tr(
          'Gagal memuat pesanan: ${pesanGalatUmum(e)}',
          'Failed to load orders: ${pesanGalatUmum(e)}',
        );
      });
    }
  }

  // =========================================================
  // STATUS
  // =========================================================

  String statusLabel(String? status) {
    switch (status) {
      case 'pending':
        return tr('Menunggu Konfirmasi', 'Awaiting Confirmation');

      case 'dikonfirmasi':
        return tr('Dikonfirmasi', 'Confirmed');

      case 'selesai':
        return tr('Selesai', 'Completed');

      case 'ditolak':
        return tr('Ditolak', 'Rejected');

      default:
        return status ?? tr('Tidak diketahui', 'Unknown');
    }
  }

  Color statusColor(String? status) {
    switch (status) {
      case 'pending':
        return Colors.orange;

      case 'dikonfirmasi':
        return Colors.blue;

      case 'selesai':
        return Colors.green;

      case 'ditolak':
        return Colors.red;

      default:
        return Colors.grey;
    }
  }

  IconData statusIcon(String? status) {
    switch (status) {
      case 'pending':
        return Icons.hourglass_top_rounded;

      case 'dikonfirmasi':
        return Icons.check_circle_outline_rounded;

      case 'selesai':
        return Icons.task_alt_rounded;

      case 'ditolak':
        return Icons.cancel_outlined;

      default:
        return Icons.info_outline_rounded;
    }
  }

  // =========================================================
  // FORMAT HARGA
  // =========================================================

  String formatRupiah(dynamic value) {
    if (value == null) {
      return 'Rp 0';
    }

    final number = double.tryParse(value.toString()) ?? 0;

    final formatted = number
        .toStringAsFixed(0)
        .replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
          (match) => '${match[1]}.',
        );

    return 'Rp $formatted';
  }

  // =========================================================
  // DETAIL PESANAN
  // =========================================================

  void showDetail(Map<String, dynamic> booking) {
    final sanggar = booking['sanggar'] as Map<String, dynamic>?;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 45,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                Text(
                  tr('Detail Pesanan', 'Order Details'),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 20),

                _detailRow(
                  tr('Sanggar', 'Studio'),
                  sanggar?['nama_sanggar'] ?? tr('Nama sanggar', 'Studio name'),
                ),

                _detailRow(
                  tr('Nama Pemesan', 'Booker Name'),
                  booking['nama_pemesan'] ?? '-',
                ),

                _detailRow(
                  tr('Nomor Telepon', 'Phone Number'),
                  booking['nomor_telepon'] ?? '-',
                ),

                _detailRow(
                  tr('Total Harga', 'Total Price'),
                  formatRupiah(booking['total_harga']),
                ),

                _detailRow('Status', statusLabel(booking['status'])),

                _detailRow(
                  tr('Pembayaran', 'Payment'),
                  booking['payment_status'] ?? 'unpaid',
                ),

                if (booking['catatan'] != null &&
                    booking['catatan'].toString().isNotEmpty)
                  _detailRow(tr('Catatan', 'Notes'), booking['catatan']),

                const SizedBox(height: 15),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF7A00),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      tr('Tutup', 'Close'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: TextStyle(color: Colors.grey.shade600)),
          ),

          const Text(':  '),

          Expanded(
            child: Text(
              value.toString(),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // TRACKING
  // =========================================================

  Widget buildTracking(String status) {
    if (status == 'ditolak') {
      return _buildRejectedTracking();
    }

    final steps = [
      {
        'status': 'pending',
        'title': tr('Menunggu Konfirmasi', 'Awaiting Confirmation'),
        'description': tr(
          'Pesanan sudah diterima dan sedang menunggu konfirmasi admin.',
          'The order has been received and is awaiting admin confirmation.',
        ),
      },
      {
        'status': 'dikonfirmasi',
        'title': tr('Pesanan Dikonfirmasi', 'Order Confirmed'),
        'description': tr(
          'Pesanan kamu sudah dikonfirmasi oleh admin.',
          'Your order has been confirmed by the admin.',
        ),
      },
      {
        'status': 'selesai',
        'title': tr('Pesanan Selesai', 'Order Completed'),
        'description': tr(
          'Pemesanan sanggar telah selesai.',
          'The studio booking has been completed.',
        ),
      },
    ];

    int currentIndex = 0;

    if (status == 'dikonfirmasi') {
      currentIndex = 1;
    } else if (status == 'selesai') {
      currentIndex = 2;
    }

    return Column(
      children: List.generate(steps.length, (index) {
        final isActive = index <= currentIndex;

        final isLast = index == steps.length - 1;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isActive
                        ? const Color(0xFFFF7A00)
                        : Colors.grey.shade200,
                  ),
                  child: Icon(
                    isActive ? Icons.check : Icons.circle,
                    size: isActive ? 18 : 8,
                    color: isActive ? Colors.white : Colors.grey,
                  ),
                ),

                if (!isLast)
                  Container(
                    width: 2,
                    height: 42,
                    color: index < currentIndex
                        ? const Color(0xFFFF7A00)
                        : Colors.grey.shade200,
                  ),
              ],
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      steps[index]['title']!,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isActive ? Colors.black87 : Colors.grey,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      steps[index]['description']!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: isActive
                            ? Colors.grey.shade600
                            : Colors.grey.shade400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildRejectedTracking() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.red,
          ),
          child: const Icon(Icons.close, color: Colors.white, size: 18),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Pesanan Ditolak', 'Order Rejected'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.red,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                tr(
                  'Pesanan kamu tidak dapat dikonfirmasi oleh admin.',
                  'Your order could not be confirmed by the admin.',
                ),
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================
  // CARD
  // =========================================================

  Widget buildBookingCard(Map<String, dynamic> booking) {
    final sanggar = booking['sanggar'] as Map<String, dynamic>?;

    final status = booking['status']?.toString() ?? 'pending';

    final color = statusColor(status);

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ===================================================
            // HEADER
            // ===================================================
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF7A00).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.theater_comedy_rounded,
                    color: Color(0xFFFF7A00),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Text(
                    sanggar?['nama_sanggar'] ?? tr('Sanggar', 'Studio'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            // ===================================================
            // STATUS
            // ===================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon(status), size: 17, color: color),

                  const SizedBox(width: 6),

                  Text(
                    statusLabel(status),
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ===================================================
            // TRACKING
            // ===================================================
            Text(
              tr('Tracking Pesanan', 'Order Tracking'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 15),

            buildTracking(status),

            const SizedBox(height: 5),

            // ===================================================
            // HARGA
            // ===================================================
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFAF4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Total Pesanan', 'Order Total'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),

                  Text(
                    formatRupiah(booking['total_harga']),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFF7A00),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ===================================================
            // DETAIL
            // ===================================================
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  showDetail(booking);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF7A00),
                  side: const BorderSide(color: Color(0xFFFF7A00)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  tr('Lihat Detail Pesanan', 'View Order Details'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFFFFFAF4);

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        title: Text(
          tr('Pesanan Saya', 'My Orders'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            onPressed: loadBookings,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),

      body: RefreshIndicator(
        onRefresh: loadBookings,
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF7A00)),
              )
            : errorMessage != null
            ? _buildError()
            : bookings.isEmpty
            ? _buildEmpty()
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                itemCount: bookings.length,
                itemBuilder: (context, index) {
                  return buildBookingCard(bookings[index]);
                },
              ),
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: MediaQuery.sizeOf(context).height * 0.3),

        Icon(
          Icons.receipt_long_outlined,
          size: 80,
          color: Colors.grey.shade300,
        ),

        const SizedBox(height: 20),

        Center(
          child: Text(
            tr('Belum ada pesanan', 'No orders yet'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),

        const SizedBox(height: 8),

        Center(
          child: Text(
            tr(
              'Pesanan sanggar kamu akan muncul di sini.',
              'Your studio orders will appear here.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 100),

        const Icon(
          Icons.error_outline_rounded,
          size: 70,
          color: Colors.redAccent,
        ),

        const SizedBox(height: 20),

        Text(
          errorMessage!,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),

        const SizedBox(height: 20),

        ElevatedButton(
          onPressed: loadBookings,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFF7A00),
            foregroundColor: Colors.white,
          ),
          child: Text(tr('Coba Lagi', 'Try Again')),
        ),
      ],
    );
  }
}
