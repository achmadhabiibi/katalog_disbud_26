import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/admin_upload_gambar_sanggar_screen.dart';
import '../admin/edit_sanggar_screen.dart';
import '../admin/kelola_karya_screen.dart';
import '../admin/kelola_paket_sanggar_screen.dart';
import '../admin/kelola_prestasi_screen.dart';
import '../auth/login_screen.dart';
import '../chat/chat_inbox_screen.dart';
import '../models/catatan_pesanan.dart';
import '../models/status_pesanan.dart';
import '../screens/detail_sanggar_screen.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/pesanan_sanggar_service.dart';
import '../services/whatsapp_helper.dart';
import '../utils/harga.dart';
import '../utils/tren_dashboard.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/rute_ringan.dart';
import '../widgets/kartu_pesanan_hari_ini.dart';
import '../widgets/tombol_gradien.dart';
import 'kelola_kursus_screen.dart';
import 'kursus_dashboard.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// DASHBOARD PENGELOLA SANGGAR
// ============================================================
//
// Untuk akun mitra sanggar (user_roles.role = 'sanggar'), mis.
// ayodyapala@admin.com -> Ayodya Pala. Sanggar yang dikelola
// selalu diambil dari server (RPC sanggar_kelolaan_saya), bukan
// dari input aplikasi, dan kebijakan RLS membatasi semua
// perubahan ke sanggar itu. Akun pelanggan biasa yang membuka
// layar ini hanya melihat pesan "Akses ditolak".
//
// Pesanan tersinkron real-time (PesananSanggarService): pesanan
// baru dan bukti transfer langsung muncul tanpa memuat ulang.
// ============================================================

class _Ui {
  // Warm terracotta (#D9531E) & dark charcoal matching Katalog Disbud's design language
  static const orange = Color(0xFFD9531E);
  static const orangeDeep = Color(0xFFB94B0A);
  static const orangeTint = Color(0xFFFFF2EB);
  static const terracotta = Color(0xFFD9531E);
  static const charcoal = Color(0xFF1F2937);
  static const charcoalSoft = Color(0xFF4B5563);
  static const ink = Color(0xFF1F2937);
  static const inkSoft = Color(0xFF4B5563);
  static const muted = Color(0xFF6B7280);
  static const canvas = Color(0xFFFBF9F5);
  static const surface = Colors.white;
  static const line = Color(0xFFEEEEEE); // 1px hairline border Colors.grey.shade200
  static const greyHairline = Color(0xFFEEEEEE);
  static const danger = Color(0xFFB3261E);
  static const dangerTint = Color(0xFFFCEEEE);

  static const shadow = [
    BoxShadow(color: Color(0x061F2937), blurRadius: 16, offset: Offset(0, 4)),
  ];
}

String _rupiah(num value) {
  return NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  ).format(value);
}

/// Warna (teks, latar) tiap keputusan: tiga gradasi jingga, merah
/// tua hanya untuk pesanan yang ditolak.
(Color, Color) _warnaKeputusan(KeputusanSanggar k) => switch (k) {
  KeputusanSanggar.menunggu => (
    StatusPesanan.menungguKonfirmasi.color,
    StatusPesanan.menungguKonfirmasi.tint,
  ),
  KeputusanSanggar.disetujui => (
    StatusPesanan.disetujui.color,
    StatusPesanan.disetujui.tint,
  ),
  KeputusanSanggar.selesai => (
    StatusPesanan.selesai.color,
    StatusPesanan.selesai.tint,
  ),
  KeputusanSanggar.ditolak => (_Ui.danger, _Ui.dangerTint),
};

String _waktuLengkap(DateTime waktu) =>
    DateFormat('EEE, d MMM y · HH:mm', lokalTanggal).format(waktu);

String _ringkas(Map<String, dynamic> item) {
  final tarian = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
      .map((t) => t['nama_tarian']?.toString() ?? '')
      .where((nama) => nama.isNotEmpty)
      .toList();
  final paket = tr(
    'Paket ${item['jumlah_tarian'] ?? tarian.length} Tarian',
    '${item['jumlah_tarian'] ?? tarian.length}-Dance Package',
  );
  return tarian.isEmpty ? paket : '$paket · ${tarian.join(', ')}';
}

bool _mendatang(Map<String, dynamic> item) =>
    item.hariAcara != null &&
    !item.sudahLewat &&
    (item.keputusan == KeputusanSanggar.menunggu ||
        item.keputusan == KeputusanSanggar.disetujui);

Future<void> _keluar(BuildContext context) async {
  final ya = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(tr('Keluar dari dashboard?', 'Sign out of the dashboard?')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          style: TextButton.styleFrom(foregroundColor: _Ui.inkSoft),
          child: Text(tr('Batal', 'Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(tr('Keluar', 'Sign Out')),
        ),
      ],
    ),
  );
  if (ya != true || !context.mounted) return;

  await AuthService().logout();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (route) => false,
  );
}

/// Bandingkan dua muatan pesanan untuk notifikasi real-time.
({List<Map<String, dynamic>> baru, List<Map<String, dynamic>> bukti})
_perubahan(List<Map<String, dynamic>> lama, List<Map<String, dynamic>> kini) {
  final statusLama = {for (final i in lama) i.idItem: i.statusMentah};
  const belumBayar = {'menunggu_pembayaran', 'ditolak'};

  return (
    baru: [
      for (final i in kini)
        if (!statusLama.containsKey(i.idItem)) i,
    ],
    bukti: [
      for (final i in kini)
        if (belumBayar.contains(statusLama[i.idItem]) &&
            i.statusMentah == 'menunggu_konfirmasi')
          i,
    ],
  );
}

// ============================================================
// DASHBOARD
// ============================================================

class DashboardSanggarScreen extends StatefulWidget {
  const DashboardSanggarScreen({super.key});

  @override
  State<DashboardSanggarScreen> createState() => _DashboardSanggarScreenState();
}

class _DashboardSanggarScreenState extends State<DashboardSanggarScreen> {
  final _auth = AuthService();

  bool loading = true;
  bool aksesDitolak = false;
  String? alasanDitolak;
  String? errorPesanan;
  String? errorMessage;
  Map<String, dynamic>? sanggar;
  List<Map<String, dynamic>> pesanan = [];

  /// Bahan grafik tren, disusun ulang setiap [pesanan] dimuat.
  List<TransaksiTren> _tren = const [];

  /// Naik setiap dashboard dimuat ulang; daftar kelas ikut dibuat ulang.
  int _muatKe = 0;

  /// Item yang masuk selama dashboard terbuka (ditandai "BARU").
  final Set<String> _idBaru = {};

  RealtimeChannel? _pesananChannel;
  Timer? _debouncePesanan;
  bool _tersambung = false;

  /// Kartu "Pesanan Hari Ini" sanggar ini, bertambah real-time; dibuat
  /// setelah sanggar kelolaan diketahui.
  PesananHariIni? _pesananHariIni;

  /// Pesan pelanggan yang belum dibaca; diperbarui real-time.
  int chatBelumDibaca = 0;
  RealtimeChannel? _chatChannel;

  String get _sanggarId => sanggar!['id'].toString();
  String get _nama =>
      sanggar?['nama_sanggar']?.toString() ?? tr('Sanggar', 'Studio');

  @override
  void initState() {
    super.initState();
    _load(awal: true);
  }

  @override
  void dispose() {
    _debouncePesanan?.cancel();
    PesananSanggarService.berhenti(_pesananChannel);
    ChatService.berhenti(_chatChannel);
    _pesananHariIni?.dispose();
    super.dispose();
  }

  static void _log(String pesan) => debugPrint('[DashboardSanggar] $pesan');

  static String _detail(Object e) => e is PostgrestException
      ? '${e.message} (code ${e.code}${e.hint != null ? ', ${e.hint}' : ''})'
      : e.toString();

