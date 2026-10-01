import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// ULASAN PUBLIK SANGGAR / PEMUSIK / KOMUNITAS
// ============================================================
//
// Ulasan dibaca per penyedia (sanggar_id / pemusik_id /
// komunitas_id), TIDAK pernah difilter dengan auth.uid(): setiap
// pengunjung -- tamu maupun akun mana pun -- melihat daftar ulasan
// dan rata-rata rating yang sama. Kebijakan baca publiknya ada di
// migrasi 20261001000500_ulasan_publik.sql.
//
//   sanggar           : ulasan_pesanan + ulasan_booking (lama)
//   pemusik/komunitas : ulasan_pesanan (pemusik_id atau komunitas_id)
// ============================================================

class RingkasanUlasan {
  const RingkasanUlasan({
    required this.ulasan,
    required this.rataRata,
    required this.jumlahRating,
  });

  static const kosong = RingkasanUlasan(
    ulasan: [],
    rataRata: 0,
    jumlahRating: 0,
  );

  /// Terbaru lebih dulu.
  final List<Map<String, dynamic>> ulasan;

  /// Rata-rata semua rating 1..5; 0 bila belum ada.
  final double rataRata;
  final int jumlahRating;

  bool get adaRating => jumlahRating > 0;
}

class UlasanPublikService {
  UlasanPublikService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<RingkasanUlasan> sanggar(String sanggarId) => _muat([
    ('ulasan_pesanan', 'sanggar_id.eq.$sanggarId'),
    ('ulasan_booking', 'sanggar_id.eq.$sanggarId'),
  ]);

  /// Untuk halaman detail pemusik, yang juga dipakai komunitas: id
  /// dicocokkan ke pemusik_id maupun komunitas_id.
  static Future<RingkasanUlasan> pemusikAtauKomunitas(String id) =>
      _muat([('ulasan_pesanan', 'pemusik_id.eq.$id,komunitas_id.eq.$id')]);

  static Future<RingkasanUlasan> _muat(
    List<(String tabel, String filter)> sumber,
  ) async {
    final semua = <Map<String, dynamic>>[];

    // Satu tabel gagal (belum dimigrasi / kolom belum ada) tidak
    // menggagalkan yang lain.
    for (final (tabel, filter) in sumber) {
      try {
        final rows = await _db
            .from(tabel)
            .select()
            .or(filter)
            .order('created_at', ascending: false);
        semua.addAll(List<Map<String, dynamic>>.from(rows));
      } catch (e) {
        debugPrint('[UlasanPublik] $tabel tidak dimuat: $e');
      }
    }

    semua.sort(
      (a, b) =>
          '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'),
    );

    final rating = [
      for (final u in semua)
        if ((u['rating'] as num?)?.toDouble() case final r?
            when r >= 1 && r <= 5)
          r,
    ];

    return RingkasanUlasan(
      ulasan: semua,
      rataRata: rating.isEmpty
          ? 0
          : rating.reduce((a, b) => a + b) / rating.length,
      jumlahRating: rating.length,
    );
  }
}
