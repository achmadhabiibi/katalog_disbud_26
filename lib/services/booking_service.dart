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
}