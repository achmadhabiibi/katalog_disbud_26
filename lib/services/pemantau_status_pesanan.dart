import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/status_pesanan.dart';
import 'layanan_notifikasi.dart';

// ============================================================
// PEMANTAU STATUS PESANAN
// ============================================================
//
// Dimulai dari akar aplikasi pelanggan (MainScreen) setelah login:
// dengarkan perubahan pesanan_group milik akun ini lewat Supabase
// Realtime. Begitu sebuah pesanan BERPINDAH tahap (pemetaan
// StatusPesanan, sama dengan Riwayat Pesanan):
//   -> Disetujui  (status 'dibayar', oleh sanggar / pemusik / admin)
//                 "Pesanan Disetujui! 🎉"
//   -> Selesai    (oleh pelanggan, penyedia, admin, atau otomatis)
//                 "Pesanan Selesai"
// Isi notifikasi menyebut kode pesanan (order_code) dan penyedianya
// ("... telah disetujui oleh Sanggar"). Notifikasi tampil sebagai banner
// heads-up Android, juga saat aplikasi di depan atau di latar.
//
// Status terakhir disimpan per akun di perangkat (SharedPreferences):
// perubahan yang terjadi saat aplikasi tertutup diberitahukan begitu
// aplikasi dibuka lagi. Pemakaian pertama di sebuah akun hanya mencatat
// (tidak ada notifikasi untuk pesanan lama). Tanpa server push (FCM),
// tidak ada notifikasi selagi aplikasi benar-benar tertutup.
// ============================================================

class PemantauStatusPesanan {
  PemantauStatusPesanan._();

  static SupabaseClient get _db => Supabase.instance.client;

  static RealtimeChannel? _channel;
  static String? _pemakai;

  /// Status terakhir yang diketahui per pesanan_group.
  static final Map<String, String> _statusTerakhir = {};

  /// Batas notifikasi susulan saat aplikasi dibuka (tidak membanjiri
  /// laci notifikasi setelah lama tidak dibuka).
  static const _maksSusulan = 3;

  static String _kunci(String uid) => 'status_pesanan_terakhir_$uid';

  /// Mulai/berhenti memantau sesuai sesi login saat ini. Aman dipanggil
  /// berkali-kali; tidak pernah melempar error.
  static Future<void> pantau() async {
    // Tanpa dukungan notifikasi (web, desktop) tidak ada yang perlu
    // dipantau.
    final uid = LayananNotifikasi.didukung ? _db.auth.currentUser?.id : null;
    if (uid == _pemakai) return;

    final lama = _channel;
    _channel = null;
    _pemakai = uid;
    _statusTerakhir.clear();
    if (lama != null) {
      try {
        await _db.removeChannel(lama);
      } catch (e) {
        debugPrint('[StatusPesanan] Gagal menutup channel: $e');
      }
    }
    if (uid == null) return;

    await _muatAwal(uid);
    if (_pemakai != uid) return;

    try {
      _channel = _db
          .channel('pemantau-status-pesanan-$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'pesanan_group',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (payload) => _periksa(payload.newRecord),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'bookings',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (payload) => _periksaBooking(payload.newRecord),
          )
          .subscribe();
    } catch (e) {
      debugPrint('[StatusPesanan] Gagal berlangganan realtime: $e');
    }
  }

  static Future<void> _periksaBooking(Map<String, dynamic> baru) async {
    final id = baru['id']?.toString();
    final uid = _pemakai;
    if (id == null || uid == null) return;

    final lama = _statusTerakhir['booking_$id'];
    final statusBaru = baru['status']?.toString().toLowerCase().trim() ?? '';
    _statusTerakhir['booking_$id'] = statusBaru;
    if (lama == null || lama == statusBaru) return;

    final target = baru['package_name']?.toString().trim() ??
        baru['customer_name']?.toString().trim() ??
        '';
    final namaLabel = target.isNotEmpty ? ' untuk $target' : '';

    if (statusBaru == 'approved' || statusBaru == 'disetujui') {
      unawaited(
        LayananNotifikasi.tampilkanKustom(
          judul: 'Pesanan Disetujui! 🎉',
          isi: 'Pesanan Anda$namaLabel telah disetujui!',
          payload: 'pesanan:$id',
        ),
      );
    } else if (statusBaru == 'completed' || statusBaru == 'selesai') {
      unawaited(
        LayananNotifikasi.tampilkanKustom(
          judul: 'Pesanan Selesai',
          isi: 'Pesanan Anda$namaLabel telah selesai!',
          payload: 'pesanan:$id',
        ),
      );
    }
  }

