import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/paket_sanggar.dart';
import '../services/paket_service.dart';
import '../services/keranjang_service.dart';
import '../widgets/cart_icon_button.dart';
import 'keranjang_screen.dart';

// ============================================================
// PILIH PAKET SCREEN
// ============================================================
//
// Pelanggan memilih paket (1/2/3 tarian) milik sanggar, lalu
// memilih tarian dari daftar tarian unggulan sesuai jumlah
// paket. Harga sudah ditentukan sanggar & terkunci begitu
// paket dipilih -- TIDAK ADA NEGOSIASI di dalam aplikasi.
// ============================================================

class PilihPaketScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  // Diisi kalau pelanggan masuk lewat "tap langsung" salah satu
  // kartu tarian unggulan (bukan lewat tombol "Pesan Paket
  // Tarian" biasa). Begitu masuk, paket 1 Tarian & tarian ini
  // langsung otomatis terpilih -- sesuai permintaan: "pelanggan
  // pencet tarian unggulan, dia mesen tarian itu, harga udah
  // ngunci".
  final String? preselectedTarianId;

  // Jika true, setelah data acara lengkap disimpan ke keranjang
  // lalu pengguna langsung diarahkan ke halaman keranjang.
  final bool langsungPesan;

  const PilihPaketScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
    this.preselectedTarianId,
    this.langsungPesan = false,
  });

  @override
  State<PilihPaketScreen> createState() => _PilihPaketScreenState();
}

class _PilihPaketScreenState extends State<PilihPaketScreen> {
  static const Color _orange = Color(0xFFF57C00);
  static const Color _background = Color(0xFFFFFAF4);

  final _paketService = PaketService();
  final _keranjangService = KeranjangService();
  final supabase = Supabase.instance.client;

  final formKey = GlobalKey<FormState>();
  final namaController = TextEditingController();
  final nomorController = TextEditingController();
  final lokasiController = TextEditingController();
  final catatanController = TextEditingController();

  bool isLoading = true;
  bool isSubmitting = false;
  String? errorMessage;

  List<PaketSanggar> paketList = [];
  List<Map<String, dynamic>> tarianUnggulan = [];

  PaketSanggar? selectedPaket;
  final Set<String> selectedTarianIds = {};

  DateTime? tanggalAcara;
  TimeOfDay? waktuAcara;

  @override
  void initState() {
    super.initState();

    final user = supabase.auth.currentUser;
    final metadata = user?.userMetadata;

    final nama = metadata?['nama']?.toString();
    if (nama != null && nama.trim().isNotEmpty) {
      namaController.text = nama.trim();
    }

    nomorController.text =
        metadata?['nomor_telepon']?.toString() ??
        metadata?['phone']?.toString() ??
        user?.phone ??
        '';

    _loadData();
  }

