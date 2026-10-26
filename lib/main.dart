import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme/app_theme.dart';
import 'l10n/app_localizations.dart';
import 'l10n/localized_text.dart';

import 'admin/admin_dashboard_screen.dart';
import 'pengelola/dashboard_pemusik_screen.dart';
import 'pengelola/dashboard_sanggar_screen.dart';
import 'chat/chat_inbox_screen.dart';
import 'services/auth_service.dart' show AuthService, perubahanAkun;
import 'services/chat_service.dart';
import 'services/google_auth_service.dart';
import 'services/keranjang_service.dart';
import 'services/layanan_notifikasi.dart';
import 'services/navigasi_tab.dart';
import 'services/pemantau_status_pesanan.dart';
import 'services/sesi_aman.dart';
import 'widgets/batas_lebar_aplikasi.dart';
import 'widgets/ikon_navigasi.dart';
import 'widgets/rute_ringan.dart';
import 'auth/penjaga_admin.dart';
import 'auth/reset_password_screen.dart';

import 'screens/splash_page.dart';
import 'screens/home_screen.dart';
import 'screens/sanggar_screen.dart';
import 'screens/pemusik_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/riwayat_pesanan_screen.dart' show DetailPesananScreen;

final GlobalKey<EtalaseAppState> etalaseKey = GlobalKey<EtalaseAppState>();

// ============================================================
// NAVIGATOR KEY GLOBAL
// ============================================================

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Batas cache gambar ter-decode di RAM (bawaan Flutter 100 MB / 1000
  // gambar). Foto katalog sudah di-decode seukuran kartu (GambarJaringan),
  // jadi 64 MB cukup untuk beberapa layar; di HP RAM 2-3 GB ini mencegah
  // aplikasi ditutup sistem saat menggulir katalog panjang. Salinan di
  // disk (cached_network_image: maks. 200 berkas, 30 hari) tidak terhapus,
  // jadi gambar yang keluar dari cache ini cukup di-decode ulang.
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = 64 << 20
    ..maximumSize = 200;

  AppFonts.daftarkanLisensi();

  // Berjalan paralel selama layar peluncuran native (krem, sama dengan
  // SplashPage) masih tampil. Keduanya lokal: sesi dibaca dari penyimpanan
  // perangkat, tanpa menunggu jaringan; pengecekan peran akun dilakukan
  // SplashPage bersamaan dengan animasinya.
  const supabaseUrl = 'https://ywvhubrzcnwsrdbgozaq.supabase.co';
  final (_, prefs) = await (
    Supabase.initialize(
      url: supabaseUrl,
      // Kunci publishable memang untuk klien; akses data dijaga RLS.
      // Kunci secret / service_role tidak boleh ada di aplikasi.
      publishableKey: 'sb_publishable_f3gb7iUdHiiP81-WO4Hyyg_d_t9U6vt',
      // Sesi di Keystore/Keychain (Android/iOS), bukan SharedPreferences.
      authOptions: FlutterAuthClientOptions(
        localStorage: penyimpananSesi(supabaseUrl),
      ),
      // Bawaannya 0: satu putus koneksi sesaat ("ClientException: Failed
      // to fetch" di web) langsung menggagalkan unggahan. Dengan ini
      // storage_client mengulang upload otomatis saat ClientException.
      storageOptions: const StorageClientOptions(retryAttempts: 3),
    ),
    SharedPreferences.getInstance(),
  ).wait;

  final savedLanguage = prefs.getString('language_code') ?? 'id';

  // Notifikasi lokal (pesanan berhasil): disiapkan di latar, tanpa
  // menahan tampilan pertama dan tanpa dialog izin di awal.
  unawaited(LayananNotifikasi.inisialisasi());

  runApp(EtalaseApp(key: etalaseKey, initialLocale: Locale(savedLanguage)));
}

// =============================================================
// APP
// =============================================================

class EtalaseApp extends StatefulWidget {
  final Locale initialLocale;

