import 'package:intl/intl.dart';

// ============================================================
// HARGA (format Rupiah + harga awal bawaan)
// ============================================================
//
// Satu formatter Rupiah untuk kartu & halaman detail katalog, dan
// harga "Mulai dari" bawaan saat sanggar/pemusik belum punya harga.
//
// Harga bawaan HANYA untuk tampilan katalog. Pemesanan tetap memakai
// harga asli dari paket/produk; harga 0 di keranjang & checkout tampil
// "Harga menunggu konfirmasi", jadi pelanggan tidak pernah ditagih
// harga bawaan ini.
// ============================================================

class IndonesianCurrencyFormatter {
  IndonesianCurrencyFormatter._();

  static final NumberFormat _format = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  /// 1500000 -> "Rp 1.500.000".
  static String format(num nilai) => _format.format(nilai);
}

class HargaBawaan {
  HargaBawaan._();

  /// Paket tari sanggar tanpa paket berharga.
  static const double tarian = 1500000;

  /// Jasa pemusik tanpa produk berharga.
  static const double pemusik = 1200000;
}

/// [nilai] sebagai harga bila > 0; null bila kosong, 0, atau bukan angka.
double? hargaValid(Object? nilai) {
  final harga = switch (nilai) {
    num n => n.toDouble(),
    String s => double.tryParse(s.trim()),
    _ => null,
  };
  return harga != null && harga > 0 ? harga : null;
}

/// "Mulai dari Rp 1.500.000" untuk paket tari tanpa harga.
String labelHargaAwalTarian() =>
    'Mulai dari ${IndonesianCurrencyFormatter.format(HargaBawaan.tarian)}';

/// "Mulai dari Rp 1.200.000" untuk jasa pemusik tanpa harga.
String labelHargaAwalPemusik() =>
    'Mulai dari ${IndonesianCurrencyFormatter.format(HargaBawaan.pemusik)}';
