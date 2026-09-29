import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/catatan_pesanan.dart';
import '../models/status_pesanan.dart';

// ============================================================
// PESANAN UNTUK PENGELOLA SANGGAR
// ============================================================
//
// Satu baris = satu pesanan_item milik sanggar (beserta
// pesanan_group-nya). Query selalu difilter sanggar_id, dan RLS
// memastikan pengelola hanya bisa membaca sanggarnya sendiri.
//
// Real-time (migrasi 20260929000500_realtime_pesanan):
//   pesanan_item  INSERT/UPDATE, filter sanggar_id -> pesanan baru
//   pesanan_group UPDATE -> bukti transfer / konfirmasi admin
// pesanan_group dibuat sebelum item-nya, jadi event INSERT group tidak
// sampai ke pengelola; sinyal pesanan baru adalah INSERT item.
// ============================================================

class PesananSanggarService {
  static SupabaseClient get _db => Supabase.instance.client;

  static Future<List<Map<String, dynamic>>> muat(String sanggarId) async {
    final data = await _db
        .from('pesanan_item')
        .select(
          '*, pesanan_group(id, order_code, status, created_at, '
          'bukti_transfer_url), pesanan_item_tarian(nama_tarian)',
        )
        .eq('sanggar_id', sanggarId);
    return List<Map<String, dynamic>>.from(data);
  }

  /// [pemakai] membedakan langganan dari layar berbeda.
  static RealtimeChannel dengar({
    required String pemakai,
    required String sanggarId,
    required VoidCallback onBerubah,
    void Function(bool tersambung)? onStatus,
  }) {
    return _db
        .channel('pesanan-sanggar-$pemakai-$sanggarId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_item',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'sanggar_id',
            value: sanggarId,
          ),
          callback: (p) {
            debugPrint('[PesananSanggar] pesanan_item ${p.eventType.name}');
            onBerubah();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'pesanan_group',
          callback: (p) {
            debugPrint('[PesananSanggar] pesanan_group update');
            onBerubah();
          },
        )
        .subscribe((status, error) {
          onStatus?.call(status == RealtimeSubscribeStatus.subscribed);
          debugPrint(
            '[PesananSanggar] realtime $pemakai: ${status.name}'
            '${error != null ? ' ($error)' : ''}',
          );
        });
  }

  static Future<void> berhenti(RealtimeChannel? channel) async {
    if (channel != null) await _db.removeChannel(channel);
  }
}

// ============================================================
// BANTUAN TAMPILAN
// ============================================================

extension PesananSanggarX on Map<String, dynamic> {
  Map<String, dynamic> get _group =>
      this['pesanan_group'] as Map<String, dynamic>? ?? const {};

  String get idItem => this['id'].toString();
  String get kodePesanan => _group['order_code']?.toString() ?? '-';
  String get statusMentah => _group['status']?.toString() ?? '';

  StatusPesanan get tahap => StatusPesanan.fromGroup({
    'status': _group['status'],
    'pesanan_item': [this],
  });

  DateTime? get dipesanPada =>
      DateTime.tryParse(_group['created_at']?.toString() ?? '')?.toLocal();

  /// Hari acara (tanpa jam).
  DateTime? get hariAcara {
    final t = DateTime.tryParse(this['tanggal_acara']?.toString() ?? '');
    return t == null ? null : DateTime(t.year, t.month, t.day);
  }

  CatatanPesanan get catatanTerurai =>
      CatatanPesanan.urai(this['catatan']?.toString());

  /// "19:00 WIB", atau beberapa jam tampil: "19:00 · 20:30 WIB".
  String get jamTampil {
    final jamTarian = catatanTerurai.jamTarian
        .map((j) => j.split('·').last.trim())
        .where((j) => j.isNotEmpty)
        .toList();
    if (jamTarian.isNotEmpty) return '${jamTarian.join(' · ')} WIB';

    final waktu = this['waktu_acara']?.toString() ?? '';
    return waktu.length >= 5
        ? '${waktu.substring(0, 5)} WIB'
        : 'Jam belum diatur';
  }

  bool get sudahLewat {
    final hari = hariAcara;
    if (hari == null) return false;
    final kini = DateTime.now();
    return hari.isBefore(DateTime(kini.year, kini.month, kini.day));
  }
}

/// "Hari ini", "Besok", "3 hari lagi", "Kemarin", "5 hari lalu".
String labelRelatifHari(DateTime hari) {
  final kini = DateTime.now();
  final hariIni = DateTime(kini.year, kini.month, kini.day);
  final selisih = hari.difference(hariIni).inDays;
  return switch (selisih) {
    0 => 'Hari ini',
    1 => 'Besok',
    -1 => 'Kemarin',
    > 1 => '$selisih hari lagi',
    _ => '${-selisih} hari lalu',
  };
}

/// Urutan untuk pengelola: acara mendatang terdekat lebih dulu, lalu
/// acara yang sudah lewat dari yang terbaru.
int urutanJadwal(Map<String, dynamic> a, Map<String, dynamic> b) {
  final ha = a.hariAcara;
  final hb = b.hariAcara;

  // Tanpa tanggal acara: taruh paling bawah.
  if (ha == null || hb == null) {
    if (ha == hb) return 0;
    return ha == null ? 1 : -1;
  }

  final lewatA = a.sudahLewat;
  final lewatB = b.sudahLewat;
  if (lewatA != lewatB) return lewatA ? 1 : -1;

  // Mendatang: terdekat dulu. Sudah lewat: terbaru dulu.
  return lewatA ? hb.compareTo(ha) : ha.compareTo(hb);
}