  const EtalaseApp({super.key, required this.initialLocale});

  @override
  EtalaseAppState createState() => EtalaseAppState();
}

class EtalaseAppState extends State<EtalaseApp> {
  late Locale _locale;

  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();

    _locale = widget.initialLocale;

    _listenAuthChanges();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Locale get locale => _locale;

  // =========================================================
  // LISTEN AUTH STATE (PASSWORD RECOVERY)
  // =========================================================

  void _listenAuthChanges() {
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (data) {
        final event = data.event;

        debugPrint('AUTH STATE CHANGE: $event');

        // Semua jalur logout (profil, admin, pengelola) berakhir di sini:
        // hapus juga kredensial Google agar pemilih akun muncul lagi.
        if (event == AuthChangeEvent.signedOut) {
          unawaited(GoogleAuthService.keluar());
        }

        // Setiap login (email, Google native, redirect OAuth web): nama &
        // foto akun disalin ke public.profiles di latar.
        //
        // Navigasi setelah login sengaja TIDAK dilakukan di sini: layar
        // yang memulai login menentukan tujuannya sendiri (LoginScreen ->
        // dashboard sesuai peran atau kembali ke halaman asal; daftar
        // pemusik / akun sanggar lanjut ke langkah berikutnya). Pindah
        // halaman dari sini akan menabrak alur-alur itu.
        if (event == AuthChangeEvent.signedIn) {
          unawaited(AuthService().sinkronkanProfilPublik());
        }

        // Tautan reset dari email. Kode OTP yang diverifikasi di
        // ResetPasswordScreen juga memicu event ini; layar itu sudah
        // terbuka, jadi jangan buka yang kedua.
        if (event == AuthChangeEvent.passwordRecovery &&
            !ResetPasswordScreen.sedangTerbuka) {
          navigatorKey.currentState?.push(
            MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
          );
        }
      },
      onError: (error) {
        debugPrint('AUTH STATE ERROR: $error');
      },
    );
  }

  // =========================================================
  // CHANGE LANGUAGE
  // =========================================================

  Future<void> setLocale(Locale locale) async {
    if (locale.languageCode == _locale.languageCode) {
      return;
    }

    kodeBahasaAktif = locale.languageCode;

    setState(() {
      _locale = locale;
    });

    _bangunUlangSemua();

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('language_code', locale.languageCode);
  }

  /// tr() membaca [kodeBahasaAktif] tanpa BuildContext, jadi widget yang
  /// hanya memakai tr() tidak ikut dibangun ulang saat locale berganti.
  /// Tandai seluruh pohon (termasuk halaman di bawah rute aktif) agar
  /// semua teks langsung berganti tanpa memulai ulang aplikasi.
  void _bangunUlangSemua() {
    void tandai(Element el) {
      el.markNeedsBuild();
      el.visitChildren(tandai);
    }

    (context as Element).visitChildren(tandai);
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    // Teks di luar widget (lihat tr() di l10n/localized_text.dart).
    kodeBahasaAktif = _locale.languageCode;

    return MaterialApp(
      navigatorKey: navigatorKey,

      debugShowCheckedModeBanner: false,

      title: 'Katalog Disbud',

      // Selalu terang: mode gelap sistem / vendor (MIUI, ColorOS) tidak
      // boleh mengganti palet. Sisi Android: forceDarkAllowed=false di
      // android/app/src/main/res/values*/styles.xml.
      theme: AppTheme.theme,
      darkTheme: AppTheme.theme,
      themeMode: ThemeMode.light,

      locale: _locale,

      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      supportedLocales: const [Locale('id'), Locale('en')],

      // Web desktop: semua halaman dipusatkan dalam kolom maks. 1200 dp;
      // di HP/tablet tidak berubah (widgets/batas_lebar_aplikasi.dart).
      builder: (context, child) =>
          BatasLebarAplikasi(child: child ?? const SizedBox.shrink()),

      home: const SplashScreen(),

      // Rute pasca-login memakai transisi ringan (geser tanpa fade dua
      // halaman penuh); lihat widgets/rute_ringan.dart.
      onGenerateRoute: (settings) {
        final halaman = switch (settings.name) {
          '/home' => const MainScreen(),
          // Dashboard pengelola memeriksa perannya sendiri; dashboard
          // admin lewat penjaga (rute ini bisa dibuka dari URL web).
          '/admin' => const PenjagaAdmin(child: AdminDashboardScreen()),
          '/sanggar' => const DashboardSanggarScreen(),
          '/pemusik' => const DashboardPemusikScreen(),
          _ => null,
        };
        if (halaman == null) return null;
        return ruteRingan((_) => halaman, settings: settings);
      },
    );
  }
}