  /// [awal]: dipanggil dari initState. Query langsung berjalan, tetapi
  /// dashboard (pohon widget besar) baru dibangun setelah transisi masuk
  /// dari layar login tuntas; selama itu tampil kerangka statis.
  Future<void> _load({bool awal = false}) async {
    if (!mounted) return;
    void mulai() {
      _muatKe++;
      loading = sanggar == null;
      errorMessage = null;
    }

    if (awal) {
      mulai();
    } else {
      setState(mulai);
    }

    try {
      final cek = await _auth.cekPengelolaSanggar();
      final kelolaan = cek.sanggar;
      if (kelolaan == null) {
        _log('Akses ditolak: ${cek.alasan}');
        if (!mounted) return;
        await tungguTransisiMasuk(context);
        if (!mounted) return;
        setState(() {
          aksesDitolak = true;
          alasanDitolak = cek.alasan;
          loading = false;
        });
        return;
      }

      final id = kelolaan['id'].toString();
      _log('Memuat profil sanggar $id');
      final row = await Supabase.instance.client
          .from('sanggar')
          .select()
          .eq('id', id)
          .single();

      if (!mounted) return;
      await tungguTransisiMasuk(context);
      if (!mounted) return;
      _pesananHariIni ??= PesananHariIni(sanggarId: id);
      setState(() {
        sanggar = Map<String, dynamic>.from(row);
        aksesDitolak = false;
        loading = false;
      });

      // Pesanan & jumlah chat dimuat paralel (bukan berurutan); hasil
      // yang tiba bersamaan digabung Flutter dalam satu frame.
      await Future.wait([_muatPesanan(beriTahu: false), _hitungChat(id)]);
      _dengarPesanan(id);
      _chatChannel ??= ChatService.dengarPercakapan(
        pemakai: 'dashboard',
        kolom: 'sanggar_id',
        nilai: id,
        onBerubah: () => _hitungChat(id),
      );
    } catch (e) {
      _log('Dashboard gagal dimuat: ${_detail(e)}');
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = tr(
          'Dashboard gagal dimuat: ${_detail(e)}',
          'The dashboard failed to load: ${_detail(e)}',
        );
      });
    }
  }

  /// Pesanan dimuat terpisah: bila gagal (mis. kebijakan RLS pesanan
  /// belum dipasang), menu kelola tetap bisa dipakai.
  Future<void> _muatPesanan({bool beriTahu = true}) async {
    if (sanggar == null) return;
    try {
      final kini = await PesananSanggarService.muat(_sanggarId);
      _log('Pesanan dimuat: ${kini.length} item');
      if (!mounted) return;

      final ubah = _perubahan(pesanan, kini);
      setState(() {
        if (beriTahu) _idBaru.addAll(ubah.baru.map((i) => i.idItem));
        pesanan = kini;
        _tren = _trenDari(kini);
        errorPesanan = null;
      });
      if (beriTahu) _beriTahu(ubah.baru, ubah.bukti);
    } catch (e) {
      _log('Pesanan gagal dimuat: ${_detail(e)}');
      if (mounted) {
        setState(
          () => errorPesanan = tr(
            'Pesanan gagal dimuat: ${_detail(e)}',
            'Orders failed to load: ${_detail(e)}',
          ),
        );
      }
    }
  }

  void _dengarPesanan(String id) {
    if (_pesananChannel != null) return;
    _pesananChannel = PesananSanggarService.dengar(
      pemakai: 'dashboard',
      sanggarId: id,
      onStatus: (tersambung) {
        if (mounted && tersambung != _tersambung) {
          setState(() => _tersambung = tersambung);
        }
      },
      onBerubah: () {
        _debouncePesanan?.cancel();
        _debouncePesanan = Timer(
          const Duration(milliseconds: 500),
          _muatPesanan,
        );
      },
    );
  }

  void _beriTahu(
    List<Map<String, dynamic>> baru,
    List<Map<String, dynamic>> bukti,
  ) {
    if (!mounted || (baru.isEmpty && bukti.isEmpty)) return;

    final String teks;
    if (baru.length == 1) {
      final i = baru.first;
      teks = tr(
        'Pesanan baru dari ${i['nama_pemesan'] ?? 'pelanggan'} · '
            '${DateFormat('EEE, d MMM', lokalTanggal).format(i.hariAcara ?? DateTime.now())}',
        'New order from ${i['nama_pemesan'] ?? 'a customer'} · ${DateFormat('EEE, d MMM', 'en_US').format(i.hariAcara ?? DateTime.now())}',
      );
    } else if (baru.length > 1) {
      teks = tr(
        '${baru.length} pesanan baru masuk',
        '${baru.length} new orders received',
      );
    } else {
      teks = tr(
        '${bukti.first['nama_pemesan'] ?? 'Pemesan'} mengunggah bukti transfer',
        '${bukti.first['nama_pemesan'] ?? 'A booker'} uploaded a transfer receipt',
      );
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(teks),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: tr('Lihat', 'View'),
            onPressed: _bukaPesanan,
          ),
        ),
      );
  }

  Future<void> _hitungChat(String sanggarId) async {
    try {
      final jumlah = await ChatService.belumDibacaSanggar(sanggarId);
      if (mounted) setState(() => chatBelumDibaca = jumlah);
    } catch (e) {
      _log('Hitung chat belum dibaca gagal: ${_detail(e)}');
    }
  }

  Future<void> _buka(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  void _bukaPesanan({
    TampilanPesanan tampilan = TampilanPesanan.terbaru,
    SaringanPesanan saringan = SaringanPesanan.semua,
  }) {
    _buka(
      PesananSanggarMasukScreen(
        sanggarId: _sanggarId,
        namaSanggar: _nama,
        tampilanAwal: tampilan,
        saringanAwal: saringan,
        idBaru: _idBaru,
      ),
    );
  }

  void _bukaKursus({bool tambah = false}) {
    _buka(
      KelolaKursusScreen(
        sanggarId: _sanggarId,
        namaSanggar: _nama,
        langsungTambah: tambah,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: _Ui.terracotta,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                tr('Katalog Disbud', 'Disbud Catalog'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _Ui.charcoal,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (!loading && !aksesDitolak && errorMessage == null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Center(child: _IndikatorSinkron(aktif: _tersambung)),
            ),
          TextButton.icon(
            onPressed: () => _keluar(context),
            icon: const Icon(Icons.logout_rounded, size: 16),
            label: Text(tr('Keluar', 'Sign Out')),
            style: TextButton.styleFrom(
              foregroundColor: _Ui.charcoalSoft,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: loading
          ? const KerangkaDashboard()
          : aksesDitolak
          ? _Kosong(
              judul: tr('Akses ditolak', 'Access denied'),
              pesan: tr(
                'Dashboard ini khusus pengelola sanggar mitra. Akun ini '
                    'tidak terdaftar sebagai pengelola sanggar.'
                    '${kDebugMode && alasanDitolak != null ? '\n\n$alasanDitolak' : ''}',
                'This dashboard is only for partner studio managers. This account is not registered as a studio manager.${kDebugMode && alasanDitolak != null ? '\n\n$alasanDitolak' : ''}',
              ),
              aksi: tr('Keluar', 'Sign Out'),
              onAksi: () => _keluar(context),
            )
          : errorMessage != null
          ? _Kosong(
              judul: tr('Terjadi kendala', 'Something went wrong'),
              pesan: errorMessage!,
              aksi: tr('Coba Lagi', 'Try Again'),
              onAksi: _load,
            )
          : RefreshIndicator(
              color: _Ui.terracotta,
              onRefresh: _load,
              child: _buildBody(),
            ),
    );
  }

  static const _hariPentas = 7;

  /// Grafik tren: tiap item dihitung sebagai pesanan pada waktu pesan;
  /// pendapatannya hanya bila disetujui / selesai.
  static List<TransaksiTren> _trenDari(List<Map<String, dynamic>> data) {
    final awal = PeriodeTren.awalData();
    return [
      for (final item in data)
        if (item.dipesanPada case final waktu? when !waktu.isBefore(awal))
          (waktu: waktu, pendapatan: _pendapatan(item)),
    ];
  }

  static num _pendapatan(Map<String, dynamic> item) => switch (item.keputusan) {
    KeputusanSanggar.disetujui ||
    KeputusanSanggar.selesai => hargaValid(item['harga']) ?? 0,
    _ => 0,
  };

  Widget _buildBody() {
    final alamat = sanggar?['alamat_sanggar']?.toString().trim() ?? '';

    // Dua sudut pandang berbeda atas data yang sama:
    //   Jadwal Berikutnya  acara mendatang, tanggal & jam tampil terdekat
    //   Pesanan Terbaru    semua pesanan, waktu pesan (created_at) terbaru
    final jadwal = pesanan.where(_mendatang).toList()..sort(urutanJadwal);
    final terbaru = List.of(pesanan)..sort(urutanTerbaru);

    int jumlah(KeputusanSanggar k) =>
        pesanan.where((item) => item.keputusan == k).length;

    Widget daftarRingkas(
      List<Map<String, dynamic>> data,
      String kosong,
      Widget Function(Map<String, dynamic> item, bool baru) baris,
    ) {
      return _Kartu(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: data.isEmpty
            ? _TeksKosong(errorPesanan ?? kosong)
            : Column(
                children: [
                  for (var i = 0; i < data.length && i < 3; i++) ...[
                    if (i > 0) const Divider(height: 1, color: _Ui.greyHairline),
                    baris(data[i], _idBaru.contains(data[i].idItem)),
                  ],
                ],
              ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final lebar = box.maxWidth;
        // Limit max width cleanly to 1040px and center content on wide displays
        final sidePadding = lebar > 1040
            ? (lebar - 1040) / 2 + 20
            : (lebar > 640 ? 24.0 : 16.0);

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(sidePadding, 8, sidePadding, 48),
          children: [
            _buildSanggarHeader(lebar, alamat),

            // ── Ringkasan Kinerja ──
            _JudulBagianDashboardBersih(
              tr('Ringkasan Kinerja', 'Performance Summary'),
              keterangan: tr(
                'Diperbarui otomatis setiap ada transaksi atau pesanan',
                'Updated automatically with every transaction or order',
              ),
            ),
            _buildKpiGrid(
              pendapatan: pesanan
                  .fold<num>(0, (s, i) => s + _pendapatan(i))
                  .toDouble(),
              selesai: jumlah(KeputusanSanggar.selesai),
              jadwalAktif: jadwal.length,
            ),

            // ── Tren Penjualan ──
            _JudulBagianDashboardBersih(
              tr('Tren Penjualan', 'Sales Trend'),
              keterangan: tr(
                'Grafik pendapatan & volume pesanan $_nama',
                'Revenue & order volume chart for $_nama',
              ),
            ),
            _buildRevenueChart(),

            // ── Perlu Diproses ──
            _JudulBagianDashboardBersih(
              tr('Perlu Diproses', 'Needs Action'),
              keterangan: tr(
                'Tindak lanjuti pesanan, verifikasi, dan pesan pelanggan',
                'Follow up on orders, verifications, and customer chats',
              ),
            ),
            _buildPendingActionList(
              perluDiputuskan: jumlah(KeputusanSanggar.menunggu),
              jadwal: jadwal,
            ),

            // ── Jadwal Berikutnya ──
            _JudulBagianDashboardBersih(
              tr('Jadwal Berikutnya', 'Upcoming Schedule'),
              keterangan: tr('Acara terdekat yang akan tampil', 'Nearest upcoming performances'),
              aksi: jadwal.isEmpty ? null : tr('Lihat semua', 'See all'),
              onAksi: () => _bukaPesanan(tampilan: TampilanPesanan.jadwal),
            ),
            daftarRingkas(
              jadwal,
              tr(
                'Belum ada jadwal tampil mendatang.',
                'No upcoming performances yet.',
              ),
              (item, baru) => _BarisJadwal(
                item: item,
                baru: baru,
                onTap: () => _bukaPesanan(tampilan: TampilanPesanan.jadwal),
              ),
            ),

            // ── Pesanan Terbaru ──
            _JudulBagianDashboardBersih(
              tr('Pesanan Terbaru', 'Latest Orders'),
              keterangan: tr('Daftar pesanan berdasarkan waktu masuk', 'Orders listed by entry date'),
              aksi: pesanan.isEmpty ? null : tr('Lihat semua', 'See all'),
              onAksi: _bukaPesanan,
            ),
            daftarRingkas(
              terbaru,
              tr('Belum ada pesanan masuk.', 'No orders received yet.'),
              (item, baru) =>
                  _BarisTerbaru(item: item, baru: baru, onTap: _bukaPesanan),
            ),

            // ── Kursus & Latihan ──
            _JudulBagianDashboardBersih(
              tr('Kursus & Latihan', 'Courses & Training'),
              keterangan: tr('Kelola kelas dan pendaftaran peserta', 'Manage classes and registrations'),
              aksi: tr('Kelola semua', 'Manage all'),
              onAksi: _bukaKursus,
            ),
            _Kartu(
              padding: EdgeInsets.zero,
              child: KursusDashboard(
                key: ValueKey('kursus-$_sanggarId-$_muatKe'),
                sanggarId: _sanggarId,
              ),
            ),

            // ── Kelola Sanggar ──
            _JudulBagianDashboardBersih(
              tr('Kelola Sanggar', 'Manage Studio'),
              keterangan: tr('Konfigurasi profil, paket, dan galeri sanggar', 'Configure studio profile, packages, and gallery'),
            ),
            _Kartu(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _MenuRow(
                    judul: tr('Profil Sanggar', 'Studio Profile'),
                    keterangan: tr(
                      'Nama, alamat, kontak, dan deskripsi',
                      'Name, address, contact and description',
                    ),
                    onTap: () => _buka(
                      EditSanggarScreen(sanggar: sanggar!, bolehUbahGrade: false),
                    ),
                  ),
                  _MenuRow(
                    judul: tr('Tarian & Karya', 'Dances & Works'),
                    keterangan: tr(
                      'Katalog tarian yang bisa dipesan',
                      'Bookable dance catalog',
                    ),
                    onTap: () => _buka(
                      KelolaKaryaScreen(
                        sanggarId: _sanggarId,
                        namaSanggar: _nama,
                      ),
                    ),
                  ),
                  _MenuRow(
                    judul: tr('Paket Harga', 'Price Packages'),
                    keterangan: tr(
                      'Harga paket 1, 2, dan 3 tarian',
                      'Prices for 1-, 2- and 3-dance packages',
                    ),
                    onTap: () => _buka(
                      KelolaPaketSanggarScreen(
                        sanggarId: _sanggarId,
                        namaSanggar: _nama,
                      ),
                    ),
                  ),
                  _MenuRow(
                    judul: tr('Foto & Galeri', 'Photos & Gallery'),
                    keterangan: tr(
                      'Foto profil, galeri, dan foto tarian',
                      'Profile photo, gallery and dance photos',
                    ),
                    onTap: () => _buka(
                      AdminUploadGambarSanggarScreen(
                        sanggarId: _sanggarId,
                        namaSanggar: _nama,
                      ),
                    ),
                  ),
                  _MenuRow(
                    judul: tr('Prestasi', 'Achievements'),
                    keterangan: tr(
                      'Penghargaan dan pencapaian sanggar',
                      'Studio awards and accomplishments',
                    ),
                    onTap: () => _buka(
                      KelolaPrestasiScreen(
                        sanggarId: _sanggarId,
                        namaSanggar: _nama,
                      ),
                    ),
                  ),
                  _MenuRow(
                    judul: tr('Lihat Halaman Publik', 'View Public Page'),
                    keterangan: tr(
                      'Tampilan sanggar di katalog pelanggan',
                      'How the studio appears in the customer catalog',
                    ),
                    terakhir: true,
                    onTap: () =>
                        _buka(DetailSanggarScreen(sanggarId: _sanggarId)),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------
  // Bagian dashboard
  // ------------------------------------------------------------

  Widget _buildSanggarHeader(double lebar, String alamat) {
    final isWide = lebar >= 640;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isWide ? 24 : 18),
      decoration: BoxDecoration(
        color: _Ui.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _Ui.greyHairline, width: 1),
        boxShadow: _Ui.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF2EB),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _Ui.terracotta.withValues(alpha: 0.25),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: _Ui.terracotta,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tr('Mitra Disbud', 'Disbud Partner'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _Ui.terracotta,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () => _buka(DetailSanggarScreen(sanggarId: _sanggarId)),
                icon: const Icon(Icons.open_in_new_rounded, size: 14),
                label: Text(tr('Halaman Publik', 'Public Page')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _Ui.charcoalSoft,
                  side: const BorderSide(color: _Ui.greyHairline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _nama,
            style: TextStyle(
              fontSize: isWide ? 26 : 21,
              fontWeight: FontWeight.w800,
              color: _Ui.charcoal,
              letterSpacing: -0.6,
              height: 1.2,
            ),
          ),
          if (alamat.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2.5),
                  child: Icon(Icons.location_on_outlined, size: 15, color: _Ui.muted),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    alamat,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _Ui.charcoalSoft,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKpiGrid({
    required double pendapatan,
    required int selesai,
    required int jadwalAktif,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 640;

        final cardPendapatan = _KartuMetrikBersih(
          microLabel: tr('Total Pendapatan', 'Total Revenue'),
          nilai: _rupiah(pendapatan),
          caption: tr('Pesanan disetujui & selesai', 'Approved & completed orders'),
          ikon: Icons.account_balance_wallet_outlined,
        );

        final cardPesananHariIni = _pesananHariIni != null
            ? ListenableBuilder(
                listenable: _pesananHariIni!,
                builder: (context, _) => _KartuMetrikBersih(
                  microLabel: tr('Pesanan Masuk Hari Ini', 'Orders Received Today'),
                  nilai: _pesananHariIni!.jumlah?.toString() ?? '–',
                  caption: tr('Sejak 00.00 WIB', 'Since 00:00 WIB'),
                  ikon: Icons.receipt_long_outlined,
                  onTap: _bukaPesanan,
                ),
              )
            : _KartuMetrikBersih(
                microLabel: tr('Pesanan Masuk Hari Ini', 'Orders Received Today'),
                nilai: '–',
                caption: tr('Sejak 00.00 WIB', 'Since 00:00 WIB'),
                ikon: Icons.receipt_long_outlined,
                onTap: _bukaPesanan,
              );

        final cardPentasSelesai = _KartuMetrikBersih(
          microLabel: tr('Pentas Selesai', 'Performances Completed'),
          nilai: '$selesai',
          caption: tr('dari ${pesanan.length} pesanan', 'of ${pesanan.length} orders'),
          ikon: Icons.theater_comedy_outlined,
          onTap: () => _bukaPesanan(saringan: SaringanPesanan.selesai),
        );

        final cardJadwalAktif = _KartuMetrikBersih(
          microLabel: tr('Jadwal Aktif', 'Active Schedules'),
          nilai: '$jadwalAktif',
          caption: tr('Pentas mendatang', 'Upcoming performances'),
          ikon: Icons.event_available_outlined,
          onTap: () => _bukaPesanan(tampilan: TampilanPesanan.jadwal),
        );

        if (isWide) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cardPendapatan),
                const SizedBox(width: 12),
                Expanded(child: cardPesananHariIni),
                const SizedBox(width: 12),
                Expanded(child: cardPentasSelesai),
                const SizedBox(width: 12),
                Expanded(child: cardJadwalAktif),
              ],
            ),
          );
        }

        return Column(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cardPendapatan),
                  const SizedBox(width: 10),
                  Expanded(child: cardPesananHariIni),
                ],
              ),
            ),
            const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cardPentasSelesai),
                  const SizedBox(width: 10),
                  Expanded(child: cardJadwalAktif),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRevenueChart() {
    return GrafikTren(
      transaksi: _tren,
      keteranganPendapatan: tr('Disetujui & selesai', 'Approved & completed'),
      keteranganPesanan: tr('Semua pesanan masuk', 'All incoming orders'),
    );
  }

  Widget _buildPendingActionList({
    required int perluDiputuskan,
    required List<Map<String, dynamic>> jadwal,
  }) {
    final bukti = pesanan
        .where(
          (i) => i.keputusan == KeputusanSanggar.menunggu && i.buktiUrl != null,
        )
        .length;

    final hariIni = DateUtils.dateOnly(DateTime.now());
    final pekanIni = [
      for (final item in jadwal)
        if (item.hariAcara!.difference(hariIni).inDays < _hariPentas) item,
    ];
    final terdekat = pekanIni.firstOrNull;

    return _Kartu(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _BarisTindakanBersih(
            ikon: Icons.fact_check_outlined,
            judul: tr('Verifikasi Pembayaran', 'Payment Verification'),
            keterangan: perluDiputuskan == 0
                ? tr(
                    'Tidak ada pesanan menunggu keputusan',
                    'No orders awaiting a decision',
                  )
                : bukti > 0
                ? tr(
                    '$bukti bukti transfer siap diperiksa, lalu setujui atau tolak',
                    '$bukti transfer receipts ready to check, then approve or reject',
                  )
                : tr(
                    'Periksa pembayaran, lalu setujui atau tolak',
                    'Check payments, then approve or reject',
                  ),
            jumlah: perluDiputuskan,
            onTap: () => _bukaPesanan(saringan: SaringanPesanan.menunggu),
          ),
          const Divider(height: 1, color: _Ui.greyHairline),
          _BarisTindakanBersih(
            ikon: Icons.event_available_outlined,
            judul: tr(
              'Konfirmasi Jadwal Pentas',
              'Confirm Performance Schedules',
            ),
            keterangan: terdekat == null
                ? tr(
                    'Tidak ada pentas dalam $_hariPentas hari ke depan',
                    'No performances in the next $_hariPentas days',
                  )
                : tr(
                    'Terdekat: ${_ringkasPentas(terdekat)}',
                    'Nearest: ${_ringkasPentas(terdekat)}',
                  ),
            jumlah: pekanIni.length,
            onTap: () => _bukaPesanan(tampilan: TampilanPesanan.jadwal),
          ),
          const Divider(height: 1, color: _Ui.greyHairline),
          _BarisTindakanBersih(
            ikon: Icons.chat_bubble_outline_rounded,
            judul: tr('Chat Pelanggan', 'Customer Chats'),
            keterangan: chatBelumDibaca > 0
                ? tr(
                    'Pesan pelanggan menunggu balasan',
                    'Customer messages awaiting a reply',
                  )
                : tr('Semua pesan pelanggan telah dibaca', 'All customer messages have been read'),
            jumlah: chatBelumDibaca,
            terakhir: true,
            onTap: () => _buka(ChatInboxScreen(sanggarId: _sanggarId)),
          ),
        ],
      ),
    );
  }

  /// "Besok · 19:00 WIB · Budi".
  String _ringkasPentas(Map<String, dynamic> item) {
    final hari = item.hariAcara!;
    final relatif = labelRelatifHari(hari);
    final kapan = relatif == 'Hari ini' || relatif == 'Besok'
        ? relatif
        : DateFormat('EEE, d MMM', lokalTanggal).format(hari);
    return '$kapan · ${item.jamTampil} · ${item['nama_pemesan'] ?? tr('Pemesan', 'Booker')}';
  }
}

// ============================================================
// KOMPONEN BERSIH DASHBOARD SANGGAR
// ============================================================

/// Kartu metrik bergaris rambut 1px, tipografi tegas, angka tabular,
/// tanpa kotak ikon berwarna/gradien dan tanpa lencana "Live" melayang.
class _KartuMetrikBersih extends StatelessWidget {
  const _KartuMetrikBersih({
    required this.microLabel,
    required this.nilai,
    required this.caption,
    this.ikon,
    this.onTap,
  });

  final String microLabel;
  final String nilai;
  final String caption;
  final IconData? ikon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: _Ui.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _Ui.greyHairline, width: 1),
        boxShadow: _Ui.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  microLabel.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: _Ui.muted,
                  ),
                ),
              ),
              if (ikon != null) ...[
                const SizedBox(width: 6),
                Icon(ikon, size: 16, color: _Ui.muted.withValues(alpha: 0.65)),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 30,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  nilai,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: _Ui.charcoal,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              color: _Ui.muted,
              height: 1.25,
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: card,
      );
    }
    return card;
  }
}

