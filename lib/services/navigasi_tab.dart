import 'package:flutter/foundation.dart';

// ============================================================
// NAVIGASI TAB UTAMA
// ============================================================
//
// Layar yang dibuka di atas MainScreen (mis. Pesanan Berhasil setelah
// checkout) bisa meminta tab tertentu tanpa mengimpor main.dart:
//
//   Navigator.of(context).popUntil((route) => route.isFirst);
//   NavigasiTab.buka(NavigasiTab.sanggar);
//
// MainScreen mendengarkan [diminta] dan mengosongkannya lagi setelah
// tab dipilih.
// ============================================================

class NavigasiTab {
  NavigasiTab._();

  // Urutan sama dengan tab navigasi bawah di MainScreen.
  static const beranda = 0;
  static const sanggar = 1;
  static const pemusik = 2;
  static const chat = 3;
  static const profil = 4;

  static final ValueNotifier<int?> diminta = ValueNotifier<int?>(null);

  static void buka(int tab) => diminta.value = tab;
}
