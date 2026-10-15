import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:table_calendar/table_calendar.dart';

import 'booking_sanggar_screen.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class KalenderSanggarScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  const KalenderSanggarScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
  });

  @override
  State<KalenderSanggarScreen> createState() => _KalenderSanggarScreenState();
}

class _KalenderSanggarScreenState extends State<KalenderSanggarScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  late DateTime focusedDay;

  // Tanggal terpilih: ketuk tanggal hanya membangun ulang kalender &
  // daftar jadwal (ValueListenableBuilder), bukan seluruh layar.
  late final ValueNotifier<DateTime> _hariDipilih;
  DateTime get selectedDay => _hariDipilih.value;

  bool isLoading = true;

  List<Map<String, dynamic>> jadwal = [];

  // ID jadwal yang sedang mempunyai booking aktif.
  final Set<String> bookedScheduleIds = {};

  // Indeks per hari, disusun SEKALI setiap data dimuat. Sebelumnya
  // eventLoader (dipanggil untuk ~42 sel tanggal di setiap build) dan
  // daftar jadwal memindai & mem-parse seluruh jadwal 13 bulan untuk
  // setiap sel; kini cukup satu lookup map per sel.
  Map<int, List<Map<String, dynamic>>> _jadwalPerHari = const {};
  Map<int, List<Map<String, dynamic>>> _tersediaPerHari = const {};

  static int _kunciHari(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static final _formatTanggalDb = DateFormat('yyyy-MM-dd');
  static DateFormat get _formatJudulTanggal =>
      DateFormat('EEEE, dd MMMM yyyy', lokalTanggal);
  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  /// Susun ulang indeks per hari dari [jadwal] & [bookedScheduleIds].
  /// Status "sudah lewat" dihitung saat ini juga (diperbarui setiap
  /// muat ulang); validasi saat memesan tetap memakai cek langsung.
  void _susunIndeks() {
    final perHari = <int, List<Map<String, dynamic>>>{};
    final tersedia = <int, List<Map<String, dynamic>>>{};
    for (final item in jadwal) {
      final DateTime tanggal;
      try {
        tanggal = _parseTanggal(item['tanggal']);
      } catch (_) {
        continue;
      }
      final kunci = _kunciHari(tanggal);
      perHari.putIfAbsent(kunci, () => []).add(item);
      if (isScheduleAvailable(item)) {
        tersedia.putIfAbsent(kunci, () => []).add(item);
      }
    }
    _jadwalPerHari = perHari;
    _tersediaPerHari = tersedia;
  }

  // =========================================================
  // INIT
  // =========================================================

  @override
  void initState() {
    super.initState();

    final today = DateTime.now();

    focusedDay = DateTime(today.year, today.month, today.day);

    _hariDipilih = ValueNotifier<DateTime>(focusedDay);

    loadJadwal();
  }

  @override
  void dispose() {
    _hariDipilih.dispose();
    super.dispose();
  }

  // =========================================================
  // LOAD SEMUA DATA
  // =========================================================

  Future<void> loadJadwal() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final today = DateTime.now();

      final startDate = DateTime(today.year, today.month, 1);

      final endDate = DateTime(today.year, today.month + 13, 0);

      // =====================================================
      // LOAD JADWAL
      // =====================================================

      final sanggarId = widget.sanggarId.trim();

      final scheduleData = await supabase
          .from('jadwal_sanggar')
          .select()
          .eq('sanggar_id', sanggarId)
          .gte('tanggal', _formatTanggalDb.format(startDate))
          .lte('tanggal', _formatTanggalDb.format(endDate))
          .order('tanggal')
          .order('jam_mulai');

      // =====================================================
      // LOAD BOOKING AKTIF
      // =====================================================

      final bookingData = await supabase
          .from('booking_sanggar')
          .select('jadwal_id, status')
          .eq('sanggar_id', sanggarId);

      final Set<String> activeBookedIds = {};

      for (final booking in bookingData) {
        final jadwalId = booking['jadwal_id'];

        if (jadwalId == null) {
          continue;
        }

        final status = booking['status']?.toString().toLowerCase() ?? 'pending';

        // Booking yang masih menggunakan slot.
        //
        // rejected / cancelled / canceled / completed
        // tidak lagi mengunci jadwal.
        final isActive = ![
          'rejected',
          'cancelled',
          'canceled',
          'completed',
        ].contains(status);

        if (isActive) {
          activeBookedIds.add(jadwalId.toString());
        }
      }

      debugPrint(
        'KALENDER JADWAL => sanggar_id=$sanggarId, jumlah=${scheduleData.length}',
      );

      for (final item in scheduleData) {
        debugPrint(
          'JADWAL => id=${item['id']} | tanggal=${item['tanggal']} | '
          'jam=${item['jam_mulai']}-${item['jam_selesai']} | '
          'status=${item['status']}',
        );
      }

      if (!mounted) return;

      setState(() {
        jadwal = List<Map<String, dynamic>>.from(scheduleData);

        bookedScheduleIds
          ..clear()
          ..addAll(activeBookedIds);

        _susunIndeks();

        isLoading = false;
      });
    } catch (e) {
      debugPrint('Gagal mengambil jadwal sanggar: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal memuat jadwal sanggar: ${pesanGalatUmum(e)}',
              'Failed to load studio schedule: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  // =========================================================
  // BOOKING
  // =========================================================

  Future<void> bukaBooking(Map<String, dynamic> schedule) async {
    final jadwalId = schedule['id']?.toString();

    if (jadwalId == null) {
      return;
    }

    // Cegah booking jika sudah ada booking aktif.
    if (isScheduleBooked(schedule)) {
      _showMessage(
        tr(
          'Jadwal ini sudah dipesan oleh pengguna lain.',
          'This schedule has already been booked by another user.',
        ),
      );

      return;
    }

    // Cegah booking jika jadwal tidak tersedia.
    if (!isScheduleAvailable(schedule)) {
      _showMessage(
        tr(
          'Jadwal ini tidak tersedia untuk dipesan.',
          'This schedule is not available for booking.',
        ),
      );

      return;
    }

    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk membooking jadwal sanggar.',
        'Sign in first to book a studio schedule.',
      ),
    )) {
      return;
    }
    if (!mounted) return;

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BookingSanggarScreen(
          sanggarId: widget.sanggarId,
          namaSanggar: widget.namaSanggar,
          jadwal: schedule,
        ),
      ),
    );

    // Setelah kembali dari halaman booking,
    // selalu reload data supaya status kalender langsung berubah.
    if (result == true || mounted) {
      await loadJadwal();
    }
  }

  // =========================================================
  // MESSAGE
  // =========================================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  // =========================================================
  // NORMALISASI TANGGAL
  // =========================================================

  DateTime _parseTanggal(dynamic value) {
    if (value is DateTime) {
      return DateTime(value.year, value.month, value.day);
    }

    final parsed = DateTime.parse(value.toString());

    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  // =========================================================
  // JADWAL PADA TANGGAL
  // =========================================================

  /// Lookup indeks (O(1)); tanggal dari TableCalendar berupa UTC, jadi
  /// kunci memakai komponen tahun/bulan/hari saja.
  List<Map<String, dynamic>> getJadwalUntukTanggal(DateTime tanggal) {
    return _jadwalPerHari[_kunciHari(tanggal)] ?? const [];
  }

  // =========================================================
  // ADA JADWAL
  // =========================================================

  bool adaJadwal(DateTime tanggal) {
    return getJadwalUntukTanggal(tanggal).isNotEmpty;
  }

  // =========================================================
  // FORMAT JAM
  // =========================================================

  String formatJam(dynamic jam) {
    if (jam == null) {
      return '-';
    }

    final value = jam.toString();

    if (value.length >= 5) {
      return value.substring(0, 5);
    }

    return value;
  }

  // =========================================================
  // FORMAT RUPIAH
  // =========================================================

  String formatRupiah(dynamic value) {
    final number = double.tryParse(value?.toString() ?? '') ?? 0;

    return _rupiah.format(number);
  }

  // =========================================================
  // NORMALISASI STATUS
  // =========================================================

  String _normalizeStatus(dynamic value) {
    final status = value?.toString().trim().toLowerCase() ?? '';

    if (['available', 'aktif', 'active', 'tersedia', 'open'].contains(status)) {
      return 'available';
    }

    if (['booked', 'reserved', 'terpesan', 'disewa'].contains(status)) {
      return 'booked';
    }

    if ([
      'unavailable',
      'inactive',
      'nonaktif',
      'tidak tersedia',
      'closed',
    ].contains(status)) {
      return 'unavailable';
    }

    // Data lama/kosong diperlakukan sebagai tidak tersedia,
    // agar pelanggan tidak dapat memesan slot yang statusnya tidak jelas.
    return 'unavailable';
  }

  // =========================================================
  // CEK BOOKED
  // =========================================================

  bool isScheduleBooked(Map<String, dynamic> item) {
    final id = item['id']?.toString();

    if (id != null && bookedScheduleIds.contains(id)) {
      return true;
    }

    final status = _normalizeStatus(item['status']);

    return status == 'booked';
  }

  // =========================================================
  // CEK AVAILABLE
  // =========================================================

  bool isScheduleAvailable(Map<String, dynamic> item) {
    if (isScheduleBooked(item)) {
      return false;
    }

    final status = _normalizeStatus(item['status']);

    if (status != 'available') {
      return false;
    }

    // Jangan izinkan booking waktu yang sudah lewat.
    if (_isScheduleExpired(item)) {
      return false;
    }

    return true;
  }

  // =========================================================
  // CEK JADWAL SUDAH LEWAT
  // =========================================================

  bool _isScheduleExpired(Map<String, dynamic> item) {
    try {
      final tanggal = _parseTanggal(item['tanggal']);

      final jamSelesai = item['jam_selesai']?.toString() ?? '';

      if (jamSelesai.isEmpty) {
        return false;
      }

      final parts = jamSelesai.split(':');

      final hour = int.tryParse(parts[0]) ?? 0;

      final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;

      final endDateTime = DateTime(
        tanggal.year,
        tanggal.month,
        tanggal.day,
        hour,
        minute,
      );

      return DateTime.now().isAfter(endDateTime);
    } catch (_) {
      return false;
    }
  }

  // =========================================================
  // STATUS
  // =========================================================

  String statusUntukJadwal(Map<String, dynamic> item) {
    if (isScheduleBooked(item)) {
      return 'booked';
    }

    if (_isScheduleExpired(item)) {
      return 'expired';
    }

    return _normalizeStatus(item['status']);
  }

  String statusLabel(String status) {
    switch (status) {
      case 'available':
        return tr('Tersedia', 'Available');

      case 'booked':
        return tr('Sudah disewa', 'Already booked');

      case 'unavailable':
        return tr('Tidak tersedia', 'Unavailable');

      case 'expired':
        return tr('Sudah lewat', 'Past');

      default:
        return status;
    }
  }

  Color statusColor(String status) {
    switch (status) {
      case 'available':
        return Colors.green;

      case 'booked':
        return Colors.red;

      case 'unavailable':
        return Colors.grey;

      case 'expired':
        return Colors.grey;

      default:
        return Colors.grey;
    }
  }

  // =========================================================
  // STATUS TANGGAL
  // =========================================================

  bool hasAvailableSchedule(DateTime day) {
    final schedules = getJadwalUntukTanggal(day);

    return schedules.any(isScheduleAvailable);
  }

  bool hasBookedSchedule(DateTime day) {
    final schedules = getJadwalUntukTanggal(day);

    return schedules.any(isScheduleBooked);
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,

        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Jadwal Sanggar', 'Studio Schedule'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            Text(
              widget.namaSanggar,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
        ),
      ),

      body: RefreshIndicator(
        onRefresh: loadJadwal,

        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Colors.orange),
              )
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),

                padding: const EdgeInsets.only(bottom: 30),

                // Hanya bagian yang bergantung pada tanggal terpilih yang
                // mendengarkan _hariDipilih. Tiap anak ListView sudah
                // punya RepaintBoundary sendiri (addRepaintBoundaries),
                // jadi kalender tidak melukis ulang bagian lain.
                children: [
                  ValueListenableBuilder<DateTime>(
                    valueListenable: _hariDipilih,
                    builder: (_, _, _) => _buildCalendar(),
                  ),

                  const SizedBox(height: 12),

                  _buildLegend(),

                  const SizedBox(height: 22),

                  ValueListenableBuilder<DateTime>(
                    valueListenable: _hariDipilih,
                    builder: (_, _, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSelectedDate(),
                        const SizedBox(height: 10),
                        _buildScheduleList(),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // =========================================================
  // CALENDAR
  // =========================================================

  Widget _buildCalendar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),

        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),

      child: TableCalendar(
        locale: 'id_ID',

        firstDay: DateTime.now(),

        lastDay: DateTime(
          DateTime.now().year + 2,
          DateTime.now().month,
          DateTime.now().day,
        ),

        focusedDay: focusedDay,

        selectedDayPredicate: (day) {
          return isSameDay(selectedDay, day);
        },

        // =====================================================
        // PENTING:
        // JANGAN LAGI memakai markerDecoration hijau untuk
        // semua event.
        // =====================================================
        // Marker hanya untuk tanggal yang memiliki jadwal yang masih
        // bisa dipesan; dibaca dari indeks yang sudah disusun.
        eventLoader: (day) => _tersediaPerHari[_kunciHari(day)] ?? const [],

        // Tanpa setState: notifier hanya membangun ulang kalender dan
        // daftar jadwal tanggal itu.
        onDaySelected: (selected, focused) {
          if (isSameDay(selectedDay, selected)) return;
          focusedDay = focused;
          _hariDipilih.value = selected;
        },

        onPageChanged: (focused) {
          focusedDay = focused;
        },

        calendarStyle: const CalendarStyle(
          outsideDaysVisible: false,

          todayDecoration: BoxDecoration(
            color: Color(0x2EFF9800), // oranye 18%
            shape: BoxShape.circle,
          ),

          todayTextStyle: TextStyle(
            color: Colors.deepOrange,
            fontWeight: FontWeight.bold,
          ),

          selectedDecoration: BoxDecoration(
            color: Colors.orange,
            shape: BoxShape.circle,
          ),

          // Marker hijau = ADA SLOT YANG TERSEDIA
          markerDecoration: BoxDecoration(
            color: Colors.green,
            shape: BoxShape.circle,
          ),

          markersMaxCount: 1,

          weekendTextStyle: TextStyle(color: Colors.redAccent),
        ),

        headerStyle: const HeaderStyle(
          titleCentered: true,
          formatButtonVisible: false,

          leftChevronIcon: Icon(Icons.chevron_left, color: Colors.orange),

          rightChevronIcon: Icon(Icons.chevron_right, color: Colors.orange),
        ),
      ),
    );
  }

  // =========================================================
  // LEGEND
  // =========================================================

  Widget _buildLegend() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),

      child: Row(
        children: [
          _legendItem(
            color: Colors.green,
            text: tr('Ada jadwal', 'Has schedule'),
          ),

          const SizedBox(width: 18),

          _legendItem(
            color: Colors.red,
            text: tr('Sudah disewa', 'Already booked'),
          ),

          const SizedBox(width: 18),

          _legendItem(
            color: Colors.grey,
            text: tr('Tidak tersedia', 'Unavailable'),
          ),
        ],
      ),
    );
  }

  Widget _legendItem({required Color color, required String text}) {
    return Expanded(
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,

            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),

          const SizedBox(width: 6),

          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // SELECTED DATE
  // =========================================================

  Widget _buildSelectedDate() {
    final schedules = getJadwalUntukTanggal(selectedDay);

    final availableCount = schedules.where(isScheduleAvailable).length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text(
            _formatJudulTanggal.format(selectedDay),

            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 5),

          if (schedules.isNotEmpty)
            Builder(
              builder: (_) {
                final bookedCount = schedules.where(isScheduleBooked).length;
                final expiredCount = schedules.where(_isScheduleExpired).length;

                final message = availableCount > 0
                    ? tr(
                        '$availableCount jadwal tersedia',
                        '$availableCount schedules available',
                      )
                    : bookedCount == schedules.length
                    ? tr(
                        'Semua jadwal sudah disewa',
                        'All schedules are already booked',
                      )
                    : expiredCount == schedules.length
                    ? tr(
                        'Semua jadwal pada hari ini sudah lewat',
                        'All schedules for today have passed',
                      )
                    : tr(
                        'Tidak ada slot yang dapat dipesan',
                        'No bookable slots',
                      );

                final color = availableCount > 0
                    ? Colors.green
                    : bookedCount == schedules.length
                    ? Colors.red
                    : Colors.grey;

                return Text(
                  message,
                  style: TextStyle(
                    fontSize: 12,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // =========================================================
  // SCHEDULE LIST
  // =========================================================

  Widget _buildScheduleList() {
    final selectedSchedules = getJadwalUntukTanggal(selectedDay);

    if (selectedSchedules.isEmpty) {
      return _emptyState(
        icon: Icons.event_busy_outlined,
        title: tr(
          'Tidak ada jadwal pada tanggal ini.',
          'No schedules on this date.',
        ),
        subtitle: tr(
          'Silakan pilih tanggal lain.',
          'Please choose another date.',
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),

      child: Column(
        children: selectedSchedules.map(_buildScheduleCard).toList(),
      ),
    );
  }

  // =========================================================
  // EMPTY STATE
  // =========================================================

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.all(30),

      child: Column(
        children: [
          Icon(icon, size: 55, color: Colors.grey.shade400),

          const SizedBox(height: 12),

          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),

          const SizedBox(height: 5),

          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // SCHEDULE CARD
  // =========================================================

  Widget _buildScheduleCard(Map<String, dynamic> item) {
    final status = statusUntukJadwal(item);

    final statusClr = statusColor(status);

    final isAvailable = isScheduleAvailable(item);

    final isBooked = isScheduleBooked(item);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),

      padding: const EdgeInsets.all(16),

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(18),

        border: Border.all(
          color: isAvailable
              ? Colors.green.withValues(alpha: 0.25)
              : isBooked
              ? Colors.red.withValues(alpha: 0.20)
              : Colors.black12,
        ),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),

                decoration: BoxDecoration(
                  color: statusClr.withValues(alpha: 0.10),

                  borderRadius: BorderRadius.circular(12),
                ),

                child: Icon(
                  isBooked
                      ? Icons.lock_clock_rounded
                      : Icons.access_time_rounded,
                  color: statusClr,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      item['nama_paket']?.toString() ??
                          tr('Sewa Sanggar', 'Studio Rental'),

                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      '${formatJam(item['jam_mulai'])} - ${formatJam(item['jam_selesai'])}',

                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),

                decoration: BoxDecoration(
                  color: statusClr.withValues(alpha: 0.10),

                  borderRadius: BorderRadius.circular(10),
                ),

                child: Text(
                  statusLabel(status),

                  style: TextStyle(
                    color: statusClr,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          if (item['deskripsi'] != null &&
              item['deskripsi'].toString().trim().isNotEmpty)
            Text(
              item['deskripsi'].toString(),
              style: const TextStyle(color: Colors.black54, height: 1.4),
            ),

          const SizedBox(height: 12),

          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 19,
                color: Colors.orange,
              ),

              const SizedBox(width: 7),

              Text(
                formatRupiah(item['harga']),

                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.deepOrange,
                ),
              ),
            ],
          ),

          // =====================================================
          // BOOK BUTTON
          // =====================================================
          if (isAvailable) ...[
            const SizedBox(height: 14),

            SizedBox(
              width: double.infinity,

              child: ElevatedButton.icon(
                onPressed: () {
                  bukaBooking(item);
                },

                icon: const Icon(Icons.calendar_month),

                label: Text(tr('Pilih Jadwal', 'Select Schedule')),

                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,

                  padding: const EdgeInsets.symmetric(vertical: 13),

                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ] else if (isBooked) ...[
            const SizedBox(height: 12),

            Container(
              width: double.infinity,

              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),

              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.06),

                borderRadius: BorderRadius.circular(12),
              ),

              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,

                children: [
                  const Icon(Icons.lock_outline, size: 17, color: Colors.red),

                  const SizedBox(width: 7),

                  Text(
                    tr('Jadwal sudah disewa', 'Schedule already booked'),
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (status == 'expired') ...[
            const SizedBox(height: 12),

            Container(
              width: double.infinity,

              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),

              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.08),

                borderRadius: BorderRadius.circular(12),
              ),

              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,

                children: [
                  const Icon(
                    Icons.history_toggle_off,
                    size: 17,
                    color: Colors.grey,
                  ),

                  const SizedBox(width: 7),

                  Text(
                    tr(
                      'Waktu jadwal ini sudah lewat',
                      'This schedule time has passed',
                    ),
                    style: const TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
