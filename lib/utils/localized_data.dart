import 'package:flutter/widgets.dart';

import '../l10n/localized_text.dart';

/// Reads a database field according to the current app language.
///
/// Important: when English is selected, this helper DOES NOT silently
/// fall back to Indonesian content. This prevents a screen that is set to
/// English from showing Indonesian descriptions/services by accident.
///
/// [terjemahkanBawaan]: in English mode with no English column filled,
/// a known stock Indonesian phrase is shown translated (see
/// [terjemahanFrasaBawaan]); any other Indonesian text stays hidden.
String localizedDataValue(
  BuildContext context,
  Map<String, dynamic> data, {
  required List<String> idKeys,
  required List<String> enKeys,
  required String fallback,
  bool terjemahkanBawaan = false,
}) {
  final isEnglish = Localizations.localeOf(context).languageCode == 'en';
  final keys = isEnglish ? enKeys : idKeys;

  for (final key in keys) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }

  if (isEnglish && terjemahkanBawaan) {
    for (final key in idKeys) {
      final terjemahan = terjemahanFrasaBawaan(data[key]?.toString() ?? '');
      if (terjemahan != null) return terjemahan;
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

// ============================================================
// TEKS DINAMIS TANPA KOLOM INGGRIS
// ============================================================
//
// Sebagian teks Supabase (tagline, harga_label, deskripsi) hanya diisi
// dalam Bahasa Indonesia. Saat bahasa Inggris aktif, frasa bawaan yang
// dikenal diterjemahkan; teks bebas lain dibiarkan (sesuai aturan
// [localizedDataValue]: tidak menampilkan Indonesia diam-diam).
// ============================================================

/// Frasa utuh yang sering diisi admin / pengelola. Kunci huruf kecil,
/// spasi dirapikan, tanpa titik / seru di ujung (lihat [_kunciFrasa]).
const Map<String, String> _frasaBawaan = {
  // Lokasi
  'kota depok': 'Depok City',
  'kota depok, jawa barat': 'Depok City, West Java',
  'depok, jawa barat': 'Depok, West Java',
  // Harga
  'gratis': 'Free',
  'nego': 'Negotiable',
  'harga nego': 'Negotiable price',
  'harga menyesuaikan': 'Price varies',
  'harga sesuai kesepakatan': 'Price by agreement',
  'hubungi sanggar': 'Contact the studio',
  'hubungi pemusik': 'Contact the musician',
  'hubungi kami': 'Contact us',
  // Tagline
  'sanggar tari': 'Dance Studio',
  'sanggar seni': 'Arts Studio',
  'sanggar seni tari': 'Dance Arts Studio',
  'sanggar tari tradisional': 'Traditional Dance Studio',
  'sanggar seni tari tradisional': 'Traditional Dance Arts Studio',
  'sanggar tari betawi': 'Betawi Dance Studio',
  'sanggar tari tradisional betawi': 'Betawi Traditional Dance Studio',
  'sanggar seni budaya': 'Cultural Arts Studio',
  'sanggar seni budaya betawi': 'Betawi Cultural Arts Studio',
  'pelestari budaya betawi': 'Preserver of Betawi Culture',
  'melestarikan budaya betawi': 'Preserving Betawi culture',
  'melestarikan seni budaya betawi': 'Preserving Betawi arts and culture',
  'musik tradisional betawi': 'Traditional Betawi Music',
};

/// Satuan harga di belakang " / " (mis. "Rp 1.000.000 / paket").
const Map<String, String> _satuanHarga = {
  'paket': 'package',
  'pertunjukan': 'performance',
  'pentas': 'performance',
  'tarian': 'dance',
  'tari': 'dance',
  'acara': 'event',
  'sesi': 'session',
  'pertemuan': 'session',
  'jam': 'hour',
  'hari': 'day',
  'bulan': 'month',
  'orang': 'person',
  'lagu': 'song',
  'produk': 'product',
};

final RegExp _polaSatuan = RegExp(
  r'(\s/\s*)(' + _satuanHarga.keys.join('|') + r')\b',
  caseSensitive: false,
);

final RegExp _polaMulai = RegExp(r'^mulai(\s+dari)?\s+', caseSensitive: false);

String _kunciFrasa(String teks) => teks
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'[.!]+$'), '');

/// Terjemahan Inggris [teks] bila seluruhnya frasa bawaan yang dikenal;
/// null bila tidak dikenal. Tidak melihat bahasa aktif.
String? terjemahanFrasaBawaan(String teks) => _frasaBawaan[_kunciFrasa(teks)];

/// Teks dinamis (mis. harga_label) sesuai bahasa aktif. Indonesia: apa
/// adanya. Inggris: frasa utuh yang dikenal, atau satuan harga diganti
/// ("/ paket" -> "/ package") beserta awalan "Mulai (dari)" -> "From".
String terjemahkanTeksDinamis(String teks) {
  if (kodeBahasaAktif != 'en' || teks.trim().isEmpty) return teks;

  final utuh = terjemahanFrasaBawaan(teks);
  if (utuh != null) return utuh;

  return teks
      .replaceFirst(_polaMulai, 'From ')
      .replaceAllMapped(
        _polaSatuan,
        (m) => '${m[1]}${_satuanHarga[m[2]!.toLowerCase()]}',
      );
}

extension TeksDinamis on String {
  /// Lihat [terjemahkanTeksDinamis].
  String get terjemahan => terjemahkanTeksDinamis(this);
}
