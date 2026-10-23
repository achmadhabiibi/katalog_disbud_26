import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_guard.dart';
import '../models/status_pesanan.dart';
import '../theme/app_theme.dart';
import '../services/auth_service.dart' show perubahanAkun;
import '../services/booking_events.dart';
import '../services/keranjang_service.dart';
import '../services/kontak_profil.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localized_text.dart';
import 'profile_menu_screen.dart';
import 'keranjang_screen.dart';
import 'pemusik_screen.dart';
import 'riwayat_pesanan_screen.dart';
import 'sanggar_screen.dart';
import 'ulasan_saya_screen.dart';
import '../widgets/language_flag.dart';

// ============================================================
// PROFIL (TATA LETAK ALA TOKOPEDIA)
// ============================================================
//
//   1. Header: avatar, nama, dan nomor HP (atau ajakan
//      "Tambah nomor HP" yang membuka Ubah Profil).
//   2. Transaksi: Belum Bayar / Menunggu / Disetujui / Selesai,
//      dihitung dari pesanan_group milik pelanggan dan diperbarui
//      real-time (pesanan_group & pesanan_item ada di publikasi
//      supabase_realtime, lihat migrasi 20260929000500).
//   3. Menu Lainnya: Keranjang, Sanggar / Pemusik, Favorit, Ulasan.
// ============================================================

/// Jumlah pesanan pelanggan per tahap Transaksi.
class _JumlahTransaksi {
  const _JumlahTransaksi({
    this.belumBayar = 0,
    this.menunggu = 0,
    this.disetujui = 0,
    this.selesai = 0,
  });

  static const kosong = _JumlahTransaksi();

  /// Pemetaan sama dengan Riwayat Pesanan ([StatusPesanan]): pesanan
  /// yang masih perlu bukti transfer dihitung "Belum Bayar", bukan
  /// "Menunggu"; pesanan yang ditolak sanggar tidak dihitung.
  factory _JumlahTransaksi.dari(List<Map<String, dynamic>> groups) {
    var belumBayar = 0, menunggu = 0, disetujui = 0, selesai = 0;
    for (final group in groups) {
      if (StatusPesanan.ditolakSanggar(group)) continue;
      if (StatusPesanan.perluBuktiTransfer(group)) {
        belumBayar++;
        continue;
      }
      switch (StatusPesanan.fromGroup(group)) {
        case StatusPesanan.menungguKonfirmasi:
          menunggu++;
        case StatusPesanan.disetujui:
          disetujui++;
        case StatusPesanan.selesai:
          selesai++;
      }
    }
    return _JumlahTransaksi(
      belumBayar: belumBayar,
      menunggu: menunggu,
      disetujui: disetujui,
      selesai: selesai,
    );
  }

  final int belumBayar;
  final int menunggu;
  final int disetujui;
  final int selesai;
}

class ProfileScreen extends StatefulWidget {
  final Future<void> Function(Locale locale)? onLanguageChanged;

  const ProfileScreen({super.key, this.onLanguageChanged});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  static const _background = Color(0xFFFFFAF4);
  static const _orange = Color(0xFFFF7A00);

  StreamSubscription<AuthState>? _authSub;

  // ============================================================
  // TRANSAKSI (REAL-TIME)
  // ============================================================

  final _transaksi = StreamController<_JumlahTransaksi>.broadcast();

  /// Nilai terakhir, jadi initialData StreamBuilder saat dibangun ulang.
  _JumlahTransaksi _jumlahTerakhir = _JumlahTransaksi.kosong;

  RealtimeChannel? _transaksiChannel;
  Timer? _transaksiDebounce;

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
    BookingEvents.bookingChanged.addListener(_jadwalkanMuatTransaksi);

