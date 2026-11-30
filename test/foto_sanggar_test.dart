import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/utils/foto_sanggar.dart';

Map<String, dynamic> _sanggar(String nama, String grade, [String? foto]) => {
  'nama_sanggar': nama,
  'grade': grade,
  'foto_url': foto,
};

List<String> _nama(List<Map<String, dynamic>> data) =>
    data.map((s) => s['nama_sanggar'] as String).toList();

void main() {
  group('urlFotoValid', () {
    test('hanya URL http(s) yang dianggap foto', () {
      expect(urlFotoValid(' https://x.co/a.jpg '), 'https://x.co/a.jpg');
      expect(urlFotoValid('http://x.co/a.jpg'), 'http://x.co/a.jpg');
      expect(urlFotoValid(null), '');
      expect(urlFotoValid(''), '');
      expect(urlFotoValid('null'), '');
      expect(urlFotoValid('sanggar/1/logo.jpg'), '');
    });
  });

  group('urutkanSanggarUnggulan', () {
    // Urutan nama dari server (getSanggar), seperti di Beranda.
    final data = [
      _sanggar('AE Production', 'B', 'https://x.co/ae.jpg'),
      _sanggar('Akusara Dance Art', 'B'),
      _sanggar('Ayodya Pala', 'A', 'https://x.co/ayodya.jpg'),
      _sanggar('Citra Art Studio', 'A'),
      _sanggar('Daya Presta', 'A', 'https://x.co/daya.jpg'),
      _sanggar('Gandrung Dance Studio', 'A', 'https://x.co/gandrung.jpg'),
      _sanggar('Wijaya Jakarta', 'B', ''),
    ];

    test('sanggar berfoto di depan, grade A lebih dulu', () {
      expect(_nama(urutkanSanggarUnggulan(data)), [
        'Ayodya Pala',
        'Daya Presta',
        'Gandrung Dance Studio',
        'AE Production',
        'Citra Art Studio',
        'Akusara Dance Art',
        'Wijaya Jakarta',
      ]);
    });

    test('dibatasi [batas]; sisa tempat diisi sanggar tanpa foto', () {
      expect(_nama(urutkanSanggarUnggulan(data, batas: 5)), [
        'Ayodya Pala',
        'Daya Presta',
        'Gandrung Dance Studio',
        'AE Production',
        'Citra Art Studio',
      ]);
    });

    test('foto lain (mis. logo) juga dihitung berfoto', () {
      final hasil = urutkanSanggarUnggulan([
        _sanggar('Tanpa Foto', 'A'),
        {..._sanggar('Hanya Logo', 'A'), 'logo_url': 'https://x.co/l.png'},
      ]);
      expect(_nama(hasil), ['Hanya Logo', 'Tanpa Foto']);
    });
  });

  group('fotoKomunitas', () {
    test('prioritaskan foto_url utama komunitas', () {
      final k = {
        'nama_komunitas': 'Komunitas Betawi',
        'foto_url': 'https://example.com/cover.jpg',
        'logo_url': 'https://example.com/logo.png',
        'pemusik_foto': [
          {'foto_url': 'https://example.com/gallery1.jpg', 'urutan': 0},
        ],
      };
      expect(fotoKomunitas(k), 'https://example.com/cover.jpg');
    });

    test('fallback ke logo_url bila foto_url kosong', () {
      final k = {
        'nama_komunitas': 'Komunitas Betawi',
        'foto_url': '',
        'logo_url': 'https://example.com/logo.png',
      };
      expect(fotoKomunitas(k), 'https://example.com/logo.png');
    });

    test('fallback ke foto pertama dari relasi pemusik_foto terurut', () {
      final k = {
        'nama_komunitas': 'Komunitas Betawi',
        'pemusik_foto': [
          {'foto_url': 'https://example.com/gallery2.jpg', 'urutan': 2},
          {'foto_url': 'https://example.com/gallery1.jpg', 'urutan': 0},
        ],
      };
      expect(fotoKomunitas(k), 'https://example.com/gallery1.jpg');
    });

    test('kembalikan string kosong bila tidak ada foto valid', () {
      final k = {
        'nama_komunitas': 'Komunitas Betawi',
        'foto_url': 'invalid-path/image.jpg',
        'media_sosial': {},
      };
      expect(fotoKomunitas(k), '');
    });
  });

  group('fotoPemusik & fotoProfilPemusik', () {
    test('fotoPemusik prioritaskan foto_url utama di atas foto_profil_url', () {
      final p = {
        'foto_url': 'https://example.com/utama.jpg',
        'foto_profil_url': 'https://example.com/profil.jpg',
        'pemusik_foto': [
          {'foto_url': 'https://example.com/galeri1.jpg', 'urutan': 0},
        ],
      };
      expect(fotoPemusik(p), 'https://example.com/utama.jpg');
    });

    test('fotoPemusik fallback ke galeri terurut lalu foto_profil_url', () {
      final denganGaleri = {
        'foto_url': '',
        'foto_profil_url': 'https://example.com/profil.jpg',
        'pemusik_foto': [
          {'foto_url': 'https://example.com/galeri2.jpg', 'urutan': 2},
          {'foto_url': 'https://example.com/galeri1.jpg', 'urutan': 0},
        ],
      };
      expect(fotoPemusik(denganGaleri), 'https://example.com/galeri1.jpg');

      final hanyaProfil = {
        'foto_url': '',
        'foto_profil_url': 'https://example.com/profil.jpg',
        'pemusik_foto': [],
      };
      expect(fotoPemusik(hanyaProfil), 'https://example.com/profil.jpg');
    });

    test('fotoProfilPemusik prioritaskan foto_profil_url lalu fallback ke foto_url', () {
      final lengkap = {
        'foto_url': 'https://example.com/utama.jpg',
        'foto_profil_url': 'https://example.com/profil.jpg',
      };
      expect(fotoProfilPemusik(lengkap), 'https://example.com/profil.jpg');

      final tanpaProfil = {
        'foto_url': 'https://example.com/utama.jpg',
        'foto_profil_url': '',
      };
      expect(fotoProfilPemusik(tanpaProfil), 'https://example.com/utama.jpg');

      expect(fotoProfilPemusik({'foto_url': 'invalid'}), '');
    });
  });
}