/// Baris tindakan satu baris penuh: menghindari pemotongan teks di tablet/desktop,
/// menonjolkan item yang perlu perhatian (lencana terakota) dan status tenang saat beres.
class _BarisTindakanBersih extends StatelessWidget {
  const _BarisTindakanBersih({
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.jumlah,
    required this.onTap,
    this.terakhir = false,
  });

  final IconData ikon;
  final String judul;
  final String keterangan;
  final int jumlah;
  final VoidCallback onTap;
  final bool terakhir;

  @override
  Widget build(BuildContext context) {
    final ada = jumlah > 0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              ikon,
              size: 20,
              color: ada ? _Ui.terracotta : _Ui.muted.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: ada ? FontWeight.w700 : FontWeight.w600,
                      color: ada ? _Ui.charcoal : _Ui.charcoalSoft,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    keterangan,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: ada ? _Ui.charcoalSoft : _Ui.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (ada)
              Container(
                constraints: const BoxConstraints(minWidth: 26),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF2EB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _Ui.terracotta.withValues(alpha: 0.35),
                  ),
                ),
                child: Center(
                  child: Text(
                    jumlah > 99 ? '99+' : '$jumlah',
                    style: const TextStyle(
                      color: _Ui.terracotta,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            else
              Text(
                tr('Rapi', 'Clear'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _Ui.muted,
                ),
              ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: _Ui.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Kepala judul bagian dashboard dengan tipografi tegas & tombol aksi terakota.
class _JudulBagianDashboardBersih extends StatelessWidget {
  const _JudulBagianDashboardBersih(
    this.judul, {
    this.keterangan,
    this.aksi,
    this.onAksi,
  });

  final String judul;
  final String? keterangan;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 28, 0, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: _Ui.charcoal,
                  ),
                ),
                if (keterangan != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    keterangan!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: _Ui.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (aksi != null)
            TextButton(
              onPressed: onAksi,
              style: TextButton.styleFrom(
                foregroundColor: _Ui.terracotta,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(aksi!),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_forward_rounded, size: 14),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// PESANAN & JADWAL
// ============================================================
//
// Daftar lengkap pesanan untuk sanggar ini, tersinkron real-time,
// dalam dua tampilan yang sengaja dipisah:
//
//   Pesanan Terbaru  urut waktu pesan (created_at) terbaru di atas,
//                    dikelompokkan per hari pesan; saring per status
//   Jadwal Tampil    agenda per tanggal acara (tanggal & jam), tanpa
//                    pesanan yang ditolak; yang sudah lewat di bawah
//
// Pengelola bisa melihat bukti transfer dan menyetujui / menolak
// pesanan (RPC putuskan_pesanan_sanggar).
// ============================================================

enum TampilanPesanan {
  terbaru('Pesanan Terbaru', 'Latest Orders'),
  jadwal('Jadwal Tampil', 'Performance Schedule');

  const TampilanPesanan(this._labelId, this._labelEn);

  final String _labelId, _labelEn;

  String get label => tr(_labelId, _labelEn);
}

/// Saringan status di tampilan Pesanan Terbaru.
enum SaringanPesanan {
  semua('Semua', 'All'),
  menunggu('Menunggu', 'Pending'),
  disetujui('Disetujui', 'Approved'),
  ditolak('Ditolak', 'Rejected'),
  selesai('Selesai', 'Completed');

  const SaringanPesanan(this._labelId, this._labelEn);

  final String _labelId, _labelEn;

  String get label => tr(_labelId, _labelEn);

  static SaringanPesanan dariKeputusan(KeputusanSanggar k) => switch (k) {
    KeputusanSanggar.menunggu => SaringanPesanan.menunggu,
    KeputusanSanggar.disetujui => SaringanPesanan.disetujui,
    KeputusanSanggar.ditolak => SaringanPesanan.ditolak,
    KeputusanSanggar.selesai => SaringanPesanan.selesai,
  };

  bool cocok(Map<String, dynamic> item) => switch (this) {
    SaringanPesanan.semua => true,
    SaringanPesanan.menunggu => item.keputusan == KeputusanSanggar.menunggu,
    SaringanPesanan.disetujui => item.keputusan == KeputusanSanggar.disetujui,
    SaringanPesanan.ditolak => item.keputusan == KeputusanSanggar.ditolak,
    SaringanPesanan.selesai => item.keputusan == KeputusanSanggar.selesai,
  };
}

class PesananSanggarMasukScreen extends StatefulWidget {
  const PesananSanggarMasukScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
    this.tampilanAwal = TampilanPesanan.terbaru,
    this.saringanAwal = SaringanPesanan.semua,
    this.idBaru = const {},
  });

  final String sanggarId;
  final String namaSanggar;
  final TampilanPesanan tampilanAwal;
  final SaringanPesanan saringanAwal;

  /// Item yang ditandai "BARU" (dibagi dengan dashboard).
  final Set<String> idBaru;

  @override
  State<PesananSanggarMasukScreen> createState() =>
      _PesananSanggarMasukScreenState();
}

class _PesananSanggarMasukScreenState extends State<PesananSanggarMasukScreen> {
  bool loading = true;
  String? errorMessage;
  List<Map<String, dynamic>> pesanan = [];
  late TampilanPesanan tampilan = widget.tampilanAwal;
  late SaringanPesanan saringan = widget.saringanAwal;
  late final Set<String> _idBaru = {...widget.idBaru};

  /// Item yang sedang disetujui / ditolak (tombol menampilkan loading).
  final Set<String> _memproses = {};

  RealtimeChannel? _channel;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load(awal: true);
    _channel = PesananSanggarService.dengar(
      pemakai: 'daftar',
      sanggarId: widget.sanggarId,
      onBerubah: () {
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 500), _load);
      },
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    PesananSanggarService.berhenti(_channel);
    super.dispose();
  }

  Future<void> _load({bool awal = false}) async {
    if (!mounted) return;
    setState(() {
      loading = pesanan.isEmpty && awal;
      errorMessage = null;
    });
    try {
      final data = await PesananSanggarService.muat(widget.sanggarId);
      if (!mounted) return;
      final ubah = _perubahan(pesanan, data);
      setState(() {
        if (!awal) _idBaru.addAll(ubah.baru.map((i) => i.idItem));
        pesanan = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = tr(
          'Pesanan gagal dimuat: ${pesanGalatUmum(e)}',
          'Orders failed to load: ${pesanGalatUmum(e)}',
        );
      });
    }
  }

  void _info(String teks, {SnackBarAction? aksi}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks), action: aksi));
  }

  Future<void> _hubungi(Map<String, dynamic> item) async {
    final tanggal = item.hariAcara == null
        ? ''
        : DateFormat('d MMMM y', lokalTanggal).format(item.hariAcara!);
    final berhasil = await WhatsAppHelper.open(
      nomor: item['nomor_telepon']?.toString(),
      pesan:
          'Halo ${item['nama_pemesan'] ?? ''}, kami dari ${widget.namaSanggar} '
          'terkait pesanan ${item.kodePesanan} untuk acara $tanggal.',
    );
    if (!berhasil) {
      _info(
        tr(
          'Nomor pemesan tidak dapat dibuka di WhatsApp.',
          'The booker\'s number cannot be opened in WhatsApp.',
        ),
      );
    }
  }

  // ------------------------------------------------------------
  // Keputusan
  // ------------------------------------------------------------

  Future<void> _setujui(Map<String, dynamic> item) async {
    final tanpaBukti =
        item.buktiUrl == null && item.statusMentah == 'menunggu_pembayaran';
    final tanggal = item.hariAcara == null
        ? tr('acara ini', 'this event')
        : DateFormat('EEEE, d MMMM y', lokalTanggal).format(item.hariAcara!);

    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Setujui pesanan ini?', 'Approve this order?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Pesanan ${item.kodePesanan} dari '
                    '${item['nama_pemesan'] ?? 'pelanggan'} untuk $tanggal akan '
                    'dikonfirmasi. Pelanggan langsung melihat status '
                    '"Disetujui Sanggar".',
                'Order ${item.kodePesanan} from ${item['nama_pemesan'] ?? 'the customer'} for $tanggal will be confirmed. The customer will immediately see the status "Approved by Studio".',
              ),
            ),
            if (tanpaBukti) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _Ui.orangeTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  tr(
                    'Pelanggan belum mengunggah bukti transfer.',
                    'The customer has not uploaded a transfer receipt yet.',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _Ui.orangeDeep,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: _Ui.inkSoft),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Setujui', 'Approve')),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;
    if (item.isExpired ||
        (item.mulaiAcara != null && item.mulaiAcara!.isBefore(DateTime.now()))) {
      _info(
        tr(
          'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
          'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
        ),
      );
      return;
    }
    await _putuskan(item, setuju: true);
  }

  Future<void> _tolak(Map<String, dynamic> item) async {
    final alasan = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FormTolakPesanan(item: item),
    );
    if (alasan == null || !mounted) return;
    await _putuskan(item, setuju: false, alasan: alasan);
  }

  /// "Konfirmasi Pembayaran Lunas" (Bayar di Tempat): setelah ini
  /// pelanggan bisa menyelesaikan pesanan lalu memberi ulasan.
  Future<void> _konfirmasiLunas(Map<String, dynamic> item) async {
    final groupId = item['pesanan_group_id']?.toString();
    if (groupId == null || !await konfirmasiLunasDialog(context, item)) return;
    if (!mounted) return;

    final id = item.idItem;
    setState(() => _memproses.add(id));
    try {
      await PesananSanggarService.konfirmasiLunas(groupId);
      await _load();
      _info(
        tr(
          'Pembayaran ${item.kodePesanan} dicatat lunas',
          'Payment for ${item.kodePesanan} marked as paid',
        ),
      );
    } on PostgrestException catch (e) {
      _info(
        e.code == 'PGRST202'
            ? tr(
                'Konfirmasi lunas belum aktif di server. Hubungi admin.',
                'Payment confirmation is not active on the server yet. '
                    'Contact the admin.',
              )
            : e.message,
      );
    } catch (e) {
      _info(
        tr(
          'Pembayaran belum tercatat: ${pesanGalatUmum(e)}',
          'The payment was not recorded: ${pesanGalatUmum(e)}',
        ),
      );
    } finally {
      if (mounted) setState(() => _memproses.remove(id));
    }
  }

  Future<void> _putuskan(
    Map<String, dynamic> item, {
    required bool setuju,
    String? alasan,
  }) async {
    final id = item.idItem;
    setState(() => _memproses.add(id));
    try {
      await PesananSanggarService.putuskan(
        itemId: id,
        setuju: setuju,
        alasan: alasan,
      );
      if (!mounted) return;

      // Langsung terlihat: kartu pindah dari "Menunggu" dan penghitung
      // berubah tanpa menunggu muat ulang.
      setState(() {
        item['status'] = setuju ? 'diterima' : 'ditolak';
        item['diputuskan_at'] = DateTime.now().toUtc().toIso8601String();
        if (alasan != null) item['catatan_sanggar'] = alasan;
      });

      // Segarkan dari server, lalu pastikan keputusan benar-benar
      // tercatat di sana sebelum menyatakannya berhasil.
      await _load();
      if (!mounted) return;
      final diServer = pesanan.where((i) => i.idItem == id).firstOrNull;
      if (errorMessage == null &&
          diServer != null &&
          diServer.keputusan == KeputusanSanggar.menunggu) {
        debugPrint(
          '[PesananSanggar] keputusan $id tidak tercatat: '
          'item=${diServer['status']} group=${diServer.statusMentah}',
        );
        _info(
          tr(
            'Keputusan belum tercatat di server '
                '(status: ${diServer['status'] ?? 'kosong'}). Coba lagi.',
            'The decision was not recorded on the server (status: ${diServer['status'] ?? 'empty'}). Please try again.',
          ),
        );
        return;
      }

      final tujuan = setuju
          ? SaringanPesanan.disetujui
          : SaringanPesanan.ditolak;
      _info(
        setuju
            ? tr('Pesanan berhasil disetujui', 'Order approved successfully')
            : tr('Pesanan berhasil ditolak', 'Order rejected successfully'),
        aksi: SnackBarAction(
          label: tr('Lihat', 'View'),
          onPressed: () {
            if (!mounted) return;
            setState(() {
              tampilan = TampilanPesanan.terbaru;
              saringan = tujuan;
            });
          },
        ),
      );
    } on PostgrestException catch (e) {
      debugPrint(
        '[PesananSanggar] putuskan gagal: ${e.message} (code ${e.code})',
      );
      _info(
        e.code == 'PGRST202'
            ? tr(
                'Fitur persetujuan belum aktif di server. Hubungi admin.',
                'The approval feature is not active on the server yet. Contact the admin.',
              )
            : e.message,
      );
      // Mis. "sudah diputuskan" dari perangkat lain: samakan tampilan.
      await _load();
    } on TimeoutException {
      debugPrint('[PesananSanggar] putuskan $id: server tidak merespons');
      _info(
        tr(
          'Server tidak merespons. Periksa koneksi, lalu coba lagi.',
          'The server is not responding. Check your connection, then try again.',
        ),
      );
      await _load();
    } catch (e) {
      debugPrint('[PesananSanggar] putuskan gagal: $e');
      _info(
        tr(
          'Keputusan belum tersimpan: ${pesanGalatUmum(e)}',
          'The decision was not saved: ${pesanGalatUmum(e)}',
        ),
      );
    } finally {
      if (mounted) setState(() => _memproses.remove(id));
    }
  }

  // ------------------------------------------------------------
  // Detail & bukti
  // ------------------------------------------------------------

  void _lihatBukti(Map<String, dynamic> item) {
    final url = item.buktiUrl;
    if (url == null) return;
    Navigator.push(
      context,
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, _, _) => PenampilBuktiTransfer(item: item, url: url),
        transitionsBuilder: (_, animasi, _, child) =>
            FadeTransition(opacity: animasi, child: child),
      ),
    );
  }

  void _bukaDetail(Map<String, dynamic> item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _DetailPesanan(
        item: item,
        onLihatBukti: () => _lihatBukti(item),
        onHubungi: () => _hubungi(item),
        onSetujui: () {
          Navigator.pop(sheetContext);
          _setujui(item);
        },
        onTolak: () {
          Navigator.pop(sheetContext);
          _tolak(item);
        },
        onKonfirmasiLunas: () {
          Navigator.pop(sheetContext);
          _konfirmasiLunas(item);
        },
      ),
    );
  }

  Widget _baris(Map<String, dynamic> item, {required bool tampilkanTanggal}) {
    return _BarisPesanan(
      item: item,
      baru: _idBaru.contains(item.idItem),
      memproses: _memproses.contains(item.idItem),
      tampilkanTanggal: tampilkanTanggal,
      onDetail: () => _bukaDetail(item),
      onLihatBukti: () => _lihatBukti(item),
      onSetujui: () => _setujui(item),
      onTolak: () => _tolak(item),
      onKonfirmasiLunas: () => _konfirmasiLunas(item),
    );
  }

  /// Satu permukaan berisi beberapa pesanan, dipisah garis rambut.
  Widget _grup(
    List<Map<String, dynamic>> grup, {
    required bool tampilkanTanggal,
  }) {
    return _Kartu(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (j, item) in grup.indexed) ...[
            if (j > 0)
              const Divider(
                height: 1,
                indent: 18,
                endIndent: 18,
                color: _Ui.line,
              ),
            _baris(item, tampilkanTanggal: tampilkanTanggal),
          ],
        ],
      ),
    );
  }

  /// Pesanan Terbaru: dikelompokkan per hari pesan, terbaru di atas.
  /// Tiap baris menampilkan tanggal acaranya sendiri.
  List<Widget> _daftarTerbaru(List<Map<String, dynamic>> tampil) {
    final hasil = <Widget>[];
    var i = 0;
    while (i < tampil.length) {
      final d = tampil[i].dipesanPada;
      final hari = d == null ? null : DateTime(d.year, d.month, d.day);
      final grup = <Map<String, dynamic>>[];
      while (i < tampil.length) {
        final di = tampil[i].dipesanPada;
        final hi = di == null ? null : DateTime(di.year, di.month, di.day);
        if (hi != hari) break;
        grup.add(tampil[i]);
        i++;
      }
      hasil
        ..add(
          _KepalaKelompok(
            judul: hari == null
                ? tr('Waktu pesan tidak tercatat', 'Order time not recorded')
                : tr(
                    'Dipesan ${_labelHariPesan(hari).toLowerCase()}',
                    'Ordered ${_labelHariPesan(hari).toLowerCase()}',
                  ),
            keterangan: tr('${grup.length} pesanan', '${grup.length} orders'),
          ),
        )
        ..add(_grup(grup, tampilkanTanggal: true));
    }
    return hasil;
  }

  /// Jadwal Tampil: agenda per tanggal acara; yang lewat diberi pemisah.
  List<Widget> _daftarJadwal(List<Map<String, dynamic>> tampil) {
    final hasil = <Widget>[];
    var sudahAdaPemisah = false;
    var i = 0;

    while (i < tampil.length) {
      final hari = tampil[i].hariAcara;
      final lewat = tampil[i].sudahLewat;
      final grup = <Map<String, dynamic>>[];
      while (i < tampil.length &&
          tampil[i].hariAcara == hari &&
          tampil[i].sudahLewat == lewat) {
        grup.add(tampil[i]);
        i++;
      }

      if (lewat && !sudahAdaPemisah && hasil.isNotEmpty) {
        hasil.add(_PemisahDaftar(tr('Acara yang sudah lewat', 'Past events')));
        sudahAdaPemisah = true;
      }

      hasil
        ..add(_KepalaTanggal(hari: hari, lewat: lewat))
        ..add(_grup(grup, tampilkanTanggal: false));
    }
    return hasil;
  }

  /// Pesanan yang akan / sudah tampil: bertanggal dan tidak ditolak.
  bool _masukJadwal(Map<String, dynamic> item) =>
      item.hariAcara != null && item.keputusan != KeputusanSanggar.ditolak;

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> tampil;
    final List<Widget> isi;
    final String pesanKosong;

    if (tampilan == TampilanPesanan.terbaru) {
      tampil = pesanan.where(saringan.cocok).toList()..sort(urutanTerbaru);
      isi = _daftarTerbaru(tampil);
      pesanKosong = saringan == SaringanPesanan.semua
          ? tr(
              'Belum ada pesanan untuk ${widget.namaSanggar}. '
                  'Pesanan baru akan muncul di sini secara otomatis.',
              'No orders for ${widget.namaSanggar} yet. New orders will appear here automatically.',
            )
          : tr(
              'Belum ada pesanan berstatus "${saringan.label}".',
              'No orders with status "${saringan.label}" yet.',
            );
    } else {
      tampil = pesanan.where(_masukJadwal).toList()..sort(urutanJadwal);
      isi = _daftarJadwal(tampil);
      pesanKosong = tr(
        'Belum ada jadwal tampil. Pesanan yang disetujui atau masih '
            'menunggu akan tersusun di sini menurut tanggal acaranya.',
        'No performance schedule yet. Approved or pending orders will be arranged here by event date.',
      );
    }

    final jumlahMendatang = pesanan.where(_mendatang).length;

    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Text(tr('Pesanan & Jadwal', 'Orders & Schedule')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: _TabTeks<TampilanPesanan>(
            pilihan: TampilanPesanan.values,
            label: (t) => t.label,
            jumlah: (t) =>
                t == TampilanPesanan.terbaru ? pesanan.length : jumlahMendatang,
            terpilih: tampilan,
            rata: true,
            onPilih: (t) => setState(() => tampilan = t),
          ),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: _Ui.orange))
          : errorMessage != null
          ? _Kosong(
              judul: tr('Terjadi kendala', 'Something went wrong'),
              pesan: errorMessage!,
              aksi: tr('Coba Lagi', 'Try Again'),
              onAksi: _load,
            )
          : RefreshIndicator(
              color: _Ui.orange,
              onRefresh: _load,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: ListView(
                  key: ValueKey((tampilan, saringan)),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                  children: [
                    if (tampilan == TampilanPesanan.terbaru)
                      _PilihanStatus(
                        pilihan: SaringanPesanan.values,
                        jumlah: (s) => pesanan.where(s.cocok).length,
                        terpilih: saringan,
                        onPilih: (s) => setState(() => saringan = s),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                        child: Text(
                          tr(
                            'Disusun menurut tanggal & jam tampil. Pesanan yang '
                                'ditolak tidak ditampilkan.',
                            'Arranged by performance date & time. Rejected orders are not shown.',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _Ui.muted,
                            height: 1.45,
                          ),
                        ),
                      ),
                    if (tampil.isEmpty)
                      _Kosong(
                        judul: tampilan == TampilanPesanan.terbaru
                            ? tr('Tidak ada pesanan', 'No orders')
                            : tr('Tidak ada jadwal', 'No schedule'),
                        pesan: pesanKosong,
                        aksi: tr('Muat Ulang', 'Reload'),
                        onAksi: _load,
                      )
                    else
                      ...isi,
                  ],
                ),
              ),
            ),
    );
  }
}

