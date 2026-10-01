import 'dart:typed_data';

// ============================================================
// MEDIA ULASAN (FOTO & VIDEO PENDEK)
// ============================================================
//
// Disimpan di ulasan_pesanan.media sebagai daftar {url, tipe} dengan
// tipe 'foto' atau 'video'. Ulasan lama hanya punya foto_urls /
// foto_url; [MediaUlasan.dariUlasan] membaca ketiganya.
// ============================================================

enum JenisMediaUlasan { foto, video }

/// Media ulasan yang sudah tersimpan (URL publik).
class MediaUlasan {
  const MediaUlasan({required this.url, required this.jenis});

  final String url;
  final JenisMediaUlasan jenis;

  bool get isVideo => jenis == JenisMediaUlasan.video;

  Map<String, dynamic> toJson() => {'url': url, 'tipe': jenis.name};

  static List<MediaUlasan> dariUlasan(Map<String, dynamic> ulasan) {
    final media = ulasan['media'];
    if (media is List) {
      final hasil = <MediaUlasan>[
        for (final m in media)
          if (m is Map && (m['url']?.toString().trim() ?? '').isNotEmpty)
            MediaUlasan(
              url: m['url'].toString().trim(),
              jenis: m['tipe'] == 'video'
                  ? JenisMediaUlasan.video
                  : JenisMediaUlasan.foto,
            ),
      ];
      if (hasil.isNotEmpty) return hasil;
    }

    final daftar = ulasan['foto_urls'];
    final urls = [
      if (daftar is List)
        for (final u in daftar) u?.toString().trim() ?? '',
    ].where((u) => u.isNotEmpty).toList();
    if (urls.isEmpty) {
      final satu = ulasan['foto_url']?.toString().trim() ?? '';
      if (satu.isNotEmpty) urls.add(satu);
    }

    return [
      for (final url in urls)
        MediaUlasan(url: url, jenis: JenisMediaUlasan.foto),
    ];
  }
}

/// Media yang baru dipilih pelanggan dan belum diunggah.
class MediaUlasanBaru {
  const MediaUlasanBaru({
    required this.bytes,
    required this.jenis,
    required this.ekstensi,
    required this.contentType,
  });

  final Uint8List bytes;
  final JenisMediaUlasan jenis;
  final String ekstensi;
  final String contentType;

  bool get isVideo => jenis == JenisMediaUlasan.video;

  static const _tipeFoto = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'heic': 'image/heic',
  };

  static const _tipeVideo = {
    'mp4': 'video/mp4',
    'm4v': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    '3gp': 'video/3gpp',
    'mkv': 'video/x-matroska',
  };

  /// Jenis media dari mime type atau ekstensi nama berkas; null bila
  /// formatnya tidak didukung bucket `ulasan-media`.
  static ({JenisMediaUlasan jenis, String ekstensi, String contentType})?
  kenali({required String nama, String? mimeType}) {
    final titik = nama.lastIndexOf('.');
    final ekstensi = titik < 0 ? '' : nama.substring(titik + 1).toLowerCase();
    final mime = mimeType?.toLowerCase() ?? '';

    if (_tipeVideo.containsKey(ekstensi) || mime.startsWith('video/')) {
      final contentType = _tipeVideo.values.contains(mime)
          ? mime
          : _tipeVideo[ekstensi];
      if (contentType == null) return null;
      final ext = _tipeVideo.containsKey(ekstensi)
          ? ekstensi
          : _tipeVideo.entries.firstWhere((e) => e.value == mime).key;
      return (
        jenis: JenisMediaUlasan.video,
        ekstensi: ext,
        contentType: contentType,
      );
    }

    final contentType = _tipeFoto.values.contains(mime)
        ? mime
        : _tipeFoto[ekstensi] ?? (mime.isEmpty ? 'image/jpeg' : null);
    if (contentType == null) return null;
    final ext = _tipeFoto.containsKey(ekstensi)
        ? ekstensi
        : _tipeFoto.entries.firstWhere((e) => e.value == contentType).key;
    return (jenis: JenisMediaUlasan.foto, ekstensi: ext, contentType: contentType);
  }
}
