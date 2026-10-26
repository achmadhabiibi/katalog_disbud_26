import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:katalog_disbud/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Query string yang benar-benar dikirim ke PostgREST.
Future<Map<String, List<String>>> _kirim(
  PostgrestFilterBuilder<dynamic> Function(PostgrestClient db) buat,
) async {
  late Uri url;
  final db = PostgrestClient(
    'http://contoh.test/rest/v1',
    httpClient: MockClient((req) async {
      url = req.url;
      return http.Response(
        '[]',
        200,
        request: req,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
  await buat(db);
  return url.queryParametersAll;
}

void main() {
  test('katalog publik: nama terisi DAN (foto ATAU deskripsi)', () async {
    final p = await _kirim(
      (db) => SupabaseService.hanyaPemusikPublik(db.from('pemusik').select()),
    );
    expect(p['nama_musisi'], [r'not.match.^\s*$']);
    expect(p['or'], [r'(foto_url.match.\S,deskripsi.match.\S)']);
  });

  test('filter tetap berlaku bersama pencarian (or kedua di-AND)', () async {
    final p = await _kirim(
      (db) => SupabaseService.hanyaPemusikPublik(
        db.from('pemusik').select(),
      ).or('nama_musisi.ilike.%a%,nama_panggung.ilike.%a%'),
    );
    expect(p['nama_musisi'], [r'not.match.^\s*$']);
    expect(p['or'], [
      r'(foto_url.match.\S,deskripsi.match.\S)',
      '(nama_musisi.ilike.%a%,nama_panggung.ilike.%a%)',
    ]);
  });
}
