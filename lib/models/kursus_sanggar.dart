import 'package:flutter/material.dart' show TimeOfDay;
import '../l10n/localized_text.dart';

// ============================================================
// MODEL: KURSUS & LATIHAN SANGGAR
// ============================================================
//
// Satu baris paket_kursus (migrasi 20260930000000_kursus_sanggar):
// kelas tari atau latihan rutin yang dibuka sanggar. Dikelola
// pengelola sanggar dari dashboard; kelas aktif tampil di halaman
// publik sanggar.
//
// hariLatihan memakai nomor hari ISO, sama dengan DateTime.weekday
// dan kolom database: 1 = Senin ... 7 = Minggu.
// ============================================================

class KursusSanggar {
  const KursusSanggar({
    this.id,
    required this.sanggarId,
    required this.nama,
    this.deskripsi,
    this.pelatih,
    this.hariLatihan = const [],
    this.jamMulai,
    this.jamSelesai,
    this.durasiBulan = 1,
    this.jumlahPertemuan,
    this.harga = 0,
    this.fotoUrl,
    this.isAktif = true,
  });

  /// null untuk kelas yang belum disimpan.
  final String? id;
  final String sanggarId;
  final String nama;
  final String? deskripsi;
  final String? pelatih;
  final List<int> hariLatihan;
  final TimeOfDay? jamMulai;
  final TimeOfDay? jamSelesai;
  final int durasiBulan;
  final int? jumlahPertemuan;
  final int harga;
  final String? fotoUrl;
  final bool isAktif;

  static List<String> get namaHari => [
    tr('Senin', 'Monday'),
    tr('Selasa', 'Tuesday'),
    tr('Rabu', 'Wednesday'),
    tr('Kamis', 'Thursday'),
    tr('Jumat', 'Friday'),
    tr('Sabtu', 'Saturday'),
    tr('Minggu', 'Sunday'),
  ];

  static List<String> get namaHariPendek => [
    tr('Sen', 'Mon'),
    tr('Sel', 'Tue'),
    tr('Rab', 'Wed'),
    tr('Kam', 'Thu'),
    tr('Jum', 'Fri'),
    tr('Sab', 'Sat'),
    tr('Min', 'Sun'),
  ];

  factory KursusSanggar.fromMap(Map<String, dynamic> map) {
    final durasi = (map['durasi_bulan'] as num?)?.toInt() ?? 1;
    return KursusSanggar(
      id: map['id']?.toString(),
      sanggarId: map['sanggar_id']?.toString() ?? '',
      nama:
          map['nama_paket']?.toString() ??
          tr('Paket $durasi Bulan', '$durasi-Month Package'),
      deskripsi: _teks(map['deskripsi'] ?? map['keterangan']),
      pelatih: _teks(map['pelatih']),
      hariLatihan: [
        for (final h in (map['hari_latihan'] as List?) ?? const [])
          if (int.tryParse('$h') case final n? when n >= 1 && n <= 7) n,
      ]..sort(),
      jamMulai: parseJam(map['jam_mulai']),
      jamSelesai: parseJam(map['jam_selesai']),
      durasiBulan: durasi,
      jumlahPertemuan: (map['jumlah_pertemuan'] as num?)?.toInt(),
      harga: (map['harga'] as num?)?.round() ?? 0,
      fotoUrl: _teks(map['foto_url']),
      isAktif: map['is_aktif'] != false,
    );
  }

  /// Paket awal yang bisa langsung dipakai sanggar yang belum punya
  /// kelas (dulu ditampilkan halaman publik sebagai data contoh).
  /// Setelah disimpan menjadi kelas biasa yang bisa diubah/dihapus.
  static List<KursusSanggar> paketStandar(String sanggarId) => [
    for (final (bulan, pertemuan, harga) in const [
      (1, 8, 300000),
      (2, 16, 550000),
      (3, 24, 750000),
    ])
      KursusSanggar(
        sanggarId: sanggarId,
        nama: tr('Paket $bulan Bulan', '$bulan-Month Package'),
        durasiBulan: bulan,
        jumlahPertemuan: pertemuan,
        harga: harga,
      ),
  ];

