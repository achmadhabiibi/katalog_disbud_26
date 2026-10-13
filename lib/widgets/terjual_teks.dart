import 'package:flutter/material.dart';
import '../l10n/localized_text.dart';

/// "Terjual 24" ala Tokopedia untuk baris rating halaman detail. Angka
/// besar dibulatkan ke bawah agar tetap pendek: 100+, 1rb+.
class TerjualTeks extends StatelessWidget {
  const TerjualTeks(this.jumlah, {super.key});

  final int jumlah;

  static String singkat(int jumlah, {bool inggris = false}) {
    if (jumlah < 100) return '$jumlah';
    if (jumlah < 1000) return '${jumlah ~/ 100 * 100}+';
    return '${jumlah ~/ 1000}${inggris ? 'k' : 'rb'}+';
  }

  /// Angka ringkas untuk kartu katalog (Lazada/Tokopedia): 12, 999,
  /// 1,2rb, 12,5rb, 125rb, 1,2jt. Dibulatkan ke bawah satu desimal
  /// supaya tidak melebihkan; ",0" tidak ditulis (1rb, bukan 1,0rb).
  static String ringkas(int jumlah, {bool inggris = false}) {
    if (jumlah < 1000) return '$jumlah';

    final (pembagi, satuan) = jumlah < 1000000
        ? (1000, inggris ? 'k' : 'rb')
        : (1000000, inggris ? 'M' : 'jt');
    final persepuluh = jumlah * 10 ~/ pembagi;
    final utuh = persepuluh ~/ 10;
    final desimal = persepuluh % 10;
    if (utuh >= 100 || desimal == 0) return '$utuh$satuan';
    return '$utuh${inggris ? '.' : ','}$desimal$satuan';
  }

  @override
  Widget build(BuildContext context) {
    final inggris = Localizations.localeOf(context).languageCode == 'en';
    final angka = TextSpan(
      text: singkat(jumlah, inggris: inggris),
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: Color(0xFF212121),
      ),
    );
    return Text.rich(
      TextSpan(
        style: const TextStyle(fontSize: 12, color: Color(0xFF6D7588)),
        children: inggris
            ? [angka, const TextSpan(text: ' sold')]
            : [TextSpan(text: tr('Terjual ', 'Sold ')), angka],
      ),
    );
  }
}
