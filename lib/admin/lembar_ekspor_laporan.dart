import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/localized_text.dart';
import '../services/laporan_pesanan_service.dart';
import '../theme/app_theme.dart';
import '../utils/harga.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// LEMBAR EXPORT LAPORAN PESANAN (CSV)
// ============================================================
//
// Ringkasan isi laporan, lalu dua cara mengambil berkasnya:
//   * Simpan File  -- dialog simpan sistem (file_picker); di web
//                     langsung terunduh.
//   * Bagikan      -- lembar bagikan (share_plus): email, WhatsApp,
//                     Drive, dsb.
// ============================================================

Future<void> tampilkanLembarEkspor(
  BuildContext context,
  LaporanPesanan laporan,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _LembarEkspor(laporan),
  );
}

class _LembarEkspor extends StatefulWidget {
  const _LembarEkspor(this.laporan);

  final LaporanPesanan laporan;

  @override
  State<_LembarEkspor> createState() => _LembarEksporState();
}

class _LembarEksporState extends State<_LembarEkspor> {
  final _waktu = DateTime.now();
  late final _namaBerkas = LaporanPesanan.namaBerkas(_waktu);
  late final _isi = widget.laporan.keCsv();
  final _tombolBagikan = GlobalKey();
  bool _sibuk = false;

  Future<void> _simpan() async {
    setState(() => _sibuk = true);
    try {
      final hasil = await FilePicker.saveFile(
        fileName: _namaBerkas,
        bytes: _isi,
        mimeType: 'text/csv',
        dialogTitle: tr('Simpan Laporan Pesanan', 'Save Order Report'),
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
      if (!mounted) return;
      // Null = dialog dibatalkan (di web berkas langsung terunduh).
      if (hasil == null && !kIsWeb) {
        setState(() => _sibuk = false);
        return;
      }
      _selesai(
        tr('Laporan tersimpan: $_namaBerkas', 'Report saved: $_namaBerkas'),
      );
    } catch (e) {
      _gagal(e);
    }
  }

  Future<void> _bagikan() async {
    setState(() => _sibuk = true);
    final kotak = _tombolBagikan.currentContext?.findRenderObject();
    try {
      final hasil = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(_isi, mimeType: 'text/csv', name: _namaBerkas),
          ],
          fileNameOverrides: [_namaBerkas],
          subject: tr(
            'Laporan Pesanan Katalog Disbud',
            'Katalog Disbud Order Report',
          ),
          // Wajib di iPad: posisi asal lembar bagikan.
          sharePositionOrigin: kotak is RenderBox
              ? kotak.localToGlobal(Offset.zero) & kotak.size
              : null,
        ),
      );
      if (!mounted) return;
      if (hasil.status == ShareResultStatus.dismissed) {
        setState(() => _sibuk = false);
        return;
      }
      _selesai(tr('Laporan siap dibagikan.', 'Report ready to share.'));
    } catch (e) {
      _gagal(e);
    }
  }

  void _selesai(String pesan) {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _gagal(Object e) {
    debugPrint('EXPORT LAPORAN ERROR: $e');
    if (!mounted) return;
    setState(() => _sibuk = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'Gagal mengekspor laporan: ${pesanGalatUmum(e)}',
            'Failed to export the report: ${pesanGalatUmum(e)}',
          ),
        ),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.laporan;
    final tanggal = DateFormat('d MMMM y, HH:mm', lokalTanggal).format(_waktu);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.greyLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              tr('Export Laporan Pesanan', 'Export Order Report'),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                'Semua transaksi sanggar & pemusik hingga $tanggal.',
                'All studio & musician transactions up to $tanggal.',
              ),
              style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
            ),
            const SizedBox(height: 18),
            _Ringkasan(
              baris: [
                (tr('Transaksi', 'Transactions'), '${l.jumlah}'),
                (
                  tr('Sanggar', 'Studios'),
                  '${l.jumlahJenis(JenisVendor.sanggar)}',
                ),
                (
                  tr('Pemusik & komunitas', 'Musicians & communities'),
                  '${l.jumlahJenis(JenisVendor.pemusik) + l.jumlahJenis(JenisVendor.komunitas)}',
                ),
                (
                  tr('Total nominal', 'Total amount'),
                  IndonesianCurrencyFormatter.format(l.totalNominal),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.description_outlined,
                  size: 16,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$_namaBerkas · '
                    '${tr('CSV (UTF-8), bisa dibuka di Excel & Google Sheets', 'CSV (UTF-8), opens in Excel & Google Sheets')}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: _tombolBagikan,
                    onPressed: _sibuk ? null : _bagikan,
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: Text(tr('Bagikan', 'Share')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.ink,
                      side: const BorderSide(color: AppColors.greyLight),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _sibuk ? null : _simpan,
                    icon: _sibuk
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: Text(tr('Simpan File', 'Save File')),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.orange,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Ringkasan extends StatelessWidget {
  const _Ringkasan({required this.baris});

  final List<(String, String)> baris;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          for (final (i, (label, nilai)) in baris.indexed) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ),
                  Text(
                    nilai,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
