class Pemusik {
  final String id;
  final String namaPemusik;
  final String jenisPemusik;
  final String? tagline;
  final String? deskripsi;
  final String? kontakWa;
  final String? instagram;
  final String? youtube;
  final String? tiktok;
  final String? portofolio;
  final String? fotoUrl;

  Pemusik({
    required this.id,
    required this.namaPemusik,
    required this.jenisPemusik,
    this.tagline,
    this.deskripsi,
    this.kontakWa,
    this.instagram,
    this.youtube,
    this.tiktok,
    this.portofolio,
    this.fotoUrl,
  });

  factory Pemusik.fromMap(Map<String, dynamic> map) {
    return Pemusik(
      id: map['id'] ?? '',
      namaPemusik: map['nama_pemusik'] ?? '',
      jenisPemusik: map['jenis_pemusik'] ?? 'solo',
      tagline: map['tagline'],
      deskripsi: map['deskripsi'],
      kontakWa: map['kontak_wa'],
      instagram: map['link_instagram'],
      youtube: map['link_youtube'],
      tiktok: map['link_tiktok'],
      portofolio: map['link_portofolio'],
      fotoUrl: map['foto_url'],
    );
  }
}
