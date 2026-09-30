import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/models/kursus_sanggar.dart';

void main() {
  group('KursusSanggar.ringkasHari', () {
    test('satu hari memakai nama lengkap', () {
      expect(KursusSanggar.ringkasHari([6]), 'Sabtu');
    });

    test('hari terpisah dipisah koma', () {
      expect(KursusSanggar.ringkasHari([5, 1, 3]), 'Sen, Rab, Jum');
      expect(KursusSanggar.ringkasHari([6, 7]), 'Sab, Min');
    });

    test('tiga hari berurutan atau lebih digabung', () {
      expect(KursusSanggar.ringkasHari([1, 2, 3, 4, 5]), 'Sen–Jum');
      expect(KursusSanggar.ringkasHari([1, 2, 3, 5, 6]), 'Sen–Rab, Jum, Sab');
    });

    test('tujuh hari menjadi "Setiap hari"', () {
      expect(KursusSanggar.ringkasHari([1, 2, 3, 4, 5, 6, 7]), 'Setiap hari');
    });

    test('nilai di luar 1–7 dan duplikat diabaikan', () {
      expect(KursusSanggar.ringkasHari([0, 3, 3, 8]), 'Rabu');
      expect(KursusSanggar.ringkasHari(const []), '');
    });
  });

  group('jam latihan', () {
    test('kolom time Postgres dibaca', () {
      expect(
        KursusSanggar.parseJam('16:30:00'),
        const TimeOfDay(hour: 16, minute: 30),
      );
      expect(
        KursusSanggar.parseJam('7:05'),
        const TimeOfDay(hour: 7, minute: 5),
      );
      expect(KursusSanggar.parseJam(null), isNull);
      expect(KursusSanggar.parseJam('25:00'), isNull);
    });

    test('ditulis ke database sebagai HH:mm', () {
      expect(
        KursusSanggar.jamKeDb(const TimeOfDay(hour: 7, minute: 5)),
        '07:05',
      );
      expect(KursusSanggar.jamKeDb(null), isNull);
    });
  });

  group('jadwal', () {
    test('hari dan jam digabung', () {
      const kelas = KursusSanggar(
        sanggarId: 's',
        nama: 'Kelas Anak',
        hariLatihan: [1, 3],
        jamMulai: TimeOfDay(hour: 16, minute: 0),
        jamSelesai: TimeOfDay(hour: 18, minute: 0),
      );
      expect(kelas.jadwal, 'Sen, Rab · 16.00–18.00');
    });

    test('null bila hari dan jam kosong', () {
      const kelas = KursusSanggar(sanggarId: 's', nama: 'Kelas');
      expect(kelas.jadwal, isNull);
    });
  });

  group('pertemuan', () {
    test('diperkirakan dari hari per minggu dan durasi', () {
      expect(KursusSanggar.perkiraanPertemuan(2, 3), 24);
      expect(KursusSanggar.perkiraanPertemuan(0, 1), 4);
    });

    test('nilai tersimpan diutamakan', () {
      const kelas = KursusSanggar(
        sanggarId: 's',
        nama: 'Kelas',
        hariLatihan: [1, 3],
        durasiBulan: 2,
        jumlahPertemuan: 10,
      );
      expect(kelas.pertemuan, 10);
    });
  });

  group('fromMap', () {
    test('membaca baris paket_kursus lengkap', () {
      final kelas = KursusSanggar.fromMap({
        'id': 'k1',
        'sanggar_id': 's1',
        'nama_paket': 'Tari Jaipong Remaja',
        'deskripsi': '  ',
        'pelatih': 'Bu Sari',
        'hari_latihan': [5, 2],
        'jam_mulai': '15:00:00',
        'jam_selesai': '17:00:00',
        'durasi_bulan': 2,
        'jumlah_pertemuan': 16,
        'harga': 550000,
        'is_aktif': false,
      });

      expect(kelas.id, 'k1');
      expect(kelas.nama, 'Tari Jaipong Remaja');
      expect(kelas.deskripsi, isNull);
      expect(kelas.pelatih, 'Bu Sari');
      expect(kelas.hariLatihan, [2, 5]);
      expect(kelas.jadwal, 'Sel, Jum · 15.00–17.00');
      expect(kelas.harga, 550000);
      expect(kelas.isAktif, isFalse);
    });

    test('baris lama tanpa kolom jadwal tetap terbaca', () {
      final kelas = KursusSanggar.fromMap({
        'durasi_bulan': 3,
        'harga': 750000.0,
        'keterangan': 'Kelas dasar',
      });

      expect(kelas.nama, 'Paket 3 Bulan');
      expect(kelas.deskripsi, 'Kelas dasar');
      expect(kelas.hariLatihan, isEmpty);
      expect(kelas.jadwal, isNull);
      expect(kelas.isAktif, isTrue);
    });

    test('toMap menulis kolom database', () {
      const kelas = KursusSanggar(
        sanggarId: 's1',
        nama: 'Kelas',
        hariLatihan: [6],
        jamMulai: TimeOfDay(hour: 9, minute: 0),
        durasiBulan: 1,
        harga: 300000,
      );
      final map = kelas.toMap();

      expect(map.containsKey('id'), isFalse);
      expect(map['hari_latihan'], [6]);
      expect(map['jam_mulai'], '09:00');
      expect(map['jam_selesai'], isNull);
      expect(map['jumlah_pertemuan'], 4);
    });
  });
}
