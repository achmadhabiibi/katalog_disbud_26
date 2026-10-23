import 'package:supabase_flutter/supabase_flutter.dart';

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
    return List<Map<String, dynamic>>.from(data)
      ..removeWhere((item) => item.statusMentah == 'dibatalkan')
      ..sort(urutanTerbaru);
  }
}
