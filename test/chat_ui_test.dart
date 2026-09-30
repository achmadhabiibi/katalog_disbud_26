import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/chat/chat_ui.dart';

void main() {
  group('pratinjauChat', () {
    test('percakapan baru tanpa pesan tidak punya pratinjau', () {
      expect(pratinjauChat({'pesan_terakhir': null}, 'pelanggan'), isNull);
      expect(pratinjauChat({'pesan_terakhir': '  '}, 'pelanggan'), isNull);
      expect(pratinjauChat({}, 'pelanggan'), isNull);
    });

    test('pesan dari diri sendiri diberi awalan "Kamu:"', () {
      final c = {'pesan_terakhir': 'Halo', 'pengirim_terakhir': 'pelanggan'};
      expect(pratinjauChat(c, 'pelanggan'), 'Kamu: Halo');
      expect(pratinjauChat(c, 'sanggar'), 'Halo');
    });

    test('baris baru diratakan menjadi satu baris', () {
      final c = {
        'pesan_terakhir': 'Jadwal latihan?\n\n  Hari Sabtu',
        'pengirim_terakhir': 'sanggar',
      };
      expect(pratinjauChat(c, 'pelanggan'), 'Jadwal latihan? Hari Sabtu');
    });
  });
}
