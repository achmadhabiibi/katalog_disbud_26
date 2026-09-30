import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:katalog_disbud/services/pesanan_sanggar_service.dart';

String _tanggal(DateTime h) =>
    '${h.year}-${h.month.toString().padLeft(2, '0')}-'
    '${h.day.toString().padLeft(2, '0')}';

Map<String, dynamic> _item(
  String id, {
  DateTime? hari,
  String? waktu,
  String? catatan,
  String? dipesan,
}) => {
  'id': id,
  'tanggal_acara': hari == null ? null : _tanggal(hari),
  'waktu_acara': waktu,
  'catatan': catatan,
  'created_at': dipesan,
  'pesanan_group': <String, dynamic>{},
};

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  final kini = DateTime.now();
  final hariIni = DateTime(kini.year, kini.month, kini.day);
  final besok = hariIni.add(const Duration(days: 1));
  final lusa = hariIni.add(const Duration(days: 2));

  group('mulaiAcara', () {
    test('tanggal + jam acara', () {
      final m = _item('a', hari: besok, waktu: '19:30:00').mulaiAcara;
      expect(m, besok.add(const Duration(hours: 19, minutes: 30)));
    });

    test('paket multi-tarian memakai jam tarian paling awal', () {
      final m = _item(
        'a',
        hari: besok,
        waktu: '20:00:00',
        catatan: 'Jam Tarian 1: 20:00\nJam Tarian 2: 08:15',
      ).mulaiAcara;
      expect(m, besok.add(const Duration(hours: 8, minutes: 15)));
    });

    test('tanpa jam ditaruh di akhir hari', () {
      final m = _item('a', hari: besok).mulaiAcara;
      expect(m, besok.add(const Duration(hours: 23, minutes: 59)));
    });
  });

  test('jadwal: tanggal lalu jam terdekat, tanpa tanggal di akhir', () {
    final data = [
      _item('lusa-pagi', hari: lusa, waktu: '09:00:00'),
      _item('tanpa-tanggal'),
      _item('besok-malam', hari: besok, waktu: '19:00:00'),
      _item('besok-pagi', hari: besok, waktu: '08:00:00'),
    ]..sort(urutanJadwal);
    expect(data.map((i) => i['id']), [
      'besok-pagi',
      'besok-malam',
      'lusa-pagi',
      'tanpa-tanggal',
    ]);
  });

  test('terbaru: created_at terbaru dulu, tanpa memandang tanggal acara', () {
    final data = [
      _item('lama', hari: besok, dipesan: '2026-09-01T10:00:00Z'),
      _item('paling-baru', hari: lusa, dipesan: '2026-09-29T08:00:00Z'),
      _item('tengah', hari: hariIni, dipesan: '2026-09-15T10:00:00Z'),
    ]..sort(urutanTerbaru);
    expect(data.map((i) => i['id']), ['paling-baru', 'tengah', 'lama']);
  });

  group('labelDipesan', () {
    final sekarang = DateTime(2026, 9, 30, 15, 0);

    test('menit dan jam hari ini', () {
      expect(
        labelDipesan(DateTime(2026, 9, 30, 14, 59, 40), sekarang: sekarang),
        'Baru saja',
      );
      expect(
        labelDipesan(DateTime(2026, 9, 30, 14, 48), sekarang: sekarang),
        '12 mnt lalu',
      );
      expect(
        labelDipesan(DateTime(2026, 9, 30, 9, 0), sekarang: sekarang),
        '6 jam lalu',
      );
    });

    test('kemarin, beberapa hari, lalu tanggal', () {
      expect(
        labelDipesan(DateTime(2026, 9, 29, 23, 0), sekarang: sekarang),
        'Kemarin',
      );
      expect(
        labelDipesan(DateTime(2026, 9, 26, 10, 0), sekarang: sekarang),
        '4 hari lalu',
      );
      expect(
        labelDipesan(DateTime(2026, 9, 12, 10, 0), sekarang: sekarang),
        '12 Sep',
      );
    });
  });
}
