import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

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
  // Aksen
  static const orange = Color(0xFFE87519);
  static const orangeDeep = Color(0xFFB94B0A);
  static const orangeSoft = Color(0xFFFFE5C7);
  static const orangeTint = Color(0xFFFFF3E8);
  static const yellow = Color(0xFFF2B84B);
  static const magenta = Color(0xFFB84D43);
  static const blue = Color(0xFF527A78);

  // Netral
  static const dark = Color(0xFF1B1A17);
  static const darkSoft = Color(0xFF2E2A26);
  static const ink = Color(0xFF16130F);
  static const inkSoft = Color(0xFF6B625B);
  static const muted = Color(0xFFA39A92);
  static const cream = Color(0xFFFFF8F1);
  static const creamDeep = Color(0xFFF5E9DC);
  static const canvas = Color(0xFFFAF8F5);
  static const field = Color(0xFFFCFAF7);
  static const grey = Color(0xFF6D625D);
  static const greyLight = Color(0xFFE9E1D9);
  static const line = Color(0xFFEFE9E3);
  static const white = Color(0xFFFFFFFF);
  static const danger = Color(0xFFB3261E);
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
    BoxShadow(color: Color(0x0A16130F), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0516130F), blurRadius: 3, offset: Offset(0, 1)),
  ];
}

class AppTheme {
  static const _fontFamily = 'sans-serif';

  static const _textTheme = TextTheme(
    displaySmall: TextStyle(
      fontSize: 32,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
      height: 1.15,
      color: AppColors.ink,
    ),
    headlineMedium: TextStyle(
      fontSize: 26,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
      height: 1.2,
      color: AppColors.ink,
    ),
    headlineSmall: TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.4,
      height: 1.25,
      color: AppColors.ink,
    ),
    titleLarge: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
      color: AppColors.ink,
    ),
    titleMedium: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.1,
      color: AppColors.ink,
    ),
    titleSmall: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: AppColors.ink,
    ),
    bodyLarge: TextStyle(fontSize: 15, height: 1.55, color: AppColors.ink),
    bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: AppColors.ink),
    bodySmall: TextStyle(
      fontSize: 12.5,
      height: 1.45,
      color: AppColors.inkSoft,
    ),
    labelLarge: TextStyle(
      fontSize: 14.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    ),
    labelMedium: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
      color: AppColors.muted,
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
    fontFamily: _fontFamily,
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
      surface: Colors.white,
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
      titleTextStyle: TextStyle(
        fontFamily: _fontFamily,
        color: AppColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),

    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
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
              : AppColors.muted,
          size: 23,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: _fontFamily,
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.ink : AppColors.muted,
        );
      }),
    ),

    cardTheme: CardThemeData(
      color: Colors.white,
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
          fontFamily: _fontFamily,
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
          fontFamily: _fontFamily,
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
          fontFamily: _fontFamily,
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
          fontFamily: _fontFamily,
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
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 14),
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
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: AppColors.orangeTint,
      disabledColor: AppColors.line,
      side: const BorderSide(color: AppColors.greyLight),
      shape: const StadiumBorder(),
      showCheckmark: false,
      labelStyle: const TextStyle(
        fontFamily: _fontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: _fontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.orangeDeep,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.orangeTint
              : Colors.white,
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
            fontFamily: _fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.ink,
      unselectedLabelColor: AppColors.muted,
      indicatorColor: AppColors.orange,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: AppColors.line,
      labelStyle: TextStyle(
        fontFamily: _fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: TextStyle(
        fontFamily: _fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    ),

    // ── Permukaan melayang ──
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Colors.white,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg + 2),
      ),
      titleTextStyle: const TextStyle(
        fontFamily: _fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
      contentTextStyle: const TextStyle(
        fontFamily: _fontFamily,
        fontSize: 14,
        height: 1.5,
        color: AppColors.inkSoft,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: const Color(0x2216130F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      actionTextColor: AppColors.orange,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      contentTextStyle: const TextStyle(
        fontFamily: _fontFamily,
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
        fontFamily: _fontFamily,
        fontSize: 12,
        color: Colors.white,
      ),
    ),

    // ── Kalender & jam (formulir booking) ──
    datePickerTheme: DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: Colors.white,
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
      backgroundColor: Colors.white,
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
        fontFamily: _fontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: _fontFamily,
        fontSize: 12.5,
        color: AppColors.inkSoft,
      ),
    ),
  );
}
