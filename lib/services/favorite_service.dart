import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/localized_text.dart';

class FavoriteService {
  static final SupabaseClient client = Supabase.instance.client;

  static String? get userId => client.auth.currentUser?.id;

  static Future<int> countFavorites() async {
    final id = userId;
    if (id == null) return 0;

    var total = 0;
    for (final table in ['pemusik_favorit', 'komunitas_favorit']) {
      final rows = await client.from(table).select('user_id').eq('user_id', id);
      total += rows.length;
    }
    return total;
  }

  static Future<List<Map<String, dynamic>>> getPemusikFavorites() async {
    final id = userId;
    if (id == null) return [];

    final rows = await client
        .from('pemusik_favorit')
        .select('pemusik(*)')
        .eq('user_id', id)
        .order('created_at', ascending: false);

    return rows
        .map<Map<String, dynamic>>((row) {
          final pemusik = row['pemusik'];
          if (pemusik == null) return <String, dynamic>{};
          return pemusik is Map<String, dynamic>
              ? pemusik
              : Map<String, dynamic>.from(pemusik as Map);
        })
        .where((item) => item.isNotEmpty)
        .toList();
  }

  static Future<List<Map<String, dynamic>>> getKomunitasFavorites() async {
    final id = userId;
    if (id == null) return [];

    final rows = await client
        .from('komunitas_favorit')
        .select('komunitas_pemusik(*)')
        .eq('user_id', id)
        .order('created_at', ascending: false);

    return rows
        .map<Map<String, dynamic>>((row) {
          final komunitas = row['komunitas_pemusik'];
          if (komunitas == null) return <String, dynamic>{};
          return komunitas is Map<String, dynamic>
              ? komunitas
              : Map<String, dynamic>.from(komunitas as Map);
        })
        .where((item) => item.isNotEmpty)
        .toList();
  }

  static Future<bool> isPemusikFavorite(String pemusikId) {
    return _isEntityFavorite('pemusik_favorit', 'pemusik_id', pemusikId);
  }

  static Future<bool> togglePemusik(String pemusikId) {
    return _toggleEntityFavorite('pemusik_favorit', 'pemusik_id', pemusikId);
  }

  static Future<bool> isKomunitasFavorite(String komunitasId) {
    return _isEntityFavorite('komunitas_favorit', 'komunitas_id', komunitasId);
  }

  static Future<bool> toggleKomunitas(String komunitasId) {
    return _toggleEntityFavorite(
      'komunitas_favorit',
      'komunitas_id',
      komunitasId,
    );
  }

  static Future<bool> _isEntityFavorite(
    String table,
    String column,
    String entityId,
  ) async {
    final id = userId;
    if (id == null) return false;
    final row = await client
        .from(table)
        .select(column)
        .eq('user_id', id)
        .eq(column, entityId)
        .maybeSingle();
    return row != null;
  }

  static Future<bool> _toggleEntityFavorite(
    String table,
    String column,
    String entityId,
  ) async {
    final id = userId;
    if (id == null) {
      throw StateError(
        tr(
          'Silakan masuk untuk menyimpan favorit.',
          'Please sign in to save favorites.',
        ),
      );
    }
    final favorite = await _isEntityFavorite(table, column, entityId);
    if (favorite) {
      await client.from(table).delete().eq('user_id', id).eq(column, entityId);
      return false;
    }
    await client.from(table).insert({'user_id': id, column: entityId});
    return true;
  }
}