// =============================================================
// MAIN SCREEN
// =============================================================
//
// CATATAN PERUBAHAN:
// Scaffold di sini SEBELUMNYA punya AppBar sendiri (judul app +
// tombol bahasa) yang tampil di ATAS setiap tab. Masalahnya,
// HomeScreen (dan ProfileScreen) sudah punya header/AppBar
// sendiri-sendiri -- jadi judul & ikon bahasa selalu tampil
// DUA KALI bertumpuk (persis yang kamu lihat di screenshot
// sebelumnya). AppBar di sini dihapus total; setiap tab sekarang
// bertanggung jawab atas header-nya masing-masing.
// =============================================================

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int currentIndex = 0;
  StreamSubscription<AuthState>? _authSub;

  static const _tabSanggar = NavigasiTab.sanggar;

  // Tab dibangun saat pertama dikunjungi, lalu tetap hidup di
  // IndexedStack seperti sebelumnya. Tanpa ini kelima tab (beserta
  // query & listener-nya) dibangun di frame pertama MainScreen --
  // tepat saat transisi setelah login / splash.
  final Set<int> _tabDibangun = {0};

  void _pilihTab(int index) {
    setState(() {
      currentIndex = index;
      _tabDibangun.add(index);
    });
  }

  /// Tab yang diminta layar lain lewat NavigasiTab.buka.
  void _tabDiminta() {
    final tab = NavigasiTab.diminta.value;
    if (tab == null || !mounted) return;
    NavigasiTab.diminta.value = null;
    _pilihTab(tab);
  }

  /// true setelah transisi masuk MainScreen selesai: Detail Pesanan dari
  /// notifikasi baru dibuka sesudahnya, tidak menabrak animasi splash.
  bool _siapBukaPesanan = false;

  /// Notifikasi status pesanan diketuk (juga yang membuka aplikasi):
  /// buka Detail Pesanan-nya.
  void _bukaPesananDariNotifikasi() {
    final id = LayananNotifikasi.pesananDibuka.value;
    if (id == null || !mounted || !_siapBukaPesanan) return;
    LayananNotifikasi.pesananDibuka.value = null;
    // Sudah keluar akun: pesanan tidak bisa dibaca lagi (RLS).
    if (Supabase.instance.client.auth.currentUser == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailPesananScreen(pesananGroupId: id),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    NavigasiTab.diminta.addListener(_tabDiminta);
    LayananNotifikasi.pesananDibuka.addListener(_bukaPesananDariNotifikasi);
    _sinkronAkunNanti();
    // Hanya saat akun berganti (masuk/keluar), bukan tiap tokenRefreshed.
    _authSub = perubahanAkun().listen(
      (_) => _sinkronAkunNanti(),
      // Galat sesi (mis. refresh token saat offline) cukup dicatat; sesi
      // dicoba diperbarui lagi otomatis saat koneksi kembali.
      onError: (Object e) => debugPrint('[MainScreen] auth error: $e'),
    );
  }

  @override
  void dispose() {
    NavigasiTab.diminta.removeListener(_tabDiminta);
    LayananNotifikasi.pesananDibuka.removeListener(_bukaPesananDariNotifikasi);
    _authSub?.cancel();
    super.dispose();
  }

  /// Data yang mengikuti akun: badge chat belum dibaca, badge keranjang
  /// (kosong saat keluar, dimuat ulang saat masuk), dan notifikasi
  /// status pesanan (Disetujui / Selesai).
  ///
  /// Dimulai SETELAH transisi masuk MainScreen (dari splash / login)
  /// tuntas dan satu frame tergambar: query + langganan realtime ketiganya
  /// tidak lagi berebut frame dengan animasi peralihan setelah login.
  void _sinkronAkunNanti() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) async {
        if (!mounted) return;
        await tungguTransisiMasuk(context);
        if (!mounted) return;
        ChatService.pantauBelumDibaca();
        KeranjangService.segarkanJumlahKeranjang();
        PemantauStatusPesanan.pantau();
        _siapBukaPesanan = true;
        _bukaPesananDariNotifikasi();
      })
      // Dari listener akun bisa saja tidak ada frame terjadwal.
      ..scheduleFrame();
  }

  // =========================================================
  // CHANGE LANGUAGE
  // =========================================================

  Future<void> _changeLanguage(Locale locale) async {
    await etalaseKey.currentState?.setLocale(locale);
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final pages = [
      HomeScreen(onLanguageChanged: _changeLanguage),

      const SanggarScreen(),

      const PemusikScreen(),

      ChatInboxScreen(onJelajahi: () => _pilihTab(_tabSanggar)),

      ProfileScreen(onLanguageChanged: _changeLanguage),
    ];

    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: [
          for (final (i, page) in pages.indexed)
            _tabDibangun.contains(i) ? page : const SizedBox.shrink(),
        ],
      ),

      // =======================================================
      // BOTTOM NAVIGATION
      // =======================================================
      bottomNavigationBar: DecoratedBox(
        // Garis rambut + bayangan tipis: bar terasa ringan, tidak
        // seperti balok yang menutupi konten.
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
          boxShadow: [
            // Blur kecil: bar ini dilukis di atas Beranda yang digulir.
            BoxShadow(
              color: AppColors.shadowSoft,
              blurRadius: 8,
              offset: Offset(0, -2),
            ),
          ],
        ),

        child: SafeArea(
          top: false,
          // Ikon gambar assets/icons/ (widgets/ikon_navigasi.dart); tanda
          // aktifnya pendar emas pada ikon, jadi indikator pil dimatikan.
          child: NavigationBar(
            selectedIndex: currentIndex,
            indicatorColor: Colors.transparent,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),

            onDestinationSelected: _pilihTab,

            destinations: [
              for (final (i, (jenis, label)) in [
                (JenisIkon.beranda, l10n.translate('homeLabel')),
                (JenisIkon.sanggar, l10n.translate('sanggarLabel')),
                (JenisIkon.pemusik, l10n.translate('pemusikLabel')),
                (JenisIkon.chat, 'Chat'),
                (JenisIkon.profil, l10n.translate('profileLabel')),
              ].indexed)
                NavigationDestination(
                  icon: jenis == JenisIkon.chat
                      ? _ikonChat(aktif: currentIndex == i)
                      : IkonNavigasi(jenis, aktif: currentIndex == i),
                  label: label,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ikon tab Chat dengan badge jumlah pesan belum dibaca.
  Widget _ikonChat({required bool aktif}) {
    return ValueListenableBuilder<int>(
      valueListenable: ChatService.belumDibaca,
      builder: (context, jumlah, child) => Badge(
        isLabelVisible: jumlah > 0,
        backgroundColor: AppColors.orangeDeep,
        textColor: Colors.white,
        label: Text(jumlah > 99 ? '99+' : '$jumlah'),
        child: child,
      ),
      child: IkonNavigasi(JenisIkon.chat, aktif: aktif),
    );
  }
}