/// "Hari ini", "Kemarin", lalu "Senin, 28 September" (+tahun bila beda).
String _labelHariPesan(DateTime hari) {
  final kini = DateTime.now();
  final hariIni = DateTime(kini.year, kini.month, kini.day);
  final selisih = hariIni.difference(hari).inDays;
  if (selisih == 0) return tr('Hari ini', 'Today');
  if (selisih == 1) return tr('Kemarin', 'Yesterday');
  return DateFormat(
    hari.year == kini.year ? 'EEEE, d MMMM' : 'EEEE, d MMMM y',
    lokalTanggal,
  ).format(hari);
}

// ============================================================
// KOMPONEN JADWAL & PESANAN
// ============================================================
//
// Prinsip: satu permukaan per kelompok, teks yang tersusun rapi
// sebagai pengganti kotak-kotak; jingga hanya untuk hal yang perlu
// perhatian (menunggu keputusan, pesanan baru, tombol Setujui).
// ============================================================

/// Baris ringkas jadwal/pesanan di dashboard: kolom tanggal berupa
/// teks (tanpa ubin), pemesan, jam & paket, lalu status.
class _BarisJadwal extends StatelessWidget {
  const _BarisJadwal({
    required this.item,
    required this.baru,
    required this.onTap,
  });

  final Map<String, dynamic> item;
  final bool baru;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hari = item.hariAcara;
    final lewat = item.sudahLewat;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            SizedBox(
              width: 42,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hari == null ? '—' : '${hari.day}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      color: lewat ? _Ui.muted : _Ui.ink,
                    ),
                  ),
                  if (hari != null)
                    Text(
                      DateFormat(
                        'MMM',
                        lokalTanggal,
                      ).format(hari).toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: _Ui.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (baru) ...[
                        const _TitikBaru(),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        child: Text(
                          item['nama_pemesan']?.toString() ??
                              tr('Pemesan', 'Booker'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _Ui.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.jamTampil} · ${_ringkas(item)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _Status(keputusan: item.keputusan, ringkas: true),
          ],
        ),
      ),
    );
  }
}