  @override
  void dispose() {
    namaController.dispose();
    nomorController.dispose();
    lokasiController.dispose();
    catatanController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final paket = await _paketService.getPaketBySanggar(widget.sanggarId);
      final tarian = await _paketService.getTarianUnggulan(widget.sanggarId);

      if (!mounted) return;

      setState(() {
        paketList = paket;
        tarianUnggulan = tarian;
        isLoading = false;
      });

      // --------------------------------------------------------
      // AUTO-PILIH KALAU DATANG DARI TAP LANGSUNG TARIAN
      // --------------------------------------------------------

      if (widget.preselectedTarianId != null) {
        _terapkanPreselect();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = 'Gagal memuat paket: $e';
        isLoading = false;
      });
    }
  }

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  void _pilihPaket(PaketSanggar paket) {
    setState(() {
      selectedPaket = paket;
      selectedTarianIds.clear();
    });
  }

  // ============================================================
  // TERAPKAN PRESELECT (dari tap langsung kartu tarian unggulan)
  // ============================================================

  void _terapkanPreselect() {
    final tarianId = widget.preselectedTarianId;
    if (tarianId == null) return;

    final adaTarianNya = tarianUnggulan.any(
      (t) => t['id'].toString() == tarianId,
    );

    if (!adaTarianNya) return;

    // Cari paket 1 Tarian -- ini yang cocok untuk pemesanan
    // 1 tarian spesifik.
    PaketSanggar? paketSatu;
    for (final p in paketList) {
      if (p.jumlahTarian == 1) {
        paketSatu = p;
        break;
      }
    }

    if (paketSatu == null) return;

    setState(() {
      selectedPaket = paketSatu;
      selectedTarianIds
        ..clear()
        ..add(tarianId);
    });
  }

  void _toggleTarian(String id) {
    final maxTarian = selectedPaket?.jumlahTarian ?? 0;

    setState(() {
      if (selectedTarianIds.contains(id)) {
        selectedTarianIds.remove(id);
      } else {
        if (selectedTarianIds.length >= maxTarian) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Paket ini hanya untuk $maxTarian tarian. '
                'Hapus salah satu pilihan dulu untuk mengganti.',
              ),
            ),
          );
          return;
        }
        selectedTarianIds.add(id);
      }
    });
  }

  Future<void> _pilihTanggal() async {
    final now = DateTime.now();

    final result = await showDatePicker(
      context: context,
      initialDate: tanggalAcara ?? now.add(const Duration(days: 3)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );

    if (result != null) {
      setState(() => tanggalAcara = result);
    }
  }

  Future<void> _pilihWaktu() async {
    final result = await showTimePicker(
      context: context,
      initialTime: waktuAcara ?? const TimeOfDay(hour: 19, minute: 0),
    );

    if (result != null) {
      setState(() => waktuAcara = result);
    }
  }

  Future<void> _tambahKeKeranjang() async {
    if (!formKey.currentState!.validate()) return;

    if (selectedPaket == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Pilih paket dulu ya')));
      return;
    }

    if (selectedTarianIds.length != selectedPaket!.jumlahTarian) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pilih ${selectedPaket!.jumlahTarian} tarian sesuai paket',
          ),
        ),
      );
      return;
    }

    if (tanggalAcara == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih tanggal acara dulu ya')),
      );
      return;
    }

    setState(() => isSubmitting = true);

    try {
      final tarianDipilih = tarianUnggulan
          .where((t) => selectedTarianIds.contains(t['id'].toString()))
          .map(
            (t) => {
              'id': t['id'].toString(),
              'nama':
                  (t['nama_karya'] ?? t['nama_tari'] ?? t['nama'] ?? 'Tarian')
                      .toString(),
            },
          )
          .toList();

      final waktuString = waktuAcara != null
          ? '${waktuAcara!.hour.toString().padLeft(2, '0')}:'
                '${waktuAcara!.minute.toString().padLeft(2, '0')}:00'
          : null;

      await _keranjangService.tambahKeKeranjang(
        sanggarId: widget.sanggarId,
        paketId: selectedPaket!.id,
        jumlahTarian: selectedPaket!.jumlahTarian,
        harga: selectedPaket!.harga,
        namaPemesan: namaController.text.trim(),
        nomorTelepon: nomorController.text.trim(),
        tanggalAcara: tanggalAcara!,
        waktuAcara: waktuString,
        lokasiAcara: lokasiController.text.trim(),
        catatan: catatanController.text.trim().isEmpty
            ? null
            : catatanController.text.trim(),
        tarianDipilih: tarianDipilih
            .map((t) => {'id': t['id']!, 'nama': t['nama']!})
            .toList(),
      );

      if (!mounted) return;

      if (!mounted) return;

      if (widget.langsungPesan) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const KeranjangScreen()),
        );
        return;
      }

      final tambahLagi = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Berhasil ditambahkan'),
          content: Text(
            '${selectedPaket!.labelPaket} dari ${widget.namaSanggar} '
            'sudah masuk keranjang.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Pesan Sanggar Lain'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, false),
              style: ElevatedButton.styleFrom(backgroundColor: _orange),
              child: const Text(
                'Lihat Keranjang',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );

      if (!mounted) return;

      if (tambahLagi == false) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const KeranjangScreen()),
        );
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menambah keranjang: $e')));
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        foregroundColor: Colors.black87,
        title: Text('Pesan Paket - ${widget.namaSanggar}'),
        actions: const [CartIconButton(), SizedBox(width: 4)],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : errorMessage != null
          ? _buildError()
          : paketList.isEmpty
          ? _buildKosong()
          : _buildForm(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 40),
            const SizedBox(height: 12),
            Text(errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadData,
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKosong() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, color: Colors.grey, size: 40),
            SizedBox(height: 12),
            Text(
              'Sanggar ini belum menyediakan paket tarian.\n'
              'Silakan hubungi admin atau cek kembali nanti.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Pilih Paket',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Harga sudah ditentukan sanggar, tidak bisa dinego di aplikasi.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 10),

          ...paketList.map(_buildPaketCard),

          if (selectedPaket != null) ...[
            const SizedBox(height: 20),
            Text(
              'Pilih ${selectedPaket!.jumlahTarian} Tarian Unggulan',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Terpilih ${selectedTarianIds.length}/${selectedPaket!.jumlahTarian}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            if (tarianUnggulan.isEmpty)
              const Text('Sanggar ini belum menambahkan tarian unggulan.')
            else
              ...tarianUnggulan.map(_buildTarianTile),
          ],

          const SizedBox(height: 20),
          const Text(
            'Detail Acara',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),

          TextFormField(
            controller: namaController,
            decoration: const InputDecoration(
              labelText: 'Nama Pemesan',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: nomorController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Nomor WhatsApp',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
          ),
          const SizedBox(height: 12),

          InkWell(
            onTap: _pilihTanggal,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Tanggal Acara',
                border: OutlineInputBorder(),
                suffixIcon: Icon(Icons.calendar_month),
              ),
              child: Text(
                tanggalAcara == null
                    ? 'Pilih tanggal'
                    : DateFormat(
                        'EEEE, d MMMM y',
                        'id_ID',
                      ).format(tanggalAcara!),
              ),
            ),
          ),
          const SizedBox(height: 12),

          InkWell(
            onTap: _pilihWaktu,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Jam Acara (opsional)',
                border: OutlineInputBorder(),
                suffixIcon: Icon(Icons.access_time),
              ),
              child: Text(
                waktuAcara == null ? 'Pilih jam' : waktuAcara!.format(context),
              ),
            ),
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: lokasiController,
            decoration: const InputDecoration(
              labelText: 'Lokasi Acara',
              hintText: 'Alamat lengkap tempat acara',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: catatanController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Catatan (opsional)',
              border: OutlineInputBorder(),
            ),
          ),

          const SizedBox(height: 24),

          if (selectedPaket != null) _buildRingkasan(),

          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isSubmitting ? null : _tambahKeKeranjang,
              icon: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      widget.langsungPesan
                          ? Icons.shopping_bag_outlined
                          : Icons.add_shopping_cart,
                    ),
              label: Text(
                isSubmitting
                    ? (widget.langsungPesan
                          ? 'Menyiapkan Pesanan...'
                          : 'Menambahkan...')
                    : (widget.langsungPesan
                          ? 'Pesan Sekarang'
                          : 'Tambah ke Keranjang'),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildPaketCard(PaketSanggar paket) {
    final isSelected = selectedPaket?.id == paket.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _pilihPaket(paket),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected ? _orange.withValues(alpha: 0.08) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? _orange : Colors.grey.shade300,
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: isSelected ? _orange : Colors.grey,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      paket.labelPaket,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (paket.keterangan != null &&
                        paket.keterangan!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          paket.keterangan!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                formatRupiah(paket.harga),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _orange,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTarianTile(Map<String, dynamic> t) {
    final id = t['id'].toString();
    final nama = (t['nama_karya'] ?? t['nama_tari'] ?? t['nama'] ?? 'Tarian')
        .toString();
    final isChecked = selectedTarianIds.contains(id);

    return CheckboxListTile(
      value: isChecked,
      onChanged: (_) => _toggleTarian(id),
      title: Text(nama),
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: _orange,
      contentPadding: EdgeInsets.zero,
    );
  }

  Widget _buildRingkasan() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ringkasan Harga',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(selectedPaket!.labelPaket),
              Text(
                formatRupiah(selectedPaket!.harga),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _orange,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Harga tetap, sudah termasuk pilihan tarian di atas.',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
