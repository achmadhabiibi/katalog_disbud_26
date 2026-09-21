import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/keranjang_item.dart';

class KeranjangService {
  final SupabaseClient supabase = Supabase.instance.client;

  String get _uid => supabase.auth.currentUser!.id;

  // ============================================================
  // TAMBAH KE KERANJANG
  // ============================================================

  // Harga di-snapshot dari paket yang dipilih pada saat ini juga
  // -- begitu masuk keranjang, harga terkunci dan tidak berubah
  // walau harga paket di sanggar diedit admin setelahnya.
  // ============================================================

  Future<void> tambahKeKeranjang({
    String? sanggarId,
    String? pemusikId,
    String? komunitasId,
    String? paketId,
    String? pemusikKaryaId,
    required int jumlahTarian,
    required double harga,
    String? namaPemesan,
    String? nomorTelepon,
    required DateTime tanggalAcara,
    String? waktuAcara,
    required String lokasiAcara,
    String? catatan,
    required List<Map<String, String>> tarianDipilih, // [{id, nama}]
  }) async {
    final providers = [
      sanggarId,
      pemusikId,
      komunitasId,
    ].where((value) => value != null && value.isNotEmpty).length;

    if (providers != 1) {
      throw ArgumentError('Tepat satu provider harus dipilih');
    }

    double hargaFinal = harga;

    if (pemusikId != null) {
      if (pemusikKaryaId == null || pemusikKaryaId.trim().isEmpty) {
        throw ArgumentError('Produk alat musik wajib dipilih');
      }

      final produk = await supabase
          .from('pemusik_karya')
          .select('id, pemusik_id, harga, judul_karya')
          .eq('id', pemusikKaryaId)
          .eq('pemusik_id', pemusikId)
          .maybeSingle();

      if (produk == null) {
        throw Exception(
          'Produk musik tidak ditemukan atau bukan milik pemusik ini',
        );
      }

      final rawHarga = produk['harga'];
      hargaFinal = rawHarga is num
          ? rawHarga.toDouble()
          : double.tryParse(rawHarga?.toString() ?? '') ?? 0;

      if (hargaFinal <= 0) {
        throw Exception('Harga produk belum diatur oleh admin');
      }

      final existing = await supabase
          .from('keranjang')
          .select('id, pemusik_karya_id')
          .eq('user_id', _uid)
          .eq('pemusik_id', pemusikId)
          .maybeSingle();

      if (existing != null) {
        throw Exception(
          'Pemusik ini sudah ada di keranjang. Satu pemusik hanya boleh dipesan untuk satu alat musik.',
        );
      }
    }

    final tanggalString =
        '${tanggalAcara.year.toString().padLeft(4, '0')}-'
        '${tanggalAcara.month.toString().padLeft(2, '0')}-'
        '${tanggalAcara.day.toString().padLeft(2, '0')}';

    final inserted = await supabase
        .from('keranjang')
        .insert({
          'user_id': _uid,
          'sanggar_id': sanggarId,
          'pemusik_id': pemusikId,
          'komunitas_id': komunitasId,
          'paket_id': paketId,
          'pemusik_karya_id': pemusikKaryaId,
          'jumlah_tarian': jumlahTarian,
          'harga': hargaFinal,
          'nama_pemesan': namaPemesan,
          'nomor_telepon': nomorTelepon,
          'tanggal_acara': tanggalString,
          'waktu_acara': waktuAcara,
          'lokasi_acara': lokasiAcara,
          'catatan': catatan,
        })
        .select()
        .single();

    final keranjangId = inserted['id'].toString();

    if (tarianDipilih.isNotEmpty) {
      await supabase
          .from('keranjang_tarian')
          .insert(
            tarianDipilih
                .map(
                  (t) => {
                    'keranjang_id': keranjangId,
                    'sanggar_karya_id': t['id'],
                    'user_id': _uid,
                  },
                )
                .toList(),
          );
    }
  }

