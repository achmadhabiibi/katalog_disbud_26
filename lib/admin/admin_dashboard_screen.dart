import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/status_pesanan.dart';
import '../services/pesanan_sanggar_service.dart' show labelRelatifHari;
import '../theme/app_theme.dart';
import '../utils/harga.dart';
import '../utils/tren_dashboard.dart';
import '../widgets/bagian_lazy.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/kartu_pesanan_hari_ini.dart';

import 'admin_booking_screen.dart';
import 'admin_jadwal_screen.dart';
import 'admin_pemusik_screen.dart';
import 'admin_sanggar_screen.dart';
import 'admin_paket_screen.dart';
import 'admin_konfirmasi_pembayaran_screen.dart';
import 'admin_verifikasi_sanggar_screen.dart';
import '../services/pengajuan_sanggar_service.dart';
import 'admin_upload_gambar_screen.dart';
import '../auth/login_screen.dart';
import '../l10n/localized_text.dart';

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

  // Satu palet dengan dashboard pengelola sanggar (theme/app_theme.dart).
  static const Color orange = AppColors.orange;
  static const Color background = AppColors.canvas;
  static const Color textDark = AppColors.ink;
  static const Color textGrey = AppColors.inkSoft;
  static const Color borderColor = AppColors.line;

  // ============================================================
  // STATISTICS
  // ============================================================

  int jumlahSanggar = 0;
  int jumlahPemusik = 0;
  int jumlahBooking = 0;
  int jumlahPesanan = 0;

  // Ringkasan pesanan checkout (pesanan_group), lihat _ringkasPesanan.
  double _totalPendapatan = 0;
  int _pesananSelesai = 0;
  int _jumlahPelanggan = 0;
  int _menungguVerifikasi = 0;

  /// Klaim sanggar (pengajuan_sanggar) yang menunggu verifikasi.
  int _klaimMenunggu = 0;
  List<TransaksiTren> _tren = const [];

  /// Pentas [_hariPentas] hari ke depan dari pesanan yang sudah dibayar,
  /// terdekat dulu (kartu "Konfirmasi Jadwal Pentas").
  List<Map<String, dynamic>> _pentasMendatang = const [];
  static const _hariPentas = 7;

  /// KPI "Pesanan Masuk Hari Ini": semua checkout hari ini, bertambah
  /// real-time setiap pesanan baru masuk.
  late final PesananHariIni _pesananHariIni;

  bool isLoading = true;
  bool _isLoggingOut = false;
  bool _isExporting = false;

  /// Booking terbaru (maks [_jumlahTerbaru]) untuk daftar "Booking Terbaru".
  List<Map<String, dynamic>> bookings = [];

  // Indeks per hari, disusun SEKALI setiap data dimuat. Sebelumnya
  // kalender (~30 sel) memindai & mem-parse seluruh booking untuk
  // setiap sel di setiap build (termasuk setiap ketuk tanggal dan
  // setiap refresh realtime).
  Map<int, List<Map<String, dynamic>>> _bookingPerHari = const {};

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
    _pesananHariIni = PesananHariIni();
  }

  @override
  void dispose() {
    _realtimeRefreshTimer?.cancel();
    if (_realtimeChannel != null) {
      supabase.removeChannel(_realtimeChannel!);
    }
    _pesananHariIni.dispose();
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
        _showSnackBar(
          tr(
            'Booking bulan ini belum dapat dimuat.',
            'This month\'s bookings could not be loaded.',
          ),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _bulanSedangDimuat.remove(kunci));
    }
  }

  // ============================================================
  // DATA PESANAN: KPI, GRAFIK TREN, PERLU DIPROSES
  // ============================================================

  /// Semua pesanan checkout, hanya 4 kolom ringkas: pendapatan,
  /// pelanggan, status, dan grafik tren dihitung dari sini. Diambil per
  /// halaman supaya tidak terpotong batas baris PostgREST.
  Future<List<Map<String, dynamic>>> _semuaPesanan() async {
    const halaman = 1000;
    final semua = <Map<String, dynamic>>[];
    for (var dari = 0; ; dari += halaman) {
      final rows = await supabase
          .from('pesanan_group')
          .select('user_id, total_harga, status, created_at')
          .order('created_at', ascending: false)
          .order('id')
          .range(dari, dari + halaman - 1);
      semua.addAll(_sebagaiPeta(rows));
      if (rows.length < halaman) break;
    }
    return semua;
  }

  static double _angka(Object? nilai) => switch (nilai) {
    num n => n.toDouble(),
    String s => double.tryParse(s) ?? 0,
    _ => 0,
  };

  /// Pendapatan = total pesanan yang pembayarannya sudah dikonfirmasi
  /// (tahap Disetujui atau Selesai, lihat StatusPesanan).
  ({
    int jumlah,
    double pendapatan,
    int selesai,
    int pelanggan,
    int menungguVerifikasi,
    List<TransaksiTren> tren,
  })
  _ringkasPesanan(
    List<Map<String, dynamic>> pesanan, {
    required DateTime awalTren,
  }) {
    var pendapatan = 0.0;
    var selesai = 0;
    var menunggu = 0;
    final pelanggan = <String>{};
    final tren = <TransaksiTren>[];

    for (final p in pesanan) {
      final tahap = StatusPesanan.fromGroup(p);
      final nilai = tahap == StatusPesanan.menungguKonfirmasi
          ? 0.0
          : _angka(p['total_harga']);
      pendapatan += nilai;
      if (tahap == StatusPesanan.selesai) selesai++;
      if (p['status'] == 'menunggu_konfirmasi') menunggu++;
      if (p['user_id'] case final id?) pelanggan.add(id.toString());

      final dibuat = DateTime.tryParse(
        p['created_at']?.toString() ?? '',
      )?.toLocal();
      if (dibuat != null && !dibuat.isBefore(awalTren)) {
        tren.add((waktu: dibuat, pendapatan: nilai));
      }
    }

    return (
      jumlah: pesanan.length,
      pendapatan: pendapatan,
      selesai: selesai,
      pelanggan: pelanggan.length,
      menungguVerifikasi: menunggu,
      tren: tren,
    );
  }

  /// Item pesanan berstatus dibayar yang pentasnya jatuh dalam
  /// [_hariPentas] hari ke depan (termasuk hari ini), terdekat dulu.
  Future<List<Map<String, dynamic>>> _muatPentasMendatang(
    DateTime hariIni,
  ) async {
    final batas = DateTime(
      hariIni.year,
      hariIni.month,
      hariIni.day + _hariPentas,
    );
    final rows = await supabase
        .from('pesanan_group')
        .select(
          'id, pesanan_item(tanggal_acara, waktu_acara, status, '
          'sanggar(nama_sanggar), pemusik(nama_musisi), '
          'komunitas:komunitas_pemusik(nama_komunitas))',
        )
        .eq('status', 'dibayar')
        // Saring item (bukan group) menurut tanggal pentas.
        .gte('pesanan_item.tanggal_acara', _tanggalIso(hariIni))
        .lt('pesanan_item.tanggal_acara', _tanggalIso(batas));

    String urutan(Map<String, dynamic> item) =>
        '${item['tanggal_acara']} ${item['waktu_acara'] ?? '99'}';

    return [
      for (final group in _sebagaiPeta(rows))
        for (final item in _sebagaiPeta(group['pesanan_item'] as List? ?? []))
          if (!const {
            'ditolak',
            'selesai',
          }.contains(item['status']?.toString().toLowerCase()))
            item,
    ]..sort((a, b) => urutan(a).compareTo(urutan(b)));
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

      // Bulan kalender yang langsung terlihat: bulan ini dan bulan yang
      // sedang dibuka.
      final bulanTampil = <int, DateTime>{
        for (final d in [today, selectedCalendarDate])
          _kunciBulan(d): DateTime(d.year, d.month, 1),
      };

      final results = await Future.wait<Object>([
        // Jumlah saja (head/count), bukan seluruh baris tabel.
        supabase.from('sanggar').count(),
        supabase.from('pemusik').count(),
        supabase.from('booking_sanggar').count(),
        // Booking terbaru (daftar "Booking Terbaru").
        supabase
            .from('booking_sanggar')
            .select(_kolomBooking)
            .order('created_at', ascending: false)
            .limit(_jumlahTerbaru),
        _semuaPesanan(),
        _muatPentasMendatang(today),
        // 0 bila migrasi klaim sanggar belum dijalankan (tidak melempar).
        PengajuanSanggarService.jumlahMenunggu(),
        for (final bulan in bulanTampil.values) _bookingBulan(bulan),
      ]);

      final totalSanggar = results[0] as int;
      final totalPemusik = results[1] as int;
      final totalBooking = results[2] as int;
      final terbaru = await _denganJadwal(
        _sebagaiPeta(results[3] as List<dynamic>),
      );
      final ringkasan = _ringkasPesanan(
        results[4] as List<Map<String, dynamic>>,
        awalTren: PeriodeTren.awalData(now),
      );
      final pentas = results[5] as List<Map<String, dynamic>>;
      final klaim = results[6] as int;

      final bookingPerBulan = <int, List<Map<String, dynamic>>>{};
      var i = 7;
      for (final kunci in bulanTampil.keys) {
        bookingPerBulan[kunci] = results[i++] as List<Map<String, dynamic>>;
      }
      final bookingPerHari = _indeksPerHari(bookingPerBulan);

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
        jumlahPesanan = ringkasan.jumlah;

        _totalPendapatan = ringkasan.pendapatan;
        _pesananSelesai = ringkasan.selesai;
        _jumlahPelanggan = ringkasan.pelanggan;
        _menungguVerifikasi = ringkasan.menungguVerifikasi;
        _klaimMenunggu = klaim;
        _tren = ringkasan.tren;
        _pentasMendatang = pentas;

        _bookingPerBulan = bookingPerBulan;
        _bookingPerHari = bookingPerHari;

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
          tr(
            'Token sesi tidak valid karena waktu perangkat maju. Aktifkan Tanggal & Waktu Otomatis, lalu login kembali.',
            'The session token is invalid because the device time is ahead. Turn on Automatic Date & Time, then sign in again.',
          ),
          error: true,
        );
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      } else {
        _showSnackBar(
          tr(
            'Gagal memuat data dashboard: $e',
            'Failed to load dashboard data: $e',
          ),
          error: true,
        );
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
        // Keputusan sanggar per item mengubah daftar pentas mendatang.
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'pesanan_item',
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
      _showSnackBar(
        tr(
          'Belum ada data booking untuk diexport.',
          'No booking data to export yet.',
        ),
        error: true,
      );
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

      _showSnackBar(
        tr(
          'Data booking berhasil diexport ke clipboard.',
          'Booking data exported to clipboard successfully.',
        ),
      );
    } catch (e) {
      debugPrint('EXPORT ERROR: $e');

      if (!mounted) {
        return;
      }

      _showSnackBar(
        tr('Gagal export data: $e', 'Failed to export data: $e'),
        error: true,
      );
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
          title: Text(
            tr('Keluar dari Dashboard', 'Sign Out of Dashboard'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Text(
            tr(
              'Apakah kamu yakin ingin keluar dari akun administrator?',
              'Are you sure you want to sign out of the administrator account?',
            ),
            style: const TextStyle(color: textGrey, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: Text(
                tr('Batal', 'Cancel'),
                style: const TextStyle(color: textGrey),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(tr('Keluar', 'Sign Out')),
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

      _showSnackBar(
        tr('Gagal keluar dari akun.', 'Failed to sign out of the account.'),
        error: true,
      );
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
            : LayoutBuilder(
                builder: (context, box) => CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    SliverPadding(
                      padding: paddingDashboard(box.maxWidth),
                      sliver: SliverBagianLazy([
                        for (final bagian in _bagianDashboard())
                          (context) => SizedBox(
                            width: double.infinity,
                            child: bagian(context),
                          ),
                      ]),
                    ),
                  ],
                ),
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
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Portal Administrator', 'Administrator Portal'),
            style: const TextStyle(
              color: textDark,
              fontWeight: FontWeight.w800,
              fontSize: 20,
              letterSpacing: -0.5,
            ),
          ),
          Text(
            tr('Dinas Kebudayaan DKI Jakarta', 'DKI Jakarta Culture Office'),
            style: const TextStyle(
              color: orange,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: tr('Segarkan Data', 'Refresh Data'),
          onPressed: isLoading ? null : _refreshDashboard,
          icon: const Icon(Icons.refresh_rounded, color: textDark, size: 22),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton(
            tooltip: tr('Keluar', 'Sign Out'),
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
                    color: AppColors.danger,
                    size: 21,
                  ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // SUSUNAN DASHBOARD
  // ============================================================

  List<WidgetBuilder> _bagianDashboard() => [
    (_) => _buildHero(),
    (_) => JudulBagianDashboard(
      tr('Ringkasan Kinerja', 'Performance Summary'),
      keterangan: tr(
        'Diperbarui otomatis setiap ada pesanan',
        'Updated automatically with every order',
      ),
    ),
    (_) => _buildKpiGrid(),
    (_) => JudulBagianDashboard(
      tr('Tren Penjualan', 'Sales Trend'),
      keterangan: tr(
        'Pendapatan & pesanan dari semua sanggar dan pemusik',
        'Revenue & orders from all studios and musicians',
      ),
    ),
    (_) => _buildRevenueChart(),
    (_) => JudulBagianDashboard(
      tr('Perlu Diproses', 'Needs Action'),
      keterangan: tr(
        'Tindak lanjuti agar pesanan tidak tertunda',
        'Follow up so orders are not delayed',
      ),
    ),
    (_) => _buildPendingActionList(),
    (_) => JudulBagianDashboard(
      tr('Kalender Booking', 'Booking Calendar'),
      keterangan: tr(
        'Pilih tanggal untuk melihat aktivitas booking',
        'Select a date to see booking activity',
      ),
    ),
    (_) => _buildCalendarCard(),
    (_) => JudulBagianDashboard(
      tr('Kelola Data', 'Manage Data'),
      keterangan: tr(
        'Atur data dan jadwal aplikasi',
        'Manage app data and schedules',
      ),
    ),
    (_) => _buildManagementMenu(),
    (_) => JudulBagianDashboard(
      tr('Booking Terbaru', 'Latest Bookings'),
      keterangan: tr(
        'Hubungi dan kelola pesanan dengan cepat',
        'Contact and manage orders quickly',
      ),
    ),
    (_) => _buildRecentBookings(),
    (_) => const SizedBox(height: 24),
    (_) => _buildExportCard(),
    (_) => const SizedBox(height: 12),
    (_) => _buildInformationCard(),
    (_) => const SizedBox(height: 12),
    (_) => _buildAdminAccountCard(),
    (_) => const Padding(
      padding: EdgeInsets.only(top: 22),
      child: Center(
        child: Text(
          'Katalog Disbud',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ),
  ];

  /// Buka layar kelola, lalu segarkan dashboard saat kembali.
  Future<void> _buka(Widget layar) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => layar));
    if (mounted) loadDashboard(diam: true);
  }

  void _bukaKonfirmasi(String status) =>
      _buka(AdminKonfirmasiPembayaranScreen(statusAwal: status));

  // ============================================================
  // HERO
  // ============================================================

  Widget _buildHero() {
    return HeroDashboard(
      label: tr('Panel Administrator', 'Administrator Panel'),
      judul: tr('Selamat datang', 'Welcome'),
      subjudul: adminEmail,
      lencana: ChipHero(tr('Sistem Aktif', 'System Active')),
      bawah: StripHero(
        ikon: Icons.auto_awesome_mosaic_rounded,
        teks: tr(
          'Katalog: $jumlahSanggar sanggar · $jumlahPemusik pemusik '
              'terdaftar',
          'Catalog: $jumlahSanggar studios · $jumlahPemusik musicians registered',
        ),
      ),
    );
  }

  // ============================================================
  // KPI
  // ============================================================

  Widget _buildKpiGrid() {
    return GridKpi(
      kartu: [
        KartuKpi(
          ikon: Icons.account_balance_wallet_rounded,
          gradien: GradienDashboard.emas,
          label: tr('Total Pendapatan', 'Total Revenue'),
          nilai: IndonesianCurrencyFormatter.format(_totalPendapatan),
          keterangan: tr('Pembayaran terkonfirmasi', 'Confirmed payments'),
        ),
        // Hanya kartu ini yang dibangun ulang saat pesanan baru masuk.
        ListenableBuilder(
          listenable: _pesananHariIni,
          builder: (context, _) => KartuKpi(
            ikon: Icons.receipt_long_rounded,
            gradien: GradienDashboard.jingga,
            label: tr('Pesanan Masuk Hari Ini', 'Orders Received Today'),
            nilai: _pesananHariIni.jumlah?.toString() ?? '–',
            keterangan: tr(
              'Semua sanggar & pemusik',
              'All studios & musicians',
            ),
            lencana: LencanaLive(aktif: _pesananHariIni.tersambung),
          ),
        ),
        KartuKpi(
          ikon: Icons.theater_comedy_rounded,
          gradien: GradienDashboard.terakota,
          label: tr(
            'Pentas / Jasa Selesai',
            'Performances / Services Completed',
          ),
          nilai: '$_pesananSelesai',
          keterangan: tr(
            'dari $jumlahPesanan pesanan',
            'of $jumlahPesanan orders',
          ),
          onTap: () => _bukaKonfirmasi('selesai'),
        ),
        KartuKpi(
          ikon: Icons.groups_rounded,
          gradien: GradienDashboard.sage,
          label: tr('Total Pelanggan', 'Total Customers'),
          nilai: '$_jumlahPelanggan',
          keterangan: tr(
            'Akun yang pernah memesan',
            'Accounts that have ordered',
          ),
        ),
      ],
    );
  }

  // ============================================================
  // GRAFIK TREN
  // ============================================================

  Widget _buildRevenueChart() {
    return GrafikTren(
      transaksi: _tren,
      keteranganPendapatan: tr(
        'Pembayaran terkonfirmasi',
        'Confirmed payments',
      ),
      keteranganPesanan: tr('Semua checkout', 'All checkouts'),
    );
  }

  // ============================================================
  // PERLU DIPROSES
  // ============================================================

  Widget _buildPendingActionList() {
    final terdekat = _pentasMendatang.firstOrNull;

    return DaftarTindakan(
      tindakan: [
        KartuTindakan(
          ikon: Icons.fact_check_rounded,
          gradien: GradienDashboard.jingga,
          judul: tr('Verifikasi Pembayaran', 'Payment Verification'),
          keterangan: _menungguVerifikasi > 0
              ? tr(
                  'Cek bukti transfer, lalu konfirmasi atau tolak',
                  'Check transfer receipts, then confirm or reject',
                )
              : tr(
                  'Semua pembayaran sudah diverifikasi',
                  'All payments have been verified',
                ),
          jumlah: _menungguVerifikasi,
          onTap: () => _bukaKonfirmasi('menunggu_konfirmasi'),
        ),
        KartuTindakan(
          ikon: Icons.event_available_rounded,
          gradien: GradienDashboard.terakota,
          judul: tr(
            'Konfirmasi Jadwal Pentas',
            'Confirm Performance Schedules',
          ),
          keterangan: terdekat == null
              ? tr(
                  'Tidak ada pentas terbayar dalam $_hariPentas hari ke depan',
                  'No paid performances in the next $_hariPentas days',
                )
              : tr(
                  'Terdekat: ${_ringkasPentas(terdekat)}',
                  'Nearest: ${_ringkasPentas(terdekat)}',
                ),
          jumlah: _pentasMendatang.length,
          onTap: () => _bukaKonfirmasi('dibayar'),
        ),
        KartuTindakan(
          ikon: Icons.how_to_reg_rounded,
          gradien: GradienDashboard.sage,
          judul: tr('Verifikasi Klaim Sanggar', 'Studio Claim Verification'),
          keterangan: _klaimMenunggu > 0
              ? tr(
                  'Periksa Dokumen Profil Sanggar, lalu setujui atau tolak',
                  'Check the Studio Profile Document, then approve or reject',
                )
              : tr(
                  'Tidak ada klaim sanggar yang menunggu',
                  'No studio claims pending',
                ),
          jumlah: _klaimMenunggu,
          onTap: () => _buka(const AdminVerifikasiSanggarScreen()),
        ),
      ],
    );
  }

  /// "Besok · 19:00 · Sanggar Ayodya Pala".
  String _ringkasPentas(Map<String, dynamic> item) {
    final tanggal = DateTime.tryParse(item['tanggal_acara']?.toString() ?? '');
    final relatif = tanggal == null ? null : labelRelatifHari(tanggal);
    final kapan = tanggal == null
        ? null
        : relatif == 'Hari ini' || relatif == 'Besok'
        ? relatif
        : DateFormat('EEE, d MMM', lokalTanggal).format(tanggal);
    final jam = item['waktu_acara']?.toString() ?? '';
    final penyedia =
        item['sanggar']?['nama_sanggar'] ??
        item['pemusik']?['nama_musisi'] ??
        item['komunitas']?['nama_komunitas'];

    return [
      ?kapan,
      if (jam.length >= 5) jam.substring(0, 5),
      if (penyedia != null) '$penyedia',
    ].join(' · ');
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
                  ? AppColors.orangeTint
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

    return KartuDashboard(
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
          Row(
            children: [
              Expanded(child: _CalendarHeader(tr('Sen', 'Mon'))),
              Expanded(child: _CalendarHeader(tr('Sel', 'Tue'))),
              Expanded(child: _CalendarHeader(tr('Rab', 'Wed'))),
              Expanded(child: _CalendarHeader(tr('Kam', 'Thu'))),
              Expanded(child: _CalendarHeader(tr('Jum', 'Fri'))),
              Expanded(child: _CalendarHeader(tr('Sab', 'Sat'))),
              Expanded(child: _CalendarHeader(tr('Min', 'Sun'))),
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
              color: AppColors.field,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr(
                      'Jadwal ${_formatDate(selectedCalendarDate)}',
                      'Schedule ${_formatDate(selectedCalendarDate)}',
                    ),
                    style: const TextStyle(
                      color: textDark,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  tr(
                    '${selectedBookings.length} booking',
                    '${selectedBookings.length} bookings',
                  ),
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
            Text(
              tr(
                'Tidak ada booking pada tanggal ini.',
                'No bookings on this date.',
              ),
              style: const TextStyle(color: textGrey, fontSize: 11.5),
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
    final menu = <(IconData, String, String, List<Color>, Widget)>[
      (
        Icons.groups_rounded,
        tr('Sanggar', 'Studios'),
        tr('Kelola data sanggar', 'Manage studio data'),
        GradienDashboard.jingga,
        const AdminSanggarScreen(),
      ),
      (
        Icons.music_note_rounded,
        tr('Pemusik', 'Musicians'),
        tr('Kelola data pemusik', 'Manage musician data'),
        GradienDashboard.jingga,
        const AdminPemusikScreen(),
      ),
      (
        Icons.receipt_long_rounded,
        tr('Konfirmasi Pembayaran', 'Payment Confirmation'),
        tr(
          'Cek bukti transfer dan konfirmasi pesanan paket',
          'Check transfer receipts and confirm package orders',
        ),
        GradienDashboard.emas,
        const AdminKonfirmasiPembayaranScreen(),
      ),
      (
        Icons.how_to_reg_rounded,
        tr('Verifikasi Klaim Sanggar', 'Studio Claim Verification'),
        tr(
          'Setujui akun pengelola dari Dokumen Profil Sanggar',
          'Approve manager accounts from the Studio Profile Document',
        ),
        GradienDashboard.emas,
        const AdminVerifikasiSanggarScreen(),
      ),
      (
        Icons.calendar_month_rounded,
        tr('Jadwal Sanggar', 'Studio Schedules'),
        tr(
          'Tambah, edit, dan atur jadwal kosong sanggar',
          'Add, edit and manage open studio schedules',
        ),
        GradienDashboard.terakota,
        const AdminJadwalScreen(),
      ),
      (
        Icons.assignment_rounded,
        tr('Booking Sanggar', 'Studio Bookings'),
        tr(
          'Kelola permintaan booking dan konfirmasi pelanggan',
          'Manage booking requests and customer confirmations',
        ),
        GradienDashboard.terakota,
        const AdminBookingScreen(),
      ),
      (
        Icons.theater_comedy_rounded,
        tr('Paket Tarian', 'Dance Packages'),
        tr(
          'Atur harga tetap paket 1/2/3 tarian per sanggar',
          'Set fixed prices for 1/2/3-dance packages per studio',
        ),
        GradienDashboard.sage,
        const AdminPaketScreen(),
      ),
      (
        Icons.photo_library_rounded,
        tr('Upload Gambar', 'Upload Images'),
        tr(
          'Upload logo, foto tari, dan galeri sekaligus',
          'Upload logos, dance photos and galleries at once',
        ),
        GradienDashboard.sage,
        const AdminUploadGambarScreen(),
      ),
    ];

    return KartuDashboard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, (ikon, judul, keterangan, gradien, layar))
              in menu.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 70, color: borderColor),
            InkWell(
              onTap: () => _buka(layar),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                child: Row(
                  children: [
                    IkonGradien(ikon, gradien: gradien),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            judul,
                            style: const TextStyle(
                              color: textDark,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            keterangan,
                            style: const TextStyle(
                              color: textGrey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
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

    return KartuDashboard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final booking in recentBookings) ...[
            _recentBookingItem(booking),
            const Divider(height: 1, color: borderColor),
          ],
          InkWell(
            onTap: () => _buka(const AdminBookingScreen()),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Center(
                child: Text(
                  tr('Lihat Semua Booking', 'See All Bookings'),
                  style: const TextStyle(
                    color: AppColors.orangeDeep,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.orangeTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.person_rounded,
              color: AppColors.orangeDeep,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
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
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  bookingDate != null ? _formatDate(bookingDate) : '-',
                  style: const TextStyle(color: textGrey, fontSize: 12),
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
    return KartuDashboard(
      padding: const EdgeInsets.all(28),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Icons.event_busy_rounded,
              color: AppColors.muted,
              size: 36,
            ),
            const SizedBox(height: 10),
            Text(
              tr('Belum ada booking', 'No bookings yet'),
              style: const TextStyle(
                color: textDark,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                'Data booking pelanggan akan tampil di sini.',
                'Customer booking data will appear here.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: textGrey, fontSize: 12.5),
            ),
          ],
        ),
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
        return tr('Menunggu', 'Pending');

      case 'confirmed':
      case 'accepted':
      case 'diterima':
        return tr('Dikonfirmasi', 'Confirmed');

      case 'process':
      case 'processing':
      case 'proses':
        return tr('Proses', 'In Process');

      case 'completed':
      case 'selesai':
        return tr('Selesai', 'Completed');

      case 'rejected':
      case 'ditolak':
        return tr('Ditolak', 'Rejected');

      case 'cancelled':
      case 'dibatalkan':
        return tr('Dibatalkan', 'Cancelled');

      default:
        return status.isEmpty ? tr('Menunggu', 'Pending') : status;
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
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ============================================================
  // EXPORT CARD
  // ============================================================

  Widget _buildExportCard() {
    return KartuDashboard(
      onTap: _isExporting ? null : _exportBookings,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
      child: Row(
        children: [
          const IkonGradien(
            Icons.file_download_outlined,
            gradien: GradienDashboard.sage,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Export Data Booking', 'Export Booking Data'),
                  style: const TextStyle(
                    color: textDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tr(
                    'Salin data booking dalam format CSV',
                    'Copy booking data in CSV format',
                  ),
                  style: const TextStyle(color: textGrey, fontSize: 12),
                ),
              ],
            ),
          ),
          if (_isExporting)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: orange),
            )
          else
            const Icon(Icons.arrow_forward_rounded, color: AppColors.muted),
        ],
      ),
    );
  }

  // ============================================================
  // INFORMATION
  // ============================================================

  Widget _buildInformationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.orangeTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.orangeSoft),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: AppColors.orangeDeep,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Informasi Admin', 'Admin Information'),
                  style: const TextStyle(
                    color: textDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'Tambahkan jadwal kosong sanggar terlebih dahulu agar pelanggan dapat memilih atau mengajukan pemesanan pada tanggal dan jam yang tersedia.',
                    'Add open studio schedules first so customers can choose or request bookings on the available dates and times.',
                  ),
                  style: const TextStyle(
                    color: textGrey,
                    fontSize: 12,
                    height: 1.5,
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
  // ADMIN ACCOUNT
  // ============================================================

  Widget _buildAdminAccountCard() {
    return KartuDashboard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.orangeTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_rounded,
              color: AppColors.orangeDeep,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Akun Administrator', 'Administrator Account'),
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  adminEmail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: textGrey, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Keluar', 'Sign Out'),
            onPressed: _isLoggingOut ? null : _logout,
            icon: const Icon(Icons.logout_rounded, color: AppColors.danger),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // FORMAT DATE
  // ============================================================

  String _formatDate(DateTime date) {
    final months = [
      tr('Januari', 'January'),
      tr('Februari', 'February'),
      tr('Maret', 'March'),
      tr('April', 'April'),
      tr('Mei', 'May'),
      tr('Juni', 'June'),
      tr('Juli', 'July'),
      tr('Agustus', 'August'),
      tr('September', 'September'),
      tr('Oktober', 'October'),
      tr('November', 'November'),
      tr('Desember', 'December'),
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _monthYear(DateTime date) {
    final months = [
      tr('Januari', 'January'),
      tr('Februari', 'February'),
      tr('Maret', 'March'),
      tr('April', 'April'),
      tr('Mei', 'May'),
      tr('Juni', 'June'),
      tr('Juli', 'July'),
      tr('Agustus', 'August'),
      tr('September', 'September'),
      tr('Oktober', 'October'),
      tr('November', 'November'),
      tr('Desember', 'December'),
    ];

    return '${months[date.month - 1]} ${date.year}';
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
          color: AppColors.muted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
