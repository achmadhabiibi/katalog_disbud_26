// ============================================================
// MODEL: CATATAN PESANAN
// ============================================================
//
// pesanan_item.catatan dulu juga menampung baris buatan sistem:
//   "Alamat profil: ..."      (checkout; duplikat lokasi_acara)
//   "Metode pembayaran: ..."  (checkout)
//   "Tujuan acara: ..."       (pilih paket)
//   "Jam Tarian 1: 19:00"     (pilih paket, bila lebih dari 1 tarian)
//   "Patokan lokasi: ..."     (checkout, dari Daftar Alamat)
//   "Penanggung jawab lokasi: Nama (HP)"  (checkout, dari Daftar Alamat)
// Parser ini memisahkan baris-baris itu dari catatan yang benar-benar
// ditulis pelanggan, sehingga pesanan lama maupun baru tampil benar.
// ============================================================

import '../l10n/localized_text.dart';

class CatatanPesanan {
  const CatatanPesanan({
    this.catatan,
    this.metodePembayaran,
    this.tujuanAcara,
    this.jamTarian = const [],
    this.patokanLokasi,
    this.penanggungJawabLokasi,
  });

  /// Dari alamat tersimpan (Daftar Alamat) yang dipilih di Checkout.
  /// Contoh: 'Masuk dari gerbang utama, panggung di lantai 2 aula.'
  final String? patokanLokasi;

  /// Contoh: 'Budi Santoso (0812 3456 7890)'.
  final String? penanggungJawabLokasi;

  /// Catatan yang ditulis pelanggan, atau null bila kosong.
  final String? catatan;
  final String? metodePembayaran;

  /// Contoh: 'Pernikahan', 'Festival Budaya', atau isian bebas.
  final String? tujuanAcara;

  /// Contoh: ['Tarian 1 · 19:00', 'Tarian 2 · 20:30'].
  final List<String> jamTarian;

  // Nilai baris "Metode pembayaran: ...". Bayar di Tempat & Tanya
  // Pembayaran (chat sanggar) dipilih di Checkout; Transfer Bank
  // ditulis saat pelanggan mengunggah bukti transfer.
  static const bayarDiTempat = 'Bayar di Tempat';
  static const tanyaPembayaran = 'Tanya Pembayaran';
  static const transferBank = 'Transfer Bank';

  /// Label metode untuk layar. Bukti transfer sudah ada berarti dibayar
  /// lewat transfer, apa pun yang dipilih di Checkout (mis. pesanan
  /// lama dari "Tanya Pembayaran" yang lunas lewat chat).
  static String? labelMetode(String? metode, {required bool adaBukti}) {
    if (adaBukti) return tr('Transfer Bank', 'Bank Transfer');
    return switch (metode) {
      bayarDiTempat => tr('Bayar di Tempat', 'Pay on Site'),
      tanyaPembayaran => tr('Tanya Pembayaran (Chat)', 'Ask via Chat'),
      transferBank => tr('Transfer Bank', 'Bank Transfer'),
      _ => metode,
    };
  }

  /// [mentah] dengan baris metode pembayaran diganti [metode] (atau
  /// ditambahkan bila belum ada); baris lain dibiarkan.
  static String gantiMetode(String? mentah, String metode) {
    final sisa = (mentah ?? '')
        .split('\n')
        .where((b) => !b.trim().toLowerCase().startsWith('metode pembayaran:'))
        .join('\n')
        .trim();
    final baris = 'Metode pembayaran: $metode';
    return sisa.isEmpty ? baris : '$sisa\n$baris';
  }

  static final _jamTarian = RegExp(
    r'^jam tarian\s*(\d+)\s*:\s*(.+)$',
    caseSensitive: false,
  );

  factory CatatanPesanan.urai(String? mentah) {
    if (mentah == null || mentah.trim().isEmpty) {
      return const CatatanPesanan();
    }

    final sisa = <String>[];
    final jam = <String>[];
    String? metode;
    String? tujuan;
    String? patokan;
    String? penanggungJawab;

    for (final baris in mentah.split('\n')) {
      final teks = baris.trim();
      final kecil = teks.toLowerCase();

      if (kecil.startsWith('alamat profil:')) continue;
      if (kecil.startsWith('metode pembayaran:')) {
        final nilai = teks.substring(teks.indexOf(':') + 1).trim();
        if (nilai.isNotEmpty) metode = nilai;
        continue;
      }
      if (kecil.startsWith('tujuan acara:')) {
        final nilai = teks.substring(teks.indexOf(':') + 1).trim();
        if (nilai.isNotEmpty) tujuan = nilai;
        continue;
      }
      if (kecil.startsWith('patokan lokasi:')) {
        final nilai = teks.substring(teks.indexOf(':') + 1).trim();
        if (nilai.isNotEmpty) patokan = nilai;
        continue;
      }
      if (kecil.startsWith('penanggung jawab lokasi:')) {
        final nilai = teks.substring(teks.indexOf(':') + 1).trim();
        if (nilai.isNotEmpty) penanggungJawab = nilai;
        continue;
      }
      final cocok = _jamTarian.firstMatch(teks);
      if (cocok != null) {
        jam.add('Tarian ${cocok[1]} · ${cocok[2]!.trim()}');
        continue;
      }
      sisa.add(teks);
    }

    final catatan = sisa
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    return CatatanPesanan(
      catatan: catatan.isEmpty ? null : catatan,
      metodePembayaran: metode,
      tujuanAcara: tujuan,
      jamTarian: jam,
      patokanLokasi: patokan,
      penanggungJawabLokasi: penanggungJawab,
    );
  }
}
