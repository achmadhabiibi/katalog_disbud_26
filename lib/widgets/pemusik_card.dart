import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../utils/localized_data.dart';
import 'gambar_jaringan.dart';

class PemusikCard extends StatelessWidget {
  final Map<String, dynamic> pemusik;
  final VoidCallback? onTap;
  final bool showFavorite;

  const PemusikCard({
    super.key,
    required this.pemusik,
    this.onTap,
    this.showFavorite = false,
  });

  @override
  Widget build(BuildContext context) {
    final fotoUrl = pemusik['foto_url'];

    // Kolom asli di Supabase adalah nama_musisi, bukan nama_pemusik.
    final l10n = AppLocalizations.of(context);
    final nama = localizedDataValue(
      context,
      pemusik,
      idKeys: const ['nama_musisi', 'nama_panggung'],
      enKeys: const ['nama_musisi_en', 'nama_panggung_en', 'english_name'],
      fallback: l10n.translate('defaultMusicianName'),
    );

    // Tidak ada kolom 'tagline'. Kita pakai nama_panggung sebagai subjudul,
    // atau kalau kosong, ambil genre_musik pertama sebagai gantinya.
    final namaPanggung = localizedDataValue(
      context,
      pemusik,
      idKeys: const ['nama_panggung'],
      enKeys: const ['nama_panggung_en'],
      fallback: '',
    ).trim();
    final genre = localizedDataList(
      context,
      pemusik,
      idKeys: const ['genre_musik'],
      enKeys: const ['genre_musik_en'],
    );
    final subtitle = namaPanggung.isNotEmpty
        ? namaPanggung
        : (genre.isNotEmpty ? genre.first : '');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Card(
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Tinggi gambar dikecilkan supaya konten teks di bawahnya
            // tidak overflow saat card ditempatkan dalam ruang terbatas
            // (mis. SizedBox height: 200 di HomeScreen).
            AspectRatio(
              aspectRatio: 1.35,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  fotoUrl != null && fotoUrl.toString().trim().isNotEmpty
                      // Cache disk + decode seukuran kartu (bukan
                      // resolusi asli kamera).
                      ? GambarJaringan(
                          fotoUrl.toString(),
                          saatGagal: _placeholder(),
                        )
                      : _placeholder(),
                  if (showFavorite)
                    const Positioned(
                      top: 6,
                      right: 6,
                      child: _FavoriteButton(),
                    ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nama.isEmpty ? '-' : nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.black54,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(width: 6),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      pemusik['jenis_pemusik'] == 'komunitas'
                          ? l10n.translate('community')
                          : l10n.translate('solo'),
                      style: const TextStyle(
                        color: Colors.orange,
                        fontWeight: FontWeight.bold,
                        fontSize: 9.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(color: const Color(0xFFF2E8DA));
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: .9),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: 'Tambah ke favorit',
        onPressed: () {},
        icon: const Icon(Icons.favorite_border_rounded, color: Colors.black54),
        iconSize: 20,
        padding: const EdgeInsets.all(7),
        constraints: const BoxConstraints(),
      ),
    );
  }
}
