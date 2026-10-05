import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

// ============================================================
// PEMUTAR VIDEO YOUTUBE DI DALAM APLIKASI
// ============================================================
// Video tarian diputar di bottom sheet gelap, bukan di aplikasi
// YouTube. Controller dibuat saat sheet terbuka dan ditutup
// (close) saat sheet ditutup agar WebView pemutar langsung
// dilepas dari memori.
// ============================================================

/// Membuka video YouTube [link] di bottom sheet pemutar.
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
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (_) => InAppYoutubePlayerWidget(videoId: videoId, title: title),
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
    const SnackBar(content: Text('Video YouTube tidak dapat dibuka.')),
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
  late final YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        strictRelatedVideos: true,
        showVideoAnnotations: false,
      ),
    );
  }

  @override
  void dispose() {
    // close() menghentikan video dan melepas kanal JS & stream pemutar.
    unawaited(_controller.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title?.trim() ?? '';

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 10),
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 6, 10),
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
                    title.isEmpty ? 'Video Tarian' : title,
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
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  tooltip: 'Tutup',
                ),
              ],
            ),
          ),
          YoutubePlayer(controller: _controller, backgroundColor: Colors.black),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}