/// Baris "Pesanan Terbaru": yang ditonjolkan kapan pelanggan memesan,
/// sedangkan tanggal acara menjadi keterangan.
class _BarisTerbaru extends StatelessWidget {
  const _BarisTerbaru({
    required this.item,
    required this.baru,
    required this.onTap,
  });

  final Map<String, dynamic> item;
  final bool baru;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dipesan = item.dipesanPada;
    final hari = item.hariAcara;
    final acara = hari == null
        ? tr('Tanggal acara belum diatur', 'Event date not set')
        : tr(
            'Acara ${DateFormat('EEE, d MMM', lokalTanggal).format(hari)}',
            'Event ${DateFormat('EEE, d MMM', 'en_US').format(hari)}',
          );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (baru) ...[
                        const _TitikBaru(),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        child: Text(
                          item['nama_pemesan']?.toString() ??
                              tr('Pemesan', 'Booker'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _Ui.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$acara · ${_ringkas(item)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  dipesan == null ? '—' : labelDipesan(dipesan),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _Ui.muted,
                  ),
                ),
                const SizedBox(height: 5),
                _Status(keputusan: item.keputusan, ringkas: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kepala kelompok tanggal di daftar Pesanan & Jadwal.
class _KepalaTanggal extends StatelessWidget {
  const _KepalaTanggal({required this.hari, required this.lewat});

  final DateTime? hari;
  final bool lewat;

  @override
  Widget build(BuildContext context) {
    final h = hari;
    final tahunIni = h != null && h.year == DateTime.now().year;
    final relatif = h == null ? null : labelRelatifHari(h);
    final dekat = relatif == 'Hari ini' || relatif == 'Besok';

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              h == null
                  ? tr('Tanggal belum diatur', 'Date not set')
                  : DateFormat(
                      tahunIni ? 'EEEE, d MMMM' : 'EEEE, d MMMM y',
                      lokalTanggal,
                    ).format(h),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: lewat ? _Ui.inkSoft : _Ui.ink,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (relatif != null)
            Text(
              relatif,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: dekat ? FontWeight.w700 : FontWeight.w500,
                color: dekat && !lewat ? _Ui.orangeDeep : _Ui.muted,
              ),
            ),
        ],
      ),
    );
  }
}

