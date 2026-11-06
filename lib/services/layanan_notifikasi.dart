import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/localized_text.dart';

// ============================================================
// LAYANAN NOTIFIKASI (notifikasi lokal)
// ============================================================
//
// Notifikasi sistem di perangkat pelanggan, tanpa server push:
// * "Pesanan Berhasil Dibuat!" setelah pesanan benar-benar terkirim ke
//   sanggar (checkout / booking jadwal / booking custom).
// * "Pesanan Disetujui! 🎉" dan "Pesanan Selesai" (dengan kode pesanan
//   & penyedianya) saat pesanan berpindah ke tahap Disetujui / Selesai
//   -- oleh sanggar, pemusik, admin, pelanggan, atau penyelesaian
//   otomatis (lihat PemantauStatusPesanan). Langsung selama aplikasi
//   berjalan (depan / latar); perubahan saat aplikasi tertutup
//   diberitahukan begitu aplikasi dibuka lagi.
//
// Kanal Android berprioritas maksimum, jadi notifikasi muncul sebagai
// banner di atas layar (heads-up). Mengetuk notifikasi status membuka
// Detail Pesanan: id pesanan diteruskan lewat [pesananDibuka], yang
// didengarkan MainScreen -- juga bila ketukan itu membuka aplikasi.
//
// Aturan pakai:
// * inisialisasi() dipanggil sekali dari main() tanpa await -- tidak
//   menahan tampilan pertama dan tidak memunculkan dialog izin.
// * Izin notifikasi (Android 13+ / iOS / macOS) diminta saat pesanan
//   pertama berhasil, atau saat pelanggan yang sudah punya pesanan
//   membuka aplikasi ([mintaIzinBilaPerlu]) -- selalu saat aplikasi di
//   depan, ketika pelanggan paham gunanya.
// * Semua fungsi publik TIDAK PERNAH melempar error: izin ditolak,
//   platform tidak didukung (web, Windows, Linux), atau plugin gagal
//   hanya dicatat ke log, alur pesanan tetap berjalan.
// ============================================================

/// Label penyedia di isi notifikasi status: bahasa Indonesia (huruf
/// besar, "oleh Sanggar") dan Inggris ("by the studio").
typedef PenyediaNotifikasi = ({String id, String en});

class LayananNotifikasi {
  LayananNotifikasi._();

  static final _plugin = FlutterLocalNotificationsPlugin();

  // Kepentingan kanal Android tidak bisa diubah setelah dibuat, jadi
  // kanal heads-up memakai id baru dan kanal lama dihapus.
  static const _idKanal = 'pesanan_heads_up';
  static const _idKanalLama = 'high_importance_channel';

  /// Nama drawable ikon kecil (android/app/src/main/res/drawable).
  static const _ikon = 'ic_notifikasi';

  static const _warnaAksen = Color(0xFFE0530A);

  /// Payload notifikasi status: `pesanan:<pesanan_group.id>`.
  static const _awalanPayload = 'pesanan:';

  static Future<bool>? _siap;

  /// Notifikasi status yang sudah ditampilkan di sesi ini, berkunci
  /// `<jenis>:<id pesanan>`: satu perubahan bisa dilaporkan lebih dari
  /// sekali (tombol Selesai, penyelesaian otomatis, gema realtime).
  static final Set<String> _diumumkan = {};

  /// Id pesanan dari notifikasi yang diketuk; MainScreen membuka Detail
  /// Pesanan lalu mengosongkannya kembali.
  static final ValueNotifier<String?> pesananDibuka = ValueNotifier(null);

