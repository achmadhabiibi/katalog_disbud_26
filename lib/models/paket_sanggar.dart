import '../l10n/localized_text.dart';
// ============================================================
// MODEL: PAKET SANGGAR
// ============================================================
//
// Paket booking tarian per sanggar (1/2/3 tarian) dengan harga
// tetap yang ditentukan sanggar. Tidak ada negosiasi harga --
// begitu paket dipilih & tarian ditentukan, harga langsung
// terkunci (sesuai keputusan rapat).
// ============================================================

class PaketSanggar {
  final String id;
  final String sanggarId;
  final int jumlahTarian;
  final double harga;
  final String? keterangan;
  final String? keteranganEn;
  final bool isAktif;

  PaketSanggar({
    required this.id,
    required this.sanggarId,
    required this.jumlahTarian,
    required this.harga,
    this.keterangan,
    this.keteranganEn,
    this.isAktif = true,
  });

  factory PaketSanggar.fromMap(Map<String, dynamic> map) {
    return PaketSanggar(
      id: map['id'].toString(),
      sanggarId: map['sanggar_id'].toString(),
      jumlahTarian: (map['jumlah_tarian'] as num).toInt(),
      harga: (map['harga'] as num).toDouble(),
      keterangan: map['keterangan']?.toString(),
      keteranganEn: map['keterangan_en']?.toString(),
      isAktif: map['is_aktif'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'sanggar_id': sanggarId,
      'jumlah_tarian': jumlahTarian,
      'harga': harga,
      'keterangan': keterangan,
      'keterangan_en': keteranganEn,
      'is_aktif': isAktif,
    };
  }

  String get labelPaket =>
      tr('Paket $jumlahTarian Tarian', '$jumlahTarian-Dance Package');
}
