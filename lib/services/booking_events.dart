import 'package:flutter/foundation.dart';

// ============================================================
// BOOKING EVENTS
// ============================================================
//
// Notifier global supaya layar lain (mis. Profile, Pesanan Saya)
// bisa tahu setiap kali ada booking/pesanan baru yang berhasil
// dibuat, tanpa perlu tahu lewat jalur navigasi mana booking itu
// dibuat, dan tanpa peduli apakah layar tujuannya sedang aktif
// di tab yang berbeda (mis. disimpan hidup lewat IndexedStack).
//
// Cara pakai:
//   1. Setelah booking/pesanan berhasil dibuat, panggil:
//        BookingEvents.notifyBookingChanged();
//
//   2. Di layar yang perlu ikut ter-update (mis. ProfileScreen),
//      di initState():
//        BookingEvents.bookingChanged.addListener(_reloadData);
//      lalu di dispose():
//        BookingEvents.bookingChanged.removeListener(_reloadData);
// ============================================================

class BookingEvents {
  BookingEvents._();

  /// Nilainya bertambah setiap kali ada booking/pesanan baru yang
  /// berhasil dibuat (sanggar, pemusik, komunitas, dll). Widget
  /// lain cukup listen ke ValueNotifier ini untuk tahu kapan harus
  /// reload data booking/statistik mereka.
  static final ValueNotifier<int> bookingChanged = ValueNotifier<int>(0);

  /// Panggil ini setiap kali booking/pesanan baru berhasil dibuat.
  static void notifyBookingChanged() {
    bookingChanged.value++;
  }
}
