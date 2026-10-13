import 'package:flutter/widgets.dart';
import 'app_localizations.dart';

/// Helper untuk teks UI yang masih hardcode.
///
/// Contoh:
/// Text(t(context, 'Konfirmasi Pesanan', 'Order Confirmation'))
///
/// Atau untuk string biasa:
/// final title = t(context, 'Pesanan Saya', 'My Orders');
String t(BuildContext context, String id, String en) {
  final languageCode = Localizations.localeOf(context).languageCode;
  return languageCode == 'en' ? en : id;
}

/// Kode bahasa aplikasi saat ini ('id' / 'en'). Diisi oleh akar
/// aplikasi (main.dart) setiap kali bahasa diganti.
String kodeBahasaAktif = 'id';

/// Seperti [t], untuk kode tanpa BuildContext (fungsi bantu, model,
/// teks di luar widget). Mengikuti [kodeBahasaAktif].
String tr(String id, String en) => kodeBahasaAktif == 'en' ? en : id;

/// Helper yang langsung memakai key AppLocalizations.
String tx(BuildContext context, String key, {Map<String, String>? args}) {
  return AppLocalizations.of(context).translate(key, args: args);
}

/// Locale intl untuk format tanggal (nama hari/bulan) sesuai bahasa
/// aplikasi. Format angka/Rupiah tetap memakai 'id_ID'.
String get lokalTanggal => kodeBahasaAktif == 'en' ? 'en_US' : 'id_ID';