    // Tab ini tetap hidup di IndexedStack: perbarui tampilan saat
    // tamu login/daftar dari mana pun, atau saat keluar.
    // Hanya saat akun berganti atau datanya diperbarui; tokenRefreshed
    // (tiap ~1 jam) tidak lagi membangun ulang tab & memuat transaksi.
    _authSub = perubahanAkun().listen(
      (_) {
        if (!mounted) return;
        setState(() {});
        _pantauTransaksi();
      },
      // Galat sesi (mis. refresh token saat offline) cukup dicatat.
      onError: (Object e) => debugPrint('[Profil] auth error: $e'),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    BookingEvents.bookingChanged.removeListener(_jadwalkanMuatTransaksi);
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
    if (state == AppLifecycleState.resumed && mounted) _muatTransaksi();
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
            .subscribe();
      } catch (e) {
        debugPrint('[Profil] Gagal berlangganan transaksi: $e');
      }
    }

    _muatTransaksi();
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
      _kirimJumlah(_JumlahTransaksi.kosong);
      return;
    }

    try {
      final rows = await client
          .from('pesanan_group')
          .select('id, status, pesanan_item(status, diputuskan_at)')
          .eq('user_id', uid);
      // Akun berganti selama memuat: hasil ini sudah basi.
      if (!mounted || client.auth.currentUser?.id != uid) return;
      _kirimJumlah(
        _JumlahTransaksi.dari(List<Map<String, dynamic>>.from(rows)),
      );
    } catch (e) {
      debugPrint('[Profil] Gagal memuat transaksi: $e');
    }
  }

  void _kirimJumlah(_JumlahTransaksi jumlah) {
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
  }

  Future<void> _bukaPesanan([StatusPesanan? filter]) => _bukaDenganLogin(
    tr('Masuk untuk memantau pesananmu.', 'Sign in to track your orders.'),
    RiwayatPesananScreen(filterAwal: filter),
  );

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

  void _bukaPusatBantuan() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.support_agent, color: _orange, size: 26),
                  const SizedBox(width: 10),
                  Text(
                    tr('Pusat Bantuan', 'Help Center'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                tr(
                  'Untuk sementara, hubungi admin melalui kontak layanan yang tersedia di aplikasi.',
                  'For now, contact the admin through the service contact available in the app.',
                ),
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  _bukaPesanan();
                },
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(tr('Lihat Status Pesanan', 'View Order Status')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pilihKatalog() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        Widget pilihan(IconData icon, String judul, Widget tujuan) {
          return ListTile(
            leading: Icon(icon, color: _orange),
            title: Text(
              judul,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: Colors.grey,
            ),
            onTap: () {
              Navigator.pop(sheetContext);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => tujuan),
              );
            },
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                pilihan(
                  Icons.theater_comedy_outlined,
                  tr('Sanggar Tari', 'Dance Studios'),
                  const SanggarScreen(),
                ),
                pilihan(
                  Icons.music_note_outlined,
                  tr('Pemusik', 'Musicians'),
                  const PemusikScreen(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: _background,

      // =========================================================
      // APP BAR
      // =========================================================
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        title: Text(
          l10n.translate('profileTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
        ),
        actions: [
          IconButton(
            tooltip: tr('Pusat Bantuan', 'Help Center'),
            onPressed: _bukaPusatBantuan,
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
      // BODY
      // =========================================================
      body: RefreshIndicator(
        onRefresh: () async {
          await _muatTransaksi();
          if (mounted) setState(() {});
        },

        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),

          children: [
            if (sudahLogin) _headerProfil() else _kartuTamu(),

            const SizedBox(height: 14),

            _kartuTransaksi(),

            const SizedBox(height: 14),

            _kartuMenuLainnya(),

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
                            color: _orange,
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
                          color: _orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add_circle_outline_rounded,
                              color: _orange,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              tr('Tambah nomor HP', 'Add phone number'),
                              style: const TextStyle(
                                color: _orange,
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
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.greyLight),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A1B1A17),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Selamat datang', 'Welcome'),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.dark,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Masuk untuk memesan pertunjukan, menyimpan keranjang, '
                  'memantau pesanan, dan memberi ulasan.',
              'Sign in to book performances, save your cart, track orders and write reviews.',
            ),
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.grey,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            onPressed: () => bukaLogin(context),
            child: Text(tr('Masuk', 'Sign In')),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => bukaLogin(context, daftar: true),
            child: Text(tr('Daftar Akun Baru', 'Create New Account')),
          ),
        ],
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
        color: _orange.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),

      child: const Icon(Icons.person_rounded, size: 33, color: _orange),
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
          foregroundColor: _orange,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          tr('Lihat Semua', 'See All'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
      child: StreamBuilder<_JumlahTransaksi>(
        stream: _transaksi.stream,
        initialData: _jumlahTerakhir,
        builder: (_, snapshot) {
          final jumlah = snapshot.data ?? _JumlahTransaksi.kosong;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ikonMenu(
                icon: Icons.account_balance_wallet_outlined,
                label: tr('Belum Bayar', 'Unpaid'),
                jumlah: jumlah.belumBayar,
                onTap: () => _bukaPesanan(StatusPesanan.menungguKonfirmasi),
              ),
              _ikonMenu(
                icon: Icons.hourglass_top_outlined,
                label: tr('Menunggu', 'Pending'),
                jumlah: jumlah.menunggu,
                onTap: () => _bukaPesanan(StatusPesanan.menungguKonfirmasi),
              ),
              _ikonMenu(
                icon: Icons.verified_outlined,
                label: tr('Disetujui', 'Approved'),
                jumlah: jumlah.disetujui,
                onTap: () => _bukaPesanan(StatusPesanan.disetujui),
              ),
              _ikonMenu(
                icon: Icons.task_alt_outlined,
                label: tr('Selesai', 'Completed'),
                jumlah: jumlah.selesai,
                onTap: () => _bukaPesanan(StatusPesanan.selesai),
              ),
            ],
          );
        },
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
          _ikonMenu(
            icon: Icons.storefront_outlined,
            label: tr('Sanggar / Pemusik', 'Studios / Musicians'),
            onTap: _pilihKatalog,
          ),
          _ikonMenu(
            icon: Icons.favorite_border_outlined,
            label: tr('Favorit', 'Favorites'),
            onTap: () => _bukaDenganLogin(
              tr(
                'Masuk untuk melihat favoritmu.',
                'Sign in to see your favorites.',
              ),
              const PemusikFavoritScreen(),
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
                label: Text(jumlah > 99 ? '99+' : '$jumlah'),
                backgroundColor: AppColors.danger,
                textColor: Colors.white,
                offset: const Offset(8, -6),
                child: Icon(icon, color: _orange, size: 27),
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
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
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
          color: selected ? const Color(0xFFFF7A00) : Colors.grey.shade200,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: RadioListTile<String>(
        value: locale.languageCode,
        activeColor: const Color(0xFFFF7A00),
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
