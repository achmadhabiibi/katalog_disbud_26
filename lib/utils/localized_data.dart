import 'package:flutter/widgets.dart';

/// Reads a database field according to the current app language.
///
/// Important: when English is selected, this helper DOES NOT silently
/// fall back to Indonesian content. This prevents a screen that is set to
/// English from showing Indonesian descriptions/services by accident.
String localizedDataValue(
  BuildContext context,
  Map<String, dynamic> data, {
  required List<String> idKeys,
  required List<String> enKeys,
  required String fallback,
}) {
  final isEnglish = Localizations.localeOf(context).languageCode == 'en';
  final keys = isEnglish ? enKeys : idKeys;

  for (final key in keys) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }

  return fallback;
}

/// Same rule as [localizedDataValue], but for Postgres arrays / JSON arrays.
///
/// In English mode, an empty English field returns an empty list instead of
/// silently returning the Indonesian list.
List<String> localizedDataList(
  BuildContext context,
  Map<String, dynamic> data, {
  required List<String> idKeys,
  required List<String> enKeys,
}) {
  final isEnglish = Localizations.localeOf(context).languageCode == 'en';
  final keys = isEnglish ? enKeys : idKeys;

  for (final key in keys) {
    final value = data[key];

    if (value is List && value.isNotEmpty) {
      return value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }

    if (value is String && value.trim().isNotEmpty) {
      return [value.trim()];
    }
  }

  return [];
}
