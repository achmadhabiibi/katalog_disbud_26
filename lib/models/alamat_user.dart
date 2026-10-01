// ============================================================
// MODEL: ALAMAT ACARA PELANGGAN
// ============================================================
//
// Satu baris alamat_user (migrasi 20261001000200_alamat_user):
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
      label: _teks(map['label']) ?? labelLainnya,
      namaPenanggungJawab: _teks(map['nama_penanggung_jawab']) ?? '',
      nomorHp: _teks(map['nomor_hp']) ?? '',
      alamat: _teks(map['alamat']) ?? '',
      patokan: _teks(map['patokan']),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      isUtama: map['is_utama'] == true,
    );
  }

  /// Kolom yang disimpan (tanpa id, user_id, dan is_utama).
  Map<String, dynamic> toMap() => {
    'label': label,
    'nama_penanggung_jawab': namaPenanggungJawab,
    'nomor_hp': nomorHp,
    'alamat': alamat,
    'patokan': patokan,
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

  static String? _teks(Object? nilai) {
    final teks = nilai?.toString().trim() ?? '';
    return teks.isEmpty ? null : teks;
  }
}
