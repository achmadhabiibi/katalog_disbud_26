import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/status_pesanan.dart';
import '../services/pesanan_sanggar_service.dart' show labelRelatifHari;
import '../theme/app_theme.dart';
import '../utils/harga.dart';
import '../utils/tren_dashboard.dart';
import '../widgets/bagian_lazy.dart';
import '../widgets/dashboard_eksekutif.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/kartu_pesanan_hari_ini.dart';

import 'admin_booking_screen.dart';
import 'admin_jadwal_screen.dart';
import 'admin_pemusik_screen.dart';
import 'kelola_komunitas_screen.dart';
import 'admin_sanggar_screen.dart';
import 'admin_paket_screen.dart';
import 'admin_konfirmasi_pembayaran_screen.dart';
import 'lembar_ekspor_laporan.dart';
import 'admin_verifikasi_sanggar_screen.dart';
import '../services/laporan_pesanan_service.dart';
import '../services/pengajuan_sanggar_service.dart';
import 'admin_upload_gambar_screen.dart';
import '../auth/login_screen.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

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
  int jumlahKomunitas = 0;
  int jumlahBooking = 0;
  int jumlahPesanan = 0;

  // Ringkasan pesanan checkout (pesanan_group), lihat _ringkasPesanan.
  double _totalPendapatan = 0;
  int _pesananSelesai = 0;
  int _jumlahPelanggan = 0;
  int _pelangganBaruBulanIni = 0;
  int _pelangganBerulang = 0;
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
  /// Kartu "Pesanan Masuk Hari Ini" (query + channel realtime sendiri):
  /// dibuat saat selnya pertama dibangun, yaitu setelah data pertama
  /// tampil (sesudah transisi masuk), bukan di initState.
  PesananHariIni? _pesananHariIniData;
  PesananHariIni get _pesananHariIni =>
      _pesananHariIniData ??= PesananHariIni();

  bool isLoading = true;
  bool _isLoggingOut = false;
  bool _isExporting = false;

  /// Tombol segarkan sedang berjalan (ikon berputar di app bar).
  bool _menyegarkan = false;

  /// Waktu data terakhir berhasil dimuat (ditampilkan di kepala).
  DateTime? _diperbaruiPada;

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
    // Query berjalan sejak awal; hasilnya diterapkan setelah transisi
    // masuk tuntas (lihat _tungguTransisiMasuk di _muatDashboard).
    loadDashboard();
    // Langganan realtime (websocket + join channel) dibuka setelah
    // transisi masuk tuntas, bukan di tengah animasi dari layar login.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await tungguTransisiMasuk(context);
      if (mounted) _subscribeToRealtimeChanges();
    });
  }

  @override
  void dispose() {
    _realtimeRefreshTimer?.cancel();
    if (_realtimeChannel != null) {
      supabase.removeChannel(_realtimeChannel!);
    }
    _pesananHariIniData?.dispose();
    super.dispose();
  }

  // ============================================================
  // LOAD DASHBOARD
  // ============================================================

  Completer<void>? _muatBerjalan;
  bool _perluMuatLagi = false;

  /// [diam]: muat ulang di latar (realtime / tarik-segarkan / kembali
  /// dari layar kelola) tanpa mengganti seluruh dashboard dengan spinner.
  /// Permintaan saat pemuatan masih berjalan digabung jadi satu muat
  /// ulang berikutnya (tidak ada dua pemuatan yang saling balap). Future
  /// yang dikembalikan selesai setelah antrean itu habis, jadi tombol
  /// segarkan & tarik-segarkan berhenti berputar tepat saat data baru.
  Future<void> loadDashboard({bool diam = false}) {
    final berjalan = _muatBerjalan;
    if (berjalan != null) {
      _perluMuatLagi = true;
      return berjalan.future;
    }
    final selesai = _muatBerjalan = Completer<void>();
    () async {
      try {
        await _muatDashboard(diam: diam);
        while (_perluMuatLagi && mounted) {
          _perluMuatLagi = false;
          await _muatDashboard(diam: true);
        }
      } finally {
        _muatBerjalan = null;
        selesai.complete();
      }
    }();
    return selesai.future;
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
    int pelangganBaru,
    int pelangganBerulang,
    int menungguVerifikasi,
    List<TransaksiTren> tren,
  })
  _ringkasPesanan(
    List<Map<String, dynamic>> pesanan, {
    required DateTime awalTren,
    required DateTime awalBulan,
  }) {
    var pendapatan = 0.0;
    var selesai = 0;
    var menunggu = 0;
    // user_id -> (jumlah pesanan, pesanan pertama).
    final pelanggan = <String, (int, DateTime?)>{};
    final tren = <TransaksiTren>[];

    for (final p in pesanan) {
      final tahap = StatusPesanan.fromGroup(p);
      final nilai = tahap == StatusPesanan.menungguKonfirmasi
          ? 0.0
          : _angka(p['total_harga']);
      pendapatan += nilai;
      if (tahap == StatusPesanan.selesai) selesai++;
      // Sama dengan isi tab Menunggu di Konfirmasi Pembayaran.
      if (AdminKonfirmasiPembayaranScreen.statusMenunggu.contains(
        p['status'],
      )) {
        menunggu++;
      }

      final dibuat = DateTime.tryParse(
        p['created_at']?.toString() ?? '',
      )?.toLocal();
      if (dibuat != null && !dibuat.isBefore(awalTren)) {
        tren.add((waktu: dibuat, pendapatan: nilai));
      }

      if (p['user_id'] case final id?) {
        final (jumlah, pertama) = pelanggan[id.toString()] ?? (0, null);
        pelanggan[id.toString()] = (
          jumlah + 1,
          pertama == null || (dibuat != null && dibuat.isBefore(pertama))
              ? dibuat
              : pertama,
        );
      }
    }

    return (
      jumlah: pesanan.length,
      pendapatan: pendapatan,
      selesai: selesai,
      pelanggan: pelanggan.length,
      pelangganBaru: pelanggan.values
          .where((p) => p.$2 != null && !p.$2!.isBefore(awalBulan))
          .length,
      pelangganBerulang: pelanggan.values.where((p) => p.$1 > 1).length,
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
        // Komunitas musik terdaftar (tabel komunitas_pemusik).
        supabase.from('komunitas_pemusik').count(),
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
        awalBulan: DateTime(now.year, now.month),
      );
      final pentas = results[5] as List<Map<String, dynamic>>;
      final klaim = results[6] as int;
      final totalKomunitas = results[7] as int;

      final bookingPerBulan = <int, List<Map<String, dynamic>>>{};
      var i = 8;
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
        jumlahKomunitas = totalKomunitas;
        jumlahBooking = totalBooking;
        jumlahPesanan = ringkasan.jumlah;

        _totalPendapatan = ringkasan.pendapatan;
        _pesananSelesai = ringkasan.selesai;
        _jumlahPelanggan = ringkasan.pelanggan;
        _pelangganBaruBulanIni = ringkasan.pelangganBaru;
        _pelangganBerulang = ringkasan.pelangganBerulang;
        _menungguVerifikasi = ringkasan.menungguVerifikasi;
        _klaimMenunggu = klaim;
        _tren = ringkasan.tren;
        _pentasMendatang = pentas;

        _bookingPerBulan = bookingPerBulan;
        _bookingPerHari = bookingPerHari;

        bookings = terbaru;

        isLoading = false;
        _diperbaruiPada = DateTime.now();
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
            'Gagal memuat data dashboard: ${pesanGalatUmum(e)}',
            'Failed to load dashboard data: ${pesanGalatUmum(e)}',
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

  /// Tarik-segarkan: indikator RefreshIndicator sudah cukup.
  Future<void> _refreshDashboard() => loadDashboard(diam: true);

  /// Tombol segarkan di app bar: ikon berputar sampai data baru tampil,
  /// lalu konfirmasi singkat.
  Future<void> _segarkanManual() async {
    if (_menyegarkan || isLoading) return;
    setState(() => _menyegarkan = true);
    final sebelum = _diperbaruiPada;
    await loadDashboard(diam: true);
    if (!mounted) return;
    setState(() => _menyegarkan = false);
    // Gagal memuat sudah ditangani _muatDashboard (snackbar merah).
    if (_diperbaruiPada != sebelum) {
      _showSnackBar(tr('Dashboard diperbarui.', 'Dashboard updated.'));
    }
  }

  // ============================================================
  // EXPORT LAPORAN (CSV)
  // ============================================================

  /// Muat semua transaksi (pesanan checkout + booking sanggar), lalu
  /// buka lembar export (simpan berkas / bagikan).
  Future<void> _eksporLaporan() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    LaporanPesanan? laporan;
    try {
      laporan = await LaporanPesananService.muat();
    } catch (e) {
      debugPrint('EXPORT ERROR: $e');
      _showSnackBar(
        tr(
          'Gagal menyiapkan laporan: ${pesanGalatUmum(e)}',
          'Failed to prepare the report: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }

    if (!mounted || laporan == null) return;
    if (laporan.kosong) {
      _showSnackBar(
        tr(
          'Belum ada transaksi untuk diexport.',
          'There are no transactions to export yet.',
        ),
        error: true,
      );
      return;
    }
    await tampilkanLembarEkspor(context, laporan);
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
            borderRadius: BorderRadius.circular(16),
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
                backgroundColor: AppColors.danger,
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
            ? const KerangkaDashboard()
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
      scrolledUnderElevation: 0,
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 20,
      toolbarHeight: 64,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr(
              'Dinas Kebudayaan DKI Jakarta',
              'DKI Jakarta Culture Office',
            ).toUpperCase(),
            style: const TextStyle(
              color: AppColors.orangeDeep,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            tr('Portal Administrator', 'Administrator Portal'),
            style: const TextStyle(
              color: textDark,
              fontWeight: FontWeight.w700,
              fontSize: 19,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
      actions: [
        _TombolAppBar(
          tooltip: tr('Segarkan Data', 'Refresh Data'),
          ikon: Icons.refresh_rounded,
          memuat: _menyegarkan,
          onPressed: isLoading ? null : _segarkanManual,
        ),
        const SizedBox(width: 8),
        _TombolAppBar(
          tooltip: tr('Keluar', 'Sign Out'),
          ikon: Icons.logout_rounded,
          memuat: _isLoggingOut,
          onPressed: _logout,
        ),
        const SizedBox(width: 16),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: borderColor),
      ),
    );
  }

  // ============================================================
  // SUSUNAN DASHBOARD
  // ============================================================

  List<WidgetBuilder> _bagianDashboard() => [
    (_) => const SizedBox(height: 12),
    (_) => _buildKepala(),
    (_) => JudulBagianDashboard(
      tr('Ringkasan Kinerja', 'Performance Summary'),
      keterangan: tr(
        'Ketuk angka untuk melihat rinciannya',
        'Tap a figure to see its details',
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
      tr('Booking Terbaru', 'Latest Bookings'),
      keterangan: tr(
        'Permintaan sewa jadwal sanggar terbaru',
        'The latest studio schedule requests',
      ),
      aksi: tr('Lihat semua', 'See all'),
      onAksi: () => _buka(const AdminBookingScreen()),
    ),
    (_) => _buildRecentBookings(),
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
    (_) => Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Center(
        child: Text(
          tr(
            'Katalog Disbud · Dinas Kebudayaan DKI Jakarta',
            'Katalog Disbud · DKI Jakarta Culture Office',
          ),
          style: const TextStyle(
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
  // KEPALA
  // ============================================================

  Widget _buildKepala() {
    final diperbarui = _diperbaruiPada;
    final hariIni = DateFormat(
      'EEEE, d MMM y',
      lokalTanggal,
    ).format(DateTime.now());

    return KepalaEksekutif(
      label: '${tr('Panel Administrator', 'Administrator Panel')} · $hariIni',
      judul: tr('Ringkasan Eksekutif', 'Executive Overview'),
      subjudul: adminEmail,
      status: diperbarui == null
          ? null
          : StatusKepala(
              teks: tr(
                'Diperbarui ${DateFormat.Hm().format(diperbarui)}',
                'Updated ${DateFormat.Hm().format(diperbarui)}',
              ),
            ),
      fakta: [
        ('$jumlahSanggar', tr('Sanggar', 'Studios')),
        ('$jumlahPemusik', tr('Pemusik', 'Musicians')),
        ('$jumlahKomunitas', tr('Komunitas', 'Communities')),
        ('$jumlahBooking', tr('Booking', 'Bookings')),
      ],
      aksi: TombolKepala(
        ikon: Icons.file_download_outlined,
        label: tr('Export Laporan (CSV)', 'Export Report (CSV)'),
        labelMemuat: tr('Menyiapkan laporan…', 'Preparing report…'),
        memuat: _isExporting,
        onPressed: _eksporLaporan,
      ),
    );
  }

  // ============================================================
  // KPI
  // ============================================================

  Widget _buildKpiGrid() {
    return PanelMetrik(
      metrik: [
        SelMetrik(
          MetrikEksekutif(
            ikon: Icons.account_balance_wallet_outlined,
            label: tr('Total Pendapatan', 'Total Revenue'),
            nilai: IndonesianCurrencyFormatter.format(_totalPendapatan),
            keterangan: tr('Pembayaran terkonfirmasi', 'Confirmed payments'),
            onTap: () => _bukaKonfirmasi('dibayar'),
          ),
        ),
        // Hanya sel ini yang dibangun ulang saat pesanan baru masuk.
        ListenableBuilder(
          listenable: _pesananHariIni,
          builder: (context, _) => SelMetrik(
            MetrikEksekutif(
              ikon: Icons.receipt_long_outlined,
              label: tr('Pesanan Masuk Hari Ini', 'Orders Received Today'),
              nilai: _pesananHariIni.jumlah?.toString() ?? '–',
              keterangan: tr('Semua vendor', 'All vendors'),
              lencana: LencanaLive(aktif: _pesananHariIni.tersambung),
              onTap: () => _bukaKonfirmasi('menunggu_konfirmasi'),
            ),
          ),
        ),
        SelMetrik(
          MetrikEksekutif(
            ikon: Icons.theater_comedy_outlined,
            label: tr('Pentas Selesai', 'Performances Completed'),
            nilai: '$_pesananSelesai',
            keterangan: tr(
              'dari $jumlahPesanan pesanan',
              'of $jumlahPesanan orders',
            ),
            onTap: () => _bukaKonfirmasi('selesai'),
          ),
        ),
        SelMetrik(
          MetrikEksekutif(
            ikon: Icons.groups_outlined,
            label: tr('Total Pelanggan', 'Total Customers'),
            nilai: '$_jumlahPelanggan',
            keterangan: tr(
              '$_pelangganBaruBulanIni baru bulan ini',
              '$_pelangganBaruBulanIni new this month',
            ),
            onTap: _tampilkanRingkasanPelanggan,
          ),
        ),
      ],
    );
  }

  /// Rincian kartu "Total Pelanggan" (belum ada layar daftar pelanggan).
  void _tampilkanRingkasanPelanggan() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.greyLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                tr('Ringkasan Pelanggan', 'Customer Summary'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr(
                  'Dihitung dari akun yang pernah checkout pesanan.',
                  'Counted from accounts that have checked out an order.',
                ),
                style: const TextStyle(fontSize: 13, color: textGrey),
              ),
              const SizedBox(height: 14),
              for (final (i, (label, nilai)) in [
                (tr('Total pelanggan', 'Total customers'), _jumlahPelanggan),
                (
                  tr('Pelanggan baru bulan ini', 'New customers this month'),
                  _pelangganBaruBulanIni,
                ),
                (
                  tr(
                    'Pelanggan berulang (≥ 2 pesanan)',
                    'Repeat customers (≥ 2 orders)',
                  ),
                  _pelangganBerulang,
                ),
              ].indexed) ...[
                if (i > 0) const Divider(height: 1, color: borderColor),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: textGrey,
                          ),
                        ),
                      ),
                      Text(
                        '$nilai',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: TombolKepala(
                  ikon: Icons.file_download_outlined,
                  label: tr('Export Laporan (CSV)', 'Export Report (CSV)'),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _eksporLaporan();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // GRAFIK TREN
  // ============================================================

  Widget _buildRevenueChart() {
    return GrafikTren(
      transaksi: _tren,
      polos: true,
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

    return PanelBaris(
      baris: [
        BarisEksekutif(
          ikon: Icons.fact_check_outlined,
          sorot: _menungguVerifikasi > 0,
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
          ujung: JumlahAntre(_menungguVerifikasi),
          onTap: () => _bukaKonfirmasi('menunggu_konfirmasi'),
        ),
        BarisEksekutif(
          ikon: Icons.event_available_outlined,
          sorot: terdekat != null,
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
          ujung: JumlahAntre(_pentasMendatang.length),
          onTap: () => _bukaKonfirmasi('dibayar'),
        ),
        BarisEksekutif(
          ikon: Icons.how_to_reg_outlined,
          sorot: _klaimMenunggu > 0,
          judul: tr(
            'Verifikasi Daftar Akun Sanggar',
            'Studio Account Registration Verification',
          ),
          keterangan: _klaimMenunggu > 0
              ? tr(
                  'Periksa Dokumen Profil Sanggar, lalu setujui atau tolak',
                  'Check the Studio Profile Document, then approve or reject',
                )
              : tr(
                  'Tidak ada pendaftaran akun sanggar yang menunggu',
                  'No studio account registrations pending',
                ),
          ujung: JumlahAntre(_klaimMenunggu),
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
        : relatif == tr('Hari ini', 'Today') ||
              relatif == tr('Besok', 'Tomorrow')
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

    return PermukaanEksekutif(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: tr('Bulan sebelumnya', 'Previous month'),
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
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        letterSpacing: -0.2,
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
                tooltip: tr('Bulan berikutnya', 'Next month'),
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
          const SizedBox(height: 10),
          const Divider(height: 1, color: borderColor),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _formatDate(selectedCalendarDate),
                    style: const TextStyle(
                      color: textDark,
                      fontSize: 13,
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
                    color: AppColors.orangeDeep,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (selectedBookings.isNotEmpty)
            ...selectedBookings
                .take(3)
                .map((booking) => _calendarBookingItem(booking))
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tr(
                    'Tidak ada booking pada tanggal ini.',
                    'No bookings on this date.',
                  ),
                  style: const TextStyle(color: textGrey, fontSize: 12),
                ),
              ),
            ),
          // Catatan untuk admin (dulu kartu informasi tersendiri).
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(
                      'Tambahkan jadwal kosong sanggar terlebih dahulu agar pelanggan dapat memilih atau mengajukan pemesanan pada tanggal dan jam yang tersedia.',
                      'Add open studio schedules first so customers can choose or request bookings on the available dates and times.',
                    ),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                      height: 1.45,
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 28,
            decoration: BoxDecoration(
              color: _warnaStatus(booking),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              booking['nama_pemesan']?.toString() ?? '-',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: textDark,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            jam,
            style: const TextStyle(
              color: textGrey,
              fontSize: 12,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // MANAGEMENT MENU
  // ============================================================

  Widget _buildManagementMenu() {
    final menu = <(IconData, String, String, Widget)>[
      (
        Icons.storefront_outlined,
        tr('Sanggar', 'Studios'),
        tr('Kelola data sanggar', 'Manage studio data'),
        const AdminSanggarScreen(),
      ),
      (
        Icons.music_note_outlined,
        tr('Pemusik', 'Musicians'),
        tr('Kelola data pemusik', 'Manage musician data'),
        const AdminPemusikScreen(),
      ),
      (
        Icons.groups_2_outlined,
        tr('Kelola Komunitas', 'Manage Communities'),
        tr(
          'Tambah, ubah, dan hapus komunitas musik',
          'Add, edit and delete music communities',
        ),
        const KelolaKomunitasScreen(),
      ),
      (
        Icons.receipt_long_outlined,
        tr('Konfirmasi Pembayaran', 'Payment Confirmation'),
        tr(
          'Pantau pesanan paket dan bukti transfer pelanggan',
          'Monitor package orders and customer transfer receipts',
        ),
        const AdminKonfirmasiPembayaranScreen(),
      ),
      (
        Icons.how_to_reg_outlined,
        tr(
          'Verifikasi Daftar Akun Sanggar',
          'Studio Account Registration Verification',
        ),
        tr(
          'Setujui akun pengelola dari Dokumen Profil Sanggar',
          'Approve manager accounts from the Studio Profile Document',
        ),
        const AdminVerifikasiSanggarScreen(),
      ),
      (
        Icons.calendar_month_outlined,
        tr('Jadwal Sanggar', 'Studio Schedules'),
        tr(
          'Tambah, edit, dan atur jadwal kosong sanggar',
          'Add, edit and manage open studio schedules',
        ),
        const AdminJadwalScreen(),
      ),
      (
        Icons.assignment_outlined,
        tr('Booking Sanggar', 'Studio Bookings'),
        tr(
          'Kelola permintaan booking dan konfirmasi pelanggan',
          'Manage booking requests and customer confirmations',
        ),
        const AdminBookingScreen(),
      ),
      (
        Icons.theater_comedy_outlined,
        tr('Paket Tarian', 'Dance Packages'),
        tr(
          'Atur harga tetap paket 1/2/3 tarian per sanggar',
          'Set fixed prices for 1/2/3-dance packages per studio',
        ),
        const AdminPaketScreen(),
      ),
      (
        Icons.photo_library_outlined,
        tr('Upload Gambar', 'Upload Images'),
        tr(
          'Upload logo, foto tari, dan galeri sekaligus',
          'Upload logos, dance photos and galleries at once',
        ),
        const AdminUploadGambarScreen(),
      ),
    ];

    List<Widget> baris(Iterable<(IconData, String, String, Widget)> isi) => [
      for (final (ikon, judul, keterangan, layar) in isi)
        BarisEksekutif(
          ikon: ikon,
          judul: judul,
          keterangan: keterangan,
          onTap: () => _buka(layar),
        ),
    ];

    // Dua kolom di layar lebar, satu daftar di ponsel.
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 720) return PanelBaris(baris: baris(menu));
        final tengah = (menu.length / 2).ceil();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: PanelBaris(baris: baris(menu.take(tengah)))),
            const SizedBox(width: 16),
            Expanded(child: PanelBaris(baris: baris(menu.skip(tengah)))),
          ],
        );
      },
    );
  }

  // ============================================================
  // RECENT BOOKINGS
  // ============================================================

  Widget _buildRecentBookings() {
    if (bookings.isEmpty) {
      return PermukaanEksekutif(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: Center(
          child: Column(
            children: [
              const Icon(
                Icons.event_busy_outlined,
                color: AppColors.muted,
                size: 30,
              ),
              const SizedBox(height: 10),
              Text(
                tr('Belum ada booking', 'No bookings yet'),
                style: const TextStyle(
                  color: textDark,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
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

    return PanelBaris(
      baris: [
        for (final booking in bookings.take(4))
          BarisEksekutif(
            ikon: Icons.person_outline_rounded,
            judul: booking['nama_pemesan']?.toString() ?? '-',
            keterangan: switch (_bookingDate(booking)) {
              final tanggal? => _formatDate(tanggal),
              null => '-',
            },
            ujung: LabelStatus(
              label: _displayStatus(booking),
              warna: _warnaStatus(booking),
            ),
            onTap: () => _buka(const AdminBookingScreen()),
          ),
      ],
    );
  }

  // ============================================================
  // STATUS
  // ============================================================

  String _statusMentah(Map<String, dynamic> booking) {
    final status = booking['status']?.toString() ?? '';
    return (status.isEmpty ? booking['admin_status']?.toString() ?? '' : status)
        .toLowerCase();
  }

  String _displayStatus(Map<String, dynamic> booking) =>
      LaporanPesananService.labelStatus(_statusMentah(booking));

  /// Warna penanda status booking (selalu berdampingan dengan label).
  Color _warnaStatus(Map<String, dynamic> booking) =>
      switch (_statusMentah(booking)) {
        'confirmed' ||
        'accepted' ||
        'diterima' ||
        'dikonfirmasi' ||
        'process' ||
        'processing' ||
        'proses' => const Color(0xFF15803D),
        'completed' || 'selesai' => AppColors.blue,
        'rejected' || 'ditolak' => AppColors.danger,
        'cancelled' || 'dibatalkan' => AppColors.muted,
        _ => AppColors.orange,
      };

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

// ============================================================
// TOMBOL APP BAR
// ============================================================

/// Tombol ikon putih bergaris rambut; menampilkan putaran saat [memuat].
class _TombolAppBar extends StatelessWidget {
  const _TombolAppBar({
    required this.tooltip,
    required this.ikon,
    required this.onPressed,
    this.memuat = false,
  });

  final String tooltip;
  final IconData ikon;
  final VoidCallback? onPressed;
  final bool memuat;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: memuat ? null : onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.ink,
        disabledBackgroundColor: Colors.white,
        fixedSize: const Size.square(40),
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: memuat
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.orange,
              ),
            )
          : Icon(ikon, size: 20),
    );
  }
}
