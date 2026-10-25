import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../utils/localized_data.dart';
import '../../widgets/gambar_jaringan.dart';
import '../../widgets/harga_teks.dart';
import '../../widgets/in_app_youtube_player.dart';
import '../../widgets/take_down.dart';
import 'gaya_sanggar.dart';
import 'kartu_etalase.dart';

// ============================================================
// 5. KATALOG TARIAN UNGGULAN (Tokopedia Product Cards)
// ============================================================

/// Etalase karya tari sanggar. Status "Lihat Semua" disimpan di sini,
/// jadi membuka/menutup daftar hanya membangun ulang bagian ini.
class SanggarKatalogTarian extends StatefulWidget {
  const SanggarKatalogTarian({
    super.key,
    required this.karya,
    required this.isAdmin,
    required this.teksHarga,
    required this.onLihatDetail,
    required this.onPesan,
    required this.onTakeDown,
  });

  final List<Map<String, dynamic>> karya;
  final bool isAdmin;

  /// Teks harga satu tarian (lihat aturan harga di layar induk).
  final String Function(Map<String, dynamic> tarian) teksHarga;

  final ValueChanged<Map<String, dynamic>> onLihatDetail;
  final ValueChanged<Map<String, dynamic>> onPesan;

  /// Admin Pusat: take down satu karya beserta fotonya.
  final ValueChanged<Map<String, dynamic>> onTakeDown;

  @override
  State<SanggarKatalogTarian> createState() => _SanggarKatalogTarianState();
}

class _SanggarKatalogTarianState extends State<SanggarKatalogTarian> {
  bool _tampilSemua = false;

  @override
  Widget build(BuildContext context) {
    final karya = widget.karya;

    if (karya.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PaletSanggar.border),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.music_note_outlined,
                color: PaletSanggar.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr(
                    'Belum ada tarian unggulan yang ditambahkan.',
                    'No featured dances have been added yet.',
                  ),
                  style: const TextStyle(
                    color: PaletSanggar.textMuted,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tampil = _tampilSemua
        ? karya
        : karya.take(jumlahPratinjauDaftar).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Judul mengisi sisa lebar (seperti header Kursus): dengan huruf
          // besar di layar sempit, judul turun baris alih-alih overflow.
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Karya & Tarian Unggulan', 'Featured Works & Dances'),
                      style: gayaJudulBagian,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(
                        '${karya.length} karya tari siap dipesan',
                        '${karya.length} dance works ready to book',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: PaletSanggar.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (karya.length > jumlahPratinjauDaftar) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => setState(() => _tampilSemua = !_tampilSemua),
                  child: Text(
                    _tampilSemua
                        ? tr('Sembunyikan', 'Hide')
                        : tr(
                            'Lihat Semua (${karya.length})',
                            'See All (${karya.length})',
                          ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PaletSanggar.primaryDark,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // Ponsel: carousel ±1,3 kartu; tablet/web: grid 2-3 kolom.
          DaftarKartuResponsif(
            jumlah: tampil.length,
            kartu: (index, lebarKartu, tinggiGambar) {
              final item = tampil[index];
              return _KartuTarian(
                item: item,
                lebar: lebarKartu,
                tinggiGambar: tinggiGambar,
                teksHarga: widget.teksHarga(item),
                isAdmin: widget.isAdmin,
                onLihatDetail: () => widget.onLihatDetail(item),
                onPesan: () => widget.onPesan(item),
                onTakeDown: () => widget.onTakeDown(item),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KartuTarian extends StatelessWidget {
  const _KartuTarian({
    required this.item,
    required this.lebar,
    required this.tinggiGambar,
    required this.teksHarga,
    required this.isAdmin,
    required this.onLihatDetail,
    required this.onPesan,
    required this.onTakeDown,
  });

  final Map<String, dynamic> item;
  final double lebar;
  final double tinggiGambar;
  final String teksHarga;
  final bool isAdmin;
  final VoidCallback onLihatDetail;
  final VoidCallback onPesan;
  final VoidCallback onTakeDown;

  @override
  Widget build(BuildContext context) {
    final nama = localizedDataValue(
      context,
      item,
      idKeys: const ['nama_karya', 'nama_tari', 'nama'],
      enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
      fallback: tr('Tari Tradisional', 'Traditional Dance'),
    );

    final deskripsi = localizedDataValue(
      context,
      item,
      idKeys: const ['deskripsi'],
      enKeys: const ['deskripsi_en', 'description_en'],
      fallback: '',
    );

    final fotoUrl = item['foto_url']?.toString();
    final youtubeUrl = item['youtube_url']?.toString().trim() ?? '';

    return BingkaiKartuEtalase(
      onTap: onLihatDetail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product Image (+ tombol putar bila ada video)
          SizedBox(
            height: tinggiGambar,
            width: double.infinity,
            child: GestureDetector(
              onTap: youtubeUrl.isEmpty
                  ? null
                  : () => bukaVideoYoutube(context, youtubeUrl, title: nama),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: const Color(0xFFF3F4F6),
                    child: fotoUrl != null && fotoUrl.trim().isNotEmpty
                        ? GambarJaringan(
                            fotoUrl,
                            saatGagal: const KaryaPlaceholder(),
                            lebarTampil: lebar,
                            tinggiTampil: tinggiGambar,
                          )
                        : youtubeUrl.isNotEmpty
                        ? null
                        : const KaryaPlaceholder(),
                  ),
                  if (youtubeUrl.isNotEmpty)
                    const Center(child: TombolPutarVideo()),
                  if (isAdmin)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: TombolTakeDown(onPressed: onTakeDown),
                    ),
                ],
              ),
            ),
          ),

          // Product Details
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Dance Title
                  Text(
                    nama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PaletSanggar.textDark,
                      height: 1.25,
                    ),
                  ),

                  // Deskripsi mengisi sisa tinggi kartu (maks 3
                  // baris); harga & tombol tetap di dasar.
                  const SizedBox(height: 3),
                  Expanded(
                    child: TeksPengisi(
                      deskripsi.trim(),
                      gaya: gayaDeskripsiKartu,
                    ),
                  ),

                  // Price
                  HargaTeks(teksHarga, ukuran: 13),
                  const SizedBox(height: 6),

                  // Order Buttons (Tokopedia "Detail" & "Pesan")
                  BarisTombolKartu(
                    onDetail: onLihatDetail,
                    labelAksi: tr('Pesan', 'Order'),
                    onAksi: onPesan,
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
