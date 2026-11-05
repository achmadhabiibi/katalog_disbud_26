import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/paket_sanggar.dart';

class PaketService {
  final SupabaseClient supabase = Supabase.instance.client;

  // ============================================================
  // STANDAR PAKET DEFAULT TIER
  // ============================================================
  //
  // Digunakan bila sanggar belum memiliki entri paket kustom di Supabase:
  // - Paket 1 Tarian: Rp 1.000.000
  // - Paket 2 Tarian: Rp 1.500.000
  // - Paket 3 Tarian: Rp 20.000.000
  // ============================================================

  static List<PaketSanggar> getDefaultPaketList(String sanggarId) {
    String makeUuid(int tier) {
      final hex = sanggarId.replaceAll('-', '').padRight(12, '0').substring(0, 12);
      return '0000000$tier-0000-4000-8000-$hex';
    }

    return [
      PaketSanggar(
        id: makeUuid(1),
        sanggarId: sanggarId,
        jumlahTarian: 1,
        harga: 1000000,
        keterangan: 'Paket 1 Tarian (Standar)',
        keteranganEn: '1-Dance Package (Standard)',
        isAktif: true,
      ),
      PaketSanggar(
        id: makeUuid(2),
        sanggarId: sanggarId,
        jumlahTarian: 2,
        harga: 1500000,
        keterangan: 'Paket 2 Tarian (Standar)',
        keteranganEn: '2-Dance Package (Standard)',
        isAktif: true,
      ),
      PaketSanggar(
        id: makeUuid(3),
        sanggarId: sanggarId,
        jumlahTarian: 3,
        harga: 20000000,
        keterangan: 'Paket 3 Tarian (Standar)',
        keteranganEn: '3-Dance Package (Standard)',
        isAktif: true,
      ),
    ];
  }

  // ============================================================
  // AMBIL PAKET AKTIF SATU SANGGAR (untuk pelanggan)
  // ============================================================

  Future<List<PaketSanggar>> getPaketBySanggar(String sanggarId) async {
    try {
      final data = await supabase
          .from('paket_sanggar')
          .select()
          .eq('sanggar_id', sanggarId)
          .eq('is_aktif', true)
          .order('jumlah_tarian');

      final list = List<Map<String, dynamic>>.from(
        data,
      ).map((e) => PaketSanggar.fromMap(e)).toList();

      if (list.isNotEmpty) {
        return list;
      }
    } catch (e) {
      debugPrint('[PaketService] Gagal mengambil paket sanggar: $e');
    }

    // Fallback dinamis: Jangan tampilkan pesan kosong, gunakan tier standar
    return getDefaultPaketList(sanggarId);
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
