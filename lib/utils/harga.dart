import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import 'localized_data.dart';

// ============================================================
// HARGA (format Rupiah + teks harga tampilan)
// ============================================================
//
// Satu formatter Rupiah untuk kartu & halaman detail katalog, dan
// aturan teks harga yang tampil:
//   1. harga paket/produk asli (angka, dipakai pemesanan);
//   2. bila belum ada: harga_label yang diisi admin;
//   3. bila kosong juga: [HargaBawaan.label].
//
// Teks (2) dan (3) HANYA tampilan. Pemesanan tetap memakai harga asli;
// harga 0 di keranjang & checkout tampil "Harga menunggu konfirmasi".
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

  /// Teks harga bawaan; juga isi awal kolom harga di form admin, jadi
  /// tetap Bahasa Indonesia (tersimpan di Supabase). Untuk tampilan
  /// pakai `HargaBawaan.label.terjemahan`.
  static const String label = 'Rp 1.000.000 - Rp 20.000.000 / paket';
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

/// Teks harga untuk kartu/detail. [min]/[max] = harga asli (boleh null);
/// [label] = harga_label pertama yang terisi (tarian, lalu sanggar, ...).
/// [satuan] bawaan "paket" / "package" mengikuti bahasa aktif; label
/// admin ikut diterjemahkan lewat [terjemahkanTeksDinamis].
String teksHarga({
  double? min,
  double? max,
  List<Object?> label = const [],
  String? satuan,
}) {
  final bawah = min ?? max;
  final atas = max ?? min;
  if (bawah != null && atas != null) {
    final rentang = bawah == atas
        ? IndonesianCurrencyFormatter.format(bawah)
        : '${IndonesianCurrencyFormatter.format(bawah)} - '
              '${IndonesianCurrencyFormatter.format(atas)}';
    return '$rentang / ${satuan ?? tr('paket', 'package')}';
  }
  for (final teks in label) {
    final isi = teks?.toString().trim() ?? '';
    if (isi.isNotEmpty) return isi.terjemahan;
  }
  return HargaBawaan.label.terjemahan;
}
