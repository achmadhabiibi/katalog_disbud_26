import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/models/komunitas.dart';

void main() {
  test('reads the complete community profile fields', () {
    final komunitas = Komunitas.fromMap({
      'id': 'community-1',
      'nama_komunitas': 'Komunitas Betawi',
      'jenis_musik': ['Tanjidor', 'Gambang Kromong'],
      'alat_musik': ['Gambang', 'Kromong'],
      'layanan': ['Pertunjukan'],
      'pengalaman_berkesenian': ['Festival 2025'],
      'prestasi_penghargaan': 'Juara 1',
      'tahun_berdiri': '1980',
      'jumlah_anggota': 24,
      'ketua_komunitas': 'Ketua Komunitas',
      'nama_kontak_pic': 'Kontak Komunitas',
      'nomor_kontak_pic': '08123456789',
      'media_sosial': {
        'instagram': 'komunitas',
        'tiktok': 'https://tiktok.com/@komunitas',
      },
      'is_verified': true,
      'is_published': true,
    });

    expect(komunitas.namaKomunitas, 'Komunitas Betawi');
    expect(komunitas.kategori, ['Tanjidor', 'Gambang Kromong']);
    expect(komunitas.alatMusik, ['Gambang', 'Kromong']);
    expect(komunitas.layanan, ['Pertunjukan']);
    expect(komunitas.pengalamanBerkesenian, ['Festival 2025']);
    expect(komunitas.prestasiPenghargaan, 'Juara 1');
    expect(komunitas.tahunBerdiri, 1980);
    expect(komunitas.jumlahAnggota, 24);
    expect(komunitas.namaKontakPic, 'Kontak Komunitas');
    expect(komunitas.mediaSosial['tiktok'], 'https://tiktok.com/@komunitas');
    expect(komunitas.isVerified, isTrue);
    expect(komunitas.isPublished, isTrue);
  });

  test('serializes the profile and publish flag for saving', () {
    final baris = const Komunitas(
      namaKomunitas: 'Komunitas Betawi',
      namaKontakPic: 'Kontak',
      kategori: ['Tanjidor'],
      alatMusik: ['Gambang'],
      layanan: ['Pertunjukan'],
      pengalamanBerkesenian: ['Festival'],
      prestasiPenghargaan: 'Juara 1',
      mediaSosial: {'facebook': 'https://facebook.com/komunitas'},
      isVerified: true,
      isPublished: true,
    ).toMap();

    expect(baris['jenis_musik'], ['Tanjidor']);
    expect(baris['alat_musik'], ['Gambang']);
    expect(baris['layanan'], ['Pertunjukan']);
    expect(baris['pengalaman_berkesenian'], ['Festival']);
    expect(baris['prestasi_penghargaan'], 'Juara 1');
    expect(baris['nama_kontak_pic'], 'Kontak');
    expect(baris['media_sosial']['facebook'], 'https://facebook.com/komunitas');
    expect(baris['is_verified'], isTrue);
    expect(baris['is_published'], isTrue);
  });
}