  /// false di web / desktop selain macOS: pemanggil boleh melewati
  /// pekerjaan yang hanya berguna untuk notifikasi.
  static bool get didukung => _didukung;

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
    importance: Importance.max,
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
        // Diketuk saat aplikasi berjalan (depan atau latar).
        onDidReceiveNotificationResponse: _saatDiketuk,
      );
      await _android?.deleteNotificationChannel(channelId: _idKanalLama);
      await _android?.createNotificationChannel(_kanal);

      // Aplikasi dibuka dari ketukan notifikasi (sebelumnya tertutup).
      final peluncuran = await _plugin.getNotificationAppLaunchDetails();
      if (peluncuran?.didNotificationLaunchApp ?? false) {
        final respons = peluncuran?.notificationResponse;
        if (respons != null) _saatDiketuk(respons);
      }
      return true;
    } catch (e) {
      debugPrint('[Notifikasi] Inisialisasi gagal: $e');
      // Boleh dicoba lagi pada pemanggilan berikutnya.
      _siap = null;
      return false;
    }
  }

  static void _saatDiketuk(NotificationResponse respons) {
    final payload = respons.payload ?? '';
    if (!payload.startsWith(_awalanPayload)) return;
    final id = payload.substring(_awalanPayload.length);
    if (id.isNotEmpty) pesananDibuka.value = id;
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
        // Android 13+: dialog POST_NOTIFICATIONS. Versi lama: izin sudah
        // diberikan saat instalasi (kecuali dimatikan di Pengaturan).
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

  /// Minta izin notifikasi bila belum diputuskan. Dipanggil saat
  /// aplikasi di depan (MainScreen, pelanggan yang sudah punya pesanan),
  /// karena notifikasi status bisa tiba saat aplikasi di latar -- saat
  /// itu dialog izin tidak bisa ditampilkan.
  static Future<void> mintaIzinBilaPerlu() async {
    if (!_didukung) return;
    try {
      if (!await inisialisasi()) return;
      await _mintaIzin();
    } catch (e) {
      debugPrint('[Notifikasi] Permintaan izin gagal: $e');
    }
  }

  /// "Pesanan Berhasil Dibuat!" -- dipanggil tepat setelah Supabase
  /// mengonfirmasi pesanan tersimpan. Pemanggil tidak perlu menunggu
  /// (unawaited) dan tidak perlu try-catch.
  static Future<void> pesananBerhasilDibuat() => _tampilkan(
    // Id unik per notifikasi: pesanan berturut-turut tidak saling menimpa.
    id: DateTime.now().millisecondsSinceEpoch.remainder(0x7FFFFFFF),
    judul: tr('Pesanan Berhasil Dibuat! 🎉', 'Order Placed! 🎉'),
    isi: tr(
      'Pesananmu sudah masuk dan sedang menunggu konfirmasi dari sanggar.',
      'Your order has been received and is awaiting confirmation from the studio.',
    ),
  );

  /// "Pesanan" + kode bila ada: "Pesanan ORD-123" / "Order ORD-123".
  static String _pesanan(String? kode) {
    final k = kode?.trim() ?? '';
    return k.isEmpty || k == '-'
        ? tr('Pesananmu', 'Your order')
        : tr('Pesanan $k', 'Order $k');
  }

  /// "Pesanan Disetujui! 🎉" -- pesanan [pesananGroupId] masuk tahap
  /// Disetujui. [kode] = order_code, [penyedia] = label penyedia
  /// (lihat [labelPenyedia]). Paling banyak sekali per pesanan per sesi.
  static Future<void> pesananDisetujui(
    String pesananGroupId, {
    String? kode,
    PenyediaNotifikasi? penyedia,
  }) => _tampilkanStatus(
    jenis: 'disetujui',
    pesananGroupId: pesananGroupId,
    judul: tr('Pesanan Disetujui! 🎉', 'Order Approved! 🎉'),
    isi: tr(
      '${_pesanan(kode)} telah disetujui oleh '
          '${penyedia?.id ?? 'penyedia'}. Cek rincian acaranya ya.',
      '${_pesanan(kode)} has been approved by the '
          '${penyedia?.en ?? 'provider'}. Check the event details.',
    ),
  );

  /// "Pesanan Selesai" -- pesanan [pesananGroupId] selesai, sekaligus
  /// ajakan memberi ulasan. Paling banyak sekali per pesanan per sesi;
  /// pemanggil tidak perlu menunggu dan tidak perlu try-catch.
  static Future<void> acaraSelesai(
    String pesananGroupId, {
    String? kode,
    PenyediaNotifikasi? penyedia,
  }) => _tampilkanStatus(
    jenis: 'selesai',
    pesananGroupId: pesananGroupId,
    judul: tr('Pesanan Selesai', 'Order Completed'),
    isi: tr(
      '${_pesanan(kode)} telah selesai. Makasih sudah memanggil seniman '
          'lokal! Yuk beri ulasan untuk ${penyedia?.id ?? 'penyedia'}.',
      '${_pesanan(kode)} is complete. Thanks for booking local artists! '
          'Leave a review for the ${penyedia?.en ?? 'provider'}.',
    ),
  );

  /// Penyedia pesanan [group] (pesanan_group + pesanan_item) untuk isi
  /// notifikasi: Sanggar, Pemusik, atau Komunitas; null bila campuran /
  /// tidak diketahui (isi memakai "penyedia").
  static PenyediaNotifikasi? labelPenyedia(Map<String, dynamic> group) {
    final jenis = <PenyediaNotifikasi>{
      for (final item in List<dynamic>.from(group['pesanan_item'] ?? []))
        if (item is Map)
          if (item['sanggar_id'] != null || item['sanggar'] != null)
            (id: 'Sanggar', en: 'studio')
          else if (item['pemusik_id'] != null || item['pemusik'] != null)
            (id: 'Pemusik', en: 'musician')
          else if (item['komunitas_id'] != null || item['komunitas'] != null)
            (id: 'Komunitas', en: 'community'),
    };
    return jenis.length == 1 ? jenis.first : null;
  }

  /// Notifikasi kustom untuk pembaruan status booking / pesanan langsung.
  static Future<void> tampilkanKustom({
    required String judul,
    required String isi,
    String? payload,
  }) =>
      _tampilkan(
        id: DateTime.now().millisecondsSinceEpoch.remainder(0x7FFFFFFF),
        judul: judul,
        isi: isi,
        payload: payload,
        mintaIzin: false,
      );

  static Future<void> _tampilkanStatus({
    required String jenis,
    required String pesananGroupId,
    required String judul,
    required String isi,
  }) async {
    if (!_didukung || !_diumumkan.add('$jenis:$pesananGroupId')) return;
    await _tampilkan(
      // Id tetap per pesanan & jenis: bila tetap muncul dua kali (mis.
      // setelah aplikasi dibuka ulang), notifikasi lama diganti, bukan
      // ditumpuk.
      id: _idTetap('$jenis:$pesananGroupId'),
      judul: judul,
      isi: isi,
      payload: '$_awalanPayload$pesananGroupId',
      // Bisa tiba saat aplikasi di latar: izin sudah diminta lebih dulu
      // (mintaIzinBilaPerlu / pesanan pertama), tidak diminta di sini.
      mintaIzin: false,
    );
  }

  /// Hash string -> int 32-bit positif (syarat id Android), sama di
  /// setiap peluncuran aplikasi (String.hashCode tidak dijamin begitu).
  static int _idTetap(String kunci) =>
      kunci.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x7FFFFFFF);

  static Future<void> _tampilkan({
    required int id,
    required String judul,
    required String isi,
    String? payload,
    bool mintaIzin = true,
  }) async {
    if (!_didukung) return;
    try {
      if (!await inisialisasi()) return;
      if (mintaIzin && !await _mintaIzin()) {
        debugPrint('[Notifikasi] Izin notifikasi tidak diberikan.');
        return;
      }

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
        id: id,
        title: judul,
        body: isi,
        payload: payload,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            kanal.id,
            kanal.name,
            channelDescription: kanal.description,
            // Heads-up: banner di atas layar, juga saat aplikasi dibuka.
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.status,
            visibility: NotificationVisibility.public,
            autoCancel: true,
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
      debugPrint('[Notifikasi] Gagal menampilkan "$judul": $e');
    }
  }
}
