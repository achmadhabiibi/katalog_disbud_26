import 'package:flutter/material.dart';

import '../utils/lokasi.dart';
import '../l10n/localized_text.dart';

// ============================================================
// FILTER WILAYAH JAKARTA
// ============================================================
//
// Chip "Semua Wilayah, Jakarta Selatan, ..., Jakarta Utara" untuk
// katalog sanggar & pemusik. [chipWilayah] untuk disisipkan ke baris
// chip lain (mis. sebelah chip grade); [WilayahFilterBar] = baris
// horizontal sendiri.
// ============================================================

/// Chip wilayah; null = "Semua Wilayah".
List<Widget> chipWilayah({
  required String? terpilih,
  required ValueChanged<String?> onPilih,
}) {
  return [
    for (final wilayah in <String?>[null, ...daftarWilayahJakarta])
      ChoiceChip(
        label: Text(wilayah ?? tr('Semua Wilayah', 'All Areas')),
        selected: terpilih == wilayah,
        onSelected: (_) {
          if (terpilih != wilayah) onPilih(wilayah);
        },
      ),
  ];
}

/// Wilayah awal untuk form: nilai tersimpan bila valid, selain itu
/// ditebak dari alamat ("..., Jakarta Selatan 12610"); null bila tidak ada.
String? wilayahAwal(Object? tersimpan, Object? alamat) {
  final simpan = tersimpan?.toString().trim();
  if (daftarWilayahJakarta.contains(simpan)) return simpan;
  final tebak = lokasiSingkat(alamat);
  return daftarWilayahJakarta.contains(tebak) ? tebak : null;
}

/// Dropdown wilayah untuk form admin (gaya sama dengan dropdown grade).
class WilayahDropdownField extends StatelessWidget {
  const WilayahDropdownField({
    super.key,
    required this.nilai,
    required this.onChanged,
  });

  final String? nilai;
  final ValueChanged<String?> onChanged;

  static const _garis = Color(0xFFEAD7C2);

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder tepi(Color warna, [double tebal = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: warna, width: tebal),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Wilayah', 'Area'),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF4B423B),
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String?>(
          initialValue: nilai,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFFAF8F6),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            helperText: tr(
              'Dipakai filter wilayah di katalog.',
              'Used by the area filter in the catalog.',
            ),
            border: tepi(_garis),
            enabledBorder: tepi(_garis),
            focusedBorder: tepi(const Color(0xFFE87519), 1.5),
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(tr('Belum dipilih', 'Not selected')),
            ),
            for (final wilayah in daftarWilayahJakarta)
              DropdownMenuItem<String?>(value: wilayah, child: Text(wilayah)),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class WilayahFilterBar extends StatelessWidget {
  const WilayahFilterBar({
    super.key,
    required this.terpilih,
    required this.onPilih,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
  });

  final String? terpilih;
  final ValueChanged<String?> onPilih;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final chips = chipWilayah(terpilih: terpilih, onPilih: onPilih);
    return SizedBox(
      height: 46,
      child: ListView.separated(
        padding: padding,
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, index) => chips[index],
      ),
    );
  }
}
