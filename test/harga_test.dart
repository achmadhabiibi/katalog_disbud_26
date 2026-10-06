import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/utils/harga.dart';

void main() {
  test('format Rupiah tanpa desimal, titik pemisah ribuan', () {
    expect(IndonesianCurrencyFormatter.format(2000000), 'Rp 2.000.000');
    expect(IndonesianCurrencyFormatter.format(750000.4), 'Rp 750.000');
    expect(IndonesianCurrencyFormatter.format(0), 'Rp 0');
  });

  test('label harga awal bawaan', () {
    expect(labelHargaAwalTarian(), 'Mulai dari Rp 1.500.000');
    expect(labelHargaAwalPemusik(), 'Mulai dari Rp 1.200.000');
  });

  test('hargaValid: kosong, 0, dan bukan angka dianggap belum ada harga', () {
    expect(hargaValid(1500000), 1500000);
    expect(hargaValid('750000'), 750000);
    expect(hargaValid(null), isNull);
    expect(hargaValid(0), isNull);
    expect(hargaValid(''), isNull);
    expect(hargaValid('abc'), isNull);
  });
}
