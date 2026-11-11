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
import 'admin_pemusik_screen.dart';
import 'kelola_komunitas_screen.dart';
import 'admin_sanggar_screen.dart';
import 'admin_paket_screen.dart';
import 'admin_konfirmasi_pembayaran_screen.dart';
import 'lembar_ekspor_laporan.dart';
import 'admin_verifikasi_sanggar_screen.dart';
import '../services/laporan_pesanan_service.dart';
import '../services/pengajuan_pemusik_service.dart';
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

  /// Pengajuan Daftar Akun Pemusik yang menunggu verifikasi.
  int _daftarPemusikMenunggu = 0;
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

  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeRefreshTimer;

  // ============================================================
  // USER
  // ============================================================

  User? get currentUser => supabase.auth.currentUser;

  String get adminEmail {
    final email = currentUser?.email;
    if (email != null && email.isNotEmpty) return email;
    return 'magangdinaskebudayaan@gmail.com';
  }

  /// Pilihan periode tren penjualan ("Mingguan" vs "Bulanan").
  PeriodeTren _periodeTren = PeriodeTren.bulanan;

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
        // 0 bila migrasi pengajuan pemusik belum dijalankan.
        PengajuanPemusikService.jumlahMenunggu(),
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
      final daftarPemusik = results[8] as int;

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
        _daftarPemusikMenunggu = daftarPemusik;
        _tren = ringkasan.tren;
        _pentasMendatang = pentas;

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
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFFD9531E),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  tr('Katalog Disbud', 'Disbud Catalog'),
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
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
    (_) => _buildTopHeader(),
    (_) => const SizedBox(height: 16),
    (_) => _buildExecutiveMetricsBar(),
    (_) => const SizedBox(height: 8),
    (_) => JudulBagianDashboard(
      tr('Ringkasan Kinerja', 'Performance Summary'),
      keterangan: tr(
        'Ketuk angka untuk melihat rinciannya',
        'Tap a figure to see its details',
      ),
    ),
    (_) => _buildPerformanceSummaryGrid(),
    (_) => const SizedBox(height: 14),
    (_) => _buildSalesTrendSection(),
    (_) => const SizedBox(height: 10),
    (_) => JudulBagianDashboard(
      tr('Perlu Diproses', 'Needs Action'),
      keterangan: tr(
        'Tindak lanjuti agar pesanan tidak tertunda',
        'Follow up so orders are not delayed',
      ),
    ),
    (_) => _buildPendingActionList(),
    (_) => JudulBagianDashboard(
      tr('Pesanan Tarian Terbaru', 'Latest Dance Orders'),
      keterangan: tr(
        'Permintaan sewa penari & jadwal sanggar terbaru',
        'The latest performer rental & studio schedule requests',
      ),
      aksi: tr('Lihat semua', 'See all'),
      onAksi: () => _buka(const AdminBookingScreen()),
    ),
    (_) => _buildRecentBookings(),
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
  // 1. TOP HEADER & PROFILE BLOCK
  // ============================================================

  Widget _buildTopHeader() {
    final sekarang = DateTime.now();
    final tanggalTeks = DateFormat('EEEE, d MMM y', lokalTanggal).format(sekarang);
    final tanggalKapital = tanggalTeks.isNotEmpty
        ? '${tanggalTeks[0].toUpperCase()}${tanggalTeks.substring(1)}'
        : tanggalTeks;
    final liveIndicatorText =
        '${tr('Panel Administrator', 'Administrator Panel')} · $tanggalKapital';

    final exportButton = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33D9531E),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: FilledButton.icon(
        onPressed: _isExporting ? null : _eksporLaporan,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFD9531E),
          foregroundColor: Colors.white,
          disabledBackgroundColor:
              const Color(0xFFD9531E).withValues(alpha: 0.6),
          disabledForegroundColor: Colors.white,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
        icon: _isExporting
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.file_download_outlined, size: 18),
        label: Text(
          _isExporting
              ? tr('Menyiapkan laporan…', 'Preparing report…')
              : tr('Export Laporan (CSV)', 'Export Report (CSV)'),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final isWide = box.maxWidth >= 768;

        final titleAndProfileBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Dinas Kebudayaan DKI Jakarta',
                'DKI Jakarta Culture Office',
              ).toUpperCase(),
              style: const TextStyle(
                color: Color(0xFF8A9099),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Portal Administrator', 'Administrator Portal'),
              style: const TextStyle(
                color: Color(0xFF1E2022),
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            // Profile Row
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFBF4EE),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFF1D8C9),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 20,
                        color: Color(0xFFD9531E),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      adminEmail,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2D3139),
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.grey.shade200,
                      width: 1,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x06000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x6610B981),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        liveIndicatorText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4B5563),
                          letterSpacing: 0.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: titleAndProfileBlock),
              const SizedBox(width: 20),
              exportButton,
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            titleAndProfileBlock,
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: exportButton,
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // 2. EXECUTIVE METRICS PILLS (BARIS KONSOLIDASI)
  // ============================================================

  Widget _buildExecutiveMetricsBar() {
    final items = [
      (
        '$jumlahSanggar',
        tr('SANGGAR', 'STUDIOS'),
        () => _buka(const AdminSanggarScreen()),
      ),
      (
        '$jumlahPemusik',
        tr('PEMUSIK', 'MUSICIANS'),
        () => _buka(const AdminPemusikScreen()),
      ),
      (
        '$jumlahKomunitas',
        tr('KOMUNITAS', 'COMMUNITIES'),
        () => _buka(const KelolaKomunitasScreen()),
      ),
      (
        '$jumlahBooking',
        tr('BOOKING', 'BOOKINGS'),
        () => _buka(const AdminBookingScreen()),
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0616130F),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x0316130F),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          final isCompact = box.maxWidth < 600;
          return IntrinsicHeight(
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    VerticalDivider(
                      width: isCompact ? 16 : 28,
                      thickness: 1,
                      indent: 4,
                      endIndent: 4,
                      color: Colors.grey.shade200,
                    ),
                  Expanded(
                    child: InkWell(
                      onTap: items[i].$3,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 2,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.center,
                          child: isCompact
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Text(
                                      items[i].$1,
                                      style: const TextStyle(
                                        color: Color(0xFF1E2022),
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.4,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      items[i].$2,
                                      style: TextStyle(
                                        color: Colors.grey.shade500,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ],
                                )
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(
                                      items[i].$1,
                                      style: const TextStyle(
                                        color: Color(0xFF1E2022),
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.4,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      items[i].$2,
                                      style: TextStyle(
                                        color: Colors.grey.shade500,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // 3. PERFORMANCE SUMMARY CARDS
  // ============================================================

  Widget _buildPerformanceSummaryGrid() {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final int crossAxisCount = w >= 960 ? 4 : (w >= 540 ? 2 : 1);

        final cards = [
          _buildPerformanceCard(
            icon: Icons.account_balance_wallet_outlined,
            color: const Color(0xFFD9531E),
            title: tr('Total Pendapatan', 'Total Revenue'),
            metric: IndonesianCurrencyFormatter.format(_totalPendapatan),
            subtext: tr('Pembayaran terkonfirmasi', 'Confirmed payments'),
            onTap: () => _bukaKonfirmasi('dibayar'),
          ),
          ListenableBuilder(
            listenable: _pesananHariIni,
            builder: (context, _) => _buildPerformanceCard(
              icon: Icons.receipt_long_outlined,
              color: const Color(0xFF2563EB),
              title: tr('Pesanan Masuk', 'Orders Received'),
              metric: _pesananHariIni.jumlah?.toString() ?? '–',
              subtext: tr('Semua vendor', 'All vendors'),
              badge: LencanaLive(aktif: _pesananHariIni.tersambung),
              onTap: () => _bukaKonfirmasi('menunggu_konfirmasi'),
            ),
          ),
          _buildPerformanceCard(
            icon: Icons.theater_comedy_outlined,
            color: const Color(0xFF7C3AED),
            title: tr('Pentas Selesai', 'Completed Shows'),
            metric: '$_pesananSelesai',
            subtext: tr(
              'dari $jumlahPesanan pesanan',
              'of $jumlahPesanan orders',
            ),
            onTap: () => _bukaKonfirmasi('selesai'),
          ),
          _buildPerformanceCard(
            icon: Icons.groups_outlined,
            color: const Color(0xFF0891B2),
            title: tr('Total Pelanggan', 'Total Customers'),
            metric: '$_jumlahPelanggan',
            subtext: tr(
              '$_pelangganBaruBulanIni baru bulan ini',
              '$_pelangganBaruBulanIni new this month',
            ),
            onTap: _tampilkanRingkasanPelanggan,
          ),
        ];

        if (crossAxisCount == 4) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 14),
                Expanded(child: cards[i]),
              ],
            ],
          );
        } else if (crossAxisCount == 2) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 14),
                  Expanded(child: cards[1]),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: 14),
                  Expanded(child: cards[3]),
                ],
              ),
            ],
          );
        } else {
          return Column(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                cards[i],
              ],
            ],
          );
        }
      },
    );
  }

  Widget _buildPerformanceCard({
    required IconData icon,
    required Color color,
    required String title,
    required String metric,
    required String subtext,
    required VoidCallback onTap,
    Widget? badge,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x02000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, size: 20, color: color),
                    ),
                    ?badge,
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 32,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        metric,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: Color(0xFF1E2022),
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        subtext,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF8A9099),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: Color(0xFF9CA3AF),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 4. SALES TREND & TOGGLE CONTROL
  // ============================================================

  Widget _buildSalesTrendSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final isNarrow = box.maxWidth < 620;

            final titleBlock = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Tren Penjualan', 'Sales Trend'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: Color(0xFF1E2022),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'Pendapatan & pesanan dari semua sanggar dan pemusik',
                    'Revenue & orders from all studios and musicians',
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            );

            final toggleControl = Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F3F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in PeriodeTren.values)
                    Semantics(
                      button: true,
                      selected: _periodeTren == p,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (_periodeTren != p) {
                            setState(() => _periodeTren = p);
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _periodeTren == p
                                ? Colors.white
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: _periodeTren == p
                                ? const [
                                    BoxShadow(
                                      color: Color(0x14000000),
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Text(
                            p.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: _periodeTren == p
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _periodeTren == p
                                  ? const Color(0xFF1E2022)
                                  : const Color(0xFF6B7280),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );

            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleBlock,
                  const SizedBox(height: 12),
                  toggleControl,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: titleBlock),
                const SizedBox(width: 16),
                toggleControl,
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200, width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: GrafikTren(
            transaksi: _tren,
            polos: true,
            periode: _periodeTren,
            onPeriodeChanged: (p) => setState(() => _periodeTren = p),
            tampilkanPilihanPeriode: false,
            keteranganPendapatan: tr(
              'Pembayaran terkonfirmasi',
              'Confirmed payments',
            ),
            keteranganPesanan: tr('Semua checkout', 'All checkouts'),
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
        BarisEksekutif(
          ikon: Icons.queue_music_outlined,
          sorot: _daftarPemusikMenunggu > 0,
          judul: tr(
            'Verifikasi Daftar Akun Pemusik',
            'Musician Account Registration Verification',
          ),
          keterangan: _daftarPemusikMenunggu > 0
              ? tr(
                  'Periksa Dokumen Profil / Portofolio, lalu setujui atau tolak',
                  'Check the Profile / Portfolio Document, then approve or reject',
                )
              : tr(
                  'Tidak ada pendaftaran akun pemusik yang menunggu',
                  'No musician account registrations pending',
                ),
          ujung: JumlahAntre(_daftarPemusikMenunggu),
          onTap: () => _buka(
            const AdminVerifikasiSanggarScreen(jenis: JenisPengajuan.pemusik),
          ),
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
        Icons.queue_music_outlined,
        tr(
          'Verifikasi Daftar Akun Pemusik',
          'Musician Account Registration Verification',
        ),
        tr(
          'Setujui akun pemusik dari Dokumen Profil / Portofolio',
          'Approve musician accounts from the Profile / Portfolio Document',
        ),
        const AdminVerifikasiSanggarScreen(jenis: JenisPengajuan.pemusik),
      ),
      (
        Icons.assignment_outlined,
        tr('Kelola Pesanan Tarian',
            'Manage Dance Orders'),
        tr(
          'Daftar pemesanan jasa sewa penari dan pertunjukan tarian',
          'Dance performer rental and performance bookings',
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
                tr('Belum ada pesanan tarian', 'No dance orders yet'),
                style: const TextStyle(
                  color: textDark,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr(
                  'Data pesanan tarian & jasa seni akan tampil di sini.',
                  'Customer dance order data will appear here.',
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
