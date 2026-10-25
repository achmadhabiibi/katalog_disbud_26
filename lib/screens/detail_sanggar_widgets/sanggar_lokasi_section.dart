import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../services/maps_launcher_helper.dart';
import 'gaya_sanggar.dart';

// ============================================================
// LOKASI SANGGAR
// ============================================================
//
// Tanpa kartu: judul, alamat dengan ikon pin, lalu tautan teks ke
// Google Maps (dan salin alamat).

class SanggarLokasiSection extends StatelessWidget {
  const SanggarLokasiSection({
    super.key,
    required this.namaSanggar,
    required this.alamatSanggar,
    required this.latitude,
    required this.longitude,
  });

  final String namaSanggar;
  final String alamatSanggar;
  final double? latitude;
  final double? longitude;

  @override
  Widget build(BuildContext context) {
    final alamat = alamatSanggar.trim().isEmpty
        ? tr('Kota Depok, Jawa Barat', 'Depok City, West Java')
        : alamatSanggar.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Lokasi Sanggar', 'Studio Location'),
            style: gayaJudulBagian,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: PaletSanggar.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      namaSanggar,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: PaletSanggar.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alamat,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: PaletSanggar.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Padding(
            // Sejajar dengan teks alamat (lebar ikon pin + jarak).
            padding: const EdgeInsets.only(left: 26),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => MapsLauncherHelper.openMapByQuery(
                    context: context,
                    query: alamat,
                    label: namaSanggar,
                    latitude: latitude,
                    longitude: longitude,
                  ),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                  label: Text(
                    t(context, 'Lihat di Google Maps', 'View on Google Maps'),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: PaletSanggar.primaryDark,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                TextButton(
                  onPressed: () => MapsLauncherHelper.copyAddress(
                    context: context,
                    address: alamat,
                    title: namaSanggar,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: PaletSanggar.textMuted,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(t(context, 'Salin alamat', 'Copy address')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
