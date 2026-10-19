import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import 'gambar_jaringan.dart';

// ============================================================
// PRATINJAU GAMBAR LAYAR PENUH (logo / foto profil)
// ============================================================
//
// Dialog transparan berlatar gelap untuk melihat logo sanggar atau
// foto profil pemusik: cubit untuk memperbesar, geser untuk menggeser,
// tombol tutup (atau tombol kembali) untuk keluar. Foto diambil dari cache
// disk dan di-decode 2x lebar layar supaya tetap tajam saat diperbesar.
// ============================================================

Future<void> showImagePreview(
  BuildContext context,
  String imageUrl, {
  String? title,
}) {
  final url = imageUrl.trim();
  if (url.isEmpty) return Future.value();

  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (dialogContext) => Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: GambarJaringan(
                  url,
                  fit: BoxFit.contain,
                  latar: Colors.transparent,
                  skalaDecode: 2,
                  saatGagal: const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 55,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filled(
                      tooltip: tr('Tutup', 'Close'),
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white24,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