  // ============================================================
  // AMBIL ISI KERANJANG
  // ============================================================

  Future<List<KeranjangItem>> getKeranjang() async {
    final data = await supabase
        .from('keranjang')
        .select(
          '*, sanggar(*), pemusik(*), komunitas:komunitas_pemusik(*), pemusik_karya:pemusik_karya_id(*)',
        )
        .eq('user_id', _uid)
        .order('created_at');

    final rows = List<Map<String, dynamic>>.from(data);

    if (rows.isEmpty) return [];

    final keranjangIds = rows.map((e) => e['id'].toString()).toList();

    final tarianData = await supabase
        .from('keranjang_tarian')
        .select('keranjang_id, sanggar_karya_id, sanggar_karya(*)')
        .inFilter('keranjang_id', keranjangIds);

    final tarianRows = List<Map<String, dynamic>>.from(tarianData);

    return rows.map((row) {
      final id = row['id'].toString();

      final tarianForItem = tarianRows
          .where((t) => t['keranjang_id'].toString() == id)
          .map(
            (t) => TarianDipilih.fromMap({
              'sanggar_karya_id': t['sanggar_karya_id'],
              'nama_tarian': t['sanggar_karya']?['nama_karya'] ?? 'Tarian',
              'nama_tarian_en': t['sanggar_karya']?['nama_karya_en'],
            }),
          )
          .toList();

      return KeranjangItem.fromMap(
        row,
        namaSanggar:
            row['sanggar']?['nama_sanggar']?.toString() ??
            row['pemusik']?['nama_musisi']?.toString() ??
            row['komunitas']?['nama_komunitas']?.toString(),
        tarian: tarianForItem,
      );
    }).toList();
  }

  // ============================================================
  // HAPUS ITEM KERANJANG
  // ============================================================

  Future<void> hapusDariKeranjang(String id) async {
    await supabase.from('keranjang').delete().eq('id', id);
  }

  // ============================================================
  // CHECKOUT: keranjang -> pesanan_group + pesanan_item
  // ============================================================

  // Satu kali checkout bisa mencakup item dari beberapa sanggar
  // berbeda (mirip checkout multi-seller di marketplace). Semua
  // item keranjang pelanggan dijadikan satu pesanan_group dengan
  // satu total harga & satu bukti transfer.
  //
  // Status awal pesanan:
  // "menunggu_pembayaran"
  //
  // Artinya pelanggan bisa memilih "Bayar Nanti".
  // Bukti transfer tetap bisa diupload kemudian melalui
  // Checkout / Detail Pesanan / Riwayat Pesanan.
  // ============================================================

  Future<Map<String, dynamic>> checkout({
    String? alamatPemesan,
    String? metodePembayaran,
    String? lokasiAcara,
  }) async {
    final lokasi = lokasiAcara?.trim() ?? '';

    if (lokasi.isEmpty) {
      throw Exception('Lokasi acara belum dipilih.');
    }

    final data = await supabase.rpc(
      'checkout_keranjang',
      params: {
        'p_lokasi_acara': lokasi,
        'p_alamat_pemesan':
            (alamatPemesan == null || alamatPemesan.trim().isEmpty)
            ? null
            : alamatPemesan.trim(),
        'p_metode_pembayaran':
            (metodePembayaran == null || metodePembayaran.trim().isEmpty)
            ? 'Bayar di Tempat'
            : metodePembayaran.trim(),
      },
    );

    if (data is! Map) {
      throw Exception('Respons checkout dari server tidak valid.');
    }

    return Map<String, dynamic>.from(data);
  }

