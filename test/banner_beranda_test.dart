import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/services/banner_service.dart';

const _sanggar = '11111111-1111-1111-1111-111111111111';

Map<String, dynamic> _baris({
  String? gambar = 'https://cdn.contoh.id/banner.jpg',
  String? judul = 'Festival Tari Betawi',
  String? aksi,
  String? target,
}) => {
  'id': 'b1',
  'title': judul,
  'image_url': gambar,
  'action_type': aksi,
  'target_id': target,
};

void main() {
  group('BannerBeranda.dariMap', () {
    test('tanpa gambar: dilewati', () {
      expect(BannerBeranda.dariMap(_baris(gambar: null)), isNull);
      expect(BannerBeranda.dariMap(_baris(gambar: '  ')), isNull);
    });

    test('sanggar_detail membawa id sanggar', () {
      final b = BannerBeranda.dariMap(
        _baris(aksi: 'sanggar_detail', target: _sanggar),
      )!;
      expect(b.aksi, AksiBanner.detailSanggar);
      expect(b.targetId, _sanggar);
      expect(b.title, 'Festival Tari Betawi');
    });

    test('external_url hanya untuk http(s)', () {
      expect(
        BannerBeranda.dariMap(
          _baris(aksi: 'external_url', target: 'https://disbud.jakarta.go.id'),
        )!.aksi,
        AksiBanner.urlLuar,
      );
      for (final berbahaya in [
        'javascript:alert(1)',
        'intent://scan/#Intent;scheme=zxing;end',
        'file:///data/data/rahasia',
        'bukan url',
      ]) {
        expect(
          BannerBeranda.dariMap(
            _baris(aksi: 'external_url', target: berbahaya),
          )!.aksi,
          AksiBanner.tidakAda,
          reason: berbahaya,
        );
      }
    });

    test('aksi tanpa target / tidak dikenal: tidak bisa diketuk', () {
      expect(
        BannerBeranda.dariMap(_baris(aksi: 'sanggar_detail'))!.aksi,
        AksiBanner.tidakAda,
      );
      expect(
        BannerBeranda.dariMap(_baris(aksi: 'promo', target: 'x'))!.aksi,
        AksiBanner.tidakAda,
      );
      expect(BannerBeranda.dariMap(_baris())!.aksi, AksiBanner.tidakAda);
    });

    test('judul kosong menjadi null (overlay teks disembunyikan)', () {
      expect(BannerBeranda.dariMap(_baris(judul: ' '))!.title, isNull);
    });
  });
}