  /// Kolom yang disimpan (tanpa id).
  Map<String, dynamic> toMap() => {
    'sanggar_id': sanggarId,
    'nama_paket': nama,
    'deskripsi': deskripsi,
    'pelatih': pelatih,
    'hari_latihan': hariLatihan,
    'jam_mulai': jamKeDb(jamMulai),
    'jam_selesai': jamKeDb(jamSelesai),
    'durasi_bulan': durasiBulan,
    'jumlah_pertemuan': pertemuan,
    'harga': harga,
    'foto_url': fotoUrl,
    'is_aktif': isAktif,
  };

  /// Jumlah pertemuan; bila belum diisi, diperkirakan dari jadwal.
  int get pertemuan =>
      jumlahPertemuan ?? perkiraanPertemuan(hariLatihan.length, durasiBulan);

  /// "Sen, Rab · 16.00–18.00"; null bila jadwal belum diatur.
  String? get jadwal {
    final bagian = [
      if (hariLatihan.isNotEmpty) ringkasHari(hariLatihan),
      if (jamMulai != null)
        jamSelesai == null
            ? formatJam(jamMulai!)
            : '${formatJam(jamMulai!)}–${formatJam(jamSelesai!)}',
    ];
    return bagian.isEmpty ? null : bagian.join(' · ');
  }

  /// Empat minggu per bulan; minimal satu latihan per minggu.
  static int perkiraanPertemuan(int hariPerMinggu, int bulan) =>
      (hariPerMinggu < 1 ? 1 : hariPerMinggu) * 4 * bulan;

  /// Ringkas hari latihan: "Sabtu", "Sen, Rab, Jum", "Sen–Jum",
  /// "Setiap hari". Tiga hari berurutan atau lebih digabung.
  static String ringkasHari(Iterable<int> hari) {
    final urut = hari.where((h) => h >= 1 && h <= 7).toSet().toList()..sort();
    if (urut.isEmpty) return '';
    if (urut.length == 7) return tr('Setiap hari', 'Every day');
    if (urut.length == 1) return namaHari[urut.first - 1];

    final bagian = <String>[];
    var awal = 0;
    for (var i = 1; i <= urut.length; i++) {
      if (i < urut.length && urut[i] == urut[i - 1] + 1) continue;
      final dari = urut[awal], sampai = urut[i - 1];
      if (sampai - dari >= 2) {
        bagian.add('${namaHariPendek[dari - 1]}–${namaHariPendek[sampai - 1]}');
      } else {
        for (var h = dari; h <= sampai; h++) {
          bagian.add(namaHariPendek[h - 1]);
        }
      }
      awal = i;
    }
    return bagian.join(', ');
  }

  /// Gaya jam Indonesia: 16.00.
  static String formatJam(TimeOfDay jam) =>
      '${_duaDigit(jam.hour)}.${_duaDigit(jam.minute)}';

  /// Kolom `time` Postgres ("16:00:00") ke TimeOfDay.
  static TimeOfDay? parseJam(Object? nilai) {
    final cocok = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch('${nilai ?? ''}');
    if (cocok == null) return null;
    final jam = int.parse(cocok[1]!), menit = int.parse(cocok[2]!);
    if (jam > 23 || menit > 59) return null;
    return TimeOfDay(hour: jam, minute: menit);
  }

  static String? jamKeDb(TimeOfDay? jam) =>
      jam == null ? null : '${_duaDigit(jam.hour)}:${_duaDigit(jam.minute)}';

  static String _duaDigit(int n) => n.toString().padLeft(2, '0');

  static String? _teks(Object? nilai) {
    final teks = nilai?.toString().trim() ?? '';
    return teks.isEmpty ? null : teks;
  }
}
