import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BookingService {
  final SupabaseClient supabase = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> getJadwalSanggar({
    required String sanggarId,
    required DateTime tanggal,
  }) async {
    final dateString =
        '${tanggal.year.toString().padLeft(4, '0')}-'
        '${tanggal.month.toString().padLeft(2, '0')}-'
        '${tanggal.day.toString().padLeft(2, '0')}';

    final data = await supabase
        .from('jadwal_sanggar')
        .select()
        .eq('sanggar_id', sanggarId)
        .eq('tanggal', dateString)
        .order('jam_mulai');

    return List<Map<String, dynamic>>.from(data);
  }

  // ============================================================
  // PESANAN MASUK HARI INI
  // ============================================================
  //
  // Admin Pusat (tanpa sanggarId): semua checkout (pesanan_group),
  // dari semua sanggar & pemusik.
  // Pengelola sanggar (sanggarId): item pesanan untuk sanggar itu
  // (pesanan_item), satu baris per pesanan yang perlu ia putuskan; RLS
  // membatasi ke sanggar yang dikelola. pesanan_group dibuat sebelum
  // item-nya dan tidak terbaca pengelola, jadi sinyal pesanan barunya
  // adalah INSERT pesanan_item (lihat PesananSanggarService).
  // ============================================================

  static String _tabelPesanan(String? sanggarId) =>
      sanggarId == null ? 'pesanan_group' : 'pesanan_item';

  /// Jumlah pesanan yang dibuat hari ini (00.00 sampai sebelum 00.00
  /// besok, waktu perangkat).
  Future<int> getJumlahPesananHariIni({String? sanggarId}) async {
    final now = DateTime.now();
    final awalHari = DateTime(now.year, now.month, now.day);
    final awalBesok = DateTime(now.year, now.month, now.day + 1);

    var query = supabase.from(_tabelPesanan(sanggarId)).count();
    if (sanggarId != null) query = query.eq('sanggar_id', sanggarId);
    return await query
        .gte('created_at', awalHari.toUtc().toIso8601String())
        .lt('created_at', awalBesok.toUtc().toIso8601String());
  }

  /// Realtime INSERT pesanan baru (cakupan sama dengan
  /// [getJumlahPesananHariIni]). [onPesananBaru] menerima created_at
  /// pesanan (waktu lokal) bila ada. [onStatus] menerima true setiap
  /// kali langganan tersambung, termasuk tersambung ulang.
  ///
  /// Lepas dengan `supabase.removeChannel(channel)`.
  RealtimeChannel dengarPesananBaru({
    String? sanggarId,
    required void Function(DateTime? dibuat) onPesananBaru,
    void Function(bool tersambung)? onStatus,
  }) {
    final cakupan = sanggarId ?? 'semua';
    return supabase
        .channel(
          'pesanan-hari-ini-$cakupan-${DateTime.now().microsecondsSinceEpoch}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: _tabelPesanan(sanggarId),
          filter: sanggarId == null
              ? null
              : PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: 'sanggar_id',
                  value: sanggarId,
                ),
          callback: (p) => onPesananBaru(
            DateTime.tryParse(
              p.newRecord['created_at']?.toString() ?? '',
            )?.toLocal(),
          ),
        )
        .subscribe((status, error) {
          onStatus?.call(status == RealtimeSubscribeStatus.subscribed);
          if (error != null) {
            debugPrint('[PesananHariIni] realtime $cakupan: $error');
          }
        });
  }
}
