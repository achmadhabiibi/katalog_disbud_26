import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// JUMLAH "TERJUAL" PENYEDIA (SANGGAR / PEMUSIK / KOMUNITAS)
// ============================================================
//
// Pesanan dilindungi RLS (pembeli hanya membaca pesanannya sendiri),
// jadi angka publiknya disediakan server, migrasi
// 20261010000000_jumlah_terjual:
//   RPC jumlah_terjual(p_id)  -> jumlah pesanan selesai penyedia
//   tabel terjual_penyedia    -> angka yang sama, dapat dibaca publik
//                                dan dipantau Realtime; trigger pesanan
//                                memperbaruinya saat pesanan dibuat,
//                                berubah status, atau dihapus
// Dipakai lewat SanggarService & PemusikService.
// ============================================================

class TerjualService {
  TerjualService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<int> jumlah(String penyediaId) async {
    final hasil = await _db.rpc(
      'jumlah_terjual',
      params: {'p_id': penyediaId},
    );
    return (hasil as num?)?.toInt() ?? 0;
  }

  /// [onBerubah] dipanggil setiap kali jumlah terjual penyedia ini
  /// berubah, dan saat langganan tersambung (termasuk tersambung ulang,
  /// agar perubahan yang terlewat ikut termuat).
  ///
  /// Lepas dengan `Supabase.instance.client.removeChannel(channel)`.
  static RealtimeChannel dengar({
    required String penyediaId,
    required VoidCallback onBerubah,
  }) {
    return _db
        .channel(
          'terjual-$penyediaId-${DateTime.now().microsecondsSinceEpoch}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'terjual_penyedia',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'penyedia_id',
            value: penyediaId,
          ),
          callback: (_) => onBerubah(),
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) onBerubah();
          if (error != null) debugPrint('[Terjual] realtime: $error');
        });
  }
}
