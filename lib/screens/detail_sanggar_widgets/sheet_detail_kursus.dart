import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../models/kursus_sanggar.dart';
import '../../utils/harga.dart';
import '../../widgets/expandable_read_more_text.dart';
import '../../widgets/tombol_gradien.dart';
import 'gaya_sanggar.dart';

// ============================================================
// DETAIL PAKET KURSUS (Bottom Sheet)
// ============================================================

/// Buka lembar detail satu paket kursus. "Daftar Kursus Ini" menutup
/// lembar dulu, lalu memanggil [onDaftar].
void bukaSheetDetailKursus(
  BuildContext context, {
  required Map<String, dynamic> paket,
  required void Function(String namaPaket, Object pertemuan) onDaftar,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _SheetDetailKursus(paket: paket, onDaftar: onDaftar),
  );
}

class _SheetDetailKursus extends StatelessWidget {
  const _SheetDetailKursus({required this.paket, required this.onDaftar});

  final Map<String, dynamic> paket;
  final void Function(String namaPaket, Object pertemuan) onDaftar;

  @override
  Widget build(BuildContext context) {
    final durasi = paket['durasi_bulan'] ?? 1;
    final pertemuan = paket['jumlah_pertemuan'] ?? (durasi * 8);
    final harga = (paket['harga'] as num?)?.toDouble() ?? 0;
    final namaPaket =
        paket['nama_paket']?.toString() ??
        tr('Paket $durasi Bulan', '$durasi-Month Package');
    // Paket umum (bukan dari paket_kursus): jumlah pertemuan belum pasti.
    final umum = paket['_umum'] == true;
    final keterangan =
        (paket['deskripsi'] ?? paket['keterangan'])?.toString().trim() ?? '';
    final kelas = KursusSanggar.fromMap(paket);
    final jadwal = kelas.jadwal;
    final pelatih = kelas.pelatih;

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: PaletSanggar.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tr('$durasi Bulan', '$durasi Months'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PaletSanggar.primaryDark,
                    ),
                  ),
                ),
                if (!umum) ...[
                  const SizedBox(width: 8),
                  Text(
                    tr('$pertemuan Pertemuan', '$pertemuan Sessions'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: PaletSanggar.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              namaPaket,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PaletSanggar.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              harga > 0
                  ? IndonesianCurrencyFormatter.format(harga)
                  : tr(
                      'Biaya ditanyakan ke sanggar',
                      'Ask the studio for fees',
                    ),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: PaletSanggar.primaryDark,
              ),
            ),
            const SizedBox(height: 12),
            if (keterangan.isNotEmpty) ...[
              ExpandableReadMoreText(
                text: keterangan,
                trimLines: 3,
                linkColor: PaletSanggar.primaryDark,
              ),
              const SizedBox(height: 12),
            ],
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PaletSanggar.border, width: 0.8),
              ),
              child: Column(
                children: [
                  _BarisDetailPaket(
                    Icons.event_repeat_outlined,
                    umum
                        ? tr(
                            'Latihan rutin selama $durasi bulan',
                            'Regular practice over $durasi months',
                          )
                        : tr(
                            '$pertemuan kali pertemuan selama $durasi bulan',
                            '$pertemuan sessions over $durasi months',
                          ),
                  ),
                  const SizedBox(height: 6),
                  _BarisDetailPaket(
                    Icons.person_outline,
                    pelatih != null
                        ? tr('Pelatih: $pelatih', 'Instructor: $pelatih')
                        : tr(
                            'Bimbingan intensif bersama pelatih tari profesional',
                            'Intensive coaching with professional dance instructors',
                          ),
                  ),
                  const SizedBox(height: 6),
                  _BarisDetailPaket(
                    Icons.calendar_month_outlined,
                    jadwal != null
                        ? tr('Latihan $jadwal', 'Practice $jadwal')
                        : tr(
                            'Jadwal latihan dikonfirmasi langsung dengan sanggar',
                            'Practice schedule confirmed directly with the studio',
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            TombolGradien(
              width: double.infinity,
              onPressed: () {
                Navigator.pop(context);
                onDaftar(namaPaket, pertemuan);
              },
              child: Text(
                tr('Daftar Kursus Ini', 'Register for This Course'),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarisDetailPaket extends StatelessWidget {
  const _BarisDetailPaket(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: PaletSanggar.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              color: PaletSanggar.textDark,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