/// Satu pesanan di daftar: pemesan & status, paket & tarian, jam &
/// harga, pembayaran, lalu tombol keputusan bila masih menunggu.
class _BarisPesanan extends StatelessWidget {
  const _BarisPesanan({
    required this.item,
    required this.baru,
    required this.memproses,
    required this.onDetail,
    required this.onLihatBukti,
    required this.onSetujui,
    required this.onTolak,
    required this.onKonfirmasiLunas,
    this.tampilkanTanggal = false,
  });

  final Map<String, dynamic> item;
  final bool baru;
  final bool memproses;
  final VoidCallback onDetail;
  final VoidCallback onLihatBukti;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;
  final VoidCallback onKonfirmasiLunas;

  /// Tampilkan tanggal acara di baris jam (daftar yang tidak
  /// dikelompokkan per tanggal acara, mis. Pesanan Terbaru).
  final bool tampilkanTanggal;

  @override
  Widget build(BuildContext context) {
    final keputusan = item.keputusan;
    final tujuan = item.catatanTerurai.tujuanAcara;
    final adaBukti = item.buktiUrl != null;
    final hari = item.hariAcara;
    final waktuAcara = !tampilkanTanggal
        ? item.jamTampil
        : hari == null
        ? tr('Tanggal acara belum diatur', 'Event date not set')
        : tr(
            'Acara ${DateFormat('EEE, d MMM', lokalTanggal).format(hari)} · '
                '${item.jamTampil}',
            'Event ${DateFormat('EEE, d MMM', 'en_US').format(hari)} · ${item.jamTampil}',
          );

    return InkWell(
      onTap: onDetail,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status (paling atas, paling jelas) + harga
            Row(
              children: [
                _Status(keputusan: keputusan),
                const Spacer(),
                Text(
                  _rupiah((item['harga'] as num?) ?? 0),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Pemesan
            Row(
              children: [
                if (baru) ...[const _TitikBaru(), const SizedBox(width: 8)],
                Expanded(
                  child: Text(
                    item['nama_pemesan']?.toString() ?? tr('Pemesan', 'Booker'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),

            // Paket & tarian
            Text(
              _ringkas(item),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                color: _Ui.inkSoft,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),

            // Jam (+ tujuan)
            Text.rich(
              TextSpan(
                text: waktuAcara,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _Ui.ink,
                ),
                children: [
                  if (tujuan != null)
                    TextSpan(
                      text: '  ·  $tujuan',
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        color: _Ui.inkSoft,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 6),

            // Pembayaran
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.statusPembayaran,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.muted),
                  ),
                ),
                if (adaBukti) ...[
                  const SizedBox(width: 10),
                  _AksiTeks(
                    label: tr('Lihat bukti', 'View receipt'),
                    redup: true,
                    onTap: onLihatBukti,
                  ),
                ],
                const SizedBox(width: 14),
                _TautanDetail(onTap: onDetail),
              ],
            ),

            // Keputusan
            if (item.isExpired ||
                (item.mulaiAcara != null &&
                    item.mulaiAcara!.isBefore(DateTime.now()))) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _Ui.line, width: 1),
                ),
                child: Text(
                  tr(
                    'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
                    'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: _Ui.muted,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ),
            ] else if (keputusan == KeputusanSanggar.menunggu) ...[
              const SizedBox(height: 16),
              TombolKeputusanPesanan(
                memproses: memproses,
                onSetujui: onSetujui,
                onTolak: onTolak,
              ),
            ] else if (item.perluKonfirmasiLunas) ...[
              const SizedBox(height: 16),
              TombolKonfirmasiLunas(
                memproses: memproses,
                onPressed: onKonfirmasiLunas,
              ),
            ] else if (keputusan == KeputusanSanggar.ditolak &&
                item.alasanTolak != null) ...[
              const SizedBox(height: 10),
              Text(
                tr(
                  'Alasan: ${item.alasanTolak}',
                  'Reason: ${item.alasanTolak}',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: _Ui.inkSoft,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Konfirmasi sebelum mencatat pesanan Bayar di Tempat lunas. Dipakai
/// juga Pesanan & Booking pemusik.
Future<bool> konfirmasiLunasDialog(
  BuildContext context,
  Map<String, dynamic> item,
) async {
  final ya = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(tr('Pembayaran sudah lunas?', 'Payment received in full?')),
      content: Text(
        tr(
          'Catat pesanan ${item.kodePesanan} dari '
              '${item['nama_pemesan'] ?? 'pelanggan'} sebagai LUNAS (dibayar '
              'di tempat / tunai / transfer langsung). Setelah itu pelanggan '
              'bisa menyelesaikan pesanan dan memberi ulasan.',
          'Mark order ${item.kodePesanan} from '
              '${item['nama_pemesan'] ?? 'the customer'} as PAID IN FULL '
              '(paid on site / cash / direct transfer). The customer can then '
              'complete the order and leave a review.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          style: TextButton.styleFrom(foregroundColor: _Ui.inkSoft),
          child: Text(tr('Batal', 'Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(tr('Ya, Lunas', 'Yes, Paid')),
        ),
      ],
    ),
  );
  return ya == true;
}

/// "Konfirmasi Pembayaran Lunas" untuk pesanan Bayar di Tempat yang sudah
/// disetujui. Dipakai juga Pesanan & Booking pemusik.
class TombolKonfirmasiLunas extends StatelessWidget {
  const TombolKonfirmasiLunas({
    super.key,
    required this.memproses,
    required this.onPressed,
  });

  final bool memproses;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TombolGradien(
      onPressed: onPressed,
      memuat: memproses,
      height: 48,
      child: Text(
        tr('Konfirmasi Pembayaran Lunas', 'Confirm Full Payment'),
        style: const TextStyle(fontSize: 14.5),
      ),
    );
  }
}

/// Tombol Tolak / Setujui: lebar penuh, mudah dijangkau ibu jari.
class TombolKeputusanPesanan extends StatelessWidget {
  const TombolKeputusanPesanan({
    super.key,
    required this.memproses,
    required this.onSetujui,
    required this.onTolak,
    this.labelTolak,
  });

  final bool memproses;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  /// null = "Tolak".
  final String? labelTolak;

  @override
  Widget build(BuildContext context) {
    const gayaLabel = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

    // Setujui lebih lebar dan berisi jingga; Tolak bergaris merah.
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: OutlinedButton(
            onPressed: memproses ? null : onTolak,
            style: OutlinedButton.styleFrom(
              foregroundColor: _Ui.danger,
              minimumSize: const Size(0, 50),
              side: BorderSide(
                color: _Ui.danger.withValues(alpha: 0.45),
                width: 1.3,
              ),
              textStyle: gayaLabel,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(labelTolak ?? tr('Tolak', 'Reject')),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: TombolGradien(
            onPressed: onSetujui,
            memuat: memproses,
            height: 50,
            child: Text(
              tr('Setujui Pesanan', 'Approve Order'),
              style: const TextStyle(fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }
}

/// Status keputusan: pil berona dengan titik dan label tebal.
/// [ringkas] (baris dashboard) memakai label pendek dan pil lebih kecil.
class _Status extends StatelessWidget {
  const _Status({required this.keputusan, this.ringkas = false});

  final KeputusanSanggar keputusan;
  final bool ringkas;

  @override
  Widget build(BuildContext context) {
    final (warna, latar) = _warnaKeputusan(keputusan);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.symmetric(
        horizontal: ringkas ? 9 : 11,
        vertical: ringkas ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            ringkas ? keputusan.labelPendek : keputusan.label,
            style: TextStyle(
              fontSize: ringkas ? 12 : 13,
              fontWeight: FontWeight.w800,
              color: warna,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Penanda pesanan yang masuk selama layar terbuka.
class _TitikBaru extends StatelessWidget {
  const _TitikBaru();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('Baru', 'New'),
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: _Ui.orange,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Kepala lembar detail: status, tanggal, jam.
class _KepalaDetail extends StatelessWidget {
  const _KepalaDetail({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final hari = item.hariAcara;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Status(keputusan: item.keputusan),
        const SizedBox(height: 10),
        Text(
          hari == null
              ? tr('Tanggal belum diatur', 'Date not set')
              : DateFormat('EEEE, d MMMM y', lokalTanggal).format(hari),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _Ui.ink,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          [
            item.jamTampil,
            if (hari != null) labelRelatifHari(hari),
          ].join(' · '),
          style: const TextStyle(fontSize: 13.5, color: _Ui.inkSoft),
        ),
      ],
    );
  }
}

class _AksiTeks extends StatelessWidget {
  const _AksiTeks({
    required this.label,
    required this.onTap,
    this.redup = false,
  });

  final String label;
  final VoidCallback onTap;

  /// Aksi sekunder: abu-abu bergaris bawah, bukan jingga.
  final bool redup;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: redup ? FontWeight.w600 : FontWeight.w700,
            color: redup ? _Ui.inkSoft : _Ui.orange,
            decoration: redup ? TextDecoration.underline : null,
            decorationColor: _Ui.line,
          ),
        ),
      ),
    );
  }
}

/// Isyarat "Detail ›" di tiap pesanan: seluruh baris bisa diketuk
/// untuk melihat lokasi, catatan, dan kontak pemesan.
class _TautanDetail extends StatelessWidget {
  const _TautanDetail({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 0, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr('Detail', 'Details'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _Ui.orange,
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: _Ui.orange,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// LEMBAR DETAIL, FORM TOLAK, PENAMPIL BUKTI
// ============================================================

class _DetailPesanan extends StatelessWidget {
  const _DetailPesanan({
    required this.item,
    required this.onLihatBukti,
    required this.onHubungi,
    required this.onSetujui,
    required this.onTolak,
    required this.onKonfirmasiLunas,
  });

  final Map<String, dynamic> item;
  final VoidCallback onLihatBukti;
  final VoidCallback onHubungi;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;
  final VoidCallback onKonfirmasiLunas;

  @override
  Widget build(BuildContext context) {
    final catatan = item.catatanTerurai;
    final lokasi = item['lokasi_acara']?.toString().trim() ?? '';
    final nomor = item['nomor_telepon']?.toString().trim() ?? '';
    final url = item.buktiUrl;
    final tarian = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
        .map((t) => t['nama_tarian']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');

    String waktu(DateTime? t) => t == null ? '—' : _waktuLengkap(t);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _Ui.line,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Detail Pesanan', 'Order Details'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _Ui.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Tutup', 'Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
                children: [
                  _KepalaDetail(item: item),
                  _JudulDetail(tr('Pemesan', 'Booker')),
                  _BarisDetail(
                    tr('Nama', 'Name'),
                    item['nama_pemesan']?.toString() ?? '—',
                  ),
                  _BarisDetail(
                    'WhatsApp',
                    nomor.isEmpty ? '—' : nomor,
                    aksi: nomor.isEmpty
                        ? null
                        : _AksiTeks(
                            label: tr('Hubungi', 'Contact'),
                            onTap: onHubungi,
                          ),
                  ),
                  _JudulDetail(tr('Rincian Pesanan', 'Order Details')),
                  _BarisDetail(
                    tr('No. Pesanan', 'Order No.'),
                    item.kodePesanan,
                  ),
                  if (catatan.tujuanAcara case final tujuan?)
                    _BarisDetail(tr('Tujuan Acara', 'Event Purpose'), tujuan),
                  _BarisDetail(
                    tr('Paket', 'Package'),
                    tr(
                      'Paket ${item['jumlah_tarian'] ?? '-'} Tarian',
                      '${item['jumlah_tarian'] ?? '-'}-Dance Package',
                    ),
                  ),
                  if (tarian.isNotEmpty)
                    _BarisDetail(tr('Tarian', 'Dances'), tarian),
                  _BarisDetail(
                    tr('Lokasi', 'Location'),
                    lokasi.isEmpty ? '—' : lokasi,
                  ),
                  if (catatan.patokanLokasi case final patokan?)
                    _BarisDetail(tr('Patokan', 'Landmark'), patokan),
                  if (catatan.penanggungJawabLokasi case final pj?)
                    _BarisDetail(tr('Kontak Lokasi', 'Location Contact'), pj),
                  _BarisDetail(tr('Catatan', 'Notes'), catatan.catatan ?? '—'),
                  _JudulDetail(tr('Pembayaran', 'Payment')),
                  _BarisDetail(
                    tr('Metode', 'Method'),
                    CatatanPesanan.labelMetode(
                          catatan.metodePembayaran,
                          adaBukti: url != null,
                        ) ??
                        '—',
                  ),
                  _BarisDetail('Status', item.statusPembayaran),
                  _BarisDetail(
                    tr('Total', 'Total'),
                    _rupiah((item['harga'] as num?) ?? 0),
                    tebal: true,
                  ),
                  _BarisDetail(
                    tr('Dipesan', 'Ordered'),
                    waktu(item.dipesanPada),
                  ),
                  _BarisDetail(
                    tr('Bukti diunggah', 'Receipt uploaded'),
                    waktu(item.buktiDiunggahPada),
                  ),
                  if (item.dikonfirmasiPada != null)
                    _BarisDetail(
                      tr('Dikonfirmasi', 'Confirmed'),
                      waktu(item.dikonfirmasiPada),
                    ),
                  if (item.diputuskanPada != null)
                    _BarisDetail(
                      item.keputusan == KeputusanSanggar.ditolak
                          ? tr('Ditolak', 'Rejected')
                          : tr('Disetujui', 'Approved'),
                      waktu(item.diputuskanPada),
                    ),
                  if (item.alasanTolak != null)
                    _BarisDetail(tr('Alasan', 'Reason'), item.alasanTolak!),
                  _JudulDetail(tr('Bukti Transfer', 'Transfer Receipt')),
                  if (url == null)
                    Text(
                      tr(
                        'Pelanggan belum mengunggah bukti transfer.',
                        'The customer has not uploaded a transfer receipt yet.',
                      ),
                      style: const TextStyle(fontSize: 13, color: _Ui.inkSoft),
                    )
                  else
                    GestureDetector(
                      onTap: onLihatBukti,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        // Pratinjau di-decode seukuran kotak 220 dp; layar
                        // penuh (ketuk) memakai resolusi lebih tinggi.
                        child: SizedBox(
                          height: 220,
                          width: double.infinity,
                          child: GambarJaringan(
                            url,
                            latar: _Ui.canvas,
                            saatGagal: Container(
                              color: _Ui.canvas,
                              alignment: Alignment.center,
                              child: Text(
                                tr(
                                  'Bukti transfer tidak dapat ditampilkan',
                                  'Transfer receipt cannot be displayed',
                                ),
                                style: const TextStyle(color: _Ui.muted),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (item.isExpired ||
                (item.mulaiAcara != null &&
                    item.mulaiAcara!.isBefore(DateTime.now())))
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _Ui.line, width: 1)),
                ),
                child: Text(
                  tr(
                    'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
                    'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: _Ui.muted,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              )
            else if (item.keputusan == KeputusanSanggar.menunggu)
              Container(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _Ui.line)),
                ),
                child: TombolKeputusanPesanan(
                  memproses: false,
                  onSetujui: onSetujui,
                  onTolak: onTolak,
                ),
              )
            else if (item.perluKonfirmasiLunas)
              Container(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _Ui.line)),
                ),
                child: TombolKonfirmasiLunas(
                  memproses: false,
                  onPressed: onKonfirmasiLunas,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _JudulDetail extends StatelessWidget {
  const _JudulDetail(this.judul);

  final String judul;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        judul.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
          color: _Ui.muted,
        ),
      ),
    );
  }
}

class _BarisDetail extends StatelessWidget {
  const _BarisDetail(this.label, this.nilai, {this.aksi, this.tebal = false});

  final String label;
  final String nilai;
  final Widget? aksi;
  final bool tebal;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: _Ui.inkSoft),
            ),
          ),
          Expanded(
            child: Text(
              nilai,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: tebal ? FontWeight.w800 : FontWeight.w600,
                color: tebal ? _Ui.orangeDeep : _Ui.ink,
                height: 1.45,
              ),
            ),
          ),
          if (aksi != null) ...[const SizedBox(width: 10), aksi!],
        ],
      ),
    );
  }
}

/// Lembar alasan penolakan (wajib diisi).
class FormTolakPesanan extends StatefulWidget {
  const FormTolakPesanan({super.key, required this.item});

  final Map<String, dynamic> item;

  @override
  State<FormTolakPesanan> createState() => _FormTolakState();
}

class _FormTolakState extends State<FormTolakPesanan> {
  static const _pilihan = [
    'Jadwal sudah penuh',
    'Lokasi di luar jangkauan',
    'Bukti transfer tidak valid',
    'Paket tidak tersedia',
  ];

  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alasan = _controller.text.trim();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _Ui.line,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  tr('Tolak pesanan', 'Reject order'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    '${widget.item.kodePesanan} · '
                        '${widget.item['nama_pemesan'] ?? 'Pemesan'}. '
                        'Alasan ini ditampilkan kepada pelanggan.',
                    '${widget.item.kodePesanan} · ${widget.item['nama_pemesan'] ?? 'Booker'}. This reason is shown to the customer.',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    color: _Ui.inkSoft,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in _pilihan)
                      ChoiceChip(
                        label: Text(p),
                        selected: alasan == p,
                        onSelected: (_) {
                          _controller.text = p;
                          _controller.selection = TextSelection.collapsed(
                            offset: p.length,
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _controller,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 300,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: tr(
                      'Tulis alasan penolakan',
                      'Write the rejection reason',
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: alasan.isEmpty
                        ? null
                        : () => Navigator.pop(context, alasan),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _Ui.danger,
                      disabledBackgroundColor: _Ui.danger.withValues(
                        alpha: 0.35,
                      ),
                    ),
                    child: Text(tr('Tolak Pesanan', 'Reject Order')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bukti transfer layar penuh (bisa di-zoom).
class PenampilBuktiTransfer extends StatelessWidget {
  const PenampilBuktiTransfer({
    super.key,
    required this.item,
    required this.url,
  });

  final Map<String, dynamic> item;
  final String url;

  @override
  Widget build(BuildContext context) {
    final diunggah = item.buktiDiunggahPada;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: tr('Tutup', 'Close'),
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Bukti Transfer', 'Transfer Receipt'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              [
                item.kodePesanan,
                if (diunggah != null) _waktuLengkap(diunggah),
              ].join(' · '),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(
          // Decode 2x lebar layar: angka/teks bukti tetap tajam saat
          // diperbesar, tanpa men-decode foto kamera resolusi penuh.
          child: GambarJaringan(
            url,
            fit: BoxFit.contain,
            latar: Colors.black,
            skalaDecode: 2,
            kilau: false,
            saatGagal: Text(
              tr(
                'Bukti transfer tidak dapat ditampilkan',
                'Transfer receipt cannot be displayed',
              ),
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

/// Status sinkronisasi real-time di bilah atas: titik + teks.
class _IndikatorSinkron extends StatelessWidget {
  const _IndikatorSinkron({required this.aktif});

  final bool aktif;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: aktif
          ? tr(
              'Pesanan baru muncul otomatis',
              'New orders appear automatically',
            )
          : tr(
              'Menghubungkan pembaruan otomatis',
              'Connecting automatic updates',
            ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: aktif ? _Ui.orange : _Ui.muted,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              aktif ? 'Langsung' : tr('Menghubungkan', 'Connecting'),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _Ui.inkSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PemisahDaftar extends StatelessWidget {
  const _PemisahDaftar(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: _Ui.muted,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider(color: _Ui.line)),
        ],
      ),
    );
  }
}

// ============================================================
// KOMPONEN KURSUS
// ============================================================

// ============================================================
// KOMPONEN UMUM
// ============================================================

class _Kartu extends StatelessWidget {
  const _Kartu({required this.child, this.padding = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _Ui.line),
        boxShadow: _Ui.shadow,
      ),
      child: child,
    );
  }
}

class _TeksKosong extends StatelessWidget {
  const _TeksKosong(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 13, color: _Ui.inkSoft, height: 1.45),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.terakhir = false,
  });

  final String judul;
  final String keterangan;
  final VoidCallback onTap;
  final bool terakhir;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          border: terakhir
              ? null
              : const Border(bottom: BorderSide(color: _Ui.greyHairline)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: _Ui.charcoal,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    keterangan,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: _Ui.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Tab teks bergaris bawah (bukan pil). [rata] membagi lebar sama rata.
class _TabTeks<T> extends StatelessWidget {
  const _TabTeks({
    required this.pilihan,
    required this.label,
    required this.jumlah,
    required this.terpilih,
    required this.onPilih,
    this.rata = false,
  });

  final List<T> pilihan;
  final String Function(T) label;
  final int Function(T) jumlah;
  final T terpilih;
  final ValueChanged<T> onPilih;
  final bool rata;

  @override
  Widget build(BuildContext context) {
    Widget tab(T s) => InkWell(
      onTap: () => onPilih(s),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: s == terpilih ? _Ui.orange : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label(s),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: s == terpilih ? FontWeight.w800 : FontWeight.w600,
                color: s == terpilih ? _Ui.ink : _Ui.inkSoft,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(width: 7),
            _LencanaJumlah(jumlah(s), aktif: s == terpilih),
          ],
        ),
      ),
    );

    return Container(
      height: 50,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _Ui.line)),
      ),
      child: rata
          ? Row(children: [for (final s in pilihan) Expanded(child: tab(s))])
          : ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [for (final s in pilihan) tab(s)],
            ),
    );
  }
}

/// Angka penghitung di tab/saringan: jingga bila [aktif].
class _LencanaJumlah extends StatelessWidget {
  const _LencanaJumlah(this.jumlah, {required this.aktif});

  final int jumlah;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      constraints: const BoxConstraints(minWidth: 22),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: aktif ? _Ui.orange : _Ui.line,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        jumlah > 99 ? '99+' : '$jumlah',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          height: 1,
          color: aktif ? Colors.white : _Ui.inkSoft,
        ),
      ),
    );
  }
}

/// Saringan status: pil bergaris; yang terpilih berona jingga. Angka
/// "Menunggu" tetap jingga selama masih ada yang perlu diputuskan.
class _PilihanStatus extends StatelessWidget {
  const _PilihanStatus({
    required this.pilihan,
    required this.jumlah,
    required this.terpilih,
    required this.onPilih,
  });

  final List<SaringanPesanan> pilihan;
  final int Function(SaringanPesanan) jumlah;
  final SaringanPesanan terpilih;
  final ValueChanged<SaringanPesanan> onPilih;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          for (final s in pilihan)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () => onPilih(s),
                borderRadius: BorderRadius.circular(30),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s == terpilih ? _Ui.orangeTint : Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: s == terpilih ? _Ui.orange : _Ui.line,
                      width: s == terpilih ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: s == terpilih
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: s == terpilih ? _Ui.orangeDeep : _Ui.ink,
                        ),
                      ),
                      const SizedBox(width: 7),
                      _LencanaJumlah(
                        jumlah(s),
                        aktif:
                            s == terpilih ||
                            (s == SaringanPesanan.menunggu && jumlah(s) > 0),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kepala kelompok hari pesan di Pesanan Terbaru.
class _KepalaKelompok extends StatelessWidget {
  const _KepalaKelompok({required this.judul, this.keterangan});

  final String judul;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              judul,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _Ui.ink,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (keterangan != null)
            Text(
              keterangan!,
              style: const TextStyle(fontSize: 12.5, color: _Ui.muted),
            ),
        ],
      ),
    );
  }
}

class _Kosong extends StatelessWidget {
  const _Kosong({
    required this.judul,
    required this.pesan,
    required this.aksi,
    required this.onAksi,
  });

  final String judul;
  final String pesan;
  final String aksi;
  final VoidCallback onAksi;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 56, 40, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              judul,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _Ui.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              pesan,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: _Ui.inkSoft,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 22),
            OutlinedButton(onPressed: onAksi, child: Text(aksi)),
          ],
        ),
      ),
    );
  }
}
