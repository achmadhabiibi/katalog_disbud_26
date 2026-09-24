import 'package:flutter/material.dart';

import '../services/paket_service.dart';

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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memuat paket: $e')));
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
          throw Exception('Harga paket $jumlah tarian tidak valid');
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

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Paket berhasil disimpan')));

      await _load();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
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
        title: const Text('Hapus paket?'),
        content: Text('Hapus paket $jumlah tarian dari sanggar ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menghapus: $e')));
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
        title: Text('Paket - ${widget.namaSanggar}'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Tentukan harga tetap untuk tiap paket. Harga ini '
                  'yang akan dikunci saat pelanggan memesan -- tidak ada '
                  'negosiasi di aplikasi.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                ...[1, 2, 3].map(_buildPaketForm),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving ? null : _simpanSemua,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Simpan Semua Paket'),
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
                'Paket $jumlah Tarian',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Row(
                children: [
                  Text(
                    aktifMap[jumlah] == true ? 'Aktif' : 'Nonaktif',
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
            decoration: const InputDecoration(
              labelText: 'Harga (Rp)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: keteranganControllers[jumlah],
            decoration: const InputDecoration(
              labelText: 'Keterangan (opsional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: keteranganEnControllers[jumlah],
            decoration: const InputDecoration(
              labelText: 'Keterangan English (optional)',
              border: OutlineInputBorder(),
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
                label: const Text(
                  'Hapus Paket',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
