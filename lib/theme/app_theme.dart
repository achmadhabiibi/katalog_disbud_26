import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

// ============================================================
// DESIGN SYSTEM
// ============================================================
//
// Satu sumber warna, tipografi, radius, dan bayangan untuk seluruh
// aplikasi. Aksen jingga/amber khas etalase dipadukan dengan
// hitam obsidian dan netral hangat; komponen Material mengikuti
// tema ini secara otomatis, jadi layar baru sebaiknya memakai
// widget bawaan (ElevatedButton, OutlinedButton, TextField, ...)
// tanpa gaya manual.
// ============================================================

class AppColors {
  // ── Palet inti ──────────────────────────────────────────────
  /// Aksen utama: Warm Heritage Orange.
  static const primary = Color(0xFFE0531D);

  /// Latar layar: putih gading hangat (tidak silau, tidak kusam).
  static const canvas = Color(0xFFFBF9F5);

  /// Kartu & permukaan: putih bersih dengan garis [border].
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFF0EFEA);

  /// Teks judul (arang gelap) & subjudul (abu batu).
  static const textPrimary = Color(0xFF1F2937);
  static const textSecondary = Color(0xFF6B7280);

  /// Ikon penunjuk ringan (chevron, ikon sekunder).
  static const textTertiary = Color(0xFF9CA3AF);

  /// Teks redup (hint, label tab/navigasi tidak aktif, keterangan kecil):
  /// abu hangat senada [muted], tapi kontras >= 4.5:1 (WCAG AA) di semua
  /// permukaan terang, termasuk [orangeTint]. [muted] sendiri hanya
  /// ~2.7:1, jadi khusus ikon/garis, bukan teks.
  static const textMuted = Color(0xFF766C64);

  // ── Aksen ───────────────────────────────────────────────────
  static const orange = primary;
  static const orangeDeep = Color(0xFFB94B0A);
  static const rust = Color(0xFF8F3F07);
  static const orangeSoft = Color(0xFFFFE5C7);
  static const orangeTint = Color(0xFFFFF3E8);

  /// Jingga untuk teks di atas permukaan gelap ([ink]): 6.3:1, sedangkan
  /// [orange] di atas [ink] hanya 3.8:1.
  static const orangeOnDark = Color(0xFFFF8A50);
  static const yellow = Color(0xFFF2B84B);
  static const magenta = Color(0xFFB84D43);
  static const blue = Color(0xFF527A78);

  // Aksen kategori katalog (ikon + latar lembutnya).
  static const violet = Color(0xFF673AB7);
  static const violetTint = Color(0xFFE9DEFF);
  static const info = Color(0xFF2E6FE0);
  static const infoTint = Color(0xFFEAF1FF);
  static const success = Color(0xFF1B8755);
  static const successTint = Color(0xFFDDF5E9);

  // ── Netral ──────────────────────────────────────────────────
  static const dark = Color(0xFF1B1A17);
  static const darkSoft = Color(0xFF2E2A26);
  static const ink = textPrimary;
  static const inkSoft = textSecondary;
  static const muted = Color(0xFFA39A92);
  static const cream = Color(0xFFFFF8F1);
  static const creamDeep = Color(0xFFF5E9DC);
  static const field = Color(0xFFFCFAF7);
  static const grey = Color(0xFF6D625D);
  static const greyLight = Color(0xFFE9E1D9);
  static const line = border;
  static const white = surface;
  static const danger = Color(0xFFB3261E);

  // ── Bayangan (arang transparan) ─────────────────────────────
  static const shadowSoft = Color(0x0A1F2937); // 4%
  static const shadow = Color(0x0F1F2937); // 6%
  static const shadowStrong = Color(0x1F1F2937); // 12%

  // ── Di atas foto (banner) ───────────────────────────────────
  static const scrim = Color(0xE016130F);
  static const scrimSoft = Color(0x5516130F);
  static const scrimWarm = Color(0x662A1405);
  static const onImage = Color(0xDBFFFFFF);
  static const onImageLine = Color(0x1AFFFFFF);
}

class AppRadius {
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;
}

class AppShadow {
  /// Bayangan kartu: lembut dan lebar, bukan gelap dan tajam.
  static const card = [
    BoxShadow(
      color: AppColors.shadowSoft,
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
    BoxShadow(color: Color(0x051F2937), blurRadius: 3, offset: Offset(0, 1)),
  ];
}

// ============================================================
// HURUF
// ============================================================
//
// Dibundel di assets/fonts (subset Latin dari Google Fonts, statis per
// ketebalan; lihat pubspec), bukan diunduh saat berjalan: tampil benar
// sejak frame pertama dan saat offline, tanpa teks "melompat" ketika
// huruf selesai diunduh. Ketebalan 800/900 ikut dibundel karena dipakai
// gaya teks di layar-layar.
//
//   judul  Plus Jakarta Sans  display, headline, titleLarge, AppBar, dialog
//   isi    Inter              body, label, tombol, input, dan semua
//                             TextStyle di layar (lewat DefaultTextStyle)
// ============================================================

class AppFonts {
  static const judul = 'PlusJakartaSans';
  static const isi = 'Inter';

