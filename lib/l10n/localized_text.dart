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

/// Helper yang langsung memakai key AppLocalizations.
String tx(BuildContext context, String key, {Map<String, String>? args}) {
  return AppLocalizations.of(context).translate(key, args: args);
}
