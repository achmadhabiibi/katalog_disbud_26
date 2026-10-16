import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'layanan_notifikasi.dart';

// ============================================================
// PEMANTAU PESANAN SELESAI
// ============================================================
//
// Selama aplikasi pelanggan berjalan (MainScreen), dengarkan perubahan
// pesanan_group milik akun ini. Begitu sebuah pesanan BERPINDAH ke
// status selesai -- oleh sanggar, admin, atau penyelesaian otomatis --
// tampilkan notifikasi "Acara Selesai!" (LayananNotifikasi.acaraSelesai).
//
// Status awal dimuat sekali saat mulai, jadi pembaruan lain pada baris
// yang sudah selesai tidak memicu notifikasi lagi. Tanpa server push:
// bila aplikasi ditutup sistem, perubahan tidak terdengar.
// ============================================================

class PemantauPesananSelesai {
  PemantauPesananSelesai._();

  static SupabaseClient get _db => Supabase.instance.client;

  static const _statusSelesai = {'selesai', 'completed'};

  static RealtimeChannel? _channel;
  static String? _pemakai;

  /// Status terakhir yang diketahui per pesanan_group.
  static final Map<String, String> _statusTerakhir = {};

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
        debugPrint('[PesananSelesai] Gagal menutup channel: $e');
      }
    }
    if (uid == null) return;

    try {
      final rows = await _db
          .from('pesanan_group')
          .select('id, status')
          .eq('user_id', uid);
      if (_pemakai != uid) return; // Akun berganti selama memuat.
      for (final row in rows) {
        _catat(row);
      }
    } catch (e) {
      debugPrint('[PesananSelesai] Gagal memuat status awal: $e');
    }
    if (_pemakai != uid) return;

    try {
      _channel = _db
          .channel('pemantau-pesanan-selesai-$uid')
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
          .subscribe();
    } catch (e) {
      debugPrint('[PesananSelesai] Gagal berlangganan realtime: $e');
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

  static void _periksa(Map<String, dynamic> baru) {
    final id = baru['id']?.toString();
    if (id == null) return; // DELETE: newRecord kosong.

    final lama = _catat(baru);
    if (!_statusSelesai.contains(_statusTerakhir[id])) return;
    if (_statusSelesai.contains(lama)) return; // Sudah selesai sebelumnya.
    unawaited(LayananNotifikasi.acaraSelesai(id));
  }
}
