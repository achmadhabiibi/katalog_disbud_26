import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================================
// BANNER BERANDA (public.banners, migrasi 20261008000000)
// ============================================================

/// Aksi saat banner diketuk, dari kolom action_type.
enum AksiBanner {
  /// Buka detail sanggar [BannerBeranda.targetId].
  detailSanggar,

  /// Buka URL [BannerBeranda.targetId] di browser.
  urlLuar,

  /// Banner informasi saja.
  tidakAda,
}

class BannerBeranda {
  const BannerBeranda({
    required this.id,
    required this.imageUrl,
    this.title,
    this.aksi = AksiBanner.tidakAda,
    this.targetId,
  });

  final String id;
  final String imageUrl;
  final String? title;
  final AksiBanner aksi;
  final String? targetId;

  /// null bila baris tidak punya gambar (tidak ditampilkan).
  static BannerBeranda? dariMap(Map<String, dynamic> row) {
    final gambar = row['image_url']?.toString().trim() ?? '';
    if (gambar.isEmpty) return null;

    final target = row['target_id']?.toString().trim() ?? '';
    final aksi = switch (row['action_type']?.toString().trim()) {
      'sanggar_detail' when target.isNotEmpty => AksiBanner.detailSanggar,
      'external_url' when urlAman(target) != null => AksiBanner.urlLuar,
      _ => AksiBanner.tidakAda,
    };
    final judul = row['title']?.toString().trim() ?? '';

    return BannerBeranda(
      id: row['id'].toString(),
      imageUrl: gambar,
      title: judul.isEmpty ? null : judul,
      aksi: aksi,
      targetId: target.isEmpty ? null : target,
    );
  }

  /// URL http/https saja; skema lain (intent:, javascript:, file:)
  /// dari data banner tidak dibuka.
  static Uri? urlAman(String nilai) {
    final uri = Uri.tryParse(nilai.trim());
    if (uri == null || uri.host.isEmpty) return null;
    return uri.scheme == 'https' || uri.scheme == 'http' ? uri : null;
  }
}

class BannerService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// Banner aktif, urut display_order.
  static Future<List<BannerBeranda>> aktif() async {
    final rows = await _db
        .from('banners')
        .select('id, title, image_url, action_type, target_id')
        .eq('is_active', true)
        .order('display_order', ascending: true);

    final hasil = [for (final row in rows) ?BannerBeranda.dariMap(row)];
    debugPrint('[Banner] ${hasil.length} banner aktif');
    return hasil;
  }
}
