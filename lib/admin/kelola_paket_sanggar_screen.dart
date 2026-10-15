import 'package:flutter/material.dart';

import '../services/paket_service.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// ADMIN: KELOLA PAKET SATU SANGGAR
// ============================================================
//
// Admin menentukan harga tetap untuk paket 1/2/3 tarian per
// sanggar. Harga ini yang akan dikunci saat pelanggan memesan
// -- tidak ada negosiasi di sisi pelanggan.
// ============================================================

class KelolaPaketSanggarScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  const KelolaPaketSanggarScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
  });

  @override
  State<KelolaPaketSanggarScreen> createState() =>
      _KelolaPaketSanggarScreenState();
}

class _KelolaPaketSanggarScreenState extends State<KelolaPaketSanggarScreen> {
  static const Color orange = Color(0xFFF57C00);

  final _service = PaketService();
  bool loading = true;
  bool saving = false;

  // Map jumlah_tarian -> controller & status aktif.
  final Map<int, TextEditingController> hargaControllers = {
    1: TextEditingController(),
    2: TextEditingController(),
    3: TextEditingController(),
  };

  final Map<int, TextEditingController> keteranganControllers = {
    1: TextEditingController(),
    2: TextEditingController(),
    3: TextEditingController(),
  };

  final Map<int, TextEditingController> keteranganEnControllers = {
    1: TextEditingController(),
    2: TextEditingController(),
    3: TextEditingController(),
  };

  final Map<int, bool> aktifMap = {1: true, 2: true, 3: true};
  final Map<int, String?> idMap = {1: null, 2: null, 3: null};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in hargaControllers.values) {
      c.dispose();
    }
    for (final c in keteranganControllers.values) {
      c.dispose();
    }
    for (final c in keteranganEnControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => loading = true);

    try {
      final paketList = await _service.getAllPaketBySanggarAdmin(
        widget.sanggarId,
      );

      for (final paket in paketList) {
        idMap[paket.jumlahTarian] = paket.id;
        hargaControllers[paket.jumlahTarian]!.text = paket.harga
            .toStringAsFixed(0);
        keteranganControllers[paket.jumlahTarian]!.text =
            paket.keterangan ?? '';
        keteranganEnControllers[paket.jumlahTarian]!.text =
            paket.keteranganEn ?? '';
        aktifMap[paket.jumlahTarian] = paket.isAktif;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Gagal memuat paket: ${pesanGalatUmum(e)}',
                'Failed to load packages: ${pesanGalatUmum(e)}',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  double? _parseHarga(String text) {
    final cleaned = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  Future<void> _simpanSemua() async {
    setState(() => saving = true);

    try {
      for (final jumlah in [1, 2, 3]) {
        final hargaText = hargaControllers[jumlah]!.text.trim();

        if (hargaText.isEmpty) continue;

        final harga = _parseHarga(hargaText);

        if (harga == null) {
          throw Exception(
            tr(
              'Harga paket $jumlah tarian tidak valid',
              'Invalid price for the $jumlah-dance package',
            ),
          );
        }

        await _service.simpanPaket(
          sanggarId: widget.sanggarId,
          jumlahTarian: jumlah,
          harga: harga,
          keterangan: keteranganControllers[jumlah]!.text.trim().isEmpty
              ? null
              : keteranganControllers[jumlah]!.text.trim(),
          keteranganEn: keteranganEnControllers[jumlah]!.text.trim().isEmpty
              ? null
              : keteranganEnControllers[jumlah]!.text.trim(),
          isAktif: aktifMap[jumlah] ?? true,
        );
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Paket berhasil disimpan', 'Package saved successfully'),
          ),
        ),
      );

      await _load();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menyimpan: ${pesanGalatUmum(e)}',
              'Failed to save: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _hapusPaket(int jumlah) async {
    final id = idMap[jumlah];
    if (id == null) return;

    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Hapus paket?', 'Delete package?')),
        content: Text(
          tr(
            'Hapus paket $jumlah tarian dari sanggar ini?',
            'Delete the $jumlah-dance package from this studio?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tr('Hapus', 'Delete'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (konfirmasi != true) return;

    try {
      await _service.hapusPaket(id);
      hargaControllers[jumlah]!.clear();
      keteranganControllers[jumlah]!.clear();
      keteranganEnControllers[jumlah]!.clear();
      idMap[jumlah] = null;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menghapus: ${pesanGalatUmum(e)}',
              'Failed to delete: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        foregroundColor: Colors.black87,
        title: Text(
          tr(
            'Paket - ${widget.namaSanggar}',
            'Packages - ${widget.namaSanggar}',
          ),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  tr(
                    'Tentukan harga tetap untuk tiap paket. Harga ini '
                        'yang akan dikunci saat pelanggan memesan -- tidak ada '
                        'negosiasi di aplikasi.',
                    'Set a fixed price for each package. This price is locked when customers order -- there is no negotiation in the app.',
                  ),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                ...[1, 2, 3].map(_buildPaketForm),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: TombolGradien(
                    onPressed: _simpanSemua,
                    memuat: saving,
                    height: 50,
                    child: Text(
                      tr('Simpan Semua Paket', 'Save All Packages'),
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildPaketForm(int jumlah) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('Paket $jumlah Tarian', '$jumlah-Dance Package'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Row(
                children: [
                  Text(
                    aktifMap[jumlah] == true
                        ? tr('Aktif', 'Active')
                        : tr('Nonaktif', 'Inactive'),
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  Switch(
                    value: aktifMap[jumlah] ?? true,
                    activeThumbColor: orange,
                    onChanged: (v) => setState(() => aktifMap[jumlah] = v),
                  ),
                ],
              ),
            ],
          ),
          TextField(
            controller: hargaControllers[jumlah],
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: tr('Harga (Rp)', 'Price (Rp)'),
              hintText: tr('Contoh: 2000000', 'Example: 2000000'),
              helperText: tr(
                'Kosongkan bila belum ada paket ini. Tanpa paket berharga, '
                    'katalog menampilkan teks harga sanggar.',
                'Leave empty if this package does not exist yet. Without a priced package, the catalog shows the studio\'s price text.',
              ),
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: keteranganControllers[jumlah],
            decoration: InputDecoration(
              labelText: tr('Keterangan (opsional)', 'Notes (optional)'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: keteranganEnControllers[jumlah],
            decoration: InputDecoration(
              labelText: tr(
                'Keterangan Bahasa Inggris (opsional)',
                'Description in English (optional)',
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          if (idMap[jumlah] != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _hapusPaket(jumlah),
                icon: const Icon(
                  Icons.delete_outline,
                  color: Colors.red,
                  size: 18,
                ),
                label: Text(
                  tr('Hapus Paket', 'Delete Package'),
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
