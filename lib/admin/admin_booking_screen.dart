import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminBookingScreen extends StatefulWidget {
  const AdminBookingScreen({super.key});

  @override
  State<AdminBookingScreen> createState() => _AdminBookingScreenState();
}

class _AdminBookingScreenState extends State<AdminBookingScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  static const Color orange = Color(0xFFFF7A00);
  static const Color background = Color(0xFFFFFAF4);

  bool isLoading = true;
  bool isUpdating = false;

  List<Map<String, dynamic>> bookings = [];

  String selectedFilter = 'pending';

  @override
  void initState() {
    super.initState();
    loadBookings();
  }

  // ============================================================
  // LOAD BOOKING
  // ============================================================

  Future<void> loadBookings() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final data = await supabase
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
            updated_at,
            alasan_penolakan,
            rejection_reason,
            tempat_booking,
            jam_mulai_booking,
            jam_selesai_booking,
            durasi_menit,
            tarif_per_menit,
            harga_usulan,
            harga_disepakati,
            is_negotiable,
            admin_status,
            sanggar_status,
            whatsapp_url,
            admin_confirmed_at,
            process_at,
            completed_at,
            cancelled_at,

            sanggar:sanggar_id (
              id,
              nama_sanggar,
              grade,
              alamat_sanggar,
              nama_pic,
              nomor_pic
            ),

            jadwal:jadwal_id (
              id,
              tanggal,
              jam_mulai,
              jam_selesai,
              nama_paket,
              harga,
              harga_per_menit,
              status
            )
          ''')
          .order('created_at', ascending: false);

      if (!mounted) return;

      setState(() {
        bookings = List<Map<String, dynamic>>.from(data);
        isLoading = false;
      });
    } catch (e) {
      debugPrint('LOAD BOOKING ERROR: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      _showSnackBar(
        tr(
          'Gagal memuat booking: ${pesanGalatUmum(e)}',
          'Failed to load bookings: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  // ============================================================
  // FILTER
  // ============================================================

  List<Map<String, dynamic>> get filteredBookings {
    if (selectedFilter == 'all') {
      return bookings;
    }

    return bookings.where((booking) {
      final status = booking['status']?.toString().toLowerCase() ?? '';

      return status == selectedFilter;
    }).toList();
  }

  int countStatus(String status) {
    return bookings.where((booking) {
      return booking['status']?.toString().toLowerCase() == status;
    }).length;
  }

  // ============================================================
  // UPDATE STATUS
  // ============================================================

  Future<void> updateBookingStatus({
    required Map<String, dynamic> booking,
    required String status,
    String? alasan,
  }) async {
    final dynamic rawId = booking['id'];

    final int? bookingId = rawId is int
        ? rawId
        : int.tryParse(rawId?.toString() ?? '');

    if (bookingId == null) {
      _showSnackBar(
        tr('ID booking tidak valid.', 'Invalid booking ID.'),
        error: true,
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      isUpdating = true;
    });

    try {
      await supabase.rpc(
        'admin_update_booking',
        params: {
          '_booking_id': bookingId,
          '_new_status': status,
          '_reason': alasan,
        },
      );

      if (!mounted) return;

      String message;

      switch (status) {
        case 'confirmed':
          message = tr(
            'Booking berhasil dikonfirmasi.',
            'Booking confirmed successfully.',
          );
          break;

        case 'process':
          message = tr(
            'Booking sedang diproses.',
            'Booking is being processed.',
          );
          break;

        case 'completed':
          message = tr(
            'Booking berhasil ditandai selesai.',
            'Booking marked as completed.',
          );
          break;

        case 'rejected':
          message = tr(
            'Booking berhasil ditolak.',
            'Booking rejected successfully.',
          );
          break;

        case 'cancelled':
          message = tr(
            'Booking berhasil dibatalkan.',
            'Booking cancelled successfully.',
          );
          break;

        default:
          message = tr(
            'Status booking berhasil diperbarui.',
            'Booking status updated successfully.',
          );
      }

      _showSnackBar(message);

      await loadBookings();
    } on PostgrestException catch (e) {
      debugPrint(
        'POSTGREST ERROR: '
        '${e.message} | '
        'code=${e.code} | '
        'details=${e.details} | '
        'hint=${e.hint}',
      );

      if (!mounted) return;

      _showSnackBar(
        tr(
          'Gagal mengubah status booking: ${e.message}',
          'Failed to change booking status: ${e.message}',
        ),
        error: true,
      );
    } catch (e) {
      debugPrint('UPDATE BOOKING ERROR: $e');

      if (!mounted) return;

      _showSnackBar(
        tr(
          'Gagal mengubah status booking: ${pesanGalatUmum(e)}',
          'Failed to change booking status: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          isUpdating = false;
        });
      }
    }
  }

  // ============================================================
  // CONFIRM
  // ============================================================

  Future<void> confirmBooking(Map<String, dynamic> booking) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            tr('Terima Booking?', 'Accept Booking?'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Text(
            tr(
              'Booking dari '
                  '${booking['nama_pemesan'] ?? 'Pemesan'} '
                  'akan dikonfirmasi.',
              'The booking from ${booking['nama_pemesan'] ?? 'Booker'} will be confirmed.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: Text(tr('Batal', 'Cancel')),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              icon: const Icon(Icons.check),
              label: Text(tr('Terima', 'Accept')),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        );
      },
    );

    if (result == true) {
      await updateBookingStatus(booking: booking, status: 'confirmed');
    }
  }

  // ============================================================
  // REJECT
  // ============================================================

  Future<void> rejectBooking(Map<String, dynamic> booking) async {
    final controller = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            tr('Tolak Booking', 'Reject Booking'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: TextField(
            controller: controller,
            minLines: 3,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: tr('Alasan Penolakan', 'Rejection Reason'),
              hintText: tr(
                'Contoh: Jadwal sanggar sudah penuh.',
                'Example: The studio schedule is already full.',
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: Text(tr('Batal', 'Cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final alasan = controller.text.trim();

                if (alasan.isEmpty) {
                  return;
                }

                Navigator.pop(dialogContext, alasan);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: Text(tr('Tolak', 'Reject')),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (result != null && result.trim().isNotEmpty) {
      await updateBookingStatus(
        booking: booking,
        status: 'rejected',
        alasan: result.trim(),
      );
    }
  }

  // ============================================================
  // WHATSAPP
  // ============================================================

  Future<void> openWhatsApp(Map<String, dynamic> booking) async {
    String? url = booking['whatsapp_url']?.toString().trim();

    if (url == null || url.isEmpty) {
      String nomor = booking['nomor_telepon']?.toString() ?? '';

      nomor = nomor.replaceAll(RegExp(r'[^0-9+]'), '').trim();

      if (nomor.startsWith('0')) {
        nomor = '62${nomor.substring(1)}';
      }

      nomor = nomor.replaceAll('+', '');

      if (nomor.isEmpty) {
        _showSnackBar(
          tr(
            'Nomor WhatsApp pemesan tidak tersedia.',
            'The booker\'s WhatsApp number is not available.',
          ),
          error: true,
        );
        return;
      }

      final nama =
          booking['nama_pemesan']?.toString() ?? tr('Pemesan', 'Booker');

      final message = Uri.encodeComponent(
        'Halo $nama, kami dari Admin Katalog Budaya '
        'ingin menghubungi terkait booking sanggar Anda.',
      );

      url = 'https://wa.me/$nomor?text=$message';
    }

    final uri = Uri.tryParse(url);

    if (uri == null) {
      _showSnackBar(
        tr('Link WhatsApp tidak valid.', 'Invalid WhatsApp link.'),
        error: true,
      );
      return;
    }

    try {
      final success = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!success && mounted) {
        _showSnackBar(
          tr('Tidak dapat membuka WhatsApp.', 'Could not open WhatsApp.'),
          error: true,
        );
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar(
          tr(
            'Gagal membuka WhatsApp: ${pesanGalatUmum(e)}',
            'Failed to open WhatsApp: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    }
  }

  // ============================================================
  // DETAIL BOOKING
  // ============================================================

  void showBookingDetail(Map<String, dynamic> booking) {
    final sanggar = _mapValue(booking['sanggar']);
    final jadwal = _mapValue(booking['jadwal']);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.88,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          builder: (context, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),

                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),

                  const SizedBox(height: 18),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: orange.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: const Icon(
                            Icons.receipt_long_outlined,
                            color: orange,
                          ),
                        ),

                        const SizedBox(width: 12),

                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('Detail Pesanan Tarian', 'Dance Order Details'),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                tr(
                                  'Informasi lengkap pesanan',
                                  'Complete order information',
                                ),
                                style: const TextStyle(
                                  color: Colors.black54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),

                        _statusBadge(
                          booking['status']?.toString().toLowerCase() ??
                              'pending',
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                      children: [
                        _detailSection(
                          tr('Informasi Pemesan', 'Booker Information'),
                          [
                            _detailRow(
                              Icons.person_outline,
                              tr('Nama Pemesan', 'Booker Name'),
                              booking['nama_pemesan']?.toString() ?? '-',
                            ),
                            _detailRow(
                              Icons.phone_outlined,
                              tr('Nomor Telepon', 'Phone Number'),
                              booking['nomor_telepon']?.toString() ?? '-',
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        _detailSection(
                          tr('Informasi Sanggar', 'Studio Information'),
                          [
                            _detailRow(
                              Icons.theater_comedy_outlined,
                              tr('Nama Sanggar', 'Studio Name'),
                              sanggar['nama_sanggar']?.toString() ?? '-',
                            ),
                            _detailRow(
                              Icons.star_outline,
                              'Grade',
                              sanggar['grade']?.toString() ?? '-',
                            ),
                            _detailRow(
                              Icons.location_on_outlined,
                              tr('Alamat', 'Address'),
                              sanggar['alamat_sanggar']?.toString() ?? '-',
                            ),
                            _detailRow(
                              Icons.person_outline,
                              'PIC',
                              sanggar['nama_pic']?.toString() ?? '-',
                            ),
                            _detailRow(
                              Icons.phone_outlined,
                              tr('Nomor PIC', 'PIC Number'),
                              sanggar['nomor_pic']?.toString() ?? '-',
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        _detailSection(
                          tr('Jadwal Layanan / Tarian', 'Service / Dance Schedule'),
                          [
                            _detailRow(
                              Icons.calendar_today_outlined,
                              tr('Tanggal', 'Date'),
                              formatTanggal(
                                booking['tempat_booking'] != null &&
                                        jadwal['tanggal'] == null
                                    ? booking['created_at']
                                    : jadwal['tanggal'],
                              ),
                            ),
                            _detailRow(
                              Icons.access_time_outlined,
                              tr('Jam', 'Time'),
                              '${formatJam(_jamMulai(booking, jadwal))} - '
                              '${formatJam(_jamSelesai(booking, jadwal))}',
                            ),
                            _detailRow(
                              Icons.timelapse_outlined,
                              tr('Durasi', 'Duration'),
                              _durasiBooking(booking, jadwal),
                            ),
                            _detailRow(
                              Icons.inventory_2_outlined,
                              tr('Paket', 'Package'),
                              jadwal['nama_paket']?.toString() ?? '-',
                            ),
                            _detailRow(
                              Icons.place_outlined,
                              tr('Lokasi Penampilan / Acara', 'Performance Venue'),
                              booking['tempat_booking']?.toString() ??
                                  sanggar['nama_sanggar']?.toString() ??
                                  '-',
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        _detailSection(
                          tr('Harga & Pembayaran', 'Price & Payment'),
                          [
                            _detailRow(
                              Icons.payments_outlined,
                              tr('Total Harga', 'Total Price'),
                              formatRupiah(_hargaBooking(booking)),
                              valueColor: Colors.green,
                            ),
                            _detailRow(
                              Icons.price_change_outlined,
                              tr('Tarif / Menit', 'Rate / Minute'),
                              formatRupiah(booking['tarif_per_menit']),
                            ),
                            _detailRow(
                              Icons.handshake_outlined,
                              tr('Harga Usulan', 'Proposed Price'),
                              formatRupiah(booking['harga_usulan']),
                            ),
                            _detailRow(
                              Icons.check_circle_outline,
                              tr('Harga Disepakati', 'Agreed Price'),
                              formatRupiah(booking['harga_disepakati']),
                            ),
                            _detailRow(
                              Icons.receipt_outlined,
                              tr('Pembayaran', 'Payment'),
                              booking['payment_status']?.toString() ?? '-',
                            ),
                            if (booking['payment_reference'] != null)
                              _detailRow(
                                Icons.confirmation_number_outlined,
                                tr('Referensi', 'Reference'),
                                booking['payment_reference'].toString(),
                              ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        _detailSection(tr('Status Pesanan', 'Order Status'), [
                          _detailRow(
                            Icons.flag_outlined,
                            'Status',
                            statusLabel(
                              booking['status']?.toString().toLowerCase() ??
                                  'pending',
                            ),
                          ),
                          _detailRow(
                            Icons.admin_panel_settings_outlined,
                            tr('Status Admin', 'Admin Status'),
                            booking['admin_status']?.toString() ?? '-',
                          ),
                          _detailRow(
                            Icons.home_work_outlined,
                            tr('Status Sanggar', 'Studio Status'),
                            booking['sanggar_status']?.toString() ?? '-',
                          ),
                          _detailRow(
                            Icons.schedule_outlined,
                            tr('Dibuat', 'Created'),
                            formatDateTime(booking['created_at']),
                          ),
                        ]),

                        if (_alasanPenolakan(booking).isNotEmpty) ...[
                          const SizedBox(height: 14),

                          _detailSection(
                            tr('Alasan Penolakan', 'Rejection Reason'),
                            [
                              Padding(
                                padding: const EdgeInsets.all(4),
                                child: Text(
                                  _alasanPenolakan(booking),
                                  style: const TextStyle(height: 1.5),
                                ),
                              ),
                            ],
                          ),
                        ],

                        if (booking['catatan'] != null &&
                            booking['catatan']
                                .toString()
                                .trim()
                                .isNotEmpty) ...[
                          const SizedBox(height: 14),

                          _detailSection(tr('Catatan', 'Notes'), [
                            Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                booking['catatan'].toString(),
                                style: const TextStyle(height: 1.5),
                              ),
                            ),
                          ]),
                        ],

                        const SizedBox(height: 20),

                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              openWhatsApp(booking);
                            },
                            icon: const Icon(Icons.chat_outlined),
                            label: Text(
                              tr(
                                'Hubungi via WhatsApp',
                                'Contact via WhatsApp',
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF16866B),
                              side: const BorderSide(color: Color(0xFF16866B)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final data = filteredBookings;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Kelola Pesanan Tarian & Kursus',
                'Manage Dance Orders & Courses',
              ),
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            Text(
              tr(
                'Permintaan sewa penari & jasa seni',
                'Dance service & performer rental requests',
              ),
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('Muat ulang', 'Reload'),
            onPressed: isLoading ? null : loadBookings,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: _summaryCard(
                    tr('Menunggu', 'Pending'),
                    countStatus('pending'),
                    Icons.hourglass_top_rounded,
                    Colors.orange,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _summaryCard(
                    tr('Diterima', 'Accepted'),
                    countStatus('confirmed'),
                    Icons.check_circle_outline,
                    Colors.green,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _summaryCard(
                    tr('Selesai', 'Completed'),
                    countStatus('completed'),
                    Icons.done_all_rounded,
                    Colors.blue,
                  ),
                ),
              ],
            ),
          ),

          _buildFilter(),

          const SizedBox(height: 4),

          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator(color: orange))
                : data.isEmpty
                ? _emptyState()
                : RefreshIndicator(
                    color: orange,
                    onRefresh: loadBookings,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
                      itemCount: data.length,
                      itemBuilder: (context, index) {
                        return _bookingCard(data[index]);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SUMMARY
  // ============================================================

  Widget _summaryCard(String title, int value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const Spacer(),
              Text(
                value.toString(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // FILTER
  // ============================================================

  Widget _buildFilter() {
    final filters = [
      ('pending', tr('Menunggu', 'Pending')),
      ('confirmed', tr('Dikonfirmasi', 'Confirmed')),
      ('process', tr('Proses', 'In Process')),
      ('completed', tr('Selesai', 'Completed')),
      ('rejected', tr('Ditolak', 'Rejected')),
      ('cancelled', tr('Dibatalkan', 'Cancelled')),
      ('all', tr('Semua', 'All')),
    ];

    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];

          final selected = selectedFilter == filter.$1;

          return ChoiceChip(
            label: Text(filter.$2),
            selected: selected,
            showCheckmark: false,
            selectedColor: orange,
            backgroundColor: Colors.white,
            side: BorderSide(color: selected ? orange : Colors.grey.shade300),
            labelStyle: TextStyle(
              color: selected ? Colors.white : Colors.black87,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            onSelected: (_) {
              setState(() {
                selectedFilter = filter.$1;
              });
            },
          );
        },
      ),
    );
  }

  // ============================================================
  // BOOKING CARD
  // ============================================================

  Widget _bookingCard(Map<String, dynamic> booking) {
    final sanggar = _mapValue(booking['sanggar']);

    final jadwal = _mapValue(booking['jadwal']);

    final status = booking['status']?.toString().toLowerCase() ?? 'pending';

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          showBookingDetail(booking);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: orange.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.theater_comedy_outlined,
                      color: orange,
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sanggar['nama_sanggar']?.toString() ??
                              tr('Sanggar', 'Studio'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          jadwal['nama_paket']?.toString() ??
                              tr('Sewa Penari / Jasa Seni',
                                  'Dance Service / Performer Rental'),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: orange.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tr('Sewa Penari', 'Performer Rental'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: orange,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  _statusBadge(status),
                ],
              ),

              const SizedBox(height: 16),

              _cardInfo(
                Icons.person_outline,
                booking['nama_pemesan']?.toString() ?? '-',
              ),

              _cardInfo(
                Icons.phone_outlined,
                booking['nomor_telepon']?.toString() ?? '-',
              ),

              _cardInfo(
                Icons.calendar_today_outlined,
                formatTanggal(jadwal['tanggal']),
              ),

              _cardInfo(
                Icons.access_time_outlined,
                '${formatJam(_jamMulai(booking, jadwal))} - '
                '${formatJam(_jamSelesai(booking, jadwal))}',
              ),

              _cardInfo(
                Icons.payments_outlined,
                formatRupiah(_hargaBooking(booking)),
                valueColor: Colors.green.shade700,
              ),

              const SizedBox(height: 16),

              _buildActions(booking, status),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActions(Map<String, dynamic> booking, String status) {
    if (isUpdating) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (status == 'pending') {
      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () {
                confirmBooking(booking);
              },
              icon: const Icon(Icons.check),
              label: Text(tr('Terima', 'Accept')),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                rejectBooking(booking);
              },
              icon: const Icon(Icons.close),
              label: Text(tr('Tolak', 'Reject')),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),
        ],
      );
    }

    if (status == 'confirmed') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                openWhatsApp(booking);
              },
              icon: const Icon(Icons.chat_outlined),
              label: const Text('WhatsApp'),
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: ElevatedButton.icon(
              onPressed: () {
                updateBookingStatus(booking: booking, status: 'completed');
              },
              icon: const Icon(Icons.done_all),
              label: Text(tr('Selesai', 'Completed')),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () {
          openWhatsApp(booking);
        },
        icon: const Icon(Icons.chat_outlined),
        label: Text(tr('Hubungi WhatsApp', 'Contact WhatsApp')),
      ),
    );
  }

  // ============================================================
  // DETAIL UI
  // ============================================================

  Widget _detailSection(String title, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFCF8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _detailRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardInfo(IconData icon, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: orange),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: valueColor,
                fontWeight: valueColor != null
                    ? FontWeight.w700
                    : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    Color color;

    switch (status) {
      case 'confirmed':
        color = Colors.green;
        break;
      case 'completed':
        color = Colors.blue;
        break;
      case 'rejected':
        color = Colors.red;
        break;
      case 'cancelled':
        color = Colors.grey;
        break;
      case 'process':
        color = Colors.purple;
        break;
      default:
        color = Colors.orange;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        statusLabel(status),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: orange.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.event_busy_outlined,
                size: 38,
                color: orange,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('Belum ada booking', 'No bookings yet'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'Data booking akan muncul di sini.',
                'Booking data will appear here.',
              ),
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  Map<String, dynamic> _mapValue(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return {};
  }

  dynamic _hargaBooking(Map<String, dynamic> booking) {
    if (booking['harga_disepakati'] != null) {
      return booking['harga_disepakati'];
    }

    if (booking['total_harga'] != null) {
      return booking['total_harga'];
    }

    return booking['harga_usulan'];
  }

  dynamic _jamMulai(Map<String, dynamic> booking, Map<String, dynamic> jadwal) {
    return booking['jam_mulai_booking'] ?? jadwal['jam_mulai'];
  }

  dynamic _jamSelesai(
    Map<String, dynamic> booking,
    Map<String, dynamic> jadwal,
  ) {
    return booking['jam_selesai_booking'] ?? jadwal['jam_selesai'];
  }

  String _durasiBooking(
    Map<String, dynamic> booking,
    Map<String, dynamic> jadwal,
  ) {
    final value = booking['durasi_menit'];

    if (value != null) {
      return tr('$value menit', '$value min');
    }

    return '${formatJam(_jamMulai(booking, jadwal))} - '
        '${formatJam(_jamSelesai(booking, jadwal))}';
  }

  String _alasanPenolakan(Map<String, dynamic> booking) {
    final alasan = booking['alasan_penolakan'] ?? booking['rejection_reason'];

    return alasan?.toString().trim() ?? '';
  }

  String formatRupiah(dynamic value) {
    if (value == null) {
      return '-';
    }

    final number = value is num
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0;

    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(number);
  }

  String formatTanggal(dynamic value) {
    if (value == null) {
      return '-';
    }

    try {
      final date = DateTime.parse(value.toString());

      return DateFormat('EEEE, d MMMM yyyy', lokalTanggal).format(date);
    } catch (_) {
      return value.toString();
    }
  }

  String formatDateTime(dynamic value) {
    if (value == null) {
      return '-';
    }

    try {
      final date = DateTime.parse(value.toString()).toLocal();

      return DateFormat('d MMM yyyy, HH:mm', lokalTanggal).format(date);
    } catch (_) {
      return value.toString();
    }
  }

  String formatJam(dynamic value) {
    if (value == null) {
      return '-';
    }

    final text = value.toString();

    if (text.length >= 5) {
      return text.substring(0, 5);
    }

    return text;
  }

  String statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return tr('Menunggu', 'Pending');

      case 'confirmed':
        return tr('Dikonfirmasi', 'Confirmed');

      case 'process':
        return tr('Proses', 'In Process');

      case 'completed':
        return tr('Selesai', 'Completed');

      case 'rejected':
        return tr('Ditolak', 'Rejected');

      case 'cancelled':
        return tr('Dibatalkan', 'Cancelled');

      default:
        return status;
    }
  }

  void _showSnackBar(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? Colors.red : Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
