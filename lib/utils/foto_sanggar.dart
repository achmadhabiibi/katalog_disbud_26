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

/// Foto cover valid untuk kartu komunitas musik. Memeriksa kolom foto_url,
/// logo_url, variasi nama kolom cover, logo pada media_sosial, serta foto
/// pertama dari relasi pemusik_foto / komunitas_foto. String kosong bila
/// belum ada foto.
String fotoKomunitas(Map<String, dynamic> k) {
  for (final key in const [
    'foto_url',
    'logo_url',
    'image_url',
    'cover_url',
    'foto_grup_url',
    'foto_ketua_url',
    'photo_url',
    'foto',
    'photo',
  ]) {
    final url = urlFotoValid(k[key]);
    if (url.isNotEmpty) return url;
  }

  if (k['media_sosial'] is Map) {
    final ms = k['media_sosial'] as Map;
    for (final key in const ['logo_url', 'foto_url', 'image_url']) {
      final url = urlFotoValid(ms[key]);
      if (url.isNotEmpty) return url;
    }
  }

  for (final listKey in const [
    'pemusik_foto',
    'komunitas_foto',
    'fotos',
    'photos',
  ]) {
    final list = k[listKey];
    if (list is List && list.isNotEmpty) {
      final sortedList = List.from(list);
      sortedList.sort((a, b) {
        if (a is Map && b is Map) {
          final ua = (a['urutan'] as num?)?.toInt() ?? 999;
          final ub = (b['urutan'] as num?)?.toInt() ?? 999;
          return ua.compareTo(ub);
        }
        return 0;
      });
      for (final item in sortedList) {
        if (item is Map) {
          final url = urlFotoValid(
            item['foto_url'] ?? item['url'] ?? item['image_url'],
          );
          if (url.isNotEmpty) return url;
        } else if (item is String) {
          final url = urlFotoValid(item);
          if (url.isNotEmpty) return url;
        }
      }
    }
  }

  return '';
}

/// Foto cover/utama untuk kartu katalog pemusik, diperiksa berurutan:
///   1. `foto_url`        (foto utama / cover)
///   2. Foto pertama dari relasi `pemusik_foto` (galeri, urutan terkecil)
///   3. `foto_profil_url` (cadangan bila foto utama & galeri kosong)
/// String kosong bila belum ada foto sama sekali.
String fotoPemusik(Map<String, dynamic> p) {
  final utama = urlFotoValid(p['foto_url']);
  if (utama.isNotEmpty) return utama;

  // Galeri: relasi pemusik_foto yang di-join oleh query katalog.
  final list = p['pemusik_foto'];
  if (list is List && list.isNotEmpty) {
    final sorted = List.from(list);
    sorted.sort((a, b) {
      if (a is Map && b is Map) {
        final ua = (a['urutan'] as num?)?.toInt() ?? 999;
        final ub = (b['urutan'] as num?)?.toInt() ?? 999;
        return ua.compareTo(ub);
      }
      return 0;
    });
    for (final item in sorted) {
      if (item is Map) {
        final url = urlFotoValid(item['foto_url'] ?? item['url']);
        if (url.isNotEmpty) return url;
      }
    }
  }

  return urlFotoValid(p['foto_profil_url']);
}

/// Foto profil/avatar khusus untuk pemusik, diperiksa berurutan:
///   1. `foto_profil_url` (foto profil)
///   2. `foto_url`        (cadangan bila foto profil kosong)
/// String kosong bila belum ada foto sama sekali.
String fotoProfilPemusik(Map<String, dynamic> p) {
  for (final key in const ['foto_profil_url', 'foto_url']) {
    final url = urlFotoValid(p[key]);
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
