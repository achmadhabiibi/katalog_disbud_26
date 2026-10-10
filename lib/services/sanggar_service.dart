import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'terjual_service.dart';

// ============================================================
// SANGGAR: JUMLAH TERJUAL
// ============================================================

class SanggarService {
  SanggarService._();

  /// Jumlah pesanan selesai sanggar ini ("Terjual X") dari semua pembeli,
  /// bukan hanya akun yang login.
  static Future<int> getSoldQuantityCount(String id) =>
      TerjualService.jumlah(id);

  /// Langganan real-time jumlah terjual; lihat [TerjualService.dengar].
  static RealtimeChannel dengarTerjual({
    required String sanggarId,
    required VoidCallback onBerubah,
  }) => TerjualService.dengar(penyediaId: sanggarId, onBerubah: onBerubah);
}
