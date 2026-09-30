// ============================================================
// MODEL: CATATAN PESANAN
// ============================================================
//
// pesanan_item.catatan dulu juga menampung baris buatan sistem:
//   "Alamat profil: ..."      (checkout; duplikat lokasi_acara)
//   "Metode pembayaran: ..."  (checkout)
//   "Tujuan acara: ..."       (pilih paket)
//   "Jam Tarian 1: 19:00"     (pilih paket, bila lebih dari 1 tarian)
// Parser ini memisahkan baris-baris itu dari catatan yang benar-benar
// ditulis pelanggan, sehingga pesanan lama maupun baru tampil benar.
// ============================================================

class CatatanPesanan {
  const CatatanPesanan({
    this.catatan,
    this.metodePembayaran,
    this.tujuanAcara,
    this.jamTarian = const [],
  });

  /// Catatan yang ditulis pelanggan, atau null bila kosong.
  final String? catatan;
  final String? metodePembayaran;

  /// Contoh: 'Pernikahan', 'Festival Budaya', atau isian bebas.
  final String? tujuanAcara;

  /// Contoh: ['Tarian 1 · 19:00', 'Tarian 2 · 20:30'].
  final List<String> jamTarian;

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
    );
  }
}
