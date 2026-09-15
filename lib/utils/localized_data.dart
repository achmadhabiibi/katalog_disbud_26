import 'package:flutter/widgets.dart';

String localizedDataValue(
  BuildContext context,
  Map<String, dynamic> data, {
  required List<String> idKeys,
  required List<String> enKeys,
  required String fallback,
}) {
  final keys = Localizations.localeOf(context).languageCode == 'en'
      ? enKeys
      : idKeys;

  for (final key in [...keys, ...idKeys, ...enKeys]) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }

  return fallback;
}

List<String> localizedDataList(
  BuildContext context,
  Map<String, dynamic> data, {
  required List<String> idKeys,
  required List<String> enKeys,
}) {
  final keys = Localizations.localeOf(context).languageCode == 'en'
      ? enKeys
      : idKeys;

  for (final key in [...keys, ...idKeys, ...enKeys]) {
    final value = data[key];
    if (value is List && value.isNotEmpty) {
      return value.map((item) => item.toString()).toList();
    }
    if (value is String && value.trim().isNotEmpty) {
      return [value];
    }
  }

  return [];
}
