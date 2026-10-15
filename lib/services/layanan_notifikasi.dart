import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/localized_text.dart';

// ============================================================
// LAYANAN NOTIFIKASI (notifikasi lokal)
// ============================================================
//
// Notifikasi di perangkat pelanggan, tanpa server push. Saat ini dipakai
// untuk "Pesanan Berhasil Dibuat!" setelah pesanan benar-benar terkirim
// ke sanggar (checkout / booking jadwal / booking custom).
//
// Aturan pakai:
// * inisialisasi() dipanggil sekali dari main() tanpa await -- tidak
//   menahan tampilan pertama dan tidak memunculkan dialog izin.
// * Izin notifikasi baru diminta saat pesanan pertama berhasil, ketika
//   pelanggan paham gunanya (Android 13+ / iOS / macOS).
// * Semua fungsi publik TIDAK PERNAH melempar error: izin ditolak,
//   platform tidak didukung (web, Windows, Linux), atau plugin gagal
//   hanya dicatat ke log, alur pesanan tetap berjalan.
// ============================================================

class LayananNotifikasi {
  LayananNotifikasi._();

  static final _plugin = FlutterLocalNotificationsPlugin();

  static const _idKanal = 'high_importance_channel';

  /// Nama drawable ikon kecil (android/app/src/main/res/drawable).
  static const _ikon = 'ic_notifikasi';

  static const _warnaAksen = Color(0xFFE0530A);

  static Future<bool>? _siap;

  static bool get _didukung =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  static AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Kanal Android; nama & deskripsi ikut bahasa aplikasi saat dibuat
  /// (dibuat ulang tiap kali menampilkan, jadi ikut berganti bahasa).
  static AndroidNotificationChannel get _kanal => AndroidNotificationChannel(
    _idKanal,
    tr('Notifikasi Pesanan', 'Order Notifications'),
    description: tr(
      'Kabar pesanan & pemesananmu.',
      'Updates about your orders and bookings.',
    ),
    importance: Importance.high,
  );

  /// Siapkan plugin & kanal. Aman dipanggil berkali-kali; hasilnya
  /// dipakai bersama. false bila tidak didukung atau gagal.
  static Future<bool> inisialisasi() => _siap ??= _inisialisasi();

  static Future<bool> _inisialisasi() async {
    if (!_didukung) return false;
    try {
      // Izin TIDAK diminta saat inisialisasi (tidak ada dialog di awal
      // aplikasi); lihat _mintaIzin.
      const darwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_ikon),
          iOS: darwin,
          macOS: darwin,
        ),
      );
      await _android?.createNotificationChannel(_kanal);
      return true;
    } catch (e) {
      debugPrint('[Notifikasi] Inisialisasi gagal: $e');
      // Boleh dicoba lagi pada pemanggilan berikutnya.
      _siap = null;
      return false;
    }
  }

  /// true bila notifikasi boleh tampil. Dialog izin sistem hanya muncul
  /// bila belum pernah diputuskan; sistem sendiri tidak menanyakan ulang
  /// setelah ditolak.
  static Future<bool> _mintaIzin() async {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final android = _android;
        if (android == null) return false;
        if (await android.areNotificationsEnabled() ?? false) return true;
        return await android.requestNotificationsPermission() ?? false;
      case TargetPlatform.iOS:
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      case TargetPlatform.macOS:
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  MacOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      default:
        return false;
    }
  }

  /// "Pesanan Berhasil Dibuat!" -- dipanggil tepat setelah Supabase
  /// mengonfirmasi pesanan tersimpan. Pemanggil tidak perlu menunggu
  /// (unawaited) dan tidak perlu try-catch.
  static Future<void> pesananBerhasilDibuat() async {
    if (!_didukung) return;
    try {
      if (!await inisialisasi()) return;
      if (!await _mintaIzin()) {
        debugPrint('[Notifikasi] Izin notifikasi tidak diberikan.');
        return;
      }

      final judul = tr(
        'Pesanan Berhasil Dibuat!',
        'Order Created Successfully!',
      );
      final isi = tr(
        'Pesananmu sudah masuk dan siap diproses. Mohon menunggu sampai '
            'sanggar mengonfirmasi jadwal acaramu.',
        'Your order has been received and is ready to be processed. '
            'Please wait for the studio to confirm your event schedule.',
      );

      // Perbarui nama kanal sesuai bahasa aktif.
      final kanal = _kanal;
      await _android?.createNotificationChannel(kanal);

      const darwin = DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: true,
      );

      await _plugin.show(
        // Id unik per notifikasi: pesanan berturut-turut tidak saling
        // menimpa. Dibatasi ke rentang int 32-bit (syarat Android).
        id: DateTime.now().millisecondsSinceEpoch.remainder(0x7FFFFFFF),
        title: judul,
        body: isi,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            kanal.id,
            kanal.name,
            channelDescription: kanal.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: _ikon,
            color: _warnaAksen,
            // Isi panjang tetap terbaca utuh saat notifikasi dibuka.
            styleInformation: BigTextStyleInformation(isi),
          ),
          iOS: darwin,
          macOS: darwin,
        ),
      );
    } catch (e) {
      debugPrint('[Notifikasi] Gagal menampilkan notifikasi pesanan: $e');
    }
  }
}
