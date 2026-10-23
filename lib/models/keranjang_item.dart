// ============================================================
// MODEL: KERANJANG ITEM
// ============================================================
//
// Satu item di keranjang pelanggan = satu paket dari satu
// sanggar (lengkap dengan tarian yang dipilih & harga yang
// sudah terkunci). Pelanggan bisa menambahkan item dari
// beberapa sanggar berbeda sebelum checkout, seperti keranjang
// belanja di marketplace.
// ============================================================

class TarianDipilih {
  final String sanggarKaryaId;
  final String namaTarian;
  final String? namaTarianEn;
  final String? fotoUrl;

  TarianDipilih({
    required this.sanggarKaryaId,
    required this.namaTarian,
    this.namaTarianEn,
    this.fotoUrl,
  });

  factory TarianDipilih.fromMap(Map<String, dynamic> map) {
    final foto = map['foto_url']?.toString().trim() ?? '';
    return TarianDipilih(
      sanggarKaryaId: map['sanggar_karya_id'].toString(),
      namaTarian: (map['nama_tarian'] ?? '').toString(),
      namaTarianEn: map['nama_tarian_en']?.toString(),
      fotoUrl: foto.isEmpty ? null : foto,
    );
  }
}

class KeranjangItem {
  final String id;
  final String? sanggarId;
  final String? pemusikId;
  final String? komunitasId;
  final String namaSanggar;
  final String? fotoSanggarUrl;
  final String? namaSanggarEn;
  final String? paketId;
  final String? pemusikKaryaId;
  final String? namaProduk;
  final String? instrumenProduk;
  final String? fotoProdukUrl;
  final int jumlahTarian;
  final double harga;
  final String? namaPemesan;
  final String? nomorTelepon;
  final DateTime tanggalAcara;
  final String? waktuAcara;
  final String lokasiAcara;

  /// Lokasi acara yang diisi saat memesan (Pesan Paket / booking
  /// pemusik); null bila kosong atau masih "-".
  String? get lokasiTerisi {
    final lokasi = lokasiAcara.trim();
    return lokasi.isEmpty || lokasi == '-' ? null : lokasi;
  }

  final String? catatan;
  final List<TarianDipilih> tarian;

  /// WhatsApp penyedia (PIC sanggar, pemusik, atau komunitas): dipakai
  /// Checkout untuk menanyakan nomor rekening ke pemusik/komunitas yang
  /// belum punya chat di aplikasi.
  final String? kontakPenyedia;

  KeranjangItem({
    required this.id,
    required this.sanggarId,
    this.pemusikId,
    this.komunitasId,
    required this.namaSanggar,
    this.fotoSanggarUrl,
    this.namaSanggarEn,
    required this.paketId,
    this.pemusikKaryaId,
    this.namaProduk,
    this.instrumenProduk,
    this.fotoProdukUrl,
    required this.jumlahTarian,
    required this.harga,
    this.namaPemesan,
    this.nomorTelepon,
    required this.tanggalAcara,
    this.waktuAcara,
    required this.lokasiAcara,
    this.catatan,
    this.tarian = const [],
    this.kontakPenyedia,
  });

  factory KeranjangItem.fromMap(
    Map<String, dynamic> map, {
    String? namaSanggar,
    List<TarianDipilih> tarian = const [],
  }) {
    return KeranjangItem(
      id: map['id'].toString(),
      sanggarId: _nullableStringUuid(map['sanggar_id']),
      pemusikId: _nullableStringUuid(map['pemusik_id']),
      komunitasId: _nullableStringUuid(map['komunitas_id']),
      namaSanggar:
          namaSanggar ??
          map['sanggar']?['nama_sanggar']?.toString() ??
          map['pemusik']?['nama_musisi']?.toString() ??
          map['komunitas']?['nama_komunitas']?.toString() ??
          '-',
      // Foto penyedia: sanggar, atau pemusik/komunitas untuk item musik.
      fotoSanggarUrl:
          map['sanggar']?['foto_url']?.toString() ??
          map['pemusik']?['foto_url']?.toString() ??
          map['komunitas']?['foto_url']?.toString(),
      namaSanggarEn:
          map['sanggar']?['nama_sanggar_en']?.toString() ??
          map['sanggar']?['nama_sanggar_english']?.toString() ??
          map['sanggar']?['nama_sanggar_inggris']?.toString(),
      paketId: _nullableStringUuid(map['paket_id']),
      pemusikKaryaId: _nullableStringUuid(map['pemusik_karya_id']),
      namaProduk:
          map['pemusik_karya']?['judul_karya']?.toString() ??
          map['nama_produk']?.toString(),
      instrumenProduk: map['pemusik_karya']?['instrumen'] is List
          ? (map['pemusik_karya']['instrumen'] as List).join(', ')
          : map['instrumen_produk']?.toString(),
      fotoProdukUrl:
          map['pemusik_karya']?['foto_url']?.toString() ??
          map['foto_produk_url']?.toString(),
      jumlahTarian: _toInt(map['jumlah_tarian']),
      harga: _toDouble(map['harga']),
      namaPemesan: map['nama_pemesan']?.toString(),
      nomorTelepon: map['nomor_telepon']?.toString(),
      tanggalAcara:
          DateTime.tryParse(map['tanggal_acara']?.toString() ?? '') ??
          DateTime.now(),
      waktuAcara: map['waktu_acara']?.toString(),
      lokasiAcara: (map['lokasi_acara'] ?? '-').toString(),
      catatan: map['catatan']?.toString(),
      tarian: tarian,
      kontakPenyedia:
          [
                map['sanggar']?['nomor_pic'],
                map['pemusik']?['kontak_wa'],
                map['komunitas']?['nomor_kontak_pic'],
              ]
              .map((v) => v?.toString().trim() ?? '')
              .where((v) => v.isNotEmpty)
              .firstOrNull,
    );
  }

  /// Gambar mini item: foto tarian pertama, foto produk musik, lalu
  /// foto penyedia; null bila tidak ada sama sekali.
  String? get fotoThumbnail {
    for (final url in [
      ...tarian.map((t) => t.fotoUrl),
      fotoProdukUrl,
      fotoSanggarUrl,
    ]) {
      if (url != null && url.trim().isNotEmpty) return url.trim();
    }
    return null;
  }

  static String? _nullableStringUuid(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty || text.toLowerCase() == 'null') return null;
    return text;
  }

  // ------------------------------------------------------------
  // KONVERSI AMAN
  // ------------------------------------------------------------
  //
  // PostgREST kadang mengirim kolom numeric/integer sebagai
  // String tergantung tipe data & versi. Konversi manual ini
  // supaya parsing data TIDAK PERNAH throw dan bikin satu item
  // keranjang gagal tampil di UI.
  // ------------------------------------------------------------

  static int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }

  static double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0;
  }
}
