import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme/app_theme.dart';
import 'l10n/app_localizations.dart';

import 'admin/admin_dashboard_screen.dart';
import 'pengelola/dashboard_sanggar_screen.dart';
import 'chat/chat_inbox_screen.dart';
import 'services/chat_service.dart';
import 'auth/reset_password_screen.dart';

import 'screens/splash_page.dart';
import 'screens/home_screen.dart';
import 'screens/sanggar_screen.dart';
import 'screens/pemusik_screen.dart';
import 'screens/profile_screen.dart';

final GlobalKey<EtalaseAppState> etalaseKey = GlobalKey<EtalaseAppState>();

// ============================================================
// NAVIGATOR KEY GLOBAL
// ============================================================

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://ywvhubrzcnwsrdbgozaq.supabase.co',
    publishableKey: 'sb_publishable_f3gb7iUdHiiP81-WO4Hyyg_d_t9U6vt',
  );

  final prefs = await SharedPreferences.getInstance();

  final savedLanguage = prefs.getString('language_code') ?? 'id';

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

        if (event == AuthChangeEvent.passwordRecovery) {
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

    setState(() {
      _locale = locale;
    });

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('language_code', locale.languageCode);
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,

      debugShowCheckedModeBanner: false,

      title: 'Etalase Seni & Budaya Jakarta',

      theme: AppTheme.theme,

      locale: _locale,

      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      supportedLocales: const [Locale('id'), Locale('en')],

      home: const SplashScreen(),

      routes: {
        '/home': (_) => const MainScreen(),

        '/admin': (_) => const AdminDashboardScreen(),

        '/sanggar': (_) => const DashboardSanggarScreen(),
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

  static const _tabSanggar = 1;

  @override
  void initState() {
    super.initState();
    // Badge chat belum dibaca mengikuti sesi: mulai saat login,
    // berhenti saat keluar.
    ChatService.pantauBelumDibaca();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen(
      (_) => ChatService.pantauBelumDibaca(),
    );
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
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

      ChatInboxScreen(
        onJelajahi: () => setState(() => currentIndex = _tabSanggar),
      ),

      ProfileScreen(onLanguageChanged: _changeLanguage),
    ];

    return Scaffold(
      body: IndexedStack(index: currentIndex, children: pages),

      // =======================================================
      // BOTTOM NAVIGATION
      // =======================================================
      bottomNavigationBar: DecoratedBox(
        // Garis rambut + bayangan tipis: bar terasa ringan, tidak
        // seperti balok yang menutupi konten.
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.line)),
          boxShadow: [
            BoxShadow(
              color: Color(0x0816130F),
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),

        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: currentIndex,

            onDestinationSelected: (index) {
              setState(() {
                currentIndex = index;
              });
            },

            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),

                selectedIcon: const Icon(Icons.home_rounded),

                label: l10n.translate('homeLabel'),
              ),

              NavigationDestination(
                icon: const Icon(Icons.theater_comedy_outlined),

                selectedIcon: const Icon(Icons.theater_comedy_rounded),

                label: l10n.translate('sanggarLabel'),
              ),

              NavigationDestination(
                icon: const Icon(Icons.music_note_outlined),

                selectedIcon: const Icon(Icons.music_note_rounded),

                label: l10n.translate('pemusikLabel'),
              ),

              NavigationDestination(
                icon: _ikonChat(Icons.chat_bubble_outline_rounded),
                selectedIcon: _ikonChat(Icons.chat_bubble_rounded),
                label: 'Chat',
              ),

              NavigationDestination(
                icon: const Icon(Icons.person_outlined),

                selectedIcon: const Icon(Icons.person_rounded),

                label: l10n.translate('profileLabel'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ikon tab Chat dengan badge jumlah pesan belum dibaca.
  Widget _ikonChat(IconData icon) {
    return ValueListenableBuilder<int>(
      valueListenable: ChatService.belumDibaca,
      builder: (context, jumlah, child) => Badge(
        isLabelVisible: jumlah > 0,
        backgroundColor: AppColors.orangeDeep,
        textColor: Colors.white,
        label: Text(jumlah > 99 ? '99+' : '$jumlah'),
        child: child,
      ),
      child: Icon(icon),
    );
  }
}
