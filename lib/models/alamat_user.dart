// ============================================================
// MODEL: ALAMAT ACARA PELANGGAN
// ============================================================
//
// Satu baris alamat_user (migrasi 20261001000200_alamat_user;
// alamat_lengkap, catatan_lokasi = patokan, is_primary = utama):
// lokasi acara tersimpan milik pelanggan, lengkap dengan penanggung
// jawab di lokasi dan patokan untuk tim sanggar/pemusik.
// ============================================================

class AlamatUser {
  const AlamatUser({
    this.id,
    required this.label,
    required this.namaPenanggungJawab,
    required this.nomorHp,
    required this.alamat,
    this.patokan,
    this.latitude,
    this.longitude,
    this.isUtama = false,
  });

  /// null untuk alamat yang belum disimpan.
  final String? id;
  final String label;
  final String namaPenanggungJawab;
  final String nomorHp;
  final String alamat;
  final String? patokan;
  final double? latitude;
  final double? longitude;
  final bool isUtama;

  /// Label cepat di formulir; selain ini disimpan sebagai isian bebas
  /// lewat "Lainnya".
  static const labelBaku = ['Gedung', 'Rumah', 'Kantor', 'Sanggar'];
  static const labelLainnya = 'Lainnya';

  /// Titik dipilih di peta (bukan hanya teks alamat).
  bool get adaTitik => latitude != null && longitude != null;

  factory AlamatUser.fromMap(Map<String, dynamic> map) {
    return AlamatUser(
      id: map['id']?.toString(),
      label: _labelDariDb(map['label']),
      namaPenanggungJawab: _teks(map['nama_penanggung_jawab']) ?? '',
      nomorHp: _teks(map['nomor_hp']) ?? '',
      alamat: _teks(map['alamat_lengkap']) ?? '',
      patokan: _teks(map['catatan_lokasi']),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      isUtama: map['is_primary'] == true,
    );
  }

  /// Kolom yang disimpan (tanpa id, user_id, dan is_primary).
  Map<String, dynamic> toMap() => {
    'label': label == 'Gedung' ? _labelGedungDb : label,
    'nama_penanggung_jawab': namaPenanggungJawab,
    'nomor_hp': nomorHp,
    'alamat_lengkap': alamat,
    'catatan_lokasi': patokan,
    'latitude': latitude,
    'longitude': longitude,
  };

  /// Cocok dengan kata kunci pencarian (label, nama, HP, alamat,
  /// patokan; tidak peka huruf besar).
  bool cocok(String kunci) {
    final k = kunci.trim().toLowerCase();
    if (k.isEmpty) return true;
    return [
      label,
      namaPenanggungJawab,
      nomorHp,
      alamat,
      ?patokan,
    ].any((s) => s.toLowerCase().contains(k));
  }

  /// Label "Gedung" disimpan sebagai 'Gedung Acara' (default kolom).
  static const _labelGedungDb = 'Gedung Acara';

  static String _labelDariDb(Object? nilai) {
    final label = _teks(nilai);
    if (label == null) return labelLainnya;
    return label.toLowerCase() == _labelGedungDb.toLowerCase()
        ? 'Gedung'
        : label;
  }

  static String? _teks(Object? nilai) {
    final teks = nilai?.toString().trim() ?? '';
    return teks.isEmpty ? null : teks;
  }
}
