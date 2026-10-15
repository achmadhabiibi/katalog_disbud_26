import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../l10n/localized_text.dart';
import '../models/media_ulasan.dart';
import 'gambar_jaringan.dart';

// ============================================================
// PENAMPIL MEDIA ULASAN (FOTO & VIDEO)
// ============================================================
//
// Dipakai bersama oleh Riwayat Pesanan (ulasan milik pelanggan) dan
// halaman publik sanggar/pemusik (ulasan semua pelanggan):
//   * [lihatFotoLayarPenuh]  foto layar penuh, bisa diperbesar;
//   * [putarVideo]           pemutar video layar penuh;
//   * [bukaMediaUlasan]      foto -> diperbesar, video -> diputar;
//   * [MediaUlasanJaringan]  gambar mini dari URL publik Storage.
// ============================================================

const _gelap = Color(0xFF1F1A16);
const _oranye = Color(0xFFE87519);

/// Foto URL untuk [lihatFotoLayarPenuh]: cache disk (tidak diunduh ulang)
/// dan di-decode 2x lebar layar — tetap tajam saat diperbesar, tanpa
/// men-decode foto kamera resolusi penuh (mis. bukti transfer 4000 px).
ImageProvider fotoLayarPenuh(BuildContext context, String url) {
  final lebar =
      (MediaQuery.sizeOf(context).width *
              MediaQuery.devicePixelRatioOf(context) *
              2)
          .ceil();
  return ResizeImage(CachedNetworkImageProvider(url), width: lebar);
}

Future<void> lihatFotoLayarPenuh(BuildContext context, ImageProvider image) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (dialogContext) => Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: Image(
                  image: image,
                  fit: BoxFit.contain,
                  // Foto resolusi tinggi butuh waktu: tampilkan indikator,
                  // bukan layar gelap kosong.
                  loadingBuilder: (_, child, progres) => progres == null
                      ? child
                      : CircularProgressIndicator(
                          color: Colors.white,
                          value: progres.expectedTotalBytes == null
                              ? null
                              : progres.cumulativeBytesLoaded /
                                    progres.expectedTotalBytes!,
                        ),
                  errorBuilder: (_, _, _) => Text(
                    tr(
                      'Foto tidak dapat ditampilkan',
                      'Photo cannot be displayed',
                    ),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: IconButton.filled(
                tooltip: tr('Tutup', 'Close'),
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white24,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

String durasiVideoTeks(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

Future<void> putarVideo(
  BuildContext context,
  VideoPlayerController Function() buatController,
) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black,
    builder: (_) => PemutarVideo(buatController: buatController),
  );
}

/// Ketuk media ulasan tersimpan: foto diperbesar, video diputar.
void bukaMediaUlasan(BuildContext context, MediaUlasan media) {
  if (media.isVideo) {
    putarVideo(
      context,
      () => VideoPlayerController.networkUrl(Uri.parse(media.url)),
    );
  } else {
    lihatFotoLayarPenuh(context, fotoLayarPenuh(context, media.url));
  }
}

Widget mediaUlasanJaringan(MediaUlasan media, {required Widget onError}) {
  if (media.isVideo) return const GambarMiniVideo();
  return GambarJaringan(media.url, saatGagal: onError);
}

// ============================================================
// GAMBAR MINI & PEMUTAR VIDEO
// ============================================================

/// Gambar mini video: frame pertama bila [controller] sudah siap
/// (video lokal), atau latar gelap untuk video tersimpan. Ikon putar
/// membedakannya dari foto.
class GambarMiniVideo extends StatelessWidget {
  const GambarMiniVideo({super.key, this.controller});

  final VideoPlayerController? controller;

  @override
  Widget build(BuildContext context) {
    final value = controller?.value;
    final siap = value != null && value.isInitialized && value.size.width > 0;

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _gelap),
        if (siap)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: value.size.width,
              height: value.size.height,
              child: VideoPlayer(controller!),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black54],
            ),
          ),
        ),
        Center(
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white70, width: 1),
            ),
            child: const Icon(
              Icons.play_arrow_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
        Positioned(
          left: 6,
          bottom: 4,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_rounded, size: 12, color: Colors.white),
              if (siap) ...[
                const SizedBox(width: 3),
                Text(
                  durasiVideoTeks(value.duration),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Pratinjau video layar penuh: ketuk untuk putar/jeda, geser bilah
/// untuk mencari posisi.
class PemutarVideo extends StatefulWidget {
  const PemutarVideo({super.key, required this.buatController});

  final VideoPlayerController Function() buatController;

  @override
  State<PemutarVideo> createState() => _PemutarVideoState();
}

class _PemutarVideoState extends State<PemutarVideo> {
  late final VideoPlayerController _c = widget.buatController();
  bool _gagal = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_ubah);
    _mulai();
  }

  Future<void> _mulai() async {
    try {
      await _c.initialize();
      if (!mounted) return;
      await _c.play();
    } catch (_) {
      if (mounted) setState(() => _gagal = true);
    }
  }

  void _ubah() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_ubah);
    _c.dispose();
    super.dispose();
  }

  void _putarJeda() {
    final v = _c.value;
    if (!v.isInitialized) return;
    if (v.isPlaying) {
      _c.pause();
    } else {
      if (v.position >= v.duration) _c.seekTo(Duration.zero);
      _c.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;

    final Widget isi;
    if (_gagal || v.hasError) {
      isi = Text(
        tr('Video tidak dapat diputar', 'Video cannot be played'),
        style: const TextStyle(color: Colors.white),
      );
    } else if (!v.isInitialized) {
      isi = const CircularProgressIndicator(color: Colors.white);
    } else {
      isi = GestureDetector(
        onTap: _putarJeda,
        child: AspectRatio(
          aspectRatio: v.aspectRatio,
          child: Stack(
            alignment: Alignment.center,
            children: [
              VideoPlayer(_c),
              AnimatedOpacity(
                opacity: v.isPlaying ? 0 : 1,
                duration: const Duration(milliseconds: 180),
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.only(top: 64, bottom: 84),
              child: Center(child: isi),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: IconButton.filled(
                tooltip: tr('Tutup', 'Close'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white24,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ),
          if (v.isInitialized && !_gagal)
            Positioned(
              left: 8,
              right: 16,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: v.isPlaying
                            ? tr('Jeda', 'Pause')
                            : tr('Putar', 'Play'),
                        onPressed: _putarJeda,
                        color: Colors.white,
                        icon: Icon(
                          v.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                      Expanded(
                        child: VideoProgressIndicator(
                          _c,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          colors: const VideoProgressColors(
                            playedColor: _oranye,
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${durasiVideoTeks(v.position)} / ${durasiVideoTeks(v.duration)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
