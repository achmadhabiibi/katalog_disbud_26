import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'terjual_service.dart';

// ============================================================
// PEMUSIK / KOMUNITAS: JUMLAH TERJUAL
// ============================================================

class PemusikService {
  PemusikService._();

  /// Jumlah pesanan selesai pemusik / komunitas ini ("Terjual X") dari
  /// semua pembeli; id dicocokkan ke pemusik_id maupun komunitas_id.
  static Future<int> getSoldQuantityCount(String id) =>
      TerjualService.jumlah(id);

  /// Langganan real-time jumlah terjual; lihat [TerjualService.dengar].
  static RealtimeChannel dengarTerjual({
    required String pemusikId,
    required VoidCallback onBerubah,
  }) => TerjualService.dengar(penyediaId: pemusikId, onBerubah: onBerubah);
}
