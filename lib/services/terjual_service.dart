import 'dart:async';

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
// Halaman detail memakai SanggarService & PemusikService; kartu
// katalog memakai TerjualKatalog (satu peta untuk semua kartu).
// ============================================================

class TerjualService {
  TerjualService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<int> jumlah(String penyediaId) async {
    final hasil = await _db.rpc('jumlah_terjual', params: {'p_id': penyediaId});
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
        .channel('terjual-$penyediaId-${DateTime.now().microsecondsSinceEpoch}')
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

  /// Jumlah terjual semua penyedia yang sudah punya pesanan selesai,
  /// {id: jumlah}. terjual_penyedia berisi satu baris per penyedia, jadi
  /// satu query kecil mencukupi seluruh katalog (tanpa daftar id
  /// panjang di URL).
  static Future<Map<String, int>> semua() async {
    final rows = await _db
        .from('terjual_penyedia')
        .select('penyedia_id, jumlah')
        .gt('jumlah', 0);
    return {
      for (final row in rows)
        row['penyedia_id'].toString(): (row['jumlah'] as num?)?.toInt() ?? 0,
    };
  }

  /// Langganan real-time seluruh terjual_penyedia (untuk katalog).
  /// [onBaris] menerima id & jumlah baru; [onTersambung] dipanggil
  /// setiap kali langganan tersambung (termasuk tersambung ulang).
  static RealtimeChannel dengarSemua({
    required void Function(String id, int jumlah) onBaris,
    required VoidCallback onTersambung,
  }) {
    return _db
        .channel('terjual-katalog-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'terjual_penyedia',
          callback: (p) {
            final id = p.newRecord['penyedia_id']?.toString();
            final jumlah = (p.newRecord['jumlah'] as num?)?.toInt();
            if (id != null && jumlah != null) onBaris(id, jumlah);
          },
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) onTersambung();
          if (error != null) debugPrint('[Terjual] realtime katalog: $error');
        });
  }
}

// ============================================================
// TERJUAL UNTUK KARTU KATALOG
// ============================================================
//
// Satu peta {id penyedia: jumlah terjual} untuk semua SanggarCard &
// PemusikCard (Beranda, katalog, favorit). Diisi oleh daftar katalog
// (SupabaseService.getSanggar / getPemusik) atau oleh kartu pertama
// yang tampil, lalu diperbarui Realtime selama masih ada kartu yang
// mendengarkan; langganan dilepas 30 detik setelah kartu terakhir
// hilang (berpindah layar tidak memutus-sambung langganan).
// ============================================================

class TerjualKatalog extends ChangeNotifier {
  TerjualKatalog._();

  static final instance = TerjualKatalog._();

  final Map<String, int> _jumlah = {};
  bool _dimuat = false;
  Future<Map<String, int>?>? _memuat;
  RealtimeChannel? _channel;
  Timer? _lepas;

  /// Jumlah terjual penyedia [id]; null bila angka belum (atau gagal)
  /// dimuat, sehingga kartu tidak menampilkan "0" yang keliru.
  int? jumlah(String? id) => !_dimuat || id == null ? null : (_jumlah[id] ?? 0);

  /// Muat sekali (panggilan bersamaan berbagi satu permintaan); [paksa]
  /// memuat ulang. null bila gagal (mis. migrasi belum dijalankan).
  Future<Map<String, int>?> muat({bool paksa = false}) {
    if (_dimuat && !paksa) return Future.value(Map.unmodifiable(_jumlah));
    return _memuat ??= _ambil().whenComplete(() => _memuat = null);
  }

  Future<Map<String, int>?> _ambil() async {
    try {
      final hasil = await TerjualService.semua();
      final berubah = !_dimuat || !mapEquals(hasil, _jumlah);
      _jumlah
        ..clear()
        ..addAll(hasil);
      _dimuat = true;
      if (berubah) notifyListeners();
      return Map.unmodifiable(_jumlah);
    } catch (e) {
      debugPrint('[TerjualKatalog] gagal dimuat: $e');
      return _dimuat ? Map.unmodifiable(_jumlah) : null;
    }
  }

  void _ubah(String id, int jumlah) {
    if (_jumlah[id] == jumlah) return;
    _jumlah[id] = jumlah;
    if (_dimuat) notifyListeners();
  }

  @override
  void addListener(VoidCallback listener) {
    final pertama = !hasListeners;
    super.addListener(listener);
    if (pertama) _mulai();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners || _channel == null) return;
    _lepas?.cancel();
    _lepas = Timer(const Duration(seconds: 30), _berhenti);
  }

  void _mulai() {
    _lepas?.cancel();
    if (_channel != null) return;
    try {
      unawaited(muat());
      _channel = TerjualService.dengarSemua(
        onBaris: _ubah,
        // Tersambung (ulang): muat ulang agar perubahan selama terputus
        // ikut masuk.
        onTersambung: () => unawaited(muat(paksa: true)),
      );
    } catch (e) {
      // Supabase belum siap (mis. uji widget): kartu tanpa angka terjual.
      debugPrint('[TerjualKatalog] realtime tidak dimulai: $e');
    }
  }

  void _berhenti() {
    if (hasListeners || _channel == null) return;
    Supabase.instance.client.removeChannel(_channel!);
    _channel = null;
  }
}
