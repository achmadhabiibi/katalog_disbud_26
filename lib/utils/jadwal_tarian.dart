import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

// ============================================================
// JADWAL TAMPIL MULTI-TARIAN
// ============================================================
//
// Paket lebih dari 1 tarian punya jam tampil per tarian. Bawaannya
// tiap tarian berjarak minimal 15 menit (satu panggung, bergantian).
// Bila pelanggan memilih tampil bersamaan di panggung terpisah, jam
// boleh sama; pilihan itu disimpan sebagai baris catatan
// [barisTampilBersamaan] supaya terbaca sanggar di catatan pesanan.
// ============================================================

const jedaMinimalTarianMenit = 15;

/// Jarak bawaan isi otomatis: Tarian 1 19:00 -> 19:20 -> 19:40.
const jedaIsiOtomatisMenit = 20;

const barisTampilBersamaan = 'Tampil bersamaan di panggung terpisah';

int _menit(TimeOfDay jam) => jam.hour * 60 + jam.minute;

/// true bila setiap dua jam tampil berjarak minimal 15 menit (urutan
/// pengisian bebas). Jam yang belum diisi diabaikan.
bool jadwalTarianBerjarak(List<TimeOfDay?> jam) {
  final menit = jam.whereType<TimeOfDay>().map(_menit).toList()..sort();
  for (var i = 1; i < menit.length; i++) {
    if (menit[i] - menit[i - 1] < jedaMinimalTarianMenit) return false;
  }
  return true;
}

String get pesanJedaTarian => tr(
  'Jam tampil tarian harus berjarak minimal 15 menit dari tarian sebelumnya.',
  'Dance performance times must be at least 15 minutes apart.',
);

String get labelTampilBersamaan => tr(
  'Tampilkan tarian bersamaan di panggung terpisah',
  'Perform simultaneously on separate stages',
);

/// Jam tarian ke-[indeks] (0 = tarian pertama) hasil isi otomatis dari
/// jam tarian pertama: sama persis bila [bersamaan], selain itu
/// bertambah 20 menit per tarian.
TimeOfDay jamIsiOtomatis(
  TimeOfDay pertama,
  int indeks, {
  required bool bersamaan,
}) {
  if (bersamaan) return pertama;
  final total = (_menit(pertama) + indeks * jedaIsiOtomatisMenit) % (24 * 60);
  return TimeOfDay(hour: total ~/ 60, minute: total % 60);
}

bool _barisBersamaan(String baris) =>
    baris.trim().toLowerCase() == barisTampilBersamaan.toLowerCase();

/// Apakah catatan item menandai tarian tampil bersamaan.
bool adaTampilBersamaan(String? catatan) =>
    (catatan ?? '').split('\n').any(_barisBersamaan);

/// Catatan tanpa baris tampil-bersamaan (untuk kolom catatan pelanggan).
String tanpaTampilBersamaan(String catatan) =>
    catatan.split('\n').where((b) => !_barisBersamaan(b)).join('\n').trim();
