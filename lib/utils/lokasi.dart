// ============================================================
// LOKASI SINGKAT DARI ALAMAT
// ============================================================
//
// Alamat sanggar/pemusik berupa teks bebas ("Jl. ..., Kec. Jagakarsa,
// Jakarta Selatan 12610"). Kartu katalog cukup menampilkan wilayahnya,
// mis. "Jakarta Selatan".
// ============================================================

final RegExp _wilayahDikenal = RegExp(
  r'(Jakarta\s+(?:Selatan|Utara|Barat|Timur|Pusat)|Kepulauan\s+Seribu|'
  r'Tangerang\s+Selatan|Depok|Bogor|Bekasi|Tangerang)',
  caseSensitive: false,
);

final RegExp _kotaKabupaten = RegExp(
  r'(?:Kota|Kabupaten|Kab\.)\s+([A-Za-z]+(?:\s+[A-Za-z]+)?)',
);

/// Wilayah singkat dari [alamat]; string kosong bila tidak dikenali.
String lokasiSingkat(Object? alamat) {
  final teks = alamat?.toString() ?? '';
  if (teks.trim().isEmpty) return '';

  final dikenal = _wilayahDikenal.firstMatch(teks);
  if (dikenal != null) return _rapikan(dikenal.group(1)!);

  final kota = _kotaKabupaten.firstMatch(teks);
  if (kota != null) return _rapikan(kota.group(1)!);

  return '';
}

/// "JAKARTA  selatan" -> "Jakarta Selatan".
String _rapikan(String teks) => teks
    .split(RegExp(r'\s+'))
    .map(
      (k) => k.isEmpty ? k : k[0].toUpperCase() + k.substring(1).toLowerCase(),
    )
    .join(' ');

/// Wilayah administratif Jakarta untuk filter katalog & dropdown admin.
/// Nilainya sama dengan kolom `wilayah` (migrasi 20261006000100).
const List<String> daftarWilayahJakarta = [
  'Jakarta Selatan',
  'Jakarta Timur',
  'Jakarta Pusat',
  'Jakarta Barat',
  'Jakarta Utara',
];
