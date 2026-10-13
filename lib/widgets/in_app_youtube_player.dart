import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../l10n/localized_text.dart';

// ============================================================
// PEMUTAR VIDEO YOUTUBE DI DALAM APLIKASI
// ============================================================
// Video tarian diputar di layar gelap penuh yang naik dari bawah,
// bukan di aplikasi YouTube.
//
// Kenapa rute OPAQUE, bukan bottom sheet:
//   Video adalah platform view (WebView); setiap frame video baru
//   membuat seluruh adegan digambar ulang. Bottom sheet tidak opaque,
//   jadi halaman detail di balik barrier (foto, gradien, bayangan blur)
//   ikut dirender ulang 30-60x per detik -> jank raster. Rute opaque
//   membuat Flutter berhenti melukis halaman di bawahnya.
//
// Controller dibuat saat layar dibuka dan ditutup (close) saat layar
// ditutup, sehingga video berhenti dan WebView langsung dilepas.
// ============================================================

/// Membuka video YouTube [link] di layar pemutar gelap.
///
/// Bila ID video tidak dapat dibaca dari tautan (misalnya tautan
/// siaran langsung), tautan dibuka di luar aplikasi sebagai cadangan.
Future<void> bukaVideoYoutube(
  BuildContext context,
  String link, {
  String? title,
}) async {
  final text = link.trim();
  final url = text.contains('://')
      ? text.replaceFirst(RegExp(r'^http://'), 'https://')
      : 'https://$text';

  final videoId = YoutubePlayerController.convertUrlToId(url);

  if (videoId != null) {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, _, _) =>
            InAppYoutubePlayerWidget(videoId: videoId, title: title),
        // Naik dari bawah seperti sheet.
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
              .animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                ),
              ),
          child: child,
        ),
      ),
    );
    return;
  }

  final uri = Uri.tryParse(url);
  if (uri != null && await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    return;
  }

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        tr(
          'Video YouTube tidak dapat dibuka.',
          'The YouTube video could not be opened.',
        ),
      ),
    ),
  );
}

class InAppYoutubePlayerWidget extends StatefulWidget {
  final String videoId;
  final String? title;

  const InAppYoutubePlayerWidget({
    super.key,
    required this.videoId,
    this.title,
  });

  @override
  State<InAppYoutubePlayerWidget> createState() =>
      _InAppYoutubePlayerWidgetState();
}

class _InAppYoutubePlayerWidgetState extends State<InAppYoutubePlayerWidget> {
  static const _rasio = 16 / 9;

  late final YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        mute: false,
        // Teks terjemahan tidak dibutuhkan untuk video tari.
        enableCaption: false,
        strictRelatedVideos: true,
        showVideoAnnotations: false,
      ),
    );
  }

  @override
  void dispose() {
    // close() menghentikan video (stopVideo) lalu melepas kanal JS dan
    // stream pemutar; versi paket ini tidak punya dispose().
    unawaited(_controller.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title?.trim() ?? '';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
                child: Row(
                  children: [
                    const Icon(
                      Icons.play_circle_outline,
                      color: Color(0xFFFFB74D),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title.isEmpty
                            ? tr('Video Tarian', 'Dance Video')
                            : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                      ),
                      tooltip: tr('Tutup', 'Close'),
                    ),
                  ],
                ),
              ),
              // Kotak 16:9 terbesar yang MUAT di ruang tersisa (lebar dan
              // tinggi), di tengah layar: tidak ada sisi atas/bawah yang
              // terpotong di layar pendek (lanskap, web, layar terbagi).
              // Pemutar yang lebih besar juga membuat YouTube memilih
              // kualitas lebih tinggi.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, batas) {
                    final lebar = batas.maxWidth < batas.maxHeight * _rasio
                        ? batas.maxWidth
                        : batas.maxHeight * _rasio;
                    return Center(
                      child: RepaintBoundary(
                        child: SizedBox(
                          width: lebar,
                          height: lebar / _rasio,
                          child: YoutubePlayer(
                            controller: _controller,
                            aspectRatio: _rasio,
                            backgroundColor: Colors.black,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
