import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../models/kursus_sanggar.dart';
import '../../utils/harga.dart';
import '../../widgets/gambar_jaringan.dart';
import 'gaya_sanggar.dart';
import 'kartu_etalase.dart';

// ============================================================
// 6. KURSUS & LATIHAN TARI (Grid Etalase Paket Kursus)
// ============================================================

/// Daftar kursus dari paket_kursus (yang aktif). Tanpa kelas, bagian ini
/// menampilkan paket umum + tanya lewat WhatsApp.
class SanggarKursusSection extends StatelessWidget {
  const SanggarKursusSection({
    super.key,
    required this.paketKursus,
    required this.onLihatDetail,
    required this.onDaftar,
  });

  final List<Map<String, dynamic>> paketKursus;
  final ValueChanged<Map<String, dynamic>> onLihatDetail;
  final void Function(String namaPaket, Object pertemuan) onDaftar;

  /// Paket umum yang ditampilkan saat sanggar belum mengisi paket_kursus,
  /// memakai kartu yang sama dengan paket sungguhan. Harga & jadwalnya
  /// belum terdaftar, jadi ditanyakan langsung ke sanggar lewat WhatsApp.
  static List<Map<String, dynamic>> get _paketKursusUmum => [
    for (final durasi in const [1, 2, 3])
      {
        '_umum': true,
        'durasi_bulan': durasi,
        'nama_paket': tr(
          'Paket Latihan $durasi Bulan',
          '$durasi-Month Practice Package',
        ),
        'deskripsi': tr(
          'Gerak dasar & tarian tradisional Betawi untuk anak dan dewasa.',
          'Basic movements & traditional Betawi dances for children and adults.',
        ),
      },
  ];

  @override
  Widget build(BuildContext context) {
    final terdaftar = paketKursus.isNotEmpty;
    final daftarPaket = terdaftar ? paketKursus : _paketKursusUmum;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Kursus & Latihan Tari', 'Dance Courses & Training'),
                      style: gayaJudulBagian,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      terdaftar
                          ? tr(
                              'Paket belajar tari rutin bersama pelatih profesional',
                              'Regular dance learning packages with professional instructors',
                            )
                          : tr(
                              'Tanyakan jadwal & biaya paket berikut langsung '
                                  'ke sanggar.',
                              'Ask the studio directly about the schedule & fees for these packages.',
                            ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: PaletSanggar.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: PaletSanggar.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tr('Kelas Rutin', 'Regular Class'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PaletSanggar.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tata letak sama dengan Karya & Tarian Unggulan.
          DaftarKartuResponsif(
            jumlah: daftarPaket.length,
            // Ruang untuk baris jadwal, agar foto semua kartu sama tinggi.
            barisTambahan: 1,
            kartu: (index, lebar, tinggiGambar) {
              final paket = daftarPaket[index];
              return _KartuKursus(
                paket: paket,
                lebar: lebar,
                tinggiGambar: tinggiGambar,
                onLihatDetail: () => onLihatDetail(paket),
                onDaftar: onDaftar,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KartuKursus extends StatelessWidget {
  const _KartuKursus({
    required this.paket,
    required this.lebar,
    required this.tinggiGambar,
    required this.onLihatDetail,
    required this.onDaftar,
  });

  final Map<String, dynamic> paket;
  final double lebar;
  final double tinggiGambar;
  final VoidCallback onLihatDetail;
  final void Function(String namaPaket, Object pertemuan) onDaftar;

  @override
  Widget build(BuildContext context) {
    final p = paket;
    final durasi = p['durasi_bulan'] ?? 1;
    final pertemuan = p['jumlah_pertemuan'] ?? (durasi * 8);
    final harga = (p['harga'] as num?)?.toDouble() ?? 0;
    final namaPaket =
        p['nama_paket']?.toString() ??
        tr('Paket $durasi Bulan', '$durasi-Month Package');
    final deskripsi =
        (p['deskripsi'] ?? p['keterangan'])?.toString().trim() ?? '';
    final jadwal =
        KursusSanggar.fromMap(p).jadwal ??
        tr('Jadwal via sanggar', 'Schedule via studio');
    final fotoUrl = p['foto_url']?.toString();

    return BingkaiKartuEtalase(
      onTap: onLihatDetail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Course Image / Placeholder with duration badge
          SizedBox(
            height: tinggiGambar,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                fotoUrl != null && fotoUrl.trim().isNotEmpty
                    ? GambarJaringan(
                        fotoUrl,
                        saatGagal: const _KursusPlaceholder(),
                        lebarTampil: lebar,
                        tinggiTampil: tinggiGambar,
                      )
                    : const _KursusPlaceholder(),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      tr('$durasi Bulan', '$durasi Months'),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: PaletSanggar.primaryDark,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Course Details
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    namaPaket,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PaletSanggar.textDark,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    jadwal,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: PaletSanggar.primaryDark,
                      height: 1.2,
                    ),
                  ),
                  // Deskripsi mengisi sisa tinggi kartu (maks 3 baris);
                  // harga & tombol tetap di dasar.
                  const SizedBox(height: 3),
                  Expanded(
                    child: TeksPengisi(
                      deskripsi.isNotEmpty
                          ? deskripsi
                          : tr(
                              '$pertemuan Pertemuan • Bimbingan Intensif',
                              '$pertemuan Sessions • Intensive Coaching',
                            ),
                      gaya: gayaDeskripsiKartu,
                    ),
                  ),

                  // Price
                  Text(
                    harga > 0
                        ? IndonesianCurrencyFormatter.format(harga)
                        : tr('Tanya Harga', 'Ask for Price'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: PaletSanggar.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Action Buttons ("Detail" & "Daftar")
                  BarisTombolKartu(
                    onDetail: onLihatDetail,
                    labelAksi: tr('Daftar', 'Register'),
                    onAksi: () => onDaftar(namaPaket, pertemuan),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KursusPlaceholder extends StatelessWidget {
  const _KursusPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            PaletSanggar.primary.withValues(alpha: 0.18),
            PaletSanggar.primary.withValues(alpha: 0.06),
          ],
        ),
      ),
      child: const Center(
        child: Icon(
          Icons.school_outlined,
          color: PaletSanggar.primary,
          size: 36,
        ),
      ),
    );
  }
}
