import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/catatan_pesanan.dart';
import '../models/keranjang_item.dart';
import '../models/media_ulasan.dart';
import '../models/paket_sanggar.dart';
import '../models/status_pesanan.dart';
import '../utils/image_compress_helper.dart';
import 'booking_events.dart';
import 'bukti_transfer.dart';
import 'kontak_profil.dart';
import 'laporan_pesanan_service.dart';
import '../l10n/localized_text.dart';

class KeranjangService {
  final SupabaseClient supabase = Supabase.instance.client;

  String get _uid => supabase.auth.currentUser!.id;

  String? _nullableUuid(dynamic value) {
    if (value == null) return null;

    final text = value.toString().trim();

    if (text.isEmpty || text.toLowerCase() == 'null') {
      return null;
    }

    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(text);

    return isUuid ? text : null;
  }

  // ============================================================
  // JUMLAH ITEM KERANJANG (BADGE)
  // ============================================================
  //
  // Satu sumber untuk badge semua CartIconButton. Hapus & checkout
  // menyegarkannya sendiri; tambahKeKeranjang tidak, supaya badge naik
  // tepat saat animasi terbang mendarat (lihat FlyToCart) -- pemanggil
  // yang tidak memakai animasi memanggil segarkanJumlahKeranjang().
  // ============================================================

  static final jumlahItem = ValueNotifier<int>(0);

