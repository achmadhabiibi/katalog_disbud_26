import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/terjual_teks.dart';

void main() {
  test('jumlah terjual: di bawah 100 tampil apa adanya', () {
    expect(TerjualTeks.singkat(0), '0');
    expect(TerjualTeks.singkat(24), '24');
    expect(TerjualTeks.singkat(99), '99');
  });

  test('jumlah terjual besar dibulatkan ke bawah ala Tokopedia', () {
    expect(TerjualTeks.singkat(100), '100+');
    expect(TerjualTeks.singkat(250), '200+');
    expect(TerjualTeks.singkat(999), '900+');
    expect(TerjualTeks.singkat(1000), '1rb+');
    expect(TerjualTeks.singkat(12500), '12rb+');
    expect(TerjualTeks.singkat(12500, inggris: true), '12k+');
  });
}
