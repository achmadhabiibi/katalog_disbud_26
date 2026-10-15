class JadwalSanggar {
  final String id;
  final String sanggarId;
  final DateTime tanggal;
  final String jamMulai;
  final String jamSelesai;
  final String status;

  JadwalSanggar({
    required this.id,
    required this.sanggarId,
    required this.tanggal,
    required this.jamMulai,
    required this.jamSelesai,
    required this.status,
  });

  factory JadwalSanggar.fromMap(Map<String, dynamic> map) {
    return JadwalSanggar(
      id: map['id']?.toString() ?? '',
      sanggarId: map['sanggar_id']?.toString() ?? '',
      // Tanggal kosong/rusak tidak boleh melempar FormatException.
      tanggal:
          DateTime.tryParse(map['tanggal']?.toString() ?? '') ?? DateTime.now(),
      jamMulai: map['jam_mulai']?.toString() ?? '',
      jamSelesai: map['jam_selesai']?.toString() ?? '',
      status: map['status']?.toString() ?? '',
    );
  }

  bool get tersedia => status == 'available';

  bool get sudahDipesan => status == 'booked';

  bool get tidakTersedia => status == 'unavailable';
}
