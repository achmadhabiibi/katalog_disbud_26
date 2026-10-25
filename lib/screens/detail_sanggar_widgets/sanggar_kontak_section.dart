import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../services/maps_launcher_helper.dart';
import '../../services/whatsapp_helper.dart';
import '../../widgets/kartu_kontak.dart';
import 'gaya_sanggar.dart';

// ============================================================
// 10. KONTAK & MEDIA SOSIAL
// ============================================================

class SanggarKontakSection extends StatelessWidget {
  const SanggarKontakSection({
    super.key,
    required this.sanggar,
    required this.namaSanggar,
    required this.alamatSanggar,
    required this.onWhatsApp,
  });

  /// Baris tabel `sanggar` (kolom kontak, media sosial & koordinat).
  final Map<String, dynamic> sanggar;

  final String namaSanggar;
  final String alamatSanggar;

  /// Hubungi pengurus lewat WhatsApp (login diperlukan).
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    String? isian(List<String> kolom) =>
        WhatsAppHelper.firstAvailable([for (final k in kolom) sanggar[k]]);

    final nomorWa = isian([
      'nomor_pic',
      'whatsapp_url',
      'whatsapp',
      'no_telepon',
      'telepon',
    ]);
    final alamat = alamatSanggar.trim();
    final lintang = (sanggar['latitude'] as num?)?.toDouble();
    final bujur = (sanggar['longitude'] as num?)?.toDouble();
    final adaLokasi = alamat.isNotEmpty || (lintang != null && bujur != null);

    final items = <ItemKontak>[
      if (nomorWa != null)
        ItemKontak(
          ikon: Icons.chat_bubble_outline_rounded,
          judul: 'WhatsApp',
          subjudul: t(
            context,
            'Chat langsung dengan pengurus sanggar',
            'Chat directly with the studio management',
          ),
          sorot: true,
          onTap: onWhatsApp,
        ),
      if (adaLokasi)
        ItemKontak(
          ikon: Icons.location_on_outlined,
          judul: 'Google Maps',
          subjudul: t(
            context,
            'Buka peta & petunjuk arah langsung',
            'Open the map & get directions',
          ),
          sorot: true,
          onTap: () => MapsLauncherHelper.openMapByQuery(
            context: context,
            query: alamat.isNotEmpty ? alamat : namaSanggar,
            label: namaSanggar,
            latitude: lintang,
            longitude: bujur,
          ),
        ),
      for (final (ikon, judul, tautan) in [
        (
          Icons.email_outlined,
          'Email',
          TautanSosial.email(isian(['email', 'email_sanggar'])),
        ),
        (
          Icons.camera_alt_outlined,
          'Instagram',
          TautanSosial.instagram(isian(['instagram_url', 'instagram'])),
        ),
        (
          Icons.facebook_outlined,
          'Facebook',
          TautanSosial.facebook(isian(['facebook_url', 'facebook'])),
        ),
        (
          Icons.play_circle_outline,
          'YouTube',
          TautanSosial.youtube(isian(['youtube_url', 'youtube'])),
        ),
        (
          Icons.music_note_outlined,
          'TikTok',
          TautanSosial.tiktok(isian(['tiktok_url', 'tiktok'])),
        ),
        (
          Icons.language_outlined,
          t(context, 'Website Resmi', 'Official Website'),
          TautanSosial.website(isian(['website_url', 'website'])),
        ),
      ])
        if (tautan != null)
          ItemKontak(
            ikon: ikon,
            judul: judul,
            subjudul: tautan.pratinjau,
            onTap: () => TautanSosial.buka(context, tautan.uri),
          ),
    ];

    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Kontak & Media Sosial', 'Contact & Social Media'),
            style: gayaJudulBagian,
          ),
          const SizedBox(height: 10),
          KartuKontak(
            items: items,
            warnaUtama: PaletSanggar.primary,
            warnaTeks: PaletSanggar.textDark,
            warnaMuted: PaletSanggar.textMuted,
            warnaGaris: PaletSanggar.border,
          ),
        ],
      ),
    );
  }
}
