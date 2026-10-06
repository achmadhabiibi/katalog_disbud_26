import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/utils/harga.dart';
import 'package:katalog_disbud/utils/lokasi.dart';
import 'package:katalog_disbud/widgets/wilayah_filter.dart';

void main() {
  test('format Rupiah tanpa desimal, titik pemisah ribuan', () {
    expect(IndonesianCurrencyFormatter.format(2000000), 'Rp 2.000.000');
    expect(IndonesianCurrencyFormatter.format(750000.4), 'Rp 750.000');
  });

  test('hargaValid: kosong, 0, dan bukan angka dianggap belum ada harga', () {
    expect(hargaValid(1500000), 1500000);
    expect(hargaValid('750000'), 750000);
    expect(hargaValid(null), isNull);
    expect(hargaValid(0), isNull);
    expect(hargaValid('abc'), isNull);
  });

  group('teksHarga', () {
    test('harga asli didahulukan dari teks admin', () {
      expect(
        teksHarga(min: 1500000, max: 3000000, label: ['Rp 9 / paket']),
        'Rp 1.500.000 - Rp 3.000.000 / paket',
      );
      expect(teksHarga(min: 2000000, max: 2000000), 'Rp 2.000.000 / paket');
    });

    test('tanpa harga asli: teks admin pertama yang terisi', () {
      expect(
        teksHarga(label: ['  ', null, 'Rp 5.000.000 / acara']),
        'Rp 5.000.000 / acara',
      );
    });

    test('tanpa harga & teks: harga bawaan', () {
      expect(teksHarga(), 'Rp 1.000.000 - Rp 20.000.000 / paket');
      expect(HargaBawaan.label, 'Rp 1.000.000 - Rp 20.000.000 / paket');
    });
  });

  group('lokasiSingkat', () {
    test('wilayah dari alamat sanggar asli', () {
      expect(
        lokasiSingkat(
          'Jalan Raya Lenteng Agung No. 1 Kel. Lenteng Agung, '
          'Kec. Jagakarsa, Jakarta Selatan 12610',
        ),
        'Jakarta Selatan',
      );
      expect(
        lokasiSingkat('Jl. Pancoran No.14, Kota Jakarta Selatan, DKI'),
        'Jakarta Selatan',
      );
      expect(lokasiSingkat('Jl. Margonda, Kota Depok'), 'Depok');
    });

    test('alamat kosong atau tak dikenali -> kosong', () {
      expect(lokasiSingkat(null), '');
      expect(lokasiSingkat('Jl. Melati No. 5'), '');
    });
  });

  group('wilayahAwal (form admin)', () {
    test('nilai tersimpan yang valid dipakai apa adanya', () {
      expect(
        wilayahAwal('Jakarta Timur', 'Jl. X, Jakarta Selatan'),
        'Jakarta Timur',
      );
    });

    test('tanpa nilai: ditebak dari alamat, termasuk Kota ...', () {
      expect(
        wilayahAwal(null, 'Jl. Pancoran, Kota Jakarta Selatan'),
        'Jakarta Selatan',
      );
      expect(wilayahAwal('', 'Kec. Cipayung, Jakarta Timur'), 'Jakarta Timur');
    });

    test('bukan wilayah Jakarta / kosong -> null', () {
      expect(wilayahAwal('Bandung', 'Jl. Margonda, Kota Depok'), isNull);
      expect(wilayahAwal(null, null), isNull);
    });
  });
}
