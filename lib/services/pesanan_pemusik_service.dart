import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/status_pesanan.dart';
import 'bukti_transfer.dart';
import 'pesanan_sanggar_service.dart';

// ============================================================
// PESANAN UNTUK PENGELOLA PEMUSIK
// ============================================================
//
// Satu baris = satu pesanan_item untuk pemusik (beserta pesanan_group
// dan karya yang dipesan). Query selalu difilter pemusik_id, dan RLS
// (migrasi 20261023000200_dashboard_pemusik) memastikan pengelola
// hanya bisa membaca pesanan pemusiknya sendiri. Status dibaca lewat
// PesananSanggarX (keputusan, hariAcara, jamTampil, dipesanPada), yang
// berlaku untuk item pesanan apa pun.
//
// Setujui / tolak lewat RPC putuskan_pesanan_pemusik (migrasi
// 20261023000400): item & pesanan_group diperbarui dalam satu
// transaksi di server.
// ============================================================

class PesananPemusikService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// Pesanan terbaru dulu, tanpa yang dibatalkan pelanggan.
  static Future<List<Map<String, dynamic>>> muat(String pemusikId) async {
    final data = await _db
        .from('pesanan_item')
        .select(
          '*, pesanan_group(*), '
          'karya:pemusik_karya_id (id, judul_karya, jenis_karya, instrumen)',
        )
        .eq('pemusik_id', pemusikId);
    final hasil = List<Map<String, dynamic>>.from(data)
      ..removeWhere((item) => item.statusMentah == 'dibatalkan')
      ..sort(urutanTerbaru);
    // Bukti transfer di bucket privat: path -> signed URL.
    await BuktiTransfer.tandatangani([
      for (final item in hasil)
        if (item['pesanan_group'] case final Map<String, dynamic> group) group,
    ], 'bukti_transfer_url');

    // Evaluasi lazy auto-expiration (Rule A & Rule B)
    try {
      await StatusPesanan.prosesAutoExpiration(hasil);
    } catch (e) {
      debugPrint('[PesananPemusik] Auto-expiration evaluation (non-blocking): $e');
    }

    return hasil;
  }

  /// Setujui atau tolak item pesanan. Mengembalikan status item yang
  /// dicatat server: 'diterima' atau 'ditolak'.
  static Future<String> putuskan({
    required String itemId,
    required bool setuju,
    String? alasan,
  }) async {
    debugPrint('[PesananPemusik] putuskan $itemId setuju=$setuju');
    // Batas waktu: tombol tidak boleh menggantung bila jaringan macet.
    final hasil = await _db
        .rpc(
          'putuskan_pesanan_pemusik',
          params: {'p_item': itemId, 'p_setuju': setuju, 'p_alasan': alasan},
        )
        .timeout(const Duration(seconds: 20));
    return hasil?.toString() ?? '';
  }
}