  String? _gabungkanCatatan(
    String? catatanAsli, {
    String? alamatPemesan,
    String? metodePembayaran,
  }) {
    final parts = <String>[];
    if (catatanAsli != null && catatanAsli.trim().isNotEmpty) {
      parts.add(catatanAsli.trim());
    }
    if (alamatPemesan != null && alamatPemesan.trim().isNotEmpty) {
      parts.add('Alamat profil: ${alamatPemesan.trim()}');
    }
    if (metodePembayaran != null && metodePembayaran.trim().isNotEmpty) {
      parts.add('Metode pembayaran: ${metodePembayaran.trim()}');
    }
    return parts.isEmpty ? null : parts.join('\n');
  }

  // ============================================================
  // UPLOAD BUKTI TRANSFER
  // ============================================================

  Future<void> uploadBuktiTransfer({
    required String pesananGroupId,
    required Uint8List fileBytes,
    required String fileExt,
  }) async {
    final path = '$_uid/$pesananGroupId.$fileExt';

    await supabase.storage
        .from('bukti_transfer')
        .uploadBinary(
          path,
          fileBytes,
          fileOptions: const FileOptions(upsert: true),
        );

    final publicUrl = supabase.storage
        .from('bukti_transfer')
        .getPublicUrl(path);

    await supabase
        .from('pesanan_group')
        .update({
          'bukti_transfer_url': publicUrl,
          'status': 'menunggu_konfirmasi',
        })
        .eq('id', pesananGroupId);
  }

  // ============================================================
  // RIWAYAT PESANAN
  // ============================================================

  Future<List<Map<String, dynamic>>> getRiwayatPesanan() async {
    final data = await supabase
        .from('pesanan_group')
        .select(
          '*, pesanan_item(*, '
          'sanggar(nama_sanggar, nama_pic, nomor_pic), '
          'pemusik(nama_musisi, nama_panggung, kontak_wa), '
          'komunitas:komunitas_pemusik(nama_komunitas, kontak_wa), '
          'pesanan_item_tarian(nama_tarian))',
        )
        .eq('user_id', _uid)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  // ============================================================
  // DETAIL PESANAN
  // ============================================================

  Future<Map<String, dynamic>> getPesananGroupDetail(String groupId) async {
    final data = await supabase
        .from('pesanan_group')
        .select(
          '*, pesanan_item(*, '
          'sanggar(nama_sanggar, nama_pic, nomor_pic), '
          'pemusik(nama_musisi, nama_panggung, kontak_wa), '
          'komunitas:komunitas_pemusik(nama_komunitas, kontak_wa), '
          'pesanan_item_tarian(nama_tarian))',
        )
        .eq('id', groupId)
        .single();

    return Map<String, dynamic>.from(data);
  }

  // ============================================================
  // ADMIN: KONFIRMASI PEMBAYARAN
  // ============================================================

  Future<List<Map<String, dynamic>>> getPesananGroupAdmin({
    String? status,
  }) async {
    var query = supabase
        .from('pesanan_group')
        .select(
          '*, pesanan_item(*, '
          'sanggar(nama_sanggar), '
          'pesanan_item_tarian(nama_tarian))',
        );

    if (status != null) {
      query = query.eq('status', status);
    }

    final data = await query.order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  // ============================================================
  // ADMIN: KONFIRMASI PEMBAYARAN
  // ============================================================

  Future<void> konfirmasiPembayaran(String groupId) async {
    await supabase
        .from('pesanan_group')
        .update({
          'status': 'dibayar',
          'confirmed_at': DateTime.now().toIso8601String(),
        })
        .eq('id', groupId);

    await supabase
        .from('pesanan_item')
        .update({'status': 'diterima'})
        .eq('pesanan_group_id', groupId);
  }

  // ============================================================
  // ADMIN: TOLAK PEMBAYARAN
  // ============================================================

  Future<void> tolakPembayaran(String groupId, {String? alasan}) async {
    await supabase
        .from('pesanan_group')
        .update({'status': 'ditolak', 'catatan_admin': alasan})
        .eq('id', groupId);

    await supabase
        .from('pesanan_item')
        .update({'status': 'ditolak'})
        .eq('pesanan_group_id', groupId);
  }
}