  /// Status awal + notifikasi susulan untuk perubahan selama aplikasi
  /// tertutup.
  static Future<void> _muatAwal(String uid) async {
    try {
      final tersimpan = await _bacaTersimpan(uid);
      final rows = List<Map<String, dynamic>>.from(
        await _db
            .from('pesanan_group')
            .select(
              'id, status, order_code, '
              'pesanan_item(sanggar_id, pemusik_id, komunitas_id)',
            )
            .eq('user_id', uid)
            .order('created_at', ascending: false),
      );
      if (_pemakai != uid) return; // Akun berganti selama memuat.

      var susulan = 0;
      for (final row in rows) {
        final id = row['id']?.toString();
        if (id == null) continue;
        final lama = tersimpan?[id];
        _catat(row);
        if (lama == null || susulan >= _maksSusulan) continue;
        if (_umumkan(row, lama)) susulan++;
      }
      await _simpan(uid);

      // Sudah punya pesanan: notifikasi status relevan, minta izinnya
      // sekarang selagi aplikasi di depan (Android 13+ / iOS).
      if (rows.isNotEmpty) unawaited(LayananNotifikasi.mintaIzinBilaPerlu());
    } catch (e) {
      debugPrint('[StatusPesanan] Gagal memuat status awal: $e');
    }
  }

  /// Simpan status baris; kembalikan status sebelumnya (null bila baru).
  static String? _catat(Map<String, dynamic> row) {
    final id = row['id']?.toString();
    if (id == null) return null;
    final lama = _statusTerakhir[id];
    _statusTerakhir[id] = row['status']?.toString().toLowerCase() ?? '';
    return lama;
  }

  /// Tahap dari status group saja (cukup untuk mendeteksi perpindahan).
  static StatusPesanan _tahap(String status) =>
      StatusPesanan.fromGroup({'status': status});

  /// Pesan realtime: catat, lalu beri tahu bila tahapnya berpindah.
  static Future<void> _periksa(Map<String, dynamic> baru) async {
    final id = baru['id']?.toString();
    final uid = _pemakai;
    if (id == null || uid == null) return; // DELETE: newRecord kosong.

    final lama = _catat(baru);
    unawaited(_simpan(uid));
    if (lama == null) return; // Pesanan baru: belum ada perpindahan.
    if (_tahap(lama) == _tahap(_statusTerakhir[id]!)) return;

    // Penyedia dari item pesanan (payload realtime hanya baris group).
    var row = baru;
    try {
      final items = await _db
          .from('pesanan_item')
          .select('sanggar_id, pemusik_id, komunitas_id')
          .eq('pesanan_group_id', id);
      row = {...baru, 'pesanan_item': items};
    } catch (e) {
      debugPrint('[StatusPesanan] Penyedia $id tidak termuat: $e');
    }
    if (_pemakai != uid) return;
    _umumkan(row, lama);
  }

  /// Notifikasi bila [row] berpindah ke Disetujui / Selesai dari
  /// [statusLama]; true bila ada yang diumumkan.
  static bool _umumkan(Map<String, dynamic> row, String statusLama) {
    final id = row['id'].toString();
    final status = row['status']?.toString().toLowerCase() ?? '';
    final sesudah = _tahap(status);
    if (sesudah == _tahap(statusLama)) return false;

    final kode = row['order_code']?.toString();
    final penyedia = LayananNotifikasi.labelPenyedia(row);
    switch (sesudah) {
      case StatusPesanan.disetujui:
        unawaited(
          LayananNotifikasi.pesananDisetujui(
            id,
            kode: kode,
            penyedia: penyedia,
          ),
        );
        return true;
      case StatusPesanan.selesai:
        unawaited(
          LayananNotifikasi.acaraSelesai(id, kode: kode, penyedia: penyedia),
        );
        return true;
      case StatusPesanan.menungguKonfirmasi:
        return false;
    }
  }

  static Future<Map<String, String>?> _bacaTersimpan(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mentah = prefs.getString(_kunci(uid));
      if (mentah == null) return null;
      final data = jsonDecode(mentah);
      return data is Map
          ? data.map((k, v) => MapEntry(k.toString(), v.toString()))
          : null;
    } catch (e) {
      debugPrint('[StatusPesanan] Status tersimpan tidak terbaca: $e');
      return null;
    }
  }

  static Future<void> _simpan(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunci(uid), jsonEncode(_statusTerakhir));
    } catch (e) {
      debugPrint('[StatusPesanan] Gagal menyimpan status: $e');
    }
  }
}
