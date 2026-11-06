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

  /// Status pesanan_group yang baru saja diubah pelanggan dari aplikasi
  /// (dibatalkan, bukti dikirim, diselesaikan). Riwayat Pesanan & Profil
  /// langsung menerapkannya ke daftar yang sudah dimuat, jadi hitungan
  /// semua tab berubah seketika, lalu memuat ulang dari server lewat
  /// [bookingChanged].
  static final ValueNotifier<({String id, String status, String? buktiUrl})?>
      statusPesanan = ValueNotifier(null);

  static void notifyStatusPesanan(
    String groupId,
    String status, {
    String? buktiUrl,
  }) {
    statusPesanan.value = (id: groupId, status: status, buktiUrl: buktiUrl);
    bookingChanged.value++;
  }

  /// Terapkan [perubahan] ke [groups] (daftar pesanan_group yang sudah
  /// dimuat); true bila ada yang berubah.
  static bool terapkan(
    List<Map<String, dynamic>> groups,
    ({String id, String status, String? buktiUrl})? perubahan,
  ) {
    if (perubahan == null) return false;
    var berubah = false;
    for (final g in groups) {
      if (g['id']?.toString() != perubahan.id &&
          g['booking_id']?.toString() != perubahan.id) {
        continue;
      }
      g['status'] = perubahan.status;
      // Bukti transfer baru diunggah: terapkan URL supaya kartu
      // langsung menampilkan "Menunggu Konfirmasi" tanpa menunggu
      // reload dari server.
      if (perubahan.buktiUrl != null) {
        g['bukti_transfer_url'] = perubahan.buktiUrl;
        g['payment_proof_url'] = perubahan.buktiUrl;
      }
      // Selesai: item yang tidak ditolak ikut selesai (sama dengan RPC
      // selesaikan_pesanan), karena tahap juga dibaca dari item.
      if (perubahan.status == 'selesai') {
        for (final item in List<dynamic>.from(g['pesanan_item'] ?? [])) {
          if (item is Map && item['status']?.toString() != 'ditolak') {
            item['status'] = 'selesai';
          }
        }
      }
      berubah = true;
    }
    return berubah;
  }
}
