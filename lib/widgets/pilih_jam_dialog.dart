import 'package:flutter/material.dart';
import '../l10n/localized_text.dart';

// ============================================================
// PEMILIH JAM 24 JAM (formulir booking)
// ============================================================
//
// Dialog jam bawaan Material yang dipaksa ke format 24 jam dan
// langsung terbuka di mode ketik (tanpa AM/PM), dengan warna
// jingga DisBud. Kolom jam/menit otomatis terblok penuh saat
// difokus, jadi angka baru langsung menimpa angka lama tanpa
// perlu menghapus dulu. Semua formulir booking memakai helper ini
// supaya tampilan dan label dialog seragam.
// ============================================================

const _jingga = Color(0xFFE0530A);
const _jinggaMuda = Color(0xFFFDEEE5);
const _tinta = Color(0xFF1F2937);
const _bidang = Color(0xFFF3F4F6);

/// Latar kolom jam/menit: jingga muda saat aktif, abu muda saat tidak.
/// Teks selalu [_tinta], jadi angka tetap terbaca di kedua latar.
final _latarKolom = WidgetStateColor.resolveWith(
  (s) => s.contains(WidgetState.focused) || s.contains(WidgetState.selected)
      ? _jinggaMuda
      : _bidang,
);

/// Membuka dialog jam 24 jam dengan input keyboard.
Future<TimeOfDay?> pilihJam24(
  BuildContext context, {
  required TimeOfDay initialTime,
  String? helpText,
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    initialEntryMode: TimePickerEntryMode.input,
    helpText: helpText ?? tr('Masukkan Jam (WIB)', 'Enter Time (WIB)'),
    cancelText: tr('Batal', 'Cancel'),
    confirmText: tr('Pilih Jam', 'Select Time'),
    hourLabelText: tr('Jam', 'Hour'),
    minuteLabelText: tr('Menit', 'Minute'),
    errorInvalidText: tr(
      'Masukkan jam 00–23 dan menit 00–59',
      'Enter hour 00–23 and minute 00–59',
    ),
    builder: (context, child) {
      final theme = Theme.of(context);
      final sudutKolom = BorderRadius.circular(12);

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
            textSelectionTheme: TextSelectionThemeData(
              cursorColor: _jingga,
              selectionColor: _jingga.withValues(alpha: 0.28),
              selectionHandleColor: _jingga,
            ),
            timePickerTheme: theme.timePickerTheme.copyWith(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              helpTextStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: _jingga,
              ),
              hourMinuteShape: RoundedRectangleBorder(borderRadius: sudutKolom),
              hourMinuteColor: _latarKolom,
              hourMinuteTextColor: _tinta,
              dialHandColor: _jingga,
              dialBackgroundColor: _bidang,
              entryModeIconColor: _jingga,
              // fillColor di sini mengalahkan hourMinuteColor untuk mode
              // ketik, jadi harus memakai warna yang sama.
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: _latarKolom,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: sudutKolom,
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: sudutKolom,
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: sudutKolom,
                  borderSide: const BorderSide(color: _jingga, width: 2),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: sudutKolom,
                  borderSide: BorderSide(color: theme.colorScheme.error),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: sudutKolom,
                  borderSide: BorderSide(
                    color: theme.colorScheme.error,
                    width: 2,
                  ),
                ),
              ),
              confirmButtonStyle: TextButton.styleFrom(
                foregroundColor: _jingga,
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              cancelButtonStyle: TextButton.styleFrom(foregroundColor: _tinta),
            ),
          ),
          child: _BlokSemuaSaatFokus(child: child!),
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

// ============================================================
// BLOK SEMUA SAAT FOKUS
// ============================================================
//
// Kolom jam/menit milik Material hanya memblok teks otomatis di
// web, dan controller-nya privat. Widget ini memantau fokus (dan
// ketukan) di dalam dialog, lalu memblok seluruh isi kolom yang
// sedang aktif sesudah frame selesai, setelah gestur ketuk selesai
// menaruh kursor.
// ============================================================

class _BlokSemuaSaatFokus extends StatefulWidget {
  const _BlokSemuaSaatFokus({required this.child});

  final Widget child;

  @override
  State<_BlokSemuaSaatFokus> createState() => _BlokSemuaSaatFokusState();
}

class _BlokSemuaSaatFokusState extends State<_BlokSemuaSaatFokus> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_blokNanti);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_blokNanti);
    super.dispose();
  }

  void _blokNanti() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _blokKolomAktif())
      ..ensureVisualUpdate();
  }

  void _blokKolomAktif() {
    if (!mounted) return;

    final konteks = FocusManager.instance.primaryFocus?.context;
    if (konteks == null || !konteks.mounted) return;

    // Hanya kolom teks di dalam dialog ini.
    if (konteks.findAncestorStateOfType<_BlokSemuaSaatFokusState>() != this) {
      return;
    }

    final kolom = konteks.findAncestorStateOfType<EditableTextState>();
    if (kolom == null) return;

    final value = kolom.textEditingValue;
    final sudahTerblok =
        value.selection.start == 0 && value.selection.end == value.text.length;
    if (value.text.isEmpty || sudahTerblok) return;

    kolom.selectAll(SelectionChangedCause.keyboard);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      // Ketuk ulang kolom yang sudah fokus juga memblok semua.
      onPointerUp: (_) => _blokNanti(),
      child: widget.child,
    );
  }
}
