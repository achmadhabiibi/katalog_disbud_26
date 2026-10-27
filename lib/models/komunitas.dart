// ============================================================
// MODEL: KOMUNITAS (tabel komunitas_pemusik)
// ============================================================
//
// Dipakai portal admin (Kelola Komunitas). Layar katalog publik masih
// membaca baris mentah tabel yang sama, jadi nama kolom di sini harus
// tetap sama dengan yang dipakai layar lain:
//   kategori       -> jenis_musik (text[])    mis. "Tanjidor", "Gambang Kromong"
//   nomorWhatsapp  -> nomor_kontak_pic        dipakai tombol WhatsApp pesanan
//   instagram      -> media_sosial->instagram (jsonb, bersama tiktok/youtube/..)
// latitude/longitude: migrasi 20261015000000_komunitas_admin.sql.
// ============================================================

class Komunitas {
  const Komunitas({
    this.id,
    required this.namaKomunitas,
    this.namaKomunitasEn,
    this.kategori = const [],
    this.kategoriEn = const [],
    this.deskripsi,
    this.deskripsiEn,
    this.ketuaKomunitas,
    this.tahunBerdiri,
    this.jumlahAnggota,
    this.nomorWhatsapp,
    this.namaKontakPic,
    this.email,
    this.instagram,
    this.mediaSosial = const {},
    this.alamat,
    this.wilayah,
    this.latitude,
    this.longitude,
    this.fotoUrl,
    this.alatMusik = const [],
    this.layanan = const [],
    this.pengalamanBerkesenian = const [],
    this.prestasiPenghargaan,
    this.isUnggulan = false,
    this.isVerified = false,
    this.isPublished = true,
    this.createdAt,
  });

  /// null untuk komunitas yang belum disimpan.
  final String? id;
  final String namaKomunitas;
  final String? namaKomunitasEn;

  /// Kolom jenis_musik.
  final List<String> kategori;
  final List<String> kategoriEn;
  final String? deskripsi;
  final String? deskripsiEn;
  final String? ketuaKomunitas;
  final int? tahunBerdiri;
  final int? jumlahAnggota;

  /// Kolom nomor_kontak_pic.
  final String? nomorWhatsapp;
  final String? namaKontakPic;
  final String? email;

  /// media_sosial->instagram, tanpa "@".
  final String? instagram;

  /// Isi media_sosial lengkap (tiktok, youtube, facebook, ...) supaya
  /// tidak hilang saat instagram diubah.
  final Map<String, dynamic> mediaSosial;
  final String? alamat;
  final String? wilayah;
  final double? latitude;
  final double? longitude;
  final String? fotoUrl;
  final List<String> alatMusik;
  final List<String> layanan;
  final List<String> pengalamanBerkesenian;
  final String? prestasiPenghargaan;
  final bool isUnggulan;
  final bool isVerified;
  final bool isPublished;
  final DateTime? createdAt;

  bool get adaKoordinat => latitude != null && longitude != null;

  factory Komunitas.fromMap(Map<String, dynamic> map) {
    final media = map['media_sosial'] is Map
        ? Map<String, dynamic>.from(map['media_sosial'] as Map)
        : <String, dynamic>{};
    return Komunitas(
      id: _teks(map['id']),
      namaKomunitas: _teks(map['nama_komunitas']) ?? '',
      namaKomunitasEn: _teks(map['nama_komunitas_en']),
      kategori: _daftar(map['jenis_musik']),
      kategoriEn: _daftar(map['jenis_musik_en']),
      deskripsi: _teks(map['deskripsi']),
      deskripsiEn: _teks(map['deskripsi_en']),
      ketuaKomunitas: _teks(map['ketua_komunitas']),
      tahunBerdiri: _bulat(map['tahun_berdiri']),
      jumlahAnggota: _bulat(map['jumlah_anggota']),
      nomorWhatsapp: _teks(map['nomor_kontak_pic']),
      namaKontakPic: _teks(map['nama_kontak_pic']),
      email: _teks(map['email']),
      instagram: _teks(media['instagram']),
      mediaSosial: media,
      alamat: _teks(map['alamat']),
      wilayah: _teks(map['wilayah']),
      latitude: _desimal(map['latitude']),
      longitude: _desimal(map['longitude']),
      fotoUrl: _teks(map['foto_url']),
      alatMusik: _daftar(map['alat_musik']),
      layanan: _daftar(map['layanan']),
      pengalamanBerkesenian: _daftar(map['pengalaman_berkesenian']),
      prestasiPenghargaan: _teks(map['prestasi_penghargaan']),
      isUnggulan: map['is_unggulan'] == true,
      isVerified: map['is_verified'] == true,
      isPublished: map['is_published'] != false,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
    );
  }