  /// Lisensi OFL kedua huruf, tampil di halaman lisensi (showLicensePage).
  static void daftarkanLisensi() {
    LicenseRegistry.addLicense(() async* {
      for (final (nama, berkas) in const [
        ('Inter', 'assets/fonts/OFL-Inter.txt'),
        ('Plus Jakarta Sans', 'assets/fonts/OFL-PlusJakartaSans.txt'),
      ]) {
        yield LicenseEntryWithLineBreaks([
          nama,
        ], await rootBundle.loadString(berkas));
      }
    });
  }
}

class AppTheme {
  // Skala teks. Ketebalan 400 / 500 / 600 / 700. Tinggi baris dibuat
  // eksplisit: nilai title* & label* sama dengan bawaan Material 3 yang
  // selama ini berlaku, jadi tinggi teks tidak berubah. Gaya tanpa
  // fontFamily memakai Inter (ThemeData.fontFamily).
  static const _textTheme = TextTheme(
    displayLarge: TextStyle(
      fontFamily: AppFonts.judul,
      fontWeight: FontWeight.w700,
      color: AppColors.ink,
    ),
    displayMedium: TextStyle(
      fontFamily: AppFonts.judul,
      fontWeight: FontWeight.w700,
      color: AppColors.ink,
    ),
    displaySmall: TextStyle(
      fontFamily: AppFonts.judul,
      fontSize: 32,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.8,
      height: 1.15,
      color: AppColors.ink,
    ),
    headlineLarge: TextStyle(
      fontFamily: AppFonts.judul,
      fontWeight: FontWeight.w700,
      color: AppColors.ink,
    ),
    headlineMedium: TextStyle(
      fontFamily: AppFonts.judul,
      fontSize: 26,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.6,
      height: 1.2,
      color: AppColors.ink,
    ),
    headlineSmall: TextStyle(
      fontFamily: AppFonts.judul,
      fontSize: 22,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      height: 1.25,
      color: AppColors.ink,
    ),
    titleLarge: TextStyle(
      fontFamily: AppFonts.judul,
      fontSize: 18,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
      height: 1.27,
      color: AppColors.ink,
    ),
    // titleMedium/Small tetap Inter: dipakai komponen mirip input
    // (DropdownButton) dan judul kecil di daftar.
    titleMedium: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.1,
      height: 1.5,
      color: AppColors.ink,
    ),
    titleSmall: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      height: 1.43,
      color: AppColors.ink,
    ),
    bodyLarge: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 1.55,
      color: AppColors.ink,
    ),
    bodyMedium: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.5,
      color: AppColors.ink,
    ),
    bodySmall: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: AppColors.inkSoft,
    ),
    labelLarge: TextStyle(
      fontSize: 14.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
      height: 1.43,
    ),
    labelMedium: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      height: 1.33,
    ),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
      height: 1.45,
      color: AppColors.textMuted,
    ),
  );

  static final _buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.md),
  );

  static OutlineInputBorder _inputBorder(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static ThemeData theme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: AppFonts.isi,
    textTheme: _textTheme,
    scaffoldBackgroundColor: AppColors.canvas,
    splashFactory: InkRipple.splashFactory,
    visualDensity: VisualDensity.standard,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.orange,
      brightness: Brightness.light,
      primary: AppColors.orange,
      onPrimary: Colors.white,
      primaryContainer: AppColors.orangeTint,
      onPrimaryContainer: AppColors.orangeDeep,
      secondary: AppColors.orangeDeep,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkSoft,
      outline: AppColors.greyLight,
      outlineVariant: AppColors.line,
      error: AppColors.danger,
    ),

    // ── Transisi halaman: fade-forward di Android, geser di iOS ──
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),

    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.canvas,
      foregroundColor: AppColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      // height 1.2 = tinggi baris alami huruf sistem (Roboto) sebelumnya;
      // tinggi alami Plus Jakarta Sans ~6% lebih besar.
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.judul,
        color: AppColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.2,
      ),
    ),

    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.orangeTint,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      height: 70,
      elevation: 0,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        return IconThemeData(
          color: states.contains(WidgetState.selected)
              ? AppColors.orangeDeep
              : AppColors.textMuted,
          size: 23,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: AppFonts.isi,
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.ink : AppColors.textMuted,
        );
      }),
    ),

    cardTheme: CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: const BorderSide(color: AppColors.line),
      ),
    ),

    // ── Tombol ──
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.orange.withValues(alpha: 0.35),
        disabledForegroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.transparent,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: _buttonShape,
        textStyle: const TextStyle(
          fontFamily: AppFonts.isi,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 52),
        shape: _buttonShape,
        textStyle: const TextStyle(
          fontFamily: AppFonts.isi,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        side: const BorderSide(color: AppColors.greyLight, width: 1.2),
        shape: _buttonShape,
        textStyle: const TextStyle(
          fontFamily: AppFonts.isi,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.orangeDeep,
        shape: _buttonShape,
        textStyle: const TextStyle(
          fontFamily: AppFonts.isi,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: AppColors.ink),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.orange,
      foregroundColor: Colors.white,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
    ),

    // ── Form ──
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
      labelStyle: const TextStyle(color: AppColors.inkSoft, fontSize: 14),
      floatingLabelStyle: const TextStyle(
        color: AppColors.orangeDeep,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: AppColors.muted,
      suffixIconColor: AppColors.muted,
      border: _inputBorder(AppColors.greyLight),
      enabledBorder: _inputBorder(AppColors.greyLight),
      focusedBorder: _inputBorder(AppColors.orange, 1.4),
      errorBorder: _inputBorder(AppColors.danger),
      focusedErrorBorder: _inputBorder(AppColors.danger, 1.4),
      disabledBorder: _inputBorder(AppColors.line),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.orange,
      selectionColor: AppColors.orange.withValues(alpha: 0.2),
      selectionHandleColor: AppColors.orange,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.orange : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.orange
            : AppColors.muted,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.orange
            : AppColors.greyLight,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),

    // ── Pilihan & tab ──
    chipTheme: const ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.orangeTint,
      disabledColor: AppColors.line,
      side: BorderSide(color: AppColors.greyLight),
      shape: StadiumBorder(),
      showCheckmark: false,
      labelStyle: TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.orangeDeep,
      ),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.orangeTint
              : AppColors.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.orangeDeep
              : AppColors.inkSoft,
        ),
        side: WidgetStateProperty.all(
          const BorderSide(color: AppColors.greyLight),
        ),
        textStyle: WidgetStateProperty.all(
          const TextStyle(
            fontFamily: AppFonts.isi,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.ink,
      unselectedLabelColor: AppColors.textMuted,
      indicatorColor: AppColors.orange,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: AppColors.line,
      labelStyle: TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    ),

    // ── Permukaan melayang ──
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: AppColors.surface,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg + 2),
      ),
      titleTextStyle: const TextStyle(
        fontFamily: AppFonts.judul,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: AppColors.ink,
      ),
      contentTextStyle: const TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 14,
        height: 1.5,
        color: AppColors.inkSoft,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: AppColors.shadowStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      actionTextColor: AppColors.orangeOnDark,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      contentTextStyle: const TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 13.5,
        height: 1.4,
        color: Colors.white,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 12,
        color: Colors.white,
      ),
    ),

    // ── Kalender & jam (formulir booking) ──
    datePickerTheme: DatePickerThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: AppColors.surface,
      headerForegroundColor: AppColors.ink,
      dividerColor: AppColors.line,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg + 2),
      ),
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Colors.white
            : AppColors.orangeDeep,
      ),
      todayBorder: const BorderSide(color: AppColors.orange),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.orange : null,
      ),
      confirmButtonStyle: TextButton.styleFrom(
        foregroundColor: AppColors.orangeDeep,
      ),
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: AppColors.inkSoft,
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: AppColors.surface,
      dialBackgroundColor: AppColors.canvas,
      dialHandColor: AppColors.orange,
      hourMinuteColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.orangeTint
            : AppColors.canvas,
      ),
      hourMinuteTextColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.orangeDeep
            : AppColors.ink,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg + 2),
      ),
      confirmButtonStyle: TextButton.styleFrom(
        foregroundColor: AppColors.orangeDeep,
      ),
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: AppColors.inkSoft,
      ),
    ),

    // ── Lain-lain ──
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.orange,
      linearTrackColor: AppColors.line,
      circularTrackColor: Colors.transparent,
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.line,
      thickness: 1,
      space: 1,
    ),
    dividerColor: AppColors.line,
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      iconColor: AppColors.inkSoft,
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: AppFonts.isi,
        fontSize: 12.5,
        color: AppColors.inkSoft,
      ),
    ),
  );
}
