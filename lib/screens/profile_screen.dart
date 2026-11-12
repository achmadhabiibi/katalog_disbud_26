import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_guard.dart';
import '../auth/register_pemusik_screen.dart';
import '../models/status_partner.dart';
import '../models/status_pesanan.dart';
import '../pengelola/dashboard_pemusik_screen.dart';
import '../pengelola/dashboard_sanggar_screen.dart';
import '../services/auth_service.dart' show AuthService, perubahanAkun;
import '../services/booking_events.dart';
import '../services/keranjang_service.dart';
import '../services/kontak_profil.dart';
import '../services/layanan_notifikasi.dart';
import '../services/pesanan_dilihat.dart';
import '../services/verifikasi_partner_service.dart';
import '../services/whatsapp_helper.dart';
import '../theme/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localized_text.dart';
import 'profile_menu_screen.dart';
import 'daftar_alamat_screen.dart';
import 'daftar_pengelola_screen.dart';
import 'keranjang_screen.dart';
import 'pusat_bantuan_screen.dart';
import 'riwayat_pesanan_screen.dart';
import 'sanggar_claim_screen.dart';
import 'ulasan_saya_screen.dart';
import '../utils/foto_sanggar.dart';
import '../widgets/kartu_verifikasi_partner.dart';
import '../widgets/language_flag.dart';
import '../widgets/rekomendasi_katalog.dart';
import '../widgets/tombol_gradien.dart';

// ============================================================
// PROFIL (TATA LETAK ALA TOKOPEDIA)
// ============================================================
//
// Sudah login:
//   1. Header: avatar, nama, dan nomor HP (atau ajakan
//      "Tambah nomor HP" yang membuka Ubah Profil).
//   2. Transaksi: Belum Bayar / Menunggu / Disetujui / Selesai,
//      dihitung dari pesanan_group milik pelanggan dan diperbarui
//      real-time (pesanan_group & pesanan_item ada di publikasi
//      supabase_realtime, lihat migrasi 20260929000500). Di bawahnya
//      satu pesanan berjalan terbaru + "Transaksi lainnya".
//   3. Menu Lainnya: Keranjang, Daftar Pengelola, Alamat, Ulasan.
//
// Tamu (belum login): kartu manfaat + "Masuk atau Daftar" dan banner
// Daftar Pengelola.
//
// Keduanya diakhiri rekomendasi sanggar & pemusik (grid 2 kolom).
// ============================================================

/// Ringkasan pesanan pelanggan untuk kartu Transaksi (badge merah) dan
/// pesanan yang masih berjalan (kartu pesanan aktif):
///
///   Belum Bayar, Menunggu, Disetujui  jumlah pesanan aktif di tahap itu
///                                     (selalu tampil selama > 0)
///   Selesai                           pesanan selesai yang belum dilihat
///                                     (PesananDilihat); hilang begitu
///                                     ikon Selesai diketuk
class _RingkasanTransaksi {
  const _RingkasanTransaksi({
    this.belumBayar = 0,
    this.menunggu = 0,
    this.disetujui = 0,
    this.selesai = 0,
    this.terbaru,
  });

  static const kosong = _RingkasanTransaksi();

  /// Tahap tiap pesanan dari [PesananDilihat.tahap] (sama dengan Riwayat
  /// Pesanan): pesanan yang masih perlu bukti transfer masuk "Belum
  /// Bayar"; yang ditolak sanggar atau dibatalkan tidak dihitung.
  /// [groups] urut terbaru dulu, jadi pesanan aktif pertama yang ditemui
  /// adalah yang terbaru.
  factory _RingkasanTransaksi.dari(
    List<Map<String, dynamic>> groups, {
    int bookingBelumBayar = 0,
    int bookingMenunggu = 0,
    int bookingDisetujui = 0,
    int bookingSelesai = 0,
  }) {
    final total = {for (final t in TahapTransaksi.values) t: 0};
    Map<String, dynamic>? terbaru;
    for (final group in groups) {
      final tahap = PesananDilihat.tahap(group);
      if (tahap == null) continue;
      total[tahap] = total[tahap]! + 1;
      if (tahap != TahapTransaksi.selesai) terbaru ??= group;
    }
    return _RingkasanTransaksi(
      belumBayar: total[TahapTransaksi.belumBayar]! + bookingBelumBayar,
      menunggu: total[TahapTransaksi.menunggu]! + bookingMenunggu,
      disetujui: total[TahapTransaksi.disetujui]! + bookingDisetujui,
      // Pesanan selesai menumpuk terus: hanya yang baru selesai.
      selesai: PesananDilihat.hitung(groups)[TahapTransaksi.selesai]! + bookingSelesai,
      terbaru: terbaru,
    );
  }

  final int belumBayar;
  final int menunggu;
  final int disetujui;
  final int selesai;

  /// Satu pesanan Menunggu / Disetujui terbaru (beserta item &
  /// penyedianya); null bila tidak ada pesanan yang masih berjalan.
  final Map<String, dynamic>? terbaru;
}

class ProfileScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const ProfileScreen({super.key, this.onLanguageChanged});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _authSub;

  // ============================================================
  // TRANSAKSI (REAL-TIME)
  // ============================================================

  final _transaksi = StreamController<_RingkasanTransaksi>.broadcast();

  /// Nilai terakhir, jadi initialData StreamBuilder saat dibangun ulang.
  _RingkasanTransaksi _jumlahTerakhir = _RingkasanTransaksi.kosong;

  /// Pesanan terakhir dimuat; badge dihitung ulang dari sini saat ada
  /// pesanan yang ditandai dilihat (di sini atau di Riwayat Pesanan).
  List<Map<String, dynamic>> _groupsTerakhir = const [];

  int _bookingBelumBayar = 0;
  int _bookingMenunggu = 0;
  int _bookingDisetujui = 0;
  int _bookingSelesai = 0;

  void _hitungUlangBadge() => _kirimJumlah(
        _RingkasanTransaksi.dari(
          _groupsTerakhir,
          bookingBelumBayar: _bookingBelumBayar,
          bookingMenunggu: _bookingMenunggu,
          bookingDisetujui: _bookingDisetujui,
          bookingSelesai: _bookingSelesai,
        ),
      );

  /// "Mungkin kamu suka ini" (tamu & akun login); dimuat sekali saat
  /// pertama ditampilkan.
  late final Future<List<Rekomendasi>> _rekomendasi = muatRekomendasi(maks: 6);

  RealtimeChannel? _transaksiChannel;
  Timer? _transaksiDebounce;

  // ============================================================
  // PERAN PENGELOLA PEMUSIK
  // ============================================================

  /// Pemusik yang dikelola akun ini ({id, nama_musisi}: user_roles role
  /// 'pemusik' + pemusik_id, lihat AuthService.pemusikKelolaan); null
  /// bila bukan pengelola pemusik. Menentukan "Kelola Pemusik" vs
  /// "Daftar Pengelola" di Menu Lainnya.
  Map<String, dynamic>? _pemusikKelolaan;

  // ============================================================
  // STATUS PENGAJUAN PARTNER (RUANG TUNGGU VERIFIKASI)
  // ============================================================

  /// Status pendaftaran mitra (Sanggar / Pemusik). Bila ada pengajuan aktif
  /// (pending / rejected / approved), tata letak pembeli biasa digantikan
  /// oleh Kartu Ruang Tunggu Verifikasi.
  PartnerApplication? _partnerApplication;

  Future<void> _muatStatusPartner() async {
    final uid = sudahLogin ? Supabase.instance.client.auth.currentUser?.id : null;
    if (uid == null) {
      if (_partnerApplication != null) {
        setState(() => _partnerApplication = null);
      }
      return;
    }

    try {
      final app = await VerifikasiPartnerService.getLatestPartnerApplication(
        targetUserId: uid,
      );
      if (!mounted || Supabase.instance.client.auth.currentUser?.id != uid) {
        return;
      }
      if (_partnerApplication?.id != app.id ||
          _partnerApplication?.status != app.status ||
          _partnerApplication?.tipe != app.tipe) {
        setState(() => _partnerApplication = app);
      }
    } catch (e) {
      debugPrint('[Profil] Gagal memuat status partner: $e');
    }
  }

  Future<void> _muatPeran() async {
    final uid = sudahLogin
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    // Tidak pernah melempar; null bila bukan pengelola / gagal dicek.
    final kelolaan = uid == null ? null : await AuthService().pemusikKelolaan();
    // Akun berganti selama memuat: hasil ini sudah basi.
    if (!mounted || Supabase.instance.client.auth.currentUser?.id != uid) {
      return;
    }
    if (kelolaan?['id'] != _pemusikKelolaan?['id']) {
      setState(() => _pemusikKelolaan = kelolaan);
    }
  }

  User? get user => Supabase.instance.client.auth.currentUser;

  String get userName {
    final metadata = user?.userMetadata;

    if (metadata != null) {
      final nama =
          metadata['nama'] ?? metadata['name'] ?? metadata['full_name'];

      if (nama != null && nama.toString().trim().isNotEmpty) {
        return nama.toString();
      }
    }

    return AppLocalizations.of(context).translate('notLoggedIn');
  }

  String get avatarUrl {
    final metadata = user?.userMetadata;

    return metadata?['avatar_url']?.toString() ??
        metadata?['picture']?.toString() ??
        '';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pantauTransaksi();
    _muatPeran();
    _muatStatusPartner();
    BookingEvents.bookingChanged.addListener(_jadwalkanMuatTransaksi);
    PesananDilihat.versi.addListener(_hitungUlangBadge);
    BookingEvents.statusPesanan.addListener(_terapkanStatusLokal);

    // Tab ini tetap hidup di IndexedStack: perbarui tampilan saat
    // tamu login/daftar dari mana pun, atau saat keluar.
    // Hanya saat akun berganti atau datanya diperbarui; tokenRefreshed
    // (tiap ~1 jam) tidak lagi membangun ulang tab & memuat transaksi.
    _authSub = perubahanAkun().listen(
      (_) {
        if (!mounted) return;
        setState(() {});
        _pantauTransaksi();
        _muatPeran();
        _muatStatusPartner();
      },
      // Galat sesi (mis. refresh token saat offline) cukup dicatat.
      onError: (Object e) => debugPrint('[Profil] auth error: $e'),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    BookingEvents.bookingChanged.removeListener(_jadwalkanMuatTransaksi);
    PesananDilihat.versi.removeListener(_hitungUlangBadge);
    BookingEvents.statusPesanan.removeListener(_terapkanStatusLokal);
    _authSub?.cancel();
    _transaksiDebounce?.cancel();
    _tutupChannelTransaksi();
    _transaksi.close();
    super.dispose();
  }

  /// Kembali ke aplikasi: muat ulang, karena pembaruan real-time bisa
  /// terlewat selama aplikasi di latar belakang.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _muatTransaksi();
      _muatStatusPartner();
    }
  }

  void _tutupChannelTransaksi() {
    final lama = _transaksiChannel;
    _transaksiChannel = null;
    if (lama != null) Supabase.instance.client.removeChannel(lama);
  }

  /// Berlangganan perubahan pesanan akun yang sedang login, lalu
  /// muat jumlah awalnya. Dipanggil ulang setiap kali akun berganti.
  void _pantauTransaksi() {
    _tutupChannelTransaksi();

    final client = Supabase.instance.client;
    final uid = sudahLogin ? client.auth.currentUser?.id : null;

    if (uid != null) {
      try {
        _transaksiChannel = client
            .channel('profil-transaksi-$uid')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'pesanan_group',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'user_id',
                value: uid,
              ),
              callback: (_) => _jadwalkanMuatTransaksi(),
            )
            // Sanggar menyetujui/menolak per item tanpa selalu mengubah
            // status group. RLS membatasi ke baris yang boleh dibaca.
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'pesanan_item',
              callback: (_) => _jadwalkanMuatTransaksi(),
            )
            // Mendengarkan perubahan pada tabel bookings (Supabase Realtime)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'bookings',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'user_id',
                value: uid,
              ),
              callback: (payload) {
                _tanganiPerubahanBooking(payload);
                _jadwalkanMuatTransaksi();
              },
            )
            .subscribe();
      } catch (e) {
        debugPrint('[Profil] Gagal berlangganan transaksi: $e');
      }
    }

    _muatTransaksi();
  }

  void _tanganiPerubahanBooking(PostgresChangePayload payload) {
    try {
      final newRec = payload.newRecord;
      if (newRec.isEmpty) return;

      final oldStatus =
          payload.oldRecord['status']?.toString().toLowerCase().trim();
      final newStatus =
          newRec['status']?.toString().toLowerCase().trim() ?? '';
      if (oldStatus != null && oldStatus == newStatus) return;

      final target = newRec['package_name']?.toString().trim() ??
          newRec['customer_name']?.toString().trim() ??
          '';
      final namaLabel = target.isNotEmpty ? ' untuk $target' : '';

      String? pesan;
      if (newStatus == 'approved' || newStatus == 'disetujui') {
        pesan = tr(
          'Pesanan Anda$namaLabel telah disetujui!',
          'Your order$namaLabel has been approved!',
        );
      } else if (newStatus == 'completed' || newStatus == 'selesai') {
        pesan = tr(
          'Pesanan Anda$namaLabel telah selesai!',
          'Your order$namaLabel has been completed!',
        );
      } else if (newStatus == 'waiting_confirmation' ||
          newStatus == 'menunggu_konfirmasi') {
        pesan = tr(
          'Bukti transfer$namaLabel sedang menunggu konfirmasi.',
          'Payment proof$namaLabel is waiting for confirmation.',
        );
      } else if (newStatus == 'rejected' || newStatus == 'ditolak') {
        pesan = tr(
          'Pesanan Anda$namaLabel telah ditolak.',
          'Your order$namaLabel was rejected.',
        );
      }

      if (pesan != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(
                    Icons.notifications_active,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      pesan,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.primary,
              duration: const Duration(seconds: 4),
            ),
          );
        }

        unawaited(
          LayananNotifikasi.tampilkanKustom(
            judul: tr('Status Pesanan Diperbarui', 'Order Status Updated'),
            isi: pesan,
            payload: 'pesanan:${newRec['id']}',
          ),
        );
      }
    } catch (e) {
      debugPrint('[Profil] Gagal menangani perubahan booking: $e');
    }
  }

  /// Beberapa perubahan beruntun (group + item) cukup dimuat sekali.
  void _jadwalkanMuatTransaksi() {
    _transaksiDebounce?.cancel();
    _transaksiDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _muatTransaksi();
    });
  }

  Future<void> _muatTransaksi() async {
    // Jumlah keranjang dibaca langsung dari KeranjangService.jumlahItem.
    if (sudahLogin) unawaited(KeranjangService.segarkanJumlahKeranjang());

    final client = Supabase.instance.client;
    final uid = sudahLogin ? client.auth.currentUser?.id : null;
    if (uid == null) {
      _groupsTerakhir = const [];
      _bookingBelumBayar = 0;
      _bookingMenunggu = 0;
      _bookingDisetujui = 0;
      _bookingSelesai = 0;
      _kirimJumlah(_RingkasanTransaksi.kosong);
      return;
    }

    // 1. Ambil hitungan status dari tabel bookings
    int bBelumBayar = 0;
    int bMenunggu = 0;
    int bDisetujui = 0;
    int bSelesai = 0;
    try {
      final bRows = await client
          .from('bookings')
          .select('id, status')
          .eq('user_id', uid);

      for (final row in bRows) {
        final st = row['status']?.toString().toLowerCase().trim() ?? '';
        if (st == 'pending_payment' ||
            st == 'pending' ||
            st == 'menunggu_pembayaran') {
          bBelumBayar++;
        } else if (st == 'waiting_confirmation' ||
            st == 'menunggu_konfirmasi') {
          bMenunggu++;
        } else if (st == 'approved' ||
            st == 'disetujui' ||
            st == 'dibayar') {
          bDisetujui++;
        } else if (st == 'completed' || st == 'selesai') {
          bSelesai++;
        }
      }
    } catch (e) {
      debugPrint('[Profil] Gagal memuat status bookings: $e');
    }
    _bookingBelumBayar = bBelumBayar;
    _bookingMenunggu = bMenunggu;
    _bookingDisetujui = bDisetujui;
    _bookingSelesai = bSelesai;

    Future<List<Map<String, dynamic>>> muat(String kolom) async {
      final rows = await client
          .from('pesanan_group')
          .select(kolom)
          .eq('user_id', uid)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    }

    try {
      // Satu query untuk hitungan tahap dan kartu pesanan aktif (nama,
      // foto penyedia, paket), terbaru dulu.
      List<Map<String, dynamic>> groups;
      try {
        groups = await muat(
          'id, status, created_at, total_harga, '
          'pesanan_item(status, diputuskan_at, jumlah_tarian, '
          'sanggar(nama_sanggar, foto_url), '
          'pemusik(nama_musisi, foto_url), '
          'komunitas:komunitas_pemusik(nama_komunitas, foto_url), '
          'pesanan_item_tarian(nama_tarian))',
        );
      } on PostgrestException catch (e) {
        // Mis. relasi / kolom penyedia tidak dikenali: badge tetap
        // dihitung dari kolom status saja (kartu pesanan aktif tanpa foto).
        debugPrint('[Profil] Query transaksi lengkap gagal: ${e.message}');
        groups = await muat(
          'id, status, created_at, total_harga, '
          'pesanan_item(status, diputuskan_at, jumlah_tarian)',
        );
      }
      await PesananDilihat.siapkan(groups);
      // Akun berganti selama memuat: hasil ini sudah basi.
      if (!mounted || client.auth.currentUser?.id != uid) return;
      _groupsTerakhir = groups;
      _hitungUlangBadge();
    } catch (e) {
      debugPrint('[Profil] Gagal memuat transaksi: $e');
    }
  }

  void _kirimJumlah(_RingkasanTransaksi jumlah) {
    if (!mounted || _transaksi.isClosed) return;
    _jumlahTerakhir = jumlah;
    _transaksi.add(jumlah);
  }

  // ============================================================
  // NAVIGASI
  // ============================================================

  /// Buka [tujuan]; tamu diminta masuk dulu dengan [alasan].
  Future<void> _bukaDenganLogin(String alasan, Widget tujuan) async {
    if (!await pastikanLogin(context, alasan: alasan)) return;
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => tujuan));
    if (mounted) {
      _muatTransaksi();
    }
  }

  Future<void> _bukaPesanan([TahapTransaksi? tab]) => _bukaDenganLogin(
    tr('Masuk untuk memantau pesananmu.', 'Sign in to track your orders.'),
    RiwayatPesananScreen(filterAwal: tab),
  );

  /// Ikon status Transaksi: buka Riwayat Pesanan di tab [tahap]. Pesanan
  /// di tahap itu ditandai dilihat; untuk Selesai badge-nya (jumlah yang
  /// belum dilihat) langsung hilang, sedangkan badge tahap aktif tetap
  /// menghitung pesanan yang masih berjalan.
  void _bukaTahap(TahapTransaksi tahap) {
    unawaited(PesananDilihat.tandai(_groupsTerakhir, {tahap}));
    _bukaPesanan(tahap);
  }

  /// Pesanan diubah pelanggan (mis. dibatalkan di Detail Pesanan):
  /// terapkan ke data terakhir sekarang juga; muat ulang menyusul lewat
  /// BookingEvents.bookingChanged.
  void _terapkanStatusLokal() {
    if (BookingEvents.terapkan(
      _groupsTerakhir,
      BookingEvents.statusPesanan.value,
    )) {
      _hitungUlangBadge();
    }
  }

  Future<void> _bukaUbahProfil() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
    // Nama/nomor HP baru dibaca dari metadata akun.
    if (mounted) setState(() {});
  }

  Future<void> _bukaPengaturan() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SettingsScreen(onLanguageChanged: widget.onLanguageChanged),
      ),
    );
    if (mounted) setState(() {});
  }

  // ============================================================
  // NAVIGASI RUANG TUNGGU VERIFIKASI MITRA
  // ============================================================

  Future<void> _bukaDetailPengajuanPartner(PartnerApplication app) async {
    if (app.tipe == PartnerType.sanggar) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SanggarClaimScreen()),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RegisterPemusikScreen()),
      );
    }
    if (mounted) {
      _muatStatusPartner();
      _muatPeran();
    }
  }

  Future<void> _hubungiAdminPusat(PartnerApplication app) async {
    final pesan = tr(
      'Halo Admin Pusat Dinas Kebudayaan, saya ingin menanyakan status ${app.tipe.labelSingkat} saya (${app.entityName}).',
      'Hello Central Admin, I would like to inquire about the status of my ${app.tipe.labelSingkat} (${app.entityName}).',
    );
    final berhasil = await WhatsAppHelper.launchWhatsApp(
      '6281286458884',
      message: pesan,
    );
    if (!berhasil && mounted) {
      await bukaKontakKami(context);
    }
  }

  Future<void> _bukaPerbaikanPengajuanPartner(PartnerApplication app) async {
    if (app.tipe == PartnerType.sanggar) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SanggarClaimScreen()),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RegisterPemusikScreen()),
      );
    }
    if (mounted) {
      _muatStatusPartner();
      _muatPeran();
    }
  }

  Future<void> _bukaDashboardPartner(PartnerApplication app) async {
    if (app.tipe == PartnerType.sanggar) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DashboardSanggarScreen()),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DashboardPemusikScreen(pemusikId: app.pemusikId),
        ),
      );
    }
    if (mounted) {
      _muatStatusPartner();
      _muatPeran();
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: AppColors.canvas,

      // =========================================================
      // APP BAR
      // =========================================================
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        elevation: 0,
        title: Text(
          l10n.translate('profileTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
        ),
        actions: [
          IconButton(
            tooltip: tr('Pusat Bantuan', 'Help Center'),
            // Lembar Kontak Kami: WhatsApp admin + pintasan FAQ.
            onPressed: () => bukaKontakKami(context),
            icon: const Icon(Icons.headset_mic_outlined, size: 23),
          ),
          IconButton(
            tooltip: tr('Pengaturan', 'Settings'),
            onPressed: _bukaPengaturan,
            icon: const Icon(Icons.settings_outlined, size: 23),
          ),
          const SizedBox(width: 4),
        ],
      ),

      // =========================================================
      // BODY (RESPONSIF MAKS. 640PX UNTUK MOBILE & WEB DESKTOP)
      // =========================================================
      body: RefreshIndicator(
        onRefresh: () async {
          await (_muatTransaksi(), _muatPeran(), _muatStatusPartner()).wait;
          if (mounted) setState(() {});
        },

        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),

              children: [
                if (sudahLogin) ...[
                  _headerProfil(),
                  const SizedBox(height: 14),
                  if (_partnerApplication != null && !_partnerApplication!.isNone) ...[
                    // RUANG TUNGGU VERIFIKASI MITRA
                    // Menggantikan menu buyer biasa selama proses verifikasi / approval
                    KartuVerifikasiPartner(
                      application: _partnerApplication!,
                      onLihatDetail: () =>
                          _bukaDetailPengajuanPartner(_partnerApplication!),
                      onHubungiAdmin: () =>
                          _hubungiAdminPusat(_partnerApplication!),
                      onPerbaiki: () =>
                          _bukaPerbaikanPengajuanPartner(_partnerApplication!),
                      onMasukDashboard: () =>
                          _bukaDashboardPartner(_partnerApplication!),
                    ),
                  ] else ...[
                    // TATA LETAK PELANGGAN BIASA (status == 'none')
                    _kartuTransaksi(),
                    const SizedBox(height: 14),
                    _kartuMenuLainnya(),
                    const SizedBox(height: 26),
                    BagianRekomendasi(
                      data: _rekomendasi,
                      judul: tr('Mungkin kamu suka ini', 'You might like these'),
                      subjudul: tr(
                        'Sanggar tari dan pemusik pilihan di Katalog Disbud',
                        'Selected dance studios and musicians on Katalog Disbud',
                      ),
                      grid: true,
                      // ListView sudah berjarak 16 dari tepi.
                      jarakTepi: 0,
                    ),
                  ],
                ] else ...[
                  // Tamu: tanpa Transaksi & Menu Lainnya (semuanya butuh akun).
                  _kartuTamu(),
                  const SizedBox(height: 14),
                  _bannerPengelola(),
                  const SizedBox(height: 26),
                  BagianRekomendasi(
                    data: _rekomendasi,
                    judul: tr('Mungkin kamu suka ini', 'You might like these'),
                    subjudul: tr(
                      'Sanggar tari dan pemusik pilihan di Katalog Disbud',
                      'Selected dance studios and musicians on Katalog Disbud',
                    ),
                    grid: true,
                    // ListView sudah berjarak 16 dari tepi.
                    jarakTepi: 0,
                  ),
                ],

                const SizedBox(height: 28),

                Center(
                  child: Text(
                    l10n.translate('appTitle'),
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // HEADER PROFIL
  // ============================================================

  Widget _headerProfil() {
    final nomor = KontakProfil.nomor;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _bukaUbahProfil,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              _avatar(),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 6),

                    if (nomor != null)
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              nomor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.verified_rounded,
                            color: AppColors.primary,
                            size: 15,
                          ),
                        ],
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add_circle_outline_rounded,
                              color: AppColors.primary,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              tr('Tambah nomor HP', 'Add phone number'),
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              const Icon(Icons.chevron_right_rounded, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // KARTU TAMU
  // ============================================================

  Widget _kartuTamu() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.greyLight),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Selamat datang!', 'Welcome!'),
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: AppColors.dark,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Masuk untuk memesan pertunjukan, memantau pesanan, dan '
                  'memberi ulasan.',
              'Sign in to book performances, track orders and write reviews.',
            ),
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.grey,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          // Ketiga kartu setinggi kartu tertinggi (IntrinsicHeight +
          // stretch); isi tiap kartu memakai slot teks tetap 2 baris.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _manfaat(
                  icon: Icons.event_available_outlined,
                  judul: tr('Pemesanan Mudah', 'Easy Booking'),
                  isi: tr(
                    'Pesan dalam beberapa langkah',
                    'Book in a few steps',
                  ),
                ),
                const SizedBox(width: 8),
                _manfaat(
                  icon: Icons.theater_comedy_outlined,
                  judul: tr('Katalog Lengkap', 'Full Catalog'),
                  isi: tr(
                    'Sanggar tari & pemusik',
                    'Dance studios & musicians',
                  ),
                ),
                const SizedBox(width: 8),
                _manfaat(
                  icon: Icons.verified_outlined,
                  judul: tr('Ulasan Asli', 'Real Reviews'),
                  isi: tr('Dari pemesan sebelumnya', 'From past customers'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Satu pintu: layar login juga menyediakan pendaftaran akun.
          TombolGradien(
            onPressed: () => bukaLogin(context),
            height: 50,
            child: Text(
              tr('Masuk atau Daftar', 'Sign In or Register'),
              style: const TextStyle(fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }

  static const _gayaJudulManfaat = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
    height: 1.25,
  );

  static const _gayaIsiManfaat = TextStyle(
    fontSize: 10.5,
    color: AppColors.inkSoft,
    height: 1.3,
  );

  /// Satu manfaat di kartu tamu: ikon, judul, keterangan singkat. Judul
  /// dan keterangan masing-masing menempati slot setinggi 2 baris (ikut
  /// skala huruf), jadi ikon, judul, dan keterangan ketiga kartu sejajar
  /// walau panjang teksnya berbeda.
  Widget _manfaat({
    required IconData icon,
    required String judul,
    required String isi,
  }) {
    final skala = MediaQuery.textScalerOf(context);
    double duaBaris(TextStyle gaya) =>
        skala.scale(gaya.fontSize!) * gaya.height! * 2;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
        decoration: BoxDecoration(
          color: AppColors.orangeTint,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.orangeDeep, size: 22),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: duaBaris(_gayaJudulManfaat),
              child: Center(
                child: Text(
                  judul,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _gayaJudulManfaat,
                ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: duaBaris(_gayaIsiManfaat),
              child: Text(
                isi,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _gayaIsiManfaat,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Banner promo untuk tamu: ajakan mendaftar sebagai pengelola (Daftar
  /// Pengelola tidak ada di Pengaturan, dan Menu Lainnya disembunyikan
  /// untuk tamu).
  Widget _bannerPengelola() {
    return Material(
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        // Jingga tua: teks putih tetap kontras (bukan jingga terang).
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.orangeDeep, AppColors.rust],
          ),
        ),
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const DaftarPengelolaScreen()),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'Punya sanggar atau grup musik?',
                    'Run a dance studio or music group?',
                  ),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr(
                    'Tampil di katalog dan terima pesanan pertunjukan '
                        'langsung dari aplikasi.',
                    'Get listed in the catalog and receive performance '
                        'bookings right from the app.',
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr('Daftar Pengelola', 'Become a Manager'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.orangeDeep,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: AppColors.orangeDeep,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // AVATAR
  // ============================================================

  Widget _avatar() {
    if (avatarUrl.isNotEmpty) {
      return ClipOval(
        child: SizedBox(
          width: 60,
          height: 60,
          child: GambarJaringan(avatarUrl, saatGagal: _defaultAvatar()),
        ),
      );
    }

    return _defaultAvatar();
  }

  Widget _defaultAvatar() {
    return Container(
      width: 60,
      height: 60,

      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),

      child: const Icon(
        Icons.person_rounded,
        size: 33,
        color: AppColors.primary,
      ),
    );
  }

  // ============================================================
  // KARTU TRANSAKSI
  // ============================================================

  Widget _kartuTransaksi() {
    return _kartu(
      judul: tr('Transaksi', 'Transactions'),
      aksi: TextButton(
        onPressed: _bukaPesanan,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          tr('Lihat Semua', 'See All'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
      child: StreamBuilder<_RingkasanTransaksi>(
        stream: _transaksi.stream,
        initialData: _jumlahTerakhir,
        builder: (_, snapshot) {
          final jumlah = snapshot.data ?? _RingkasanTransaksi.kosong;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _barisStatus(jumlah),
              // Tidak ada pesanan berjalan: bagian ini tidak ditampilkan.
              if (jumlah.terbaru case final terbaru?) ...[
                const SizedBox(height: 12),
                _barisPesananAktif(terbaru),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _barisStatus(_RingkasanTransaksi jumlah) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ikonMenu(
          icon: Icons.account_balance_wallet_outlined,
          label: tr('Belum Bayar', 'Unpaid'),
          jumlah: jumlah.belumBayar,
          onTap: () => _bukaTahap(TahapTransaksi.belumBayar),
        ),
        _ikonMenu(
          icon: Icons.hourglass_top_outlined,
          label: tr('Menunggu', 'Pending'),
          jumlah: jumlah.menunggu,
          onTap: () => _bukaTahap(TahapTransaksi.menunggu),
        ),
        _ikonMenu(
          icon: Icons.verified_outlined,
          label: tr('Disetujui', 'Approved'),
          jumlah: jumlah.disetujui,
          onTap: () => _bukaTahap(TahapTransaksi.disetujui),
        ),
        _ikonMenu(
          icon: Icons.task_alt_outlined,
          label: tr('Selesai', 'Completed'),
          jumlah: jumlah.selesai,
          onTap: () => _bukaTahap(TahapTransaksi.selesai),
        ),
      ],
    );
  }

  /// Pesanan berjalan terbaru (kiri) + "Transaksi lainnya" (kanan).
  /// Tinggi baris mengikuti isi kartu (IntrinsicHeight), bukan angka
  /// tetap, jadi teks besar tidak membuat kartu meluap.
  Widget _barisPesananAktif(Map<String, dynamic> group) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _KartuPesananAktif(
              group: group,
              onTap: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DetailPesananScreen(
                      pesananGroupId: group['id'].toString(),
                    ),
                  ),
                );
                if (result == true && mounted) {
                  _muatTransaksi();
                }
              },
            ),
          ),
          const SizedBox(width: 10),
          _kartuTransaksiLainnya(),
        ],
      ),
    );
  }

  Widget _kartuTransaksiLainnya() {
    return SizedBox(
      width: 92,
      child: Material(
        color: AppColors.orangeTint,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: _bukaPesanan,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: AppColors.orangeDeep,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr('Transaksi lainnya', 'Other transactions'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: AppColors.orangeDeep,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // KARTU MENU LAINNYA
  // ============================================================

  Widget _kartuMenuLainnya() {
    return _kartu(
      judul: tr('Menu Lainnya', 'More Menu'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<int>(
            valueListenable: KeranjangService.jumlahItem,
            builder: (_, jumlahKeranjang, _) => _ikonMenu(
              icon: Icons.shopping_cart_outlined,
              label: tr('Keranjang Saya', 'My Cart'),
              jumlah: sudahLogin ? jumlahKeranjang : 0,
              onTap: () => _bukaDenganLogin(
                tr(
                  'Masuk untuk melihat keranjangmu.',
                  'Sign in to see your cart.',
                ),
                const KeranjangScreen(),
              ),
            ),
          ),
          // Pengelola pemusik: langsung ke Dashboard Pemusik. Selain itu
          // satu-satunya pintu pendaftaran pengelola (tidak lagi di
          // Pengaturan); layar tujuan melayani tamu maupun akun login.
          if (_pemusikKelolaan?['id']?.toString() case final pemusikId?)
            _ikonMenu(
              icon: Icons.queue_music_outlined,
              label: tr('Kelola Pemusik', 'Manage Musician'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DashboardPemusikScreen(pemusikId: pemusikId),
                ),
              ),
            )
          else
            _ikonMenu(
              icon: Icons.storefront_outlined,
              label: tr('Daftar Pengelola', 'Become a Manager'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const DaftarPengelolaScreen(),
                ),
              ),
            ),
          _ikonMenu(
            icon: Icons.location_on_outlined,
            label: tr('Alamat Saya', 'My Addresses'),
            onTap: () => _bukaDenganLogin(
              tr(
                'Masuk untuk mengelola alamatmu.',
                'Sign in to manage your addresses.',
              ),
              const DaftarAlamatScreen(),
            ),
          ),
          _ikonMenu(
            icon: Icons.rate_review_outlined,
            label: tr('Ulasan Saya', 'My Reviews'),
            onTap: () => _bukaDenganLogin(
              tr(
                'Masuk untuk melihat ulasanmu.',
                'Sign in to see your reviews.',
              ),
              const UlasanSayaScreen(),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // KOMPONEN
  // ============================================================

  Widget _kartu({required String judul, Widget? aksi, required Widget child}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 32,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    judul,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ?aksi,
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.only(right: 8), child: child),
        ],
      ),
    );
  }

  /// Ikon + label dalam satu kolom; badge jumlah tampil bila > 0.
  Widget _ikonMenu({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    int jumlah = 0,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(
            children: [
              Badge(
                isLabelVisible: jumlah > 0,
                label: Text(
                  jumlah > 99 ? '99+' : '$jumlah',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                backgroundColor: AppColors.danger,
                textColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                offset: const Offset(8, -6),
                child: Icon(icon, color: AppColors.primary, size: 27),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.25,
                  color: Colors.grey.shade800,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// KARTU PESANAN AKTIF
// ============================================================

/// Pesanan berjalan terbaru di kartu Transaksi: foto penyedia, badge
/// tahap, nama penyedia + paket, dan total harga. Tingginya mengikuti
/// isi; setiap baris teks satu baris dengan elipsis.
class _KartuPesananAktif extends StatelessWidget {
  const _KartuPesananAktif({required this.group, required this.onTap});

  final Map<String, dynamic> group;
  final VoidCallback onTap;

  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  List<Map<String, dynamic>> get _items =>
      List<Map<String, dynamic>>.from(group['pesanan_item'] ?? []);

  static String _namaPenyedia(Map<String, dynamic> item) =>
      item['sanggar']?['nama_sanggar']?.toString() ??
      item['pemusik']?['nama_musisi']?.toString() ??
      item['komunitas']?['nama_komunitas']?.toString() ??
      tr('Penyedia', 'Provider');

  static String _judulPaket(Map<String, dynamic> item) {
    if (item['sanggar'] == null) {
      return tr('Layanan Pertunjukan', 'Performance Service');
    }
    final jumlah =
        item['jumlah_tarian'] ??
        List<dynamic>.from(item['pesanan_item_tarian'] ?? []).length;
    return tr('Paket $jumlah Tarian', 'Package of $jumlah Dances');
  }

  /// Label tahap ringkas, sama dengan badge Detail Pesanan.
  ({String label, Color warna, Color latar}) get _badge {
    final tahap = StatusPesanan.fromGroup(group);
    final label = StatusPesanan.perluBuktiTransfer(group)
        ? tr('Menunggu pembayaran', 'Awaiting payment')
        : switch (tahap) {
            StatusPesanan.menungguKonfirmasi => tr(
              'Menunggu konfirmasi',
              'Awaiting confirmation',
            ),
            StatusPesanan.disetujui => tr('Disetujui', 'Approved'),
            StatusPesanan.selesai => tr('Selesai', 'Completed'),
          };
    return (label: label, warna: tahap.color, latar: tahap.tint);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final pertama = items.firstOrNull ?? const <String, dynamic>{};
    final foto = urlFotoValid(
      pertama['sanggar']?['foto_url'] ??
          pertama['pemusik']?['foto_url'] ??
          pertama['komunitas']?['foto_url'],
    );
    final penyedia = {for (final item in items) _namaPenyedia(item)}.toList();
    final judul = switch (penyedia.length) {
      0 => tr('Pesanan', 'Order'),
      1 => penyedia.first,
      _ => '${penyedia.first} +${penyedia.length - 1}',
    };
    final badge = _badge;
    final total = (group['total_harga'] as num?) ?? 0;
    final cadangan = Container(
      color: AppColors.orangeTint,
      alignment: Alignment.center,
      child: Icon(
        pertama['sanggar'] != null
            ? Icons.theater_comedy_outlined
            : Icons.music_note_outlined,
        color: AppColors.orange,
        size: 24,
      ),
    );

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: foto.isEmpty
                      ? cadangan
                      : GambarJaringan(foto, saatGagal: cadangan),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badge.latar,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: badge.warna,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      judul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    if (items.isNotEmpty)
                      Text(
                        _judulPaket(pertama),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      // Harga 0 = ditentukan penyedia (lihat Checkout).
                      total > 0
                          ? _rupiah.format(total)
                          : tr('Harga menyusul', 'Price to follow'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.orangeDeep,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// LANGUAGE SCREEN
// ============================================================

class LanguageScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const LanguageScreen({super.key, this.onLanguageChanged});

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  bool saving = false;

  Future<void> _selectLanguage(Locale locale) async {
    if (saving) return;

    setState(() => saving = true);

    try {
      await widget.onLanguageChanged?.call(locale);

      if (!mounted) return;

      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('languageChanged'))),
      );

      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selected = Localizations.localeOf(context).languageCode;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        elevation: 0,
        title: Text(
          l10n.translate('languageTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            l10n.translate('languageTitle'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          RadioGroup<String>(
            groupValue: selected,
            onChanged: saving
                ? (_) {}
                : (val) {
                    if (val != null) {
                      _selectLanguage(Locale(val));
                    }
                  },
            child: Column(
              children: [
                _languageTile(
                  context,
                  locale: const Locale('id'),
                  title: l10n.translate('languageIndonesian'),
                  selected: selected == 'id',
                ),
                _languageTile(
                  context,
                  locale: const Locale('en'),
                  title: l10n.translate('languageEnglish'),
                  selected: selected == 'en',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _languageTile(
    BuildContext context, {
    required Locale locale,
    required String title,
    required bool selected,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? AppColors.primary : Colors.grey.shade200,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: RadioListTile<String>(
        value: locale.languageCode,
        activeColor: AppColors.primary,
        title: Row(
          children: [
            LanguageFlag(languageCode: locale.languageCode),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
