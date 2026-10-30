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
  /// Menerima nomor telepon tujuan spesifik (primer atau sekunder).
  final void Function([String? targetNomor]) onWhatsApp;

  @override
  Widget build(BuildContext context) {
    String? isian(List<String> kolom) =>
        WhatsAppHelper.firstAvailable([for (final k in kolom) sanggar[k]]);

    final rawCombined = isian([
      'nomor_pic',
      'no_wa',
      'whatsapp_url',
      'whatsapp',
      'no_telepon',
      'telepon',
    ]);
    final rawSecondary = sanggar['nomor_pic_2'] ?? sanggar['no_wa_2'];

    final parsedWa = WhatsAppHelper.parseNumbers(rawCombined, rawSecondary);
    final primaryWa = parsedWa.primary;
    final secondaryWa = parsedWa.secondary;

    final alamat = alamatSanggar.trim();
    final lintang = (sanggar['latitude'] as num?)?.toDouble();
    final bujur = (sanggar['longitude'] as num?)?.toDouble();
    final adaLokasi = alamat.isNotEmpty || (lintang != null && bujur != null);

    final items = <ItemKontak>[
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

    final adaWa = primaryWa != null;
    final adaKontakLain = items.isNotEmpty;

    if (!adaWa && !adaKontakLain) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Kontak & Media Sosial', 'Contact & Social Media'),
            style: gayaJudulBagian,
          ),
          const SizedBox(height: 12),
          if (adaWa) ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth > 500;
                final primaryBtn = ElevatedButton.icon(
                  key: const ValueKey('btn_primary_wa'),
                  onPressed: () => onWhatsApp(primaryWa),
                  icon: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 19,
                    color: Colors.white,
                  ),
                  label: Text(
                    t(context, 'Contact Primary WA', 'Contact Primary WA'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                );

                final secondaryBtn = secondaryWa != null
                    ? OutlinedButton.icon(
                        key: const ValueKey('btn_secondary_wa'),
                        onPressed: () => onWhatsApp(secondaryWa),
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 19,
                          color: Color(0xFF128C7E),
                        ),
                        label: Text(
                          t(
                            context,
                            'Contact Secondary WA',
                            'Contact Secondary WA',
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: Color(0xFF128C7E),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(
                            color: Color(0xFF25D366),
                            width: 1.5,
                          ),
                          foregroundColor: const Color(0xFF128C7E),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      )
                    : null;

                if (secondaryBtn == null) {
                  return primaryBtn;
                }

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(child: primaryBtn),
                      const SizedBox(width: 10),
                      Expanded(child: secondaryBtn),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    primaryBtn,
                    const SizedBox(height: 8),
                    secondaryBtn,
                  ],
                );
              },
            ),
            if (adaKontakLain) const SizedBox(height: 12),
          ],
          if (adaKontakLain)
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
