import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../l10n/localized_text.dart';

// ============================================================
// KARTU KONTAK & MEDIA SOSIAL
// ============================================================
//
// Dipakai halaman detail sanggar & pemusik. Setiap baris bisa
// diketuk (ripple) dan diakhiri chevron. Baris hanya dibuat bila
// datanya ada -- lihat [TautanSosial] untuk membentuk tautan dari
// nilai database yang bisa berupa username, @handle, atau URL penuh.
// ============================================================

class ItemKontak {
  const ItemKontak({
    required this.ikon,
    required this.judul,
    required this.subjudul,
    required this.onTap,
    this.sorot = false,
  });

  final IconData ikon;
  final String judul;
  final String subjudul;
  final VoidCallback onTap;

  /// Subjudul berwarna utama (aksi seperti chat/peta), bukan pratinjau.
  final bool sorot;
}

class KartuKontak extends StatelessWidget {
  const KartuKontak({
    super.key,
    required this.items,
    required this.warnaUtama,
    this.warnaTeks = const Color(0xFF212121),
    this.warnaMuted = const Color(0xFF6D7588),
    this.warnaGaris = const Color(0xFFE5E7EB),
  });

  final List<ItemKontak> items;
  final Color warnaUtama;
  final Color warnaTeks;
  final Color warnaMuted;
  final Color warnaGaris;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: warnaGaris, width: 0.8),
      ),
      child: Column(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0)
              Divider(height: 1, thickness: 0.8, indent: 46, color: warnaGaris),
            _baris(item),
          ],
        ],
      ),
    );
  }

  Widget _baris(ItemKontak item) {
    return InkWell(
      onTap: item.onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(
          children: [
            Icon(item.ikon, size: 20, color: warnaUtama),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.judul,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: warnaTeks,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    item.subjudul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: item.sorot ? warnaUtama : warnaMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: warnaMuted),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// TAUTAN MEDIA SOSIAL
// ============================================================

/// Tautan siap buka + teks pratinjaunya (mis. "@sanggar_ayodya").
typedef Tautan = ({Uri uri, String pratinjau});

class TautanSosial {
  TautanSosial._();

  static Tautan? instagram(String? nilai) => _profil(
    nilai,
    domain: 'instagram.com',
    dasar: 'https://instagram.com/',
    cari: 'https://www.instagram.com/explore/search/keyword/?q=',
  );

  static Tautan? facebook(String? nilai) => _profil(
    nilai,
    domain: 'facebook.com',
    dasar: 'https://www.facebook.com/',
    cari: 'https://www.facebook.com/search/top?q=',
  );

  static Tautan? tiktok(String? nilai) => _profil(
    nilai,
    domain: 'tiktok.com',
    dasar: 'https://www.tiktok.com/@',
    handleDiPath: true,
  );

  /// Nilai bisa URL penuh (youtube.com/@kanal, youtu.be/xxx,
  /// m.youtube.com/...), "@handle", "handle", ID kanal "UC...", atau nama
  /// kanal berspasi -- yang terakhir dibuka lewat pencarian YouTube.
  static Tautan? youtube(String? nilai) {
    final v = _bersih(nilai);
    if (v == null) return null;
    if (RegExp(r'youtube\.com|youtu\.be', caseSensitive: false).hasMatch(v)) {
      var uri = _url(v.replaceAll(RegExp(r'\s+'), ''));
      if (uri == null) return null;
      final host = uri.host.toLowerCase();
      // youtube.com / m.youtube.com -> www.youtube.com: tautan aplikasi
      // YouTube hanya terdaftar untuk domain ini & youtu.be.
      uri = uri.replace(
        scheme: 'https',
        host: host == 'youtube.com' || host == 'm.youtube.com'
            ? 'www.youtube.com'
            : host,
      );
      final segmen = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      final handle = segmen.isNotEmpty && segmen.first.startsWith('@')
          ? segmen.first
          : null;
      return (uri: uri, pratinjau: handle ?? _rapikan(uri));
    }
    final handle = v.replaceFirst(RegExp(r'^@+'), '').trim();
    if (RegExp(r'^UC[\w-]{22}$').hasMatch(handle)) {
      return (
        uri: Uri.parse('https://www.youtube.com/channel/$handle'),
        pratinjau: handle,
      );
    }
    // Handle YouTube: 3-30 huruf, angka, titik, garis bawah, atau strip.
    if (RegExp(r'^[\w.-]{3,30}$').hasMatch(handle)) {
      return (
        uri: Uri.parse('https://www.youtube.com/@$handle'),
        pratinjau: '@$handle',
      );
    }
    return (uri: _cariYoutube(handle), pratinjau: handle);
  }

  static Tautan? website(String? nilai) {
    final v = _bersih(nilai);
    if (v == null) return null;
    final uri = _url(v);
    return uri == null ? null : (uri: uri, pratinjau: _rapikan(uri));
  }

  static Tautan? email(String? nilai) {
    final v = _bersih(nilai);
    if (v == null || !v.contains('@')) return null;
    return (uri: Uri(scheme: 'mailto', path: v), pratinjau: v);
  }

  /// Buka [uri] di aplikasi terkait (Instagram, TikTok, YouTube, email,
  /// browser); beri tahu pengguna bila gagal.
  static Future<void> buka(BuildContext context, Uri uri) async {
    var berhasil = false;
    try {
      final tujuan = await _kanalYoutubeAda(uri);
      if (tujuan.scheme == 'mailto') {
        berhasil = await launchUrl(tujuan);
      } else {
        // Aplikasi terkait (YouTube/Instagram/...) bila terpasang; bila
        // tidak ada yang menangani, jatuh ke browser bawaan.
        berhasil =
            await canLaunchUrl(tujuan) &&
            await launchUrl(tujuan, mode: LaunchMode.externalApplication);
        if (!berhasil) {
          berhasil = await launchUrl(tujuan, mode: LaunchMode.platformDefault);
        }
      }
    } catch (_) {}
    if (berhasil || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('Tautan tidak dapat dibuka.', 'The link could not be opened.'),
        ),
      ),
    );
  }

  // Profil berbasis username: nilai bisa "nama", "@nama", atau URL penuh.
  // Nama tampilan berspasi (mis. "dheconk percussion") bukan username
  // yang sah, jadi dibuka lewat halaman pencarian [cari].
  static Tautan? _profil(
    String? nilai, {
    required String domain,
    required String dasar,
    bool handleDiPath = false,
    String? cari,
  }) {
    final v = _bersih(nilai);
    if (v == null) return null;
    if (cari != null && !v.contains(domain) && v.contains(RegExp(r'\s'))) {
      return (
        uri: Uri.parse('$cari${Uri.encodeQueryComponent(v)}'),
        pratinjau: v,
      );
    }
    if (v.contains(domain)) {
      final uri = _url(v);
      if (uri == null) return null;
      final segmen = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      final handle = segmen.isEmpty
          ? null
          : segmen.first.replaceFirst(RegExp(r'^@+'), '');
      return (
        uri: uri,
        pratinjau: handle == null || handle.isEmpty
            ? _rapikan(uri)
            : '@$handle',
      );
    }
    final handle = v.replaceFirst(RegExp(r'^@+'), '');
    if (handle.isEmpty) return null;
    return (uri: Uri.parse('$dasar$handle'), pratinjau: '@$handle');
  }

  static Uri _cariYoutube(String kata) =>
      Uri.https('www.youtube.com', '/results', {'search_query': kata});

  /// Kanal YouTube berbasis nama (/@handle, /c/nama, /user/nama) yang
  /// salah ketik berujung halaman 404 -- cek dulu, lalu alihkan ke
  /// pencarian YouTube dengan nama itu. Gagal cek (offline, web/CORS)
  /// -> tautan asli dibuka apa adanya.
  static Future<Uri> _kanalYoutubeAda(Uri uri) async {
    if (kIsWeb || uri.host != 'www.youtube.com') return uri;
    final segmen = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final String nama;
    if (segmen.isNotEmpty && segmen.first.startsWith('@')) {
      nama = segmen.first.substring(1);
    } else if (segmen.length > 1 && (segmen[0] == 'c' || segmen[0] == 'user')) {
      nama = segmen[1];
    } else {
      return uri;
    }
    try {
      final res = await http.head(uri).timeout(const Duration(seconds: 3));
      if (res.statusCode == 404) return _cariYoutube(nama);
    } catch (_) {}
    return uri;
  }

  static String? _bersih(String? nilai) {
    final v = nilai?.trim() ?? '';
    return v.isEmpty || v == '-' ? null : v;
  }

  static Uri? _url(String nilai) {
    final teks = RegExp(r'^https?://', caseSensitive: false).hasMatch(nilai)
        ? nilai
        : 'https://$nilai';
    final uri = Uri.tryParse(teks);
    return uri == null || uri.host.isEmpty ? null : uri;
  }

  /// "https://www.example.com/path/" -> "example.com/path"
  static String _rapikan(Uri uri) {
    final host = uri.host.replaceFirst(RegExp(r'^www\.'), '');
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return '$host$path';
  }
}