  static Future<void> segarkanJumlahKeranjang() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      jumlahItem.value = 0;
      return;
    }

    try {
      final res = await client
          .from('keranjang')
          .select('id')
          .eq('user_id', uid)
          .count(CountOption.exact);
      // Sesi bisa berganti selama query berjalan.
      if (client.auth.currentUser?.id == uid) jumlahItem.value = res.count;
    } catch (e) {
      debugPrint('[Keranjang] jumlah item gagal dimuat: $e');
    }
  }

  // ============================================================
  // TAMBAH KE KERANJANG
  // ============================================================

  // Harga di-snapshot dari paket yang dipilih pada saat ini juga
  // -- begitu masuk keranjang, harga terkunci dan tidak berubah
  // walau harga paket di sanggar diedit admin setelahnya.
  // Mengembalikan id baris keranjang baru (dipakai Pesan Langsung).
  // ============================================================

  Future<String> tambahKeKeranjang({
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

    final tanggalString =
        '${tanggalAcara.year.toString().padLeft(4, '0')}-'
        '${tanggalAcara.month.toString().padLeft(2, '0')}-'
        '${tanggalAcara.day.toString().padLeft(2, '0')}';

    final inserted = await supabase
        .from('keranjang')
        .insert({
          'user_id': _uid,
          'sanggar_id': _nullableUuid(sanggarId),
          'pemusik_id': _nullableUuid(pemusikId),
          'komunitas_id': _nullableUuid(komunitasId),
          'paket_id': _nullableUuid(paketId),
          'pemusik_karya_id': _nullableUuid(pemusikKaryaId),
          'jumlah_tarian': jumlahTarian,
          'harga': harga,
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

    return keranjangId;
  }

  // ============================================================
  // AMBIL ISI KERANJANG
  // ============================================================

  Future<List<KeranjangItem>> getKeranjang() async {
    final data = await supabase
        .from('keranjang')
        .select('*, sanggar(*), pemusik(*), komunitas:komunitas_pemusik(*)')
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

    // Produk pemusik (judul, instrumen, foto) untuk item musik: dimuat
    // terpisah lalu ditempel sebagai row['pemusik_karya'], yang sudah
    // dibaca KeranjangItem.fromMap. Gagal dimuat tidak menggagalkan
    // keranjang (judul jatuh ke "Pemesanan musik").
    final karyaIds = {
      for (final row in rows) ?_nullableUuid(row['pemusik_karya_id']),
    };
    if (karyaIds.isNotEmpty) {
      try {
        final karya = await supabase
            .from('pemusik_karya')
            .select('id, judul_karya, instrumen, foto_url')
            .inFilter('id', karyaIds.toList());
        final perId = {for (final k in karya) k['id'].toString(): k};
        for (final row in rows) {
          final k = perId[row['pemusik_karya_id']?.toString()];
          if (k != null) row['pemusik_karya'] = k;
        }
      } catch (e) {
        debugPrint('[Keranjang] produk pemusik tidak dimuat: $e');
      }
    }

    return rows.map((row) {
      final id = row['id'].toString();

      final tarianForItem = tarianRows
          .where((t) => t['keranjang_id'].toString() == id)
          .map(
            (t) => TarianDipilih.fromMap({
              'sanggar_karya_id': t['sanggar_karya_id'],
              'nama_tarian': t['sanggar_karya']?['nama_karya'] ?? 'Tarian',
              'nama_tarian_en': t['sanggar_karya']?['nama_karya_en'],
              'foto_url': t['sanggar_karya']?['foto_url'],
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
    await segarkanJumlahKeranjang();
  }

  // ============================================================
  // UBAH ITEM KERANJANG
  // ============================================================
  //
  // Detail acara (tanggal, jam, lokasi, catatan) selalu bisa diubah.
  // Untuk item sanggar, [paket] & [tarianBaru] (id sanggar_karya)
  // mengganti paket dan tarian: harga & jumlah tarian ikut paket
  // baru. Tanpa [paket], harga yang sudah terkunci tidak disentuh.
  // ============================================================

  Future<void> ubahItemKeranjang({
    required String id,
    required DateTime tanggalAcara,
    String? waktuAcara,
    required String lokasiAcara,
    String? catatan,
    PaketSanggar? paket,
    List<String>? tarianLama,
    List<String>? tarianBaru,
  }) async {
    final tanggalString =
        '${tanggalAcara.year.toString().padLeft(4, '0')}-'
        '${tanggalAcara.month.toString().padLeft(2, '0')}-'
        '${tanggalAcara.day.toString().padLeft(2, '0')}';

    final rows = await supabase
        .from('keranjang')
        .update({
          'tanggal_acara': tanggalString,
          'waktu_acara': waktuAcara,
          'lokasi_acara': lokasiAcara,
          'catatan': catatan,
          if (paket != null) ...{
            'paket_id': paket.id,
            'jumlah_tarian': paket.jumlahTarian,
            'harga': paket.harga,
          },
        })
        .eq('id', id)
        .eq('user_id', _uid)
        .select('id');

    // RLS yang menolak UPDATE tidak melempar error, hanya 0 baris.
    if (rows.isEmpty) {
      throw StateError(
        tr('Item keranjang tidak ditemukan', 'Cart item not found'),
      );
    }

    if (tarianBaru == null) return;

    // Hanya selisihnya yang disentuh: tarian baru ditambah dulu, baru
    // yang dilepas dihapus, jadi item tidak pernah kosong tarian.
    final lama = (tarianLama ?? const <String>[]).toSet();
    final baru = tarianBaru.toSet();
    final tambah = baru.difference(lama);
    final hapus = lama.difference(baru);

    if (tambah.isNotEmpty) {
      await supabase
          .from('keranjang_tarian')
          .insert(
            tambah
                .map(
                  (karyaId) => {
                    'keranjang_id': id,
                    'sanggar_karya_id': karyaId,
                    'user_id': _uid,
                  },
                )
                .toList(),
          );
    }

    if (hapus.isNotEmpty) {
      await supabase
          .from('keranjang_tarian')
          .delete()
          .eq('keranjang_id', id)
          .inFilter('sanggar_karya_id', hapus.toList());
    }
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
  //
  // [itemIds]: hanya item terpilih (centang di keranjang) yang
  // dipesan; sisanya tetap di keranjang. null = seluruh keranjang.
  //
  // Lokasi acara tiap item: [lokasiAcara] bila pelanggan memilih
  // alamat di Checkout (berlaku untuk semua item), selain itu lokasi
  // yang diisi saat memesan; [lokasiCadangan] (alamat utama / lokasi
  // Profil) hanya untuk item yang belum punya lokasi.
  // [catatanLokasi] / [catatanLokasiCadangan] (patokan & penanggung
  // jawab) ikut ke catatan item yang memakai lokasi tersebut.
  // ============================================================

  Future<Map<String, dynamic>> checkout({
    String? metodePembayaran,
    String? lokasiAcara,
    String? catatanLokasi,
    String? lokasiCadangan,
    String? catatanLokasiCadangan,
    Set<String>? itemIds,
  }) async {
    String? isi(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    final lokasiUbahan = isi(lokasiAcara);
    final cadangan = isi(lokasiCadangan);

    final semua = await getKeranjang();
    final items = itemIds == null
        ? semua
        : semua.where((item) => itemIds.contains(item.id)).toList();

    if (items.isEmpty) {
      throw Exception(
        itemIds == null
            ? tr('Keranjang kosong', 'Cart is empty')
            : tr('Tidak ada item yang dipilih', 'No items selected'),
      );
    }

    final totalHarga = items.fold<double>(0, (sum, item) => sum + item.harga);

    final orderCode =
        'ORD-${DateTime.now().millisecondsSinceEpoch.toString().substring(3)}';

    // ==========================================================
    // BUAT PESANAN GROUP
    // ==========================================================
    //
    // Status sengaja ditulis secara eksplisit agar pesanan baru
    // SELALU masuk sebagai "menunggu_pembayaran".
    //
    // Jadi tombol "Bayar Nanti" di checkout akan menghasilkan:
    //
    // menunggu_pembayaran
    //
    // lalu pelanggan dapat upload bukti transfer nanti.
    // ==========================================================

    final group = await supabase
        .from('pesanan_group')
        .insert({
          'user_id': _uid,
          'order_code': orderCode,
          'total_harga': totalHarga,
          'status': metodePembayaran == 'Bayar di Tempat'
              ? 'menunggu_konfirmasi'
              : 'menunggu_pembayaran',
        })
        .select()
        .single();

    final groupId = group['id'].toString();

    // ==========================================================
    // PINDAHKAN ITEM KERANJANG -> PESANAN ITEM
    // ==========================================================

    for (final item in items) {
      final lokasi =
          lokasiUbahan ?? item.lokasiTerisi ?? cadangan ?? item.lokasiAcara;
      // Patokan & penanggung jawab ikut bila lokasinya alamat tersimpan:
      // yang dipilih di Checkout, atau alamat utama (termasuk yang
      // sudah terisi otomatis sejak Pesan Paket).
      final catatanLokasiItem = lokasiUbahan != null
          ? catatanLokasi
          : lokasi == cadangan
          ? catatanLokasiCadangan
          : null;

      final itemInserted = await supabase
          .from('pesanan_item')
          .insert({
            'pesanan_group_id': groupId,
            'user_id': _uid,
            'sanggar_id': _nullableUuid(item.sanggarId),
            'pemusik_id': _nullableUuid(item.pemusikId),
            'komunitas_id': _nullableUuid(item.komunitasId),
            'paket_id': _nullableUuid(item.paketId),
            'pemusik_karya_id': _nullableUuid(item.pemusikKaryaId),
            'jumlah_tarian': item.jumlahTarian,
            'harga': item.harga,
            'nama_pemesan': item.namaPemesan,
            'nomor_telepon': item.nomorTelepon,
            'tanggal_acara':
                '${item.tanggalAcara.year.toString().padLeft(4, '0')}-'
                '${item.tanggalAcara.month.toString().padLeft(2, '0')}-'
                '${item.tanggalAcara.day.toString().padLeft(2, '0')}',
            'waktu_acara': item.waktuAcara,
            'lokasi_acara': lokasi,
            'catatan': _gabungkanCatatan(
              item.catatan,
              metodePembayaran: metodePembayaran,
              catatanLokasi: catatanLokasiItem,
            ),
          })
          .select()
          .single();

      final itemId = itemInserted['id'].toString();

      // ========================================================
      // PINDAHKAN TARIAN YANG DIPILIH
      // ========================================================

      if (item.tarian.isNotEmpty) {
        await supabase
            .from('pesanan_item_tarian')
            .insert(
              item.tarian
                  .map(
                    (t) => {
                      'pesanan_item_id': itemId,
                      'sanggar_karya_id': t.sanggarKaryaId,
                      'nama_tarian': t.namaTarian,
                      'user_id': _uid,
                    },
                  )
                  .toList(),
            );
      }

      // ========================================================
      // HAPUS ITEM DARI KERANJANG
      // ========================================================

      await supabase.from('keranjang').delete().eq('id', item.id);
    }

    await segarkanJumlahKeranjang();

    return {
      'id': groupId,
      'order_code': orderCode,
      'total_harga': totalHarga,
      'status': metodePembayaran == 'Bayar di Tempat'
          ? 'menunggu_konfirmasi'
          : 'menunggu_pembayaran',
    };
  }

  // Catatan item + metode pembayaran (belum ada kolom khusus; diurai
  // kembali oleh models/catatan_pesanan.dart). Catatan item sudah
  // membawa baris "Tujuan acara: ..." dari halaman Pesan Paket.
  // Alamat TIDAK lagi disisipkan: lokasi acara sudah punya kolom
  // sendiri dan dulu malah tampil sebagai "Catatan" (lihat
  // models/catatan_pesanan.dart untuk data lama).
  String? _gabungkanCatatan(
    String? catatanAsli, {
    String? metodePembayaran,
    String? catatanLokasi,
  }) {
    final parts = <String>[];

    if (catatanAsli != null && catatanAsli.trim().isNotEmpty) {
      parts.add(catatanAsli.trim());
    }
    if (metodePembayaran != null && metodePembayaran.trim().isNotEmpty) {
      parts.add('Metode pembayaran: ${metodePembayaran.trim()}');
    }
    if (catatanLokasi != null && catatanLokasi.trim().isNotEmpty) {
      parts.add(catatanLokasi.trim());
    }

    return parts.isEmpty ? null : parts.join('\n');
  }

  // ============================================================
  // UPLOAD BUKTI TRANSFER
  // ============================================================

  Future<void> uploadBuktiTransfer({
    required String pesananGroupId,
    required Uint8List fileBytes,
  }) async {
    try {
      // Pastikan ada sesi terautentikasi (login anonim otomatis jika belum masuk)
      var user = supabase.auth.currentUser;
      if (user == null) {
        try {
          debugPrint('[KeranjangService] Sesi kosong, mencoba signInAnonymously...');
          final authRes = await supabase.auth.signInAnonymously();
          user = authRes.user ?? supabase.auth.currentUser;
        } catch (authErr) {
          debugPrint('[KeranjangService] Fallback signInAnonymously gagal / dinonaktifkan: $authErr');
        }
      }
      final uid = user?.id ?? 'anon_${DateTime.now().millisecondsSinceEpoch}';

      // Hanya gambar yang terbaca, dikodekan ulang jadi JPEG (EXIF/GPS
      // ikut terbuang). Resolusi lebih longgar dari foto katalog agar teks
      // bukti transfer tetap terbaca.
      final bytes = await ImageCompressHelper.compressImage(
        fileBytes,
        maxWidth: 2048,
        maxSizeBytes: 2 * 1024 * 1024,
      );

      // '<user_id>/<pesanan_group_id>.jpg': folder akun sendiri (RLS
      // bucket privat) dan nama berkas = id pesanan, agar pengelola
      // sanggar pada pesanan ini ikut bisa melihatnya.
      final uploadPath = '$uid/$pesananGroupId.jpg';
      debugPrint('[KeranjangService] Mengunggah bukti transfer ke: $uploadPath');
      final path = await BuktiTransfer.unggah(uploadPath, bytes);

      // Path, bukan URL: signed URL dibuat saat data dimuat.
      debugPrint('[KeranjangService] Memperbarui pesanan_group ID: $pesananGroupId');
      await supabase
          .from('pesanan_group')
          .update({'bukti_transfer_url': path, 'status': 'menunggu_konfirmasi'})
          .eq('id', pesananGroupId);
      BookingEvents.notifyStatusPesanan(pesananGroupId, 'menunggu_konfirmasi');

      await _tandaiTransferBank(pesananGroupId);
    } catch (e, st) {
      debugPrint('[KeranjangService] ERROR uploadBuktiTransfer: ${e.toString()}');
      debugPrint('[KeranjangService] StackTrace: $st');
      rethrow;
    }
  }

  /// Bukti transfer terunggah = dibayar lewat transfer: ganti baris
  /// "Metode pembayaran: ..." (Tanya Pembayaran / Bayar di Tempat dari
  /// Checkout) menjadi Transfer Bank di setiap item pesanan.
  ///
  /// Pelengkap saja: bukti sudah tersimpan, dan layar tetap menampilkan
  /// Transfer Bank bila ada bukti (CatatanPesanan.labelMetode), jadi
  /// kegagalan (mis. RLS) tidak menggagalkan unggahan.
  Future<void> _tandaiTransferBank(String pesananGroupId) async {
    try {
      final rows = await supabase
          .from('pesanan_item')
          .select('id, catatan')
          .eq('pesanan_group_id', pesananGroupId);

      for (final row in rows) {
        final lama = row['catatan']?.toString();
        final baru = CatatanPesanan.gantiMetode(
          lama,
          CatatanPesanan.transferBank,
        );
        if (baru == lama) continue;
        await supabase
            .from('pesanan_item')
            .update({'catatan': baru})
            .eq('id', row['id']);
      }
    } catch (e) {
      debugPrint('[Pesanan] Metode $pesananGroupId tidak diperbarui: $e');
    }
  }

  // ============================================================
  // RIWAYAT PESANAN
  // ============================================================

  Future<List<Map<String, dynamic>>> getRiwayatPesanan() async {
    final data = await supabase
        .from('pesanan_group')
        .select(
          '*, pesanan_item(*, '
          'sanggar(nama_sanggar, nama_pic, nomor_pic, foto_url), '
          'pemusik(nama_musisi, nama_panggung, kontak_wa), '
          'komunitas:komunitas_pemusik(nama_komunitas, nomor_kontak_pic), '
          'pesanan_item_tarian(nama_tarian))',
        )
        .eq('user_id', _uid)
        .order('created_at', ascending: false);

    final hasil = List<Map<String, dynamic>>.from(data);
    await BuktiTransfer.tandatangani(hasil, 'bukti_transfer_url');

    // Sinkronisasi bukti transfer & status dari tabel bookings.
    // Pesanan yang dibuat lewat jalur pilih_paket_screen menyimpan
    // payment_proof_url di tabel bookings; jika pesanan_group belum
    // tersinkron (update best-effort gagal), data di-merge di sini.
    try {
      final ids = hasil
          .expand((g) => [g['id']?.toString(), g['booking_id']?.toString()])
          .whereType<String>()
          .toSet()
          .toList();
      if (ids.isNotEmpty) {
        final bookingsData = await supabase
            .from('bookings')
            .select('id, payment_proof_url, status')
            .inFilter('id', ids);
        final bookingsMap = <String, Map<String, dynamic>>{
          for (final b in List<Map<String, dynamic>>.from(bookingsData))
            if (b['id'] != null) b['id'].toString(): b,
        };
        for (final g in hasil) {
          final b = bookingsMap[g['id']?.toString()] ??
              bookingsMap[g['booking_id']?.toString()];
          if (b == null) continue;
          final pUrl = b['payment_proof_url']?.toString().trim() ?? '';
          final gUrl = g['bukti_transfer_url']?.toString().trim() ?? '';
          if (pUrl.isNotEmpty && gUrl.isEmpty) {
            g['bukti_transfer_url'] = pUrl;
            g['payment_proof_url'] = pUrl;
          }
          // Status bookings lebih baru (bukti sudah dikirim) tapi
          // pesanan_group belum ter-update.
          final bStatus = b['status']?.toString().trim().toLowerCase() ?? '';
          final gStatus = g['status']?.toString().trim().toLowerCase() ?? '';
          if (bStatus == 'waiting_confirmation' &&
              gStatus != 'menunggu_konfirmasi' &&
              gStatus != 'waiting_confirmation') {
            g['status'] = 'menunggu_konfirmasi';
          }
        }
      }
    } catch (e) {
      debugPrint('[Pesanan] Merge bookings data (non-blocking): $e');
    }

    // Evaluasi lazy auto-expiration (Rule A & Rule B)
    try {
      await StatusPesanan.prosesAutoExpiration(hasil);
    } catch (e) {
      debugPrint('[Pesanan] Auto-expiration evaluation (non-blocking): $e');
    }

    return hasil;
  }

  // ============================================================
  // DETAIL PESANAN
  // ============================================================

  Future<Map<String, dynamic>> getPesananGroupDetail(String groupId) async {
    final data = await supabase
        .from('pesanan_group')
        .select(
          // foto_url penyedia: gambar mini produk di Detail Pesanan.
          '*, pesanan_item(*, '
          'sanggar(nama_sanggar, nama_pic, nomor_pic, foto_url), '
          'pemusik(nama_musisi, nama_panggung, kontak_wa, foto_url), '
          'komunitas:komunitas_pemusik(nama_komunitas, nomor_kontak_pic, foto_url), '
          'pesanan_item_tarian(nama_tarian))',
        )
        .eq('id', groupId)
        .single();

    final hasil = Map<String, dynamic>.from(data);
    await BuktiTransfer.tandatangani([hasil], 'bukti_transfer_url');
    try {
      await StatusPesanan.prosesAutoExpiration([hasil]);
    } catch (e) {
      debugPrint('[Pesanan] Auto-expiration detail (non-blocking): $e');
    }
    return hasil;
  }

  // ============================================================
  // ADMIN: KONFIRMASI PEMBAYARAN
  // ============================================================

  /// [status]: nilai pesanan_group.status yang dimuat (satu tab bisa
  /// memuat beberapa status); null = semua.
  Future<List<Map<String, dynamic>>> getPesananGroupAdmin({
    List<String>? status,
  }) async {
    // Nama vendor (sanggar/pemusik/komunitas), karya & tarian untuk
    // kartu pesanan admin.
    var query = supabase
        .from('pesanan_group')
        .select('*, ${LaporanPesananService.pilihItem}');

    if (status != null) {
      query = query.inFilter('status', status);
    }

    final data = await query.order('created_at', ascending: false);

    final hasil = List<Map<String, dynamic>>.from(data);
    await BuktiTransfer.tandatangani(hasil, 'bukti_transfer_url');

    // Sinkronisasi bukti transfer & status dari tabel bookings.
    // Pesanan yang dibuat lewat jalur pilih_paket_screen menyimpan
    // payment_proof_url di tabel bookings; jika pesanan_group belum
    // tersinkron (update best-effort gagal), data di-merge di sini.
    try {
      final ids = hasil
          .expand((g) => [g['id']?.toString(), g['booking_id']?.toString()])
          .whereType<String>()
          .toSet()
          .toList();
      if (ids.isNotEmpty) {
        final bookingsData = await supabase
            .from('bookings')
            .select('id, payment_proof_url, status')
            .inFilter('id', ids);
        final bookingsMap = <String, Map<String, dynamic>>{
          for (final b in List<Map<String, dynamic>>.from(bookingsData))
            if (b['id'] != null) b['id'].toString(): b,
        };
        for (final g in hasil) {
          final b = bookingsMap[g['id']?.toString()] ??
              bookingsMap[g['booking_id']?.toString()];
          if (b == null) continue;
          final pUrl = b['payment_proof_url']?.toString().trim() ?? '';
          final gUrl = g['bukti_transfer_url']?.toString().trim() ?? '';
          if (pUrl.isNotEmpty && gUrl.isEmpty) {
            g['bukti_transfer_url'] = pUrl;
            g['payment_proof_url'] = pUrl;
          }
          // Status bookings lebih baru (bukti sudah dikirim) tapi
          // pesanan_group belum ter-update.
          final bStatus = b['status']?.toString().trim().toLowerCase() ?? '';
          final gStatus = g['status']?.toString().trim().toLowerCase() ?? '';
          if (bStatus == 'waiting_confirmation' &&
              gStatus != 'menunggu_konfirmasi' &&
              gStatus != 'waiting_confirmation') {
            g['status'] = 'menunggu_konfirmasi';
          }
        }
      }
    } catch (e) {
      debugPrint('[Pesanan] Merge bookings data (non-blocking): $e');
    }

    // Evaluasi lazy auto-expiration (Rule A & Rule B)
    try {
      await StatusPesanan.prosesAutoExpiration(hasil);
    } catch (e) {
      debugPrint('[PesananAdmin] Auto-expiration evaluation (non-blocking): $e');
    }

    return hasil;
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

  // ============================================================
  // BATALKAN PESANAN
  // ============================================================

  // Lewat RPC batalkan_pesanan (migrasi 20261023000000): penjaga
  // pesanan_group menolak perubahan status langsung oleh pelanggan.
  // Hanya pemilik, sebelum dibayar & sebelum diputuskan sanggar
  // (StatusPesanan.bisaDibatalkan).
  Future<void> batalkanPesanan(String groupId) async {
    try {
      await supabase.rpc('batalkan_pesanan', params: {'p_group': groupId});
      // Riwayat & Profil langsung mengeluarkannya dari tab aktif.
      BookingEvents.notifyStatusPesanan(groupId, 'dibatalkan');
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      // Migrasi belum diterapkan di server.
      throw Exception(
        tr(
          'Pembatalan pesanan belum tersedia. Hubungi admin.',
          'Order cancellation is not available yet. Please contact the admin.',
        ),
      );
    }
  }

  // ============================================================
  // SELESAIKAN PESANAN
  // ============================================================

  // Tahap terakhir alur 3 tahap (Menunggu -> Disetujui -> Selesai).
  // Dipanggil oleh admin ("Tandai Selesai"), oleh pelanggan
  // ("Selesai"), dan otomatis oleh Riwayat Pesanan setelah jadwal
  // acara lewat. Setelah ini pelanggan bisa memberi ulasan.
  //
  // Lewat RPC selesaikan_pesanan (migrasi 20260930000100): server
  // memeriksa pemilik/admin, tahap, dan jadwal, lalu hanya
  // menyelesaikan item yang tidak ditolak sanggar.
  Future<void> selesaikanPesanan(String groupId) async {
    try {
      await supabase.rpc('selesaikan_pesanan', params: {'p_group': groupId});
    } on PostgrestException catch (e) {
      // RPC belum dipasang: cara lama (update langsung), tanpa
      // menyentuh item yang ditolak sanggar.
      if (e.code != 'PGRST202') rethrow;
      debugPrint('[Pesanan] selesaikan_pesanan belum ada, pakai update');
      await _selesaikanLangsung(groupId);
    }
    BookingEvents.notifyStatusPesanan(groupId, 'selesai');
  }

  Future<void> _selesaikanLangsung(String groupId) async {
    final updated = await supabase
        .from('pesanan_group')
        .update({'status': 'selesai'})
        .eq('id', groupId)
        .select('id');

    // RLS yang menolak update tidak melempar error, hanya 0 baris.
    if (updated.isEmpty) {
      throw Exception(
        tr(
          'Pesanan tidak dapat diperbarui.',
          'The order could not be updated.',
        ),
      );
    }

    // Status item hanya pelengkap (StatusPesanan membaca status group),
    // jadi kegagalan di sini tidak membatalkan penyelesaian pesanan.
    try {
      await supabase
          .from('pesanan_item')
          .update({'status': 'selesai'})
          .eq('pesanan_group_id', groupId)
          .neq('status', 'ditolak');
    } catch (e) {
      debugPrint('Status item pesanan $groupId tidak diperbarui: $e');
    }
  }

  // ============================================================
  // ULASAN PESANAN
  // ============================================================

  /// Ulasan milik pelanggan, dikelompokkan per pesanan_item_id.
  Future<Map<String, Map<String, dynamic>>> getUlasanPesanan(
    List<String> itemIds,
  ) async {
    if (itemIds.isEmpty) return {};

    final data = await supabase
        .from('ulasan_pesanan')
        .select()
        .inFilter('pesanan_item_id', itemIds);

    return {
      for (final row in data)
        row['pesanan_item_id'].toString(): Map<String, dynamic>.from(row),
    };
  }

  Future<Map<String, dynamic>> kirimUlasanPesanan({
    required Map<String, dynamic> group,
    required Map<String, dynamic> item,
    required int rating,
    required String ulasan,
    List<MediaUlasanBaru> media = const [],
  }) async {
    // Unggah foto/video penampilan (maksimal [maksMediaUlasan]) ke
    // bucket ulasan-media lalu simpan URL publik & jenisnya bersama
    // ulasan.
    final bucket = supabase.storage.from(bucketMediaUlasan);
    final stempel = DateTime.now().millisecondsSinceEpoch;
    final paths = <String>[];
    final tersimpan = <MediaUlasan>[];

    try {
      for (final (i, m) in media.take(maksMediaUlasan).indexed) {
        final path = '$_uid/pesanan_${item['id']}_${stempel}_$i.${m.ekstensi}';

        await bucket.uploadBinary(
          path,
          m.bytes,
          fileOptions: FileOptions(contentType: m.contentType, upsert: false),
        );
        paths.add(path);
        tersimpan.add(
          MediaUlasan(url: bucket.getPublicUrl(path), jenis: m.jenis),
        );
      }

      final fotoUrls = [
        for (final m in tersimpan)
          if (!m.isVideo) m.url,
      ];

      final curUser = supabase.auth.currentUser;
      final meta = curUser?.userMetadata;
      final uName =
          KontakProfil.nama ??
          meta?['nama']?.toString().trim() ??
          meta?['name']?.toString().trim() ??
          meta?['full_name']?.toString().trim() ??
          curUser?.email?.split('@').first ??
          'Pengguna';
      final avUrl =
          meta?['avatar_url']?.toString().trim() ??
          meta?['picture']?.toString().trim() ??
          '';

      try {
        if (curUser != null) {
          await supabase.from('profiles').upsert({
            'id': curUser.id,
            'user_name': uName,
            'avatar_url': avUrl,
            'updated_at': DateTime.now().toIso8601String(),
          });
        }
      } catch (_) {}

      final data =
          {
              'pesanan_item_id': item['id'].toString(),
              'pesanan_group_id': group['id'].toString(),
              'user_id': _uid,
              'user_name': uName,
              'avatar_url': avUrl,
              'sanggar_id': _nullableUuid(item['sanggar_id']),
              'pemusik_id': _nullableUuid(item['pemusik_id']),
              'komunitas_id': _nullableUuid(item['komunitas_id']),
              'rating': rating,
              'ulasan': ulasan,
              // Foto pertama tetap di kolom lama agar halaman publik sanggar
              // (yang membaca foto_url) tidak berubah.
              'foto_url': fotoUrls.firstOrNull,
            }
            // Provider yang tidak dipakai (null) tidak perlu dikirim; kolomnya
            // default null.
            ..removeWhere((_, value) => value == null);

      return await _simpanUlasan(
        data,
        opsional: {
          'foto_urls': fotoUrls,
          'media': [for (final m in tersimpan) m.toJson()],
        },
        adaVideo: tersimpan.any((m) => m.isVideo),
      );
    } catch (_) {
      // Ulasan gagal tersimpan: jangan tinggalkan berkas yatim.
      if (paths.isNotEmpty) {
        try {
          await bucket.remove(paths);
        } catch (e) {
          debugPrint('[Ulasan] media gagal dibersihkan: $e');
        }
      }
      rethrow;
    }
  }

  /// Insert ulasan. Kolom [opsional] yang migrasinya belum dijalankan
  /// (PGRST204) dilewati, kecuali `media` saat ada video, karena tanpa
  /// kolom itu videonya hilang.
  Future<Map<String, dynamic>> _simpanUlasan(
    Map<String, dynamic> data, {
    required Map<String, dynamic> opsional,
    required bool adaVideo,
  }) async {
    final kolom = {...opsional};
    while (true) {
      try {
        final saved = await supabase
            .from('ulasan_pesanan')
            .insert({...data, ...kolom})
            .select()
            .single();
        return Map<String, dynamic>.from(saved);
      } on PostgrestException catch (e) {
        final hilang = kolom.keys
            .where((k) => e.message.contains("'$k'"))
            .firstOrNull;
        if (e.code != 'PGRST204' || hilang == null) rethrow;
        if (hilang == 'media' && adaVideo) rethrow;
        debugPrint('[Ulasan] kolom $hilang belum ada, simpan tanpa kolom itu');
        kolom.remove(hilang);
      }
    }
  }

  static const bucketMediaUlasan = 'ulasan-media';
  static const maksMediaUlasan = 3;
  static const maksVideoUlasan = 1;

  /// Sama dengan file_size_limit bucket ulasan-media (15 MB).
  static const maksBytesMediaUlasan = 15 * 1024 * 1024;
  static const maksDurasiVideoUlasan = Duration(seconds: 15);
  static const maksUkuranVideoUlasan = 15 * 1024 * 1024;
}
