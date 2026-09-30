import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/models/catatan_pesanan.dart';

void main() {
  test('catatan kosong', () {
    final c = CatatanPesanan.urai(null);
    expect(c.catatan, isNull);
    expect(c.metodePembayaran, isNull);
    expect(c.jamTarian, isEmpty);
  });

  test('alamat profil tidak pernah tampil sebagai catatan', () {
    final c = CatatanPesanan.urai(
      'Alamat profil: Jl. Kenanga No. 5, Jakarta\n'
      'Metode pembayaran: Bayar di Tempat',
    );
    expect(c.catatan, isNull);
    expect(c.metodePembayaran, 'Bayar di Tempat');
  });

  test('catatan pelanggan dipertahankan, baris sistem dipisah', () {
    final c = CatatanPesanan.urai(
      'Jam Tarian 1: 19:00\nJam Tarian 2: 20:30\n\n'
      'Mohon datang 1 jam sebelum acara.\n'
      'Alamat profil: Jl. Melati 2\n'
      'Metode pembayaran: Transfer Bank',
    );
    expect(c.catatan, 'Mohon datang 1 jam sebelum acara.');
    expect(c.metodePembayaran, 'Transfer Bank');
    expect(c.jamTarian, ['Tarian 1 · 19:00', 'Tarian 2 · 20:30']);
  });

  test('tujuan acara dipisah dari catatan pelanggan', () {
    final c = CatatanPesanan.urai(
      'Mohon kostum warna emas.\n'
      'Metode pembayaran: Bayar di Tempat\n'
      'Tujuan acara: Pernikahan',
    );
    expect(c.catatan, 'Mohon kostum warna emas.');
    expect(c.metodePembayaran, 'Bayar di Tempat');
    expect(c.tujuanAcara, 'Pernikahan');
  });

  test('pesanan lama tanpa tujuan acara', () {
    final c = CatatanPesanan.urai('Metode pembayaran: Transfer Bank');
    expect(c.tujuanAcara, isNull);
  });

  test('catatan multi-baris tetap utuh', () {
    final c = CatatanPesanan.urai('Baris satu\nBaris dua');
    expect(c.catatan, 'Baris satu\nBaris dua');
  });
}