  /// Complete row data for create/update, including profile and publication
  /// fields managed by the community form.
  Map<String, dynamic> toMap() {
    final media = Map<String, dynamic>.from(mediaSosial);
    final ig = instagram?.trim() ?? '';
    if (ig.isEmpty) {
      media.remove('instagram');
    } else {
      media['instagram'] = ig;
    }
    return {
      'nama_komunitas': namaKomunitas.trim(),
      'nama_komunitas_en': _kosongJadiNull(namaKomunitasEn),
      'jenis_musik': kategori,
      'jenis_musik_en': kategoriEn,
      'deskripsi': _kosongJadiNull(deskripsi),
      'deskripsi_en': _kosongJadiNull(deskripsiEn),
      'ketua_komunitas': _kosongJadiNull(ketuaKomunitas),
      'tahun_berdiri': tahunBerdiri,
      'jumlah_anggota': jumlahAnggota,
      'nomor_kontak_pic': _kosongJadiNull(nomorWhatsapp),
      'nama_kontak_pic': _kosongJadiNull(namaKontakPic),
      'email': _kosongJadiNull(email),
      'media_sosial': media,
      'alamat': _kosongJadiNull(alamat),
      'wilayah': wilayah,
      'foto_url': _kosongJadiNull(fotoUrl),
      'alat_musik': alatMusik,
      'layanan': layanan,
      'pengalaman_berkesenian': pengalamanBerkesenian,
      'prestasi_penghargaan': _kosongJadiNull(prestasiPenghargaan),
      'is_unggulan': isUnggulan,
      'is_verified': isVerified,
      'is_published': isPublished,
      // Selalu dikirim (null = titik peta dihapus); bila kolomnya belum
      // ada di server, KomunitasService menyimpan ulang tanpa keduanya.
      'latitude': adaKoordinat ? latitude : null,
      'longitude': adaKoordinat ? longitude : null,
    };
  }

  Komunitas copyWith({String? id, String? fotoUrl, bool hapusFoto = false}) {
    return Komunitas(
      id: id ?? this.id,
      namaKomunitas: namaKomunitas,
      namaKomunitasEn: namaKomunitasEn,
      kategori: kategori,
      kategoriEn: kategoriEn,
      deskripsi: deskripsi,
      deskripsiEn: deskripsiEn,
      ketuaKomunitas: ketuaKomunitas,
      tahunBerdiri: tahunBerdiri,
      jumlahAnggota: jumlahAnggota,
      nomorWhatsapp: nomorWhatsapp,
      namaKontakPic: namaKontakPic,
      email: email,
      instagram: instagram,
      mediaSosial: mediaSosial,
      alamat: alamat,
      wilayah: wilayah,
      latitude: latitude,
      longitude: longitude,
      fotoUrl: hapusFoto ? null : (fotoUrl ?? this.fotoUrl),
      alatMusik: alatMusik,
      layanan: layanan,
      pengalamanBerkesenian: pengalamanBerkesenian,
      prestasiPenghargaan: prestasiPenghargaan,
      isUnggulan: isUnggulan,
      isVerified: isVerified,
      isPublished: isPublished,
      createdAt: createdAt,
    );
  }

  // ------------------------------------------------------------
  // Konversi aman: kolom kosong / tipe tak terduga tidak melempar.
  // ------------------------------------------------------------

  static String? _teks(dynamic v) {
    final t = v?.toString().trim() ?? '';
    return t.isEmpty || t.toLowerCase() == 'null' ? null : t;
  }

  static String? _kosongJadiNull(String? v) {
    final t = v?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

  static int? _bulat(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString().trim() ?? '');
  }

  static double? _desimal(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString().trim() ?? '');
  }

  static List<String> _daftar(dynamic v) {
    if (v is List) {
      return v
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final t = _teks(v);
    return t == null ? const [] : [t];
  }
}
