import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/bagian_lazy.dart';

import 'admin_booking_screen.dart';
import 'admin_jadwal_screen.dart';
import 'admin_pemusik_screen.dart';
import 'admin_sanggar_screen.dart';
import 'admin_paket_screen.dart';
import 'admin_konfirmasi_pembayaran_screen.dart';
import 'admin_upload_gambar_screen.dart';
import '../auth/login_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  // ============================================================
  // SUPABASE
  // ============================================================

  final SupabaseClient supabase = Supabase.instance.client;

  // ============================================================
  // COLORS
  // ============================================================

  static const Color orange = Color(0xFFB85D19);
  static const Color background = Color(0xFFF8F6F2);
  static const Color textDark = Color(0xFF1C1917);
  static const Color textGrey = Color(0xFF6B645C);
  static const Color borderColor = Color(0xFFE8E2D9);

  // ============================================================
  // STATISTICS
  // ============================================================

  int jumlahSanggar = 0;
  int jumlahPemusik = 0;
  int jumlahBooking = 0;
  int jumlahPesanan = 0;

  int bookingHariIni = 0;
  int bookingBesok = 0;
  int pesananHariIni = 0;

  bool isLoading = true;
  bool _isLoggingOut = false;
  bool _isExporting = false;

  /// Booking terbaru (maks [_jumlahTerbaru]) untuk daftar "Booking Terbaru".
  List<Map<String, dynamic>> bookings = [];

  // Indeks per hari, disusun SEKALI setiap data dimuat. Sebelumnya
  // kalender (~30 sel) dan grafik 7 hari memindai & mem-parse seluruh
  // booking/pesanan untuk setiap sel di setiap build (termasuk setiap
  // ketuk tanggal dan setiap refresh realtime).
  Map<int, List<Map<String, dynamic>>> _bookingPerHari = const {};
  Map<int, int> _pesananPerHari = const {};

  static int _kunciHari(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeRefreshTimer;

  DateTime selectedCalendarDate = DateTime.now();

  // ============================================================
  // USER
  // ============================================================

  User? get currentUser => supabase.auth.currentUser;

  String get adminEmail {
    return currentUser?.email ?? 'Administrator';
  }

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();
    loadDashboard();
    _subscribeToRealtimeChanges();
  }

  @override
  void dispose() {
    _realtimeRefreshTimer?.cancel();
    if (_realtimeChannel != null) {
      supabase.removeChannel(_realtimeChannel!);
    }
    super.dispose();
  }

  // ============================================================
  // LOAD DASHBOARD
  // ============================================================

  bool _sedangMemuat = false;
  bool _perluMuatLagi = false;

  /// [diam]: muat ulang di latar (realtime / tarik-segarkan / kembali
  /// dari layar kelola) tanpa mengganti seluruh dashboard dengan spinner.
  /// Permintaan saat pemuatan masih berjalan digabung jadi satu muat
  /// ulang berikutnya (tidak ada dua pemuatan yang saling balap).
  Future<void> loadDashboard({bool diam = false}) async {
    if (_sedangMemuat) {
      _perluMuatLagi = true;
      return;
    }
    _sedangMemuat = true;
    try {
      await _muatDashboard(diam: diam);
    } finally {
      _sedangMemuat = false;
      if (_perluMuatLagi && mounted) {
        _perluMuatLagi = false;
        loadDashboard(diam: true);
      }
    }
  }

  // ============================================================
  // DATA BOOKING: hanya yang tampil
  // ============================================================
  //
  // Sebelumnya SELURUH tabel booking_sanggar diambil setiap dashboard
  // dibuka (dan setiap refresh realtime), di-parse di UI thread, lalu
  // semua jadwal_id-nya dikirim dalam satu URL inFilter yang terus
  // memanjang. Sekarang yang dimuat hanya yang tampil:
  //   - jumlah booking: count di server
  //   - booking terbaru: 15 baris
  //   - kalender: per bulan, dimuat saat bulan itu dibuka
  //   - export CSV: semua booking, diambil per halaman saat tombol diketuk

  static const _jumlahTerbaru = 10;
  static const _potonganId = 100;

  static const _kolomBooking = '''
    id,
    nama_pemesan,
    nomor_telepon,
    jadwal_id,
    status,
    admin_status,
    sanggar_status,
    total_harga,
    created_at
  ''';

  static const _kolomJadwal = '''
    id,
    sanggar_id,
    tanggal,
    jam_mulai,
    jam_selesai,
    nama_paket,
    harga,
    status
  ''';

  static int _kunciBulan(DateTime d) => d.year * 100 + d.month;

  static String _tanggalIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static List<Map<String, dynamic>> _sebagaiPeta(List<dynamic> rows) => rows
      .map<Map<String, dynamic>>(
        (item) => Map<String, dynamic>.from(item as Map),
      )
      .toList();

  /// Jadwal untuk [ids], dipecah per [_potonganId] supaya URL GET tetap
  /// pendek berapa pun jumlah booking-nya.
  Future<Map<String, Map<String, dynamic>>> _jadwalUntuk(
    Iterable<String> ids,
  ) async {
    final unik = ids.toSet().toList();
    final hasil = <String, Map<String, dynamic>>{};
    for (var i = 0; i < unik.length; i += _potonganId) {
      final rows = await supabase
          .from('jadwal_sanggar')
          .select(_kolomJadwal)
          .inFilter('id', unik.sublist(i, min(i + _potonganId, unik.length)));
      for (final jadwal in _sebagaiPeta(rows)) {
        hasil[jadwal['id'].toString()] = jadwal;
      }
    }
    return hasil;
  }

  /// Tempel data jadwal ke tiap booking (kunci 'jadwal').
  Future<List<Map<String, dynamic>>> _denganJadwal(
    List<Map<String, dynamic>> bookingRows,
  ) async {
    final jadwalMap = await _jadwalUntuk(
      bookingRows
          .map((b) => b['jadwal_id'])
          .where((id) => id != null)
          .map((id) => id.toString()),
    );
    return [
      for (final booking in bookingRows)
        {
          ...booking,
          if (booking['jadwal_id'] != null)
            'jadwal': jadwalMap[booking['jadwal_id'].toString()],
        },
    ];
  }

  /// Booking yang tampil di kalender pada [bulan]: booking yang jadwalnya
  /// jatuh di bulan itu, ditambah booking tanpa jadwal yang dibuat di bulan
  /// itu (lihat _bookingDate).
  Future<List<Map<String, dynamic>>> _bookingBulan(DateTime bulan) async {
    final awal = DateTime(bulan.year, bulan.month, 1);
    final akhir = DateTime(bulan.year, bulan.month + 1, 1);

    final results = await Future.wait<List<dynamic>>([
      supabase
          .from('jadwal_sanggar')
          .select(_kolomJadwal)
          .gte('tanggal', _tanggalIso(awal))
          .lt('tanggal', _tanggalIso(akhir)),
      supabase
          .from('booking_sanggar')
          .select(_kolomBooking)
          .isFilter('jadwal_id', null)
          .gte('created_at', awal.toUtc().toIso8601String())
          .lt('created_at', akhir.toUtc().toIso8601String()),
    ]);

    final jadwalMap = {
      for (final jadwal in _sebagaiPeta(results[0]))
        jadwal['id'].toString(): jadwal,
    };
    final hasil = _sebagaiPeta(results[1]);

    final ids = jadwalMap.keys.toList();
    for (var i = 0; i < ids.length; i += _potonganId) {
      final rows = await supabase
          .from('booking_sanggar')
          .select(_kolomBooking)
          .inFilter(
            'jadwal_id',
            ids.sublist(i, min(i + _potonganId, ids.length)),
          );
      for (final booking in _sebagaiPeta(rows)) {
        booking['jadwal'] = jadwalMap[booking['jadwal_id'].toString()];
        hasil.add(booking);
      }
    }
    return hasil;
  }

  Map<int, List<Map<String, dynamic>>> _indeksPerHari(
    Map<int, List<Map<String, dynamic>>> perBulan,
  ) {
    final perHari = <int, List<Map<String, dynamic>>>{};
    for (final daftar in perBulan.values) {
      for (final booking in daftar) {
        final tanggal = _bookingDate(booking);
        if (tanggal == null) continue;
        perHari.putIfAbsent(_kunciHari(tanggal), () => []).add(booking);
      }
    }
    return perHari;
  }

  /// Bulan kalender yang booking-nya sudah dimuat.
  Map<int, List<Map<String, dynamic>>> _bookingPerBulan = const {};
  final Set<int> _bulanSedangDimuat = {};

  void _pindahBulan(int arah) {
    final bulan = DateTime(
      selectedCalendarDate.year,
      selectedCalendarDate.month + arah,
      1,
    );
    setState(() => selectedCalendarDate = bulan);
    unawaited(_pastikanBulanDimuat(bulan));
  }

  Future<void> _pastikanBulanDimuat(DateTime bulan) async {
    final kunci = _kunciBulan(bulan);
    if (_bookingPerBulan.containsKey(kunci) ||
        _bulanSedangDimuat.contains(kunci)) {
      return;
    }
    setState(() => _bulanSedangDimuat.add(kunci));
    try {
      final data = await _bookingBulan(bulan);
      if (!mounted) return;
      setState(() {
        _bookingPerBulan = {..._bookingPerBulan, kunci: data};
        _bookingPerHari = _indeksPerHari(_bookingPerBulan);
      });
    } catch (e) {
      debugPrint('LOAD BOOKING BULAN ERROR: $e');
      if (mounted) {
        _showSnackBar('Booking bulan ini belum dapat dimuat.', error: true);
      }
    } finally {
      if (mounted) setState(() => _bulanSedangDimuat.remove(kunci));
    }
  }

  /// Saat dashboard baru dibuka, data diterapkan setelah transisi masuk
  /// selesai: membangun seluruh dashboard di tengah animasi geser membuat
  /// frame transisi tersendat. Jaringan tetap berjalan sejak awal.
  Future<void> _tungguTransisiMasuk() async {
    final animasi = ModalRoute.of(context)?.animation;
    if (animasi == null || animasi.isCompleted) return;
    final selesai = Completer<void>();
    void dengar(AnimationStatus status) {
      if (status != AnimationStatus.forward && !selesai.isCompleted) {
        selesai.complete();
      }
    }

    animasi.addStatusListener(dengar);
    try {
      await selesai.future.timeout(const Duration(seconds: 1));
    } on TimeoutException {
      // Transisi tidak selesai wajar (mis. rute dibuang): lanjutkan saja.
    } finally {
      animasi.removeStatusListener(dengar);
    }
    // Rute lama (layar login & halaman di bawahnya) dibuang pada frame
    // saat transisi selesai. Dashboard dibangun di frame berikutnya supaya
    // kedua pekerjaan berat itu tidak menumpuk dalam satu frame.
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _muatDashboard({required bool diam}) async {
    if (mounted && !diam) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final tomorrow = today.add(const Duration(days: 1));
      final awal7Hari = now.subtract(const Duration(days: 7));

      // Bulan kalender yang langsung terlihat: bulan ini, bulan besok
      // (kartu "besok" di akhir bulan), dan bulan yang sedang dibuka.
      final bulanTampil = <int, DateTime>{
        for (final d in [today, tomorrow, selectedCalendarDate])
          _kunciBulan(d): DateTime(d.year, d.month, 1),
      };

      final results = await Future.wait<Object>([
        // Jumlah saja (head/count), bukan seluruh baris tabel.
        supabase.from('sanggar').count(),
        supabase.from('pemusik').count(),
        supabase.from('pesanan_group').count(),
        supabase.from('booking_sanggar').count(),
        // Booking terbaru (daftar "Booking Terbaru").
        supabase
            .from('booking_sanggar')
            .select(_kolomBooking)
            .order('created_at', ascending: false)
            .limit(_jumlahTerbaru),
        // Pesanan cukup 7 hari terakhir (grafik traffic & "hari ini");
        // totalnya dari count di atas.
        supabase
            .from('pesanan_group')
            .select('id, order_code, status, total_harga, created_at')
            .gte('created_at', awal7Hari.toUtc().toIso8601String())
            .order('created_at', ascending: false),
        for (final bulan in bulanTampil.values) _bookingBulan(bulan),
      ]);

      final totalSanggar = results[0] as int;
      final totalPemusik = results[1] as int;
      final totalPesanan = results[2] as int;
      final totalBooking = results[3] as int;
      final terbaru = await _denganJadwal(
        _sebagaiPeta(results[4] as List<dynamic>),
      );
      final loadedPesanan = _sebagaiPeta(results[5] as List<dynamic>);

      final bookingPerBulan = <int, List<Map<String, dynamic>>>{};
      var i = 6;
      for (final kunci in bulanTampil.keys) {
        bookingPerBulan[kunci] = results[i++] as List<Map<String, dynamic>>;
      }
      final bookingPerHari = _indeksPerHari(bookingPerBulan);

      final pesananPerHari = <int, int>{};
      for (final order in loadedPesanan) {
        final createdAt = DateTime.tryParse(
          order['created_at']?.toString() ?? '',
        )?.toLocal();
        if (createdAt == null) continue;
        final kunci = _kunciHari(createdAt);
        pesananPerHari[kunci] = (pesananPerHari[kunci] ?? 0) + 1;
      }

      if (!mounted) {
        return;
      }
      if (!diam) await _tungguTransisiMasuk();
      if (!mounted) {
        return;
      }

      setState(() {
        jumlahSanggar = totalSanggar;
        jumlahPemusik = totalPemusik;
        jumlahBooking = totalBooking;
        jumlahPesanan = totalPesanan;

        _bookingPerBulan = bookingPerBulan;
        _bookingPerHari = bookingPerHari;
        _pesananPerHari = pesananPerHari;

        bookingHariIni = bookingPerHari[_kunciHari(today)]?.length ?? 0;
        bookingBesok = bookingPerHari[_kunciHari(tomorrow)]?.length ?? 0;
        pesananHariIni = pesananPerHari[_kunciHari(today)] ?? 0;

        bookings = terbaru;

        isLoading = false;
      });
    } catch (e) {
      debugPrint('LOAD DASHBOARD ERROR: $e');

      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
      });

      if (_isJwtClockError(e)) {
        await _clearInvalidSession();
        if (!mounted) {
          return;
        }
        _showSnackBar(
          'Token sesi tidak valid karena waktu perangkat maju. Aktifkan Tanggal & Waktu Otomatis, lalu login kembali.',
          error: true,
        );
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      } else {
        _showSnackBar('Gagal memuat data dashboard: $e', error: true);
      }
    }
  }

  bool _isJwtClockError(Object error) {
    return error.toString().contains('JWT issued at future');
  }

  Future<void> _clearInvalidSession() async {
    try {
      await supabase.auth.signOut(scope: SignOutScope.local);
    } catch (error) {
      debugPrint('CLEAR INVALID SESSION ERROR: $error');
    }
  }

  void _subscribeToRealtimeChanges() {
    _realtimeChannel = supabase
        .channel('admin-dashboard-live')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'booking_sanggar',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_group',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .subscribe();
  }

  void _scheduleRealtimeRefresh() {
    _realtimeRefreshTimer?.cancel();
    _realtimeRefreshTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted && !isLoading) {
        loadDashboard(diam: true);
      }
    });
  }

  // ============================================================
  // BOOKING DATE
  // ============================================================

  DateTime? _bookingDate(Map<String, dynamic> booking) {
    try {
      final jadwal = booking['jadwal'];

      if (jadwal is Map) {
        final tanggal = jadwal['tanggal'];

        if (tanggal != null) {
          return DateTime.tryParse(tanggal.toString());
        }
      }

      final createdAt = booking['created_at'];

      if (createdAt != null) {
        return DateTime.tryParse(createdAt.toString())?.toLocal();
      }
    } catch (_) {}

    return null;
  }

  // ============================================================
  // SAME DATE
  // ============================================================

  bool _isSameDate(DateTime first, DateTime second) {
    return first.year == second.year &&
        first.month == second.month &&
        first.day == second.day;
  }

  // ============================================================
  // REFRESH
  // ============================================================

  Future<void> _refreshDashboard() async {
    await loadDashboard(diam: true);
  }

  // ============================================================
  // EXPORT BOOKING
  // ============================================================

  /// Semua booking untuk export, diambil per halaman (bukan satu payload
  /// raksasa) hanya saat tombol export diketuk.
  Future<List<Map<String, dynamic>>> _semuaBooking() async {
    const halaman = 500;
    final semua = <Map<String, dynamic>>[];
    for (var dari = 0; ; dari += halaman) {
      final rows = await supabase
          .from('booking_sanggar')
          .select(_kolomBooking)
          .order('created_at', ascending: false)
          .range(dari, dari + halaman - 1);
      semua.addAll(_sebagaiPeta(rows));
      if (rows.length < halaman) break;
    }
    return _denganJadwal(semua);
  }

  Future<void> _exportBookings() async {
    if (jumlahBooking == 0) {
      _showSnackBar('Belum ada data booking untuk diexport.', error: true);
      return;
    }

    setState(() {
      _isExporting = true;
    });

    try {
      final semuaBooking = await _semuaBooking();

      final buffer = StringBuffer();

      buffer.writeln(
        'ID,Nama Pemesan,Nomor Telepon,Tanggal,Jam Mulai,Jam Selesai,Status,Total Harga',
      );

      for (final booking in semuaBooking) {
        final jadwal = booking['jadwal'];

        String tanggal = '-';
        String jamMulai = '-';
        String jamSelesai = '-';

        if (jadwal is Map) {
          tanggal = jadwal['tanggal']?.toString() ?? '-';
          jamMulai = jadwal['jam_mulai']?.toString() ?? '-';
          jamSelesai = jadwal['jam_selesai']?.toString() ?? '-';
        }

        buffer.writeln(
          '${booking['id'] ?? ''},'
          '"${booking['nama_pemesan'] ?? '-'}",'
          '"${booking['nomor_telepon'] ?? '-'}",'
          '"$tanggal",'
          '"$jamMulai",'
          '"$jamSelesai",'
          '"${_displayStatus(booking)}",'
          '"${booking['total_harga'] ?? 0}"',
        );
      }

      await Clipboard.setData(ClipboardData(text: buffer.toString()));

      if (!mounted) {
        return;
      }

      _showSnackBar('Data booking berhasil diexport ke clipboard.');
    } catch (e) {
      debugPrint('EXPORT ERROR: $e');

      if (!mounted) {
        return;
      }

      _showSnackBar('Gagal export data: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
        });
      }
    }
  }

  // ============================================================
  // LOGOUT
  // ============================================================

  Future<void> _logout() async {
    if (_isLoggingOut) {
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Text(
            'Keluar dari Dashboard',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: const Text(
            'Apakah kamu yakin ingin keluar dari akun administrator?',
            style: TextStyle(color: textGrey, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Batal', style: TextStyle(color: textGrey)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Keluar'),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) {
      return;
    }

    setState(() {
      _isLoggingOut = true;
    });

    try {
      await supabase.auth.signOut();

      if (!mounted) {
        return;
      }

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoggingOut = false;
      });

      _showSnackBar('Gagal keluar dari akun.', error: true);
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: _buildAppBar(),
      body: RefreshIndicator(
        color: orange,
        onRefresh: _refreshDashboard,
        child: isLoading
            ? const Center(child: CircularProgressIndicator(color: orange))
            // Bagian dashboard dibangun lazily: hanya kartu yang tampil yang
            // di-layout & dilukis (lihat widgets/bagian_lazy.dart).
            : CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
                    sliver: SliverBagianLazy([
                      for (final bagian in <Widget>[
                        _buildWelcomeCard(),

                        const SizedBox(height: 24),

                        _sectionHeader(
                          'Ringkasan',
                          'Pantau kondisi aplikasi secara cepat',
                        ),

                        const SizedBox(height: 12),

                        _buildStatistics(),

                        const SizedBox(height: 24),

                        _sectionHeader(
                          'Aktivitas Pesanan',
                          'Booking dan pesanan yang masuk hari ini',
                        ),

                        const SizedBox(height: 12),

                        _buildTodayTomorrowCards(),

                        const SizedBox(height: 24),

                        _sectionHeader(
                          'Traffic Checkout',
                          'Jumlah pesanan dalam 7 hari terakhir',
                        ),

                        const SizedBox(height: 12),

                        _buildTrafficCard(),

                        const SizedBox(height: 24),

                        _sectionHeader(
                          'Kalender Booking',
                          'Pilih tanggal untuk melihat aktivitas booking',
                        ),

                        const SizedBox(height: 12),

                        _buildCalendarCard(),

                        const SizedBox(height: 24),

                        _sectionHeader(
                          'Kelola Data',
                          'Atur data dan jadwal aplikasi',
                        ),

                        const SizedBox(height: 12),

                        _buildManagementMenu(),

                        const SizedBox(height: 24),

                        _sectionHeader(
                          'Booking Terbaru',
                          'Hubungi dan kelola pesanan dengan cepat',
                        ),

                        const SizedBox(height: 12),

                        _buildRecentBookings(),

                        const SizedBox(height: 24),

                        _buildExportCard(),

                        const SizedBox(height: 24),

                        _buildInformationCard(),

                        const SizedBox(height: 24),

                        _buildAdminAccountCard(),

                        const SizedBox(height: 22),

                        Center(
                          child: Text(
                            'Etalase Seni & Budaya Jakarta',
                            style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ])
                        (_) => bagian,
                    ]),
                  ),
                ],
              ),
      ),
    );
  }

  // ============================================================
  // APP BAR
  // ============================================================

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      elevation: 0,
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 16,
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Portal Administrator',
            style: TextStyle(
              color: textDark,
              fontWeight: FontWeight.w800,
              fontSize: 20,
              letterSpacing: -0.5,
            ),
          ),
          Text(
            'Dinas Kebudayaan DKI Jakarta',
            style: TextStyle(
              color: orange,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Segarkan Data',
          onPressed: isLoading ? null : _refreshDashboard,
          icon: const Icon(Icons.refresh_rounded, color: textDark, size: 22),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton(
            tooltip: 'Keluar',
            onPressed: _isLoggingOut ? null : _logout,
            icon: _isLoggingOut
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: textDark,
                    ),
                  )
                : const Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFB91C1C),
                    size: 21,
                  ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // WELCOME CARD (EXECUTIVE LUXURY)
  // ============================================================

  Widget _buildWelcomeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFC2611A), Color(0xFF9E4B11)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFB85D19).withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'PANEL ADMINISTRATOR',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Sistem Aktif',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Selamat Datang',
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            adminEmail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.analytics_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Aktivitas Hari Ini: $bookingHariIni Booking • $pesananHariIni Pesanan',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SECTION HEADER
  // ============================================================

  Widget _sectionHeader(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: textDark,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            color: textGrey,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // STATISTICS
  // ============================================================

  Widget _buildStatistics() {
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.85,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _statCard(
          title: 'Sanggar Terdaftar',
          value: jumlahSanggar.toString(),
          icon: Icons.storefront_outlined,
        ),
        _statCard(
          title: 'Pemusik Tradisional',
          value: jumlahPemusik.toString(),
          icon: Icons.music_note_outlined,
        ),
        _statCard(
          title: 'Total Booking',
          value: jumlahBooking.toString(),
          icon: Icons.event_note_outlined,
        ),
        _statCard(
          title: 'Pesanan Paket',
          value: jumlahPesanan.toString(),
          icon: Icons.shopping_bag_outlined,
        ),
      ],
    );
  }

  Widget _statCard({
    required String title,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: textDark,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              Icon(icon, size: 20, color: orange),
            ],
          ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: textGrey,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TODAY & TOMORROW (OPERATIONAL OVERVIEW)
  // ============================================================

  Widget _buildTodayTomorrowCards() {
    final now = DateTime.now();

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _smallInfoCard(
                icon: Icons.today_rounded,
                iconColor: orange,
                title: 'Booking Hari Ini',
                subtitle: _formatDate(now),
                value: bookingHariIni.toString(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _smallInfoCard(
                icon: Icons.event_available_rounded,
                iconColor: const Color(0xFF2563EB),
                title: 'Booking Besok',
                subtitle: _formatDate(now.add(const Duration(days: 1))),
                value: bookingBesok.toString(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF15803D).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.shopping_bag_rounded,
                  color: Color(0xFF15803D),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pesanan Paket Hari Ini',
                      style: TextStyle(
                        color: textDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Checkout paket tarian oleh pelanggan',
                      style: TextStyle(color: textGrey, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Text(
                pesananHariIni.toString(),
                style: const TextStyle(
                  color: Color(0xFF15803D),
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _smallInfoCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              Text(
                value,
                style: TextStyle(
                  color: iconColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: textDark,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: textGrey, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TRAFFIC
  // ============================================================

  Widget _buildTrafficCard() {
    final dailyData = _getTrafficData();

    int maxValue = 1;

    for (final item in dailyData) {
      if (item['count'] > maxValue) {
        maxValue = item['count'];
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.show_chart_rounded,
                  color: orange,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Traffic Checkout',
                      style: TextStyle(
                        color: textDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Volume pesanan 7 hari terakhir',
                      style: TextStyle(color: textGrey, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: dailyData.map((item) {
                final count = item['count'] as int;

                final heightFactor = count == 0 ? 0.08 : count / maxValue;

                final barHeight = 18 + (heightFactor * 78);

                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        count.toString(),
                        style: TextStyle(
                          color: count > 0 ? textDark : textGrey,
                          fontSize: 11,
                          fontWeight: count > 0
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: barHeight,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          color: count == 0 ? const Color(0xFFF3EEE6) : orange,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item['label'].toString(),
                        style: const TextStyle(
                          color: textGrey,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _getTrafficData() {
    final now = DateTime.now();

    final result = <Map<String, dynamic>>[];

    for (int i = 6; i >= 0; i--) {
      final date = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: i));

      final count = _pesananPerHari[_kunciHari(date)] ?? 0;

      result.add({
        'date': date,
        'count': count,
        'label': _shortDay(date.weekday),
      });
    }

    return result;
  }

  // ============================================================
  // CALENDAR
  // ============================================================

  Widget _buildCalendarCard() {
    final monthStart = DateTime(
      selectedCalendarDate.year,
      selectedCalendarDate.month,
      1,
    );

    final daysInMonth = DateTime(
      selectedCalendarDate.year,
      selectedCalendarDate.month + 1,
      0,
    ).day;

    final firstWeekday = monthStart.weekday;

    final selectedBookings =
        _bookingPerHari[_kunciHari(selectedCalendarDate)] ?? const [];

    final cells = <Widget>[];

    for (int i = 1; i < firstWeekday; i++) {
      cells.add(const SizedBox());
    }

    for (int day = 1; day <= daysInMonth; day++) {
      final date = DateTime(
        selectedCalendarDate.year,
        selectedCalendarDate.month,
        day,
      );

      final count = _bookingCountOnDate(date);
      final isSelected = _isSameDate(date, selectedCalendarDate);
      final isToday = _isSameDate(date, DateTime.now());

      cells.add(
        GestureDetector(
          onTap: () {
            setState(() {
              selectedCalendarDate = date;
            });
          },
          child: Container(
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: isSelected
                  ? orange
                  : isToday
                  ? const Color(0xFFF3EEE6)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  day.toString(),
                  style: TextStyle(
                    color: isSelected ? Colors.white : textDark,
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
                if (count > 0)
                  Positioned(
                    bottom: 4,
                    child: Container(
                      width: 4.5,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white : orange,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => _pindahBulan(-1),
                icon: const Icon(Icons.chevron_left_rounded, color: textDark),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _monthYear(selectedCalendarDate),
                      style: const TextStyle(
                        color: textDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    // Booking bulan ini sedang dimuat (bulan baru dibuka).
                    if (_bulanSedangDimuat.contains(
                      _kunciBulan(selectedCalendarDate),
                    )) ...[
                      const SizedBox(width: 8),
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: orange,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _pindahBulan(1),
                icon: const Icon(Icons.chevron_right_rounded, color: textDark),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Expanded(child: _CalendarHeader('Sen')),
              Expanded(child: _CalendarHeader('Sel')),
              Expanded(child: _CalendarHeader('Rab')),
              Expanded(child: _CalendarHeader('Kam')),
              Expanded(child: _CalendarHeader('Jum')),
              Expanded(child: _CalendarHeader('Sab')),
              Expanded(child: _CalendarHeader('Min')),
            ],
          ),
          const SizedBox(height: 8),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 7,
            childAspectRatio: 1.1,
            children: cells,
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF7F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Jadwal ${_formatDate(selectedCalendarDate)}',
                    style: const TextStyle(
                      color: textDark,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${selectedBookings.length} booking',
                  style: const TextStyle(
                    color: orange,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (selectedBookings.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...selectedBookings
                .take(3)
                .map((booking) => _calendarBookingItem(booking)),
          ] else ...[
            const SizedBox(height: 12),
            const Text(
              'Tidak ada booking pada tanggal ini.',
              style: TextStyle(color: textGrey, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }

  int _bookingCountOnDate(DateTime date) =>
      _bookingPerHari[_kunciHari(date)]?.length ?? 0;

  Widget _calendarBookingItem(Map<String, dynamic> booking) {
    final jadwal = booking['jadwal'];

    String jam = '-';

    if (jadwal is Map) {
      final mulai = jadwal['jam_mulai'];
      final selesai = jadwal['jam_selesai'];

      if (mulai != null && selesai != null) {
        jam = '${_formatTime(mulai)} - ${_formatTime(selesai)}';
      }
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: orange.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.person_rounded, color: orange, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              booking['nama_pemesan']?.toString() ?? '-',
              style: const TextStyle(
                color: textDark,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(jam, style: const TextStyle(color: textGrey, fontSize: 11.5)),
        ],
      ),
    );
  }

  // ============================================================
  // MANAGEMENT MENU
  // ============================================================

  Widget _buildManagementMenu() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _managementCard(
                icon: Icons.groups_rounded,
                title: 'Sanggar',
                subtitle: 'Kelola data sanggar',
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AdminSanggarScreen(),
                    ),
                  );

                  if (mounted) {
                    loadDashboard(diam: true);
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _managementCard(
                icon: Icons.music_note_rounded,
                title: 'Pemusik',
                subtitle: 'Kelola data pemusik',
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AdminPemusikScreen(),
                    ),
                  );

                  if (mounted) {
                    loadDashboard(diam: true);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        _managementCard(
          icon: Icons.photo_library_rounded,
          title: 'Upload Gambar',
          subtitle: 'Upload logo, foto tari, dan galeri sekaligus',
          highlight: true,
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AdminUploadGambarScreen(),
              ),
            );
          },
        ),
        const SizedBox(height: 12),

        // ========================================================
        // JADWAL
        // ========================================================
        _managementCard(
          icon: Icons.calendar_month_rounded,
          title: 'Jadwal Sanggar',
          subtitle: 'Tambah, edit, dan atur jadwal kosong sanggar',
          highlight: true,
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminJadwalScreen()),
            );

            if (mounted) {
              loadDashboard(diam: true);
            }
          },
        ),
        const SizedBox(height: 12),

        _managementCard(
          icon: Icons.assignment_rounded,
          title: 'Booking Sanggar',
          subtitle: 'Kelola permintaan booking dan konfirmasi pelanggan',
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminBookingScreen()),
            );

            if (mounted) {
              loadDashboard(diam: true);
            }
          },
        ),
        const SizedBox(height: 12),

        _managementCard(
          icon: Icons.theater_comedy_rounded,
          title: 'Paket Tarian',
          subtitle: 'Atur harga tetap paket 1/2/3 tarian per sanggar',
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminPaketScreen()),
            );

            if (mounted) {
              loadDashboard(diam: true);
            }
          },
        ),
        const SizedBox(height: 12),

        _managementCard(
          icon: Icons.receipt_long_rounded,
          title: 'Konfirmasi Pembayaran',
          subtitle: 'Cek bukti transfer dan konfirmasi pesanan paket',
          highlight: true,
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AdminKonfirmasiPembayaranScreen(),
              ),
            );

            if (mounted) {
              loadDashboard(diam: true);
            }
          },
        ),
      ],
    );
  }

  Widget _managementCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: highlight ? orange.withValues(alpha: 0.35) : borderColor,
            ),
            color: highlight ? orange.withValues(alpha: 0.025) : Colors.white,
          ),
          child: Row(
            children: [
              Container(
                width: 47,
                height: 47,
                decoration: BoxDecoration(
                  color: highlight ? orange : orange.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  color: highlight ? Colors.white : orange,
                  size: 23,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: textDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(color: textGrey, fontSize: 9),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: textGrey),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // RECENT BOOKINGS
  // ============================================================

  Widget _buildRecentBookings() {
    if (bookings.isEmpty) {
      return _buildEmptyBookingCard();
    }

    final recentBookings = bookings.take(4).toList();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          ...recentBookings.map((booking) => _recentBookingItem(booking)),
          InkWell(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminBookingScreen()),
              );

              if (mounted) {
                loadDashboard(diam: true);
              }
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              alignment: Alignment.center,
              child: const Text(
                'Lihat Semua Booking',
                style: TextStyle(
                  color: orange,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _recentBookingItem(Map<String, dynamic> booking) {
    final bookingDate = _bookingDate(booking);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: orange.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.person_rounded, color: orange, size: 21),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  booking['nama_pemesan']?.toString() ?? '-',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  bookingDate != null ? _formatDate(bookingDate) : '-',
                  style: const TextStyle(color: textGrey, fontSize: 9),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _statusChip(_displayStatus(booking)),
        ],
      ),
    );
  }

  Widget _buildEmptyBookingCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Icon(Icons.event_busy_rounded, color: Colors.grey.shade400, size: 40),
          const SizedBox(height: 10),
          const Text(
            'Belum ada booking',
            style: TextStyle(color: textDark, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Data booking pelanggan akan tampil di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: textGrey, fontSize: 10),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STATUS
  // ============================================================

  String _displayStatus(Map<String, dynamic> booking) {
    String status = booking['status']?.toString() ?? '';

    if (status.isEmpty) {
      status = booking['admin_status']?.toString() ?? '';
    }

    status = status.toLowerCase();

    switch (status) {
      case 'pending':
      case 'menunggu':
        return 'Menunggu';

      case 'confirmed':
      case 'accepted':
      case 'diterima':
        return 'Dikonfirmasi';

      case 'process':
      case 'processing':
      case 'proses':
        return 'Proses';

      case 'completed':
      case 'selesai':
        return 'Selesai';

      case 'rejected':
      case 'ditolak':
        return 'Ditolak';

      case 'cancelled':
      case 'dibatalkan':
        return 'Dibatalkan';

      default:
        return status.isEmpty ? 'Menunggu' : status;
    }
  }

  Widget _statusChip(String status) {
    Color color = orange;

    final lowerStatus = status.toLowerCase();

    if (lowerStatus.contains('konfirmasi') ||
        lowerStatus.contains('diterima')) {
      color = Colors.green;
    } else if (lowerStatus.contains('selesai')) {
      color = Colors.blue;
    } else if (lowerStatus.contains('tolak')) {
      color = Colors.red;
    } else if (lowerStatus.contains('batal')) {
      color = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 8,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ============================================================
  // EXPORT CARD
  // ============================================================

  Widget _buildExportCard() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: _isExporting ? null : _exportBookings,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.file_download_outlined,
                  color: Colors.green,
                ),
              ),
              const SizedBox(width: 13),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Export Data Booking',
                      style: TextStyle(
                        color: textDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Salin data booking dalam format CSV',
                      style: TextStyle(color: textGrey, fontSize: 9),
                    ),
                  ],
                ),
              ),
              if (_isExporting)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: orange,
                  ),
                )
              else
                const Icon(Icons.arrow_forward_rounded, color: orange),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // INFORMATION
  // ============================================================

  Widget _buildInformationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF2E2),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFFF3D8B8)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.info_outline_rounded, color: orange),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Informasi Admin',
                  style: TextStyle(
                    color: textDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Tambahkan jadwal kosong sanggar terlebih dahulu agar pelanggan dapat memilih atau mengajukan pemesanan pada tanggal dan jam yang tersedia.',
                  style: TextStyle(color: textGrey, fontSize: 10, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ADMIN ACCOUNT
  // ============================================================

  Widget _buildAdminAccountCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: orange.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_rounded, color: orange),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Akun Administrator',
                  style: TextStyle(
                    color: textDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  adminEmail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: textGrey, fontSize: 9),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Keluar',
            onPressed: _isLoggingOut ? null : _logout,
            icon: Icon(Icons.logout_rounded, color: Colors.red.shade600),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // FORMAT DATE
  // ============================================================

  String _formatDate(DateTime date) {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _monthYear(DateTime date) {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    return '${months[date.month - 1]} ${date.year}';
  }

  String _shortDay(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'Sen';

      case DateTime.tuesday:
        return 'Sel';

      case DateTime.wednesday:
        return 'Rab';

      case DateTime.thursday:
        return 'Kam';

      case DateTime.friday:
        return 'Jum';

      case DateTime.saturday:
        return 'Sab';

      case DateTime.sunday:
        return 'Min';

      default:
        return '';
    }
  }

  String _formatTime(dynamic value) {
    if (value == null) {
      return '-';
    }

    final text = value.toString();

    if (text.length >= 5) {
      return text.substring(0, 5);
    }

    return text;
  }

  // ============================================================
  // SNACKBAR
  // ============================================================

  void _showSnackBar(String message, {bool error = false}) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

// ============================================================
// CALENDAR HEADER
// ============================================================

class _CalendarHeader extends StatelessWidget {
  final String text;

  const _CalendarHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF757575),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
