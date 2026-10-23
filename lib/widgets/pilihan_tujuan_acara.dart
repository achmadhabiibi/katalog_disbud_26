import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../theme/app_theme.dart';

// ============================================================
// PILIHAN TUJUAN ACARA
// ============================================================
//
// Dipakai bersama oleh Pesan Paket (sanggar) dan Booking Pemusik.
// Label Indonesia disimpan ke catatan item keranjang sebagai baris
// "Tujuan acara: ..." (diurai models/catatan_pesanan.dart), jadi ikut
// terbawa ke Checkout, pesanan, dan dashboard pengelola.
// ============================================================

/// (label Indonesia yang disimpan, label Inggris).
const pilihanTujuanAcara = [
  ('Pernikahan', 'Wedding'),
  ('Festival Budaya', 'Cultural Festival'),
  ('Acara Perusahaan', 'Corporate Event'),
  ('Grand Opening', 'Grand Opening'),
  ('Penyambutan Tamu', 'Guest Welcoming'),
  ('Lainnya', 'Other'),
];

const tujuanAcaraLainnya = 'Lainnya';

/// Tujuan yang disimpan: pilihan, atau isian sendiri untuk "Lainnya".
/// null bila belum dipilih / isian "Lainnya" masih kosong.
String? tujuanAcaraTersimpan(String? dipilih, String isianLain) {
  if (dipilih != tujuanAcaraLainnya) return dipilih;
  final isian = isianLain.trim();
  return isian.isEmpty ? null : isian;
}

/// Judul, keterangan, pil pilihan, dan kolom isian "Lainnya".
class PilihanTujuanAcara extends StatelessWidget {
  const PilihanTujuanAcara({
    super.key,
    required this.terpilih,
    required this.onPilih,
    required this.lainController,
    required this.lainFocus,
    required this.keterangan,
    this.opsional = false,
  });

  final String? terpilih;
  final ValueChanged<String> onPilih;
  final TextEditingController lainController;
  final FocusNode lainFocus;

  /// Kalimat di bawah judul (mis. untuk siapa informasi ini).
  final String keterangan;

  /// Tampilkan penanda "(opsional)" di judul.
  final bool opsional;

  @override
  Widget build(BuildContext context) {
    final lainnya = terpilih == tujuanAcaraLainnya;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: tr('Tujuan Acara', 'Event Purpose'),
            children: [
              if (opsional)
                TextSpan(
                  text: tr(' (opsional)', ' (optional)'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          keterangan,
          style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (id, en) in pilihanTujuanAcara)
              _PilTujuan(
                label: tr(id, en),
                terpilih: terpilih == id,
                onTap: () {
                  onPilih(id);
                  if (id == tujuanAcaraLainnya) {
                    lainFocus.requestFocus();
                  } else {
                    lainFocus.unfocus();
                  }
                },
              ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: lainnya
              ? Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    controller: lainController,
                    focusNode: lainFocus,
                    maxLength: 60,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                    decoration: InputDecoration(
                      hintText: tr(
                        'Contoh: Syukuran, wisuda, pentas sekolah',
                        'e.g. Thanksgiving, graduation, school show',
                      ),
                      counterText: '',
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 15,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.greyLight,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.orange,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Pilihan tujuan acara: pil teks tanpa ikon; terpilih = aksen jingga.
class _PilTujuan extends StatelessWidget {
  const _PilTujuan({
    required this.label,
    required this.terpilih,
    required this.onTap,
  });

  final String label;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: terpilih,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            color: terpilih ? AppColors.orangeTint : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: terpilih ? AppColors.orange : AppColors.greyLight,
              width: terpilih ? 1.4 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: terpilih ? FontWeight.w700 : FontWeight.w500,
              color: terpilih ? AppColors.orangeDeep : AppColors.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}
