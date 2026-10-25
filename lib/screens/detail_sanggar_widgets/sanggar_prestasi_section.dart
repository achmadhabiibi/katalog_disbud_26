import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../utils/localized_data.dart';
import 'gaya_sanggar.dart';

// ============================================================
// 9b. PRESTASI & PENGHARGAAN
// ============================================================

/// Daftar prestasi sanggar. Status "Lihat Semua" disimpan di sini, jadi
/// membuka/menutup daftar hanya membangun ulang bagian ini.
class SanggarPrestasiSection extends StatefulWidget {
  const SanggarPrestasiSection({super.key, required this.prestasi});

  final List<Map<String, dynamic>> prestasi;

  @override
  State<SanggarPrestasiSection> createState() => _SanggarPrestasiSectionState();
}

class _SanggarPrestasiSectionState extends State<SanggarPrestasiSection> {
  bool _tampilSemua = false;

  @override
  Widget build(BuildContext context) {
    final prestasi = widget.prestasi;
    final tampil = _tampilSemua
        ? prestasi
        : prestasi.take(jumlahPratinjauDaftar).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('Prestasi & Penghargaan', 'Achievements & Awards'),
                style: gayaJudulBagian,
              ),
              if (prestasi.length > jumlahPratinjauDaftar)
                InkWell(
                  onTap: () => setState(() => _tampilSemua = !_tampilSemua),
                  child: Text(
                    _tampilSemua
                        ? tr('Tutup', 'Close')
                        : tr(
                            'Lihat Semua (${prestasi.length})',
                            'See All (${prestasi.length})',
                          ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PaletSanggar.primaryDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Satu kartu tipis berisi daftar bertitik aksen, dipisah garis
          // rambut, alih-alih kartu bertrofi per baris.
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PaletSanggar.border, width: 0.6),
            ),
            child: Column(
              children: [
                for (final (i, p) in tampil.indexed) ...[
                  if (i > 0)
                    const Divider(
                      height: 0.6,
                      thickness: 0.6,
                      indent: 30,
                      color: PaletSanggar.border,
                    ),
                  _BarisPrestasi(p),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BarisPrestasi extends StatelessWidget {
  const _BarisPrestasi(this.prestasi);

  final Map<String, dynamic> prestasi;

  @override
  Widget build(BuildContext context) {
    final nama = localizedDataValue(
      context,
      prestasi,
      idKeys: const ['judul', 'nama_prestasi', 'prestasi', 'nama'],
      enKeys: const ['judul_en', 'nama_prestasi_en', 'prestasi_en', 'nama_en'],
      fallback: tr('Penghargaan Sanggar', 'Studio Award'),
    );
    final tahun = prestasi['tahun']?.toString().trim() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 6, right: 12),
            decoration: BoxDecoration(
              color: PaletSanggar.primary.withValues(alpha: 0.8),
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              nama,
              style: const TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: PaletSanggar.textDark,
              ),
            ),
          ),
          if (tahun.isNotEmpty) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: PaletSanggar.bgGrey,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                tahun,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: PaletSanggar.textMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
