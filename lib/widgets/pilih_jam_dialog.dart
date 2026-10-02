import 'package:flutter/material.dart';

// ============================================================
// PEMILIH JAM 24 JAM (formulir booking)
// ============================================================
//
// Dialog jam bawaan Material yang dipaksa ke format 24 jam dan
// langsung terbuka di mode ketik (tanpa AM/PM), dengan warna
// jingga DisBud. Semua formulir booking memakai helper ini supaya
// tampilan dan label dialog seragam.
// ============================================================

const _jingga = Color(0xFFE0530A);
const _tinta = Color(0xFF1F2937);
const _bidang = Color(0xFFF3F4F6);

/// Membuka dialog jam 24 jam dengan input keyboard.
Future<TimeOfDay?> pilihJam24(
  BuildContext context, {
  required TimeOfDay initialTime,
  String helpText = 'Masukkan Jam (WIB)',
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    initialEntryMode: TimePickerEntryMode.input,
    helpText: helpText,
    cancelText: 'Batal',
    confirmText: 'Pilih Jam',
    hourLabelText: 'Jam',
    minuteLabelText: 'Menit',
    errorInvalidText: 'Masukkan jam 00–23 dan menit 00–59',
    builder: (context, child) {
      final theme = Theme.of(context);
      final radius = BorderRadius.circular(16);

      return MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              primary: _jingga,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _tinta,
            ),
            timePickerTheme: theme.timePickerTheme.copyWith(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: radius),
              helpTextStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: _jingga,
              ),
              hourMinuteShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              hourMinuteColor: WidgetStateColor.resolveWith(
                (s) => s.contains(WidgetState.selected) ? _jingga : _bidang,
              ),
              hourMinuteTextColor: WidgetStateColor.resolveWith(
                (s) => s.contains(WidgetState.selected) ? Colors.white : _tinta,
              ),
              dialHandColor: _jingga,
              dialBackgroundColor: _bidang,
              entryModeIconColor: _jingga,
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: _bidang,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _jingga, width: 2),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: theme.colorScheme.error),
                ),
              ),
              confirmButtonStyle: TextButton.styleFrom(
                foregroundColor: _jingga,
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              cancelButtonStyle: TextButton.styleFrom(foregroundColor: _tinta),
            ),
          ),
          child: child!,
        ),
      );
    },
  );
}

/// "19:00 WIB" — tampilan jam yang tidak bergantung locale/AM-PM.
String formatJamWib(TimeOfDay jam) {
  String dua(int n) => n.toString().padLeft(2, '0');
  return '${dua(jam.hour)}:${dua(jam.minute)} WIB';
}
