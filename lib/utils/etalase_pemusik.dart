import '../l10n/localized_text.dart';

// ============================================================
// ETALASE & KELENGKAPAN PROFIL PEMUSIK
// ============================================================
//
// Satu sumber untuk halaman publik (DetailPemusikScreen), Dashboard
// Pemusik, dan layar Karya & Jasa (KelolaProdukPemusikScreen), supaya
// jumlah dan daftar yang tampil di ketiganya selalu sama:
//
//   etalasePemusik      baris pemusik_karya; bila kosong, jasa otomatis
//                       dari alat musik (jasaOtomatisPemusik)
//   KelengkapanPemusik  bagian profil yang sudah / belum terisi
// ============================================================

/// Kolom array (text[] / jsonb) atau teks "a, b" / "{a,b}" -> daftar.
List<String> daftarTeksPemusik(dynamic nilai) {
  if (nilai == null) return [];
  if (nilai is List) {
    return nilai
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  var teks = nilai.toString().trim();
  // Literal array Postgres / JSON yang terbaca sebagai teks.
  if ((teks.startsWith('{') && teks.endsWith('}')) ||
      (teks.startsWith('[') && teks.endsWith(']'))) {
    teks = teks.substring(1, teks.length - 1);
  }
  return teks
      .split(',')
      .map((e) => e.trim().replaceAll(RegExp(r'^"|"$'), '').trim())
      .where((e) => e.isNotEmpty && e != 'null')
      .toList();
}

/// Jasa otomatis untuk pemusik yang belum punya baris pemusik_karya: satu
/// jasa per alat musiknya (maks. 4), agar etalase tetap terisi. Tanpa id
/// dan harga: kartu memakai teks harga bawaan, dan pesanan dibuat tanpa
/// produk dengan harga dikonfirmasi pemusik.
List<Map<String, dynamic>> jasaOtomatisPemusik(Map<String, dynamic> pemusik) {
  final alat = daftarTeksPemusik(pemusik['alat_musik']).take(4).toList();
  if (alat.isEmpty) {
    return [
      {
        '_contoh': true,
        'jenis_karya': 'jasa',
        'judul_karya': tr(
          'Pertunjukan Musik Tradisional',
          'Traditional Music Performance',
        ),
        'deskripsi': tr(
          'Penampilan musik tradisional Betawi untuk acara dan pertunjukan.',
          'Traditional Betawi music performance for events and shows.',
        ),
      },
      {
        '_contoh': true,
        'jenis_karya': 'jasa',
        'judul_karya': tr(
          'Pengiring Tari & Acara',
          'Dance & Event Accompaniment',
        ),
        'deskripsi': tr(
          'Iringan musik langsung untuk tarian, hajatan, dan acara resmi.',
          'Live music accompaniment for dances, celebrations, and formal events.',
        ),
      },
    ];
  }
  return [
    for (final a in alat)
      {
        '_contoh': true,
        'jenis_karya': 'jasa',
        'judul_karya': tr('Jasa Pemusik - $a', 'Musician Service - $a'),
        'instrumen': [a],
        'deskripsi': tr(
          'Pemusik memainkan alat musik $a untuk pertunjukan atau acara.',
          'The musician plays the $a for performances or events.',
        ),
      },
  ];
}

/// Daftar yang tampil di etalase publik pemusik.
List<Map<String, dynamic>> etalasePemusik(
  List<Map<String, dynamic>> karya,
  Map<String, dynamic> pemusik,
) => karya.isEmpty ? jasaOtomatisPemusik(pemusik) : karya;

/// Item etalase yang dibuat otomatis (belum tersimpan di pemusik_karya).
bool jasaOtomatis(Map<String, dynamic> item) => item['_contoh'] == true;

/// Satu bagian profil yang dihitung untuk kelengkapan.
typedef BagianProfilPemusik = ({String label, bool terisi});

class KelengkapanPemusik {
  KelengkapanPemusik._(this.bagian);

  /// [jumlahKarya]: baris pemusik_karya tersimpan (jasa otomatis tidak
  /// dihitung, karena belum bisa diubah harga & deskripsinya).
  factory KelengkapanPemusik.dari(
    Map<String, dynamic> pemusik, {
    required int jumlahKarya,
  }) {
    bool isi(String kolom) => _terisi(pemusik[kolom]);
    return KelengkapanPemusik._([
      (label: tr('Nama musisi', 'Musician name'), terisi: isi('nama_musisi')),
      (label: tr('Nama panggung', 'Stage name'), terisi: isi('nama_panggung')),
      (
        label: tr('Foto profil', 'Profile photo'),
        terisi: isi('foto_profil_url') || isi('foto_url'),
      ),
      (label: tr('Biografi', 'Biography'), terisi: isi('deskripsi_biografi')),
      (label: tr('Wilayah', 'Region'), terisi: isi('wilayah')),
      (
        label: tr('Nomor WhatsApp', 'WhatsApp number'),
        terisi: isi('kontak_wa'),
      ),
      (label: tr('Genre musik', 'Music genres'), terisi: isi('genre_musik')),
      (label: tr('Alat musik', 'Instruments'), terisi: isi('alat_musik')),
      (label: tr('Layanan', 'Services'), terisi: isi('layanan')),
      (label: tr('Karya & jasa', 'Works & services'), terisi: jumlahKarya > 0),
    ]);
  }

  final List<BagianProfilPemusik> bagian;

  int get terisi => bagian.where((b) => b.terisi).length;
  int get total => bagian.length;
  double get rasio => total == 0 ? 0 : terisi / total;
  int get persen => (rasio * 100).round();
  List<String> get belumTerisi => [
    for (final b in bagian)
      if (!b.terisi) b.label,
  ];

  static bool _terisi(dynamic nilai) {
    if (nilai == null) return false;
    if (nilai is List || nilai is Map || nilai is String) {
      return daftarTeksPemusik(
        nilai is Map ? nilai.values.toList() : nilai,
      ).isNotEmpty;
    }
    return nilai.toString().trim().isNotEmpty;
  }
}
