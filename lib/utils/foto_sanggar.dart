// ============================================================
// FOTO SANGGAR
// ============================================================
//
// Satu aturan "foto valid" untuk kartu sanggar dan urutan Sanggar
// Unggulan di Beranda, supaya sanggar yang diletakkan di depan memang
// sanggar yang kartunya menampilkan foto asli (bukan gambar cadangan).
// ============================================================

/// [nilai] bila berupa URL http(s); selain itu string kosong.
String urlFotoValid(Object? nilai) {
  final url = nilai?.toString().trim() ?? '';
  return url.startsWith('http://') || url.startsWith('https://') ? url : '';
}

/// Foto pertama yang valid untuk kartu sanggar; foto_url (foto utama /
/// cover) didahulukan. String kosong bila sanggar belum punya foto.
String fotoSanggar(Map<String, dynamic> sanggar) {
  for (final key in const [
    'foto_url',
    'foto_grup_url',
    'image_url',
    'logo_url',
    'foto_ketua_url',
    'foto',
    'photo_url',
    'photo',
  ]) {
    final url = urlFotoValid(sanggar[key]);
    if (url.isNotEmpty) return url;
  }
  return '';
}

/// Daftar Sanggar Unggulan: yang punya foto lebih dulu, lalu grade A
/// sebelum B; sanggar tanpa foto mengisi sisa tempat di belakang bila
/// yang berfoto kurang dari [batas]. Urutan asal (nama) dipertahankan
/// di dalam tiap kelompok.
List<Map<String, dynamic>> urutkanSanggarUnggulan(
  List<Map<String, dynamic>> data, {
  int batas = 10,
}) {
  int kelompok(Map<String, dynamic> s) =>
      (fotoSanggar(s).isEmpty ? 2 : 0) +
      (s['grade']?.toString().toUpperCase() == 'A' ? 0 : 1);

  return [
    for (var k = 0; k < 4; k++) ...data.where((s) => kelompok(s) == k),
  ].take(batas).toList();
}
