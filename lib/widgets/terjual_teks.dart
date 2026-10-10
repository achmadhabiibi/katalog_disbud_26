import 'package:flutter/material.dart';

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
            : [const TextSpan(text: 'Terjual '), angka],
      ),
    );
  }
}
