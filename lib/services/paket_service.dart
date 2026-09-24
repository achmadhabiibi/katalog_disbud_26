import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/paket_sanggar.dart';

class PaketService {
  final SupabaseClient supabase = Supabase.instance.client;

  // ============================================================
  // AMBIL PAKET AKTIF SATU SANGGAR (untuk pelanggan)
  // ============================================================

  Future<List<PaketSanggar>> getPaketBySanggar(String sanggarId) async {
    final data = await supabase
        .from('paket_sanggar')
        .select()
        .eq('sanggar_id', sanggarId)
        .eq('is_aktif', true)
        .order('jumlah_tarian');

    return List<Map<String, dynamic>>.from(
      data,
    ).map((e) => PaketSanggar.fromMap(e)).toList();
  }

  // ============================================================
  // AMBIL TARIAN UNGGULAN SATU SANGGAR (dari sanggar_karya)
  // ============================================================

  Future<List<Map<String, dynamic>>> getTarianUnggulan(String sanggarId) async {
    final data = await supabase
        .from('sanggar_karya')
        .select()
        .eq('sanggar_id', sanggarId)
        .order('urutan');

    return List<Map<String, dynamic>>.from(data);
  }

  // ============================================================
  // ADMIN: SEMUA PAKET SATU SANGGAR (termasuk nonaktif)
  // ============================================================

  Future<List<PaketSanggar>> getAllPaketBySanggarAdmin(String sanggarId) async {
    final data = await supabase
        .from('paket_sanggar')
        .select()
        .eq('sanggar_id', sanggarId)
        .order('jumlah_tarian');

    return List<Map<String, dynamic>>.from(
      data,
    ).map((e) => PaketSanggar.fromMap(e)).toList();
  }

  // ============================================================
  // ADMIN: SIMPAN (UPSERT) HARGA PAKET
  // ============================================================

  Future<void> simpanPaket({
    required String sanggarId,
    required int jumlahTarian,
    required double harga,
    String? keterangan,
    String? keteranganEn,
    bool isAktif = true,
  }) async {
    await supabase.from('paket_sanggar').upsert({
      'sanggar_id': sanggarId,
      'jumlah_tarian': jumlahTarian,
      'harga': harga,
      'keterangan': keterangan,
      'keterangan_en': keteranganEn,
      'is_aktif': isAktif,
      'updated_at': DateTime.now().toIso8601String(),
    }, onConflict: 'sanggar_id,jumlah_tarian');
  }

  Future<void> hapusPaket(String id) async {
    await supabase.from('paket_sanggar').delete().eq('id', id);
  }
}
