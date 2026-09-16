import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/keranjang_item.dart';
import '../services/keranjang_service.dart';
import '../services/booking_events.dart';
import '../services/whatsapp_helper.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const Color _orange = Color(0xFFF57C00);
  static const Color _orangeDark = Color(0xFFC55A00);
  static const Color _background = Color(0xFFFFFAF4);
  static const Color _ink = Color(0xFF231A12);
  static const Color _inkSoft = Color(0xFF8A7B6C);
  static const Color _cardBorder = Color(0xFFF0E6D8);

  final _service = KeranjangService();

  bool isLoading = true;
  bool isCreatingOrder = false;
  bool isUploading = false;
  List<KeranjangItem> items = [];
  Uint8List? buktiBytes;
  Map<String, dynamic>? pesananGroup;

  final _namaController = TextEditingController();
  final _teleponController = TextEditingController();
  final _alamatController = TextEditingController();
  String _metodePembayaran = 'Bayar di Tempat';

  @override
  void initState() {
    super.initState();
    final user = Supabase.instance.client.auth.currentUser;
    final metadata = user?.userMetadata ?? const <String, dynamic>{};

    _namaController.text =
        metadata['nama']?.toString() ??
        metadata['full_name']?.toString() ??
        metadata['name']?.toString() ??
        '';
    _teleponController.text = metadata['nomor_telepon']?.toString() ?? '';
    _alamatController.text = metadata['alamat_pemesanan']?.toString() ?? '';

    _load();
  }

  @override
  void dispose() {
    _namaController.dispose();
    _teleponController.dispose();
    _alamatController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => isLoading = true);
    try {
      final data = await _service.getKeranjang();
      if (!mounted) return;
      setState(() {
        items = data;
        if (_namaController.text.trim().isEmpty && data.isNotEmpty) {
          _namaController.text = data.first.namaPemesan?.trim() ?? '';
        }
        if (_teleponController.text.trim().isEmpty && data.isNotEmpty) {
          _teleponController.text = data.first.nomorTelepon?.trim() ?? '';
        }
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat keranjang: $e')));
    }
  }

  Future<void> _simpanDataCheckout() async {
    await Supabase.instance.client.auth.updateUser(
      UserAttributes(
        data: {
          'nama': _namaController.text.trim(),
          'nomor_telepon': _teleponController.text.trim(),
          'alamat_pemesanan': _alamatController.text.trim(),
        },
      ),
    );
  }

  Future<void> _editAlamat() async {
    final nama = TextEditingController(text: _namaController.text);
    final telepon = TextEditingController(text: _teleponController.text);
    final alamat = TextEditingController(text: _alamatController.text);

    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ubah data pemesanan'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nama,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nama pemesan',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: telepon,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nomor WhatsApp',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: alamat,
                maxLines: 5,
                autofocus: _alamatController.text.trim().isEmpty,
                decoration: const InputDecoration(
                  labelText: 'Alamat lengkap',
                  hintText:
                      'Nama jalan, nomor rumah, kecamatan, kota, provinsi',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, [
              nama.text.trim(),
              telepon.text.trim(),
              alamat.text.trim(),
            ]),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    nama.dispose();
    telepon.dispose();
    alamat.dispose();

    if (result != null && result.length == 3) {
      setState(() {
        _namaController.text = result[0];
        _teleponController.text = result[1];
        _alamatController.text = result[2];
      });
    }
  }

  String? get _kontakSanggar {
    for (final item in items) {
      if (item.kontakSanggar != null && item.kontakSanggar!.trim().isNotEmpty) {
        return item.kontakSanggar;
      }
    }
    return null;
  }

  String? get _namaSanggarUntukWa {
    for (final item in items) {
      if (item.kontakSanggar != null && item.kontakSanggar!.trim().isNotEmpty) {
        return item.namaSanggar;
      }
    }
    return null;
  }

  Future<void> _hubungiSanggar() async {
    final nomor = _kontakSanggar;
    if (nomor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor WhatsApp sanggar belum tersedia.')),
      );
      return;
    }

    final kode = pesananGroup?['order_code']?.toString() ?? '-';
    final pesan =
        'Halo ${_namaSanggarUntukWa ?? 'Sanggar'}, saya ingin menanyakan pembayaran '
        'pesanan $kode. Mohon informasi nomor rekening atau metode pembayaran '
        'yang tersedia. Terima kasih.';

    final opened = await WhatsAppHelper.open(nomor: nomor, pesan: pesan);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('WhatsApp tidak dapat dibuka.')),
      );
    }
  }

  String formatRupiah(num value) => NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  ).format(value);

  String _formatTanggal(DateTime tanggal) {
    try {
      return DateFormat('EEEE, d MMMM y', 'id_ID').format(tanggal);
    } catch (_) {
      return '${tanggal.day}/${tanggal.month}/${tanggal.year}';
    }
  }

  double get totalHarga => items.fold(0, (sum, item) => sum + item.harga);
  bool get adaHargaMenunggu => items.any((item) => item.harga <= 0);

  BoxDecoration _cardDecoration() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: _cardBorder),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.035),
        blurRadius: 18,
        offset: const Offset(0, 8),
      ),
    ],
  );

  Future<void> _buatPesanan() async {
    if (items.isEmpty || isCreatingOrder) return;

    if (_namaController.text.trim().isEmpty ||
        _teleponController.text.trim().isEmpty ||
        _alamatController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Lengkapi nama, nomor WhatsApp, dan alamat terlebih dahulu.',
          ),
        ),
      );
      return;
    }

    setState(() => isCreatingOrder = true);

    try {
      await _simpanDataCheckout();

      final result = await _service.checkout(
        alamatPemesan: _alamatController.text.trim(),
        metodePembayaran: _metodePembayaran,
      );

      if (!mounted) return;

      setState(() {
        pesananGroup = result;
        isCreatingOrder = false;
      });

      BookingEvents.notifyBookingChanged();

      if (_metodePembayaran == 'Hubungi Sanggar via WhatsApp') {
        await _hubungiSanggar();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => isCreatingOrder = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal membuat pesanan: $e')));
    }
  }

  Future<void> _pilihBuktiTransfer() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );

    if (file == null) return;

    final bytes = await file.readAsBytes();
    if (!mounted) return;

    setState(() => buktiBytes = bytes);
  }

  Future<void> _uploadBukti() async {
    if (buktiBytes == null || pesananGroup == null || isUploading) return;

    setState(() => isUploading = true);

    try {
      await _service.uploadBuktiTransfer(
        pesananGroupId: pesananGroup!['id'],
        fileBytes: buktiBytes!,
        fileExt: 'jpg',
      );

      if (!mounted) return;

      setState(() {
        isUploading = false;
        pesananGroup = {...pesananGroup!, 'status': 'menunggu_konfirmasi'};
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bukti transfer terkirim. Menunggu konfirmasi admin.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => isUploading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengunggah bukti: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _ink,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Checkout',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : pesananGroup != null
          ? _buildSuccess()
          : _buildReview(),
    );
  }

  Widget _buildReview() {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shopping_cart_outlined,
                size: 64,
                color: Colors.orange.shade200,
              ),
              const SizedBox(height: 14),
              const Text(
                'Keranjang masih kosong',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tambahkan pesanan terlebih dahulu sebelum checkout.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _inkSoft),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            children: [
              _buildAddressCard(),
              const SizedBox(height: 12),
              _sectionTitle('DETAIL PESANAN'),
              ...items.map(_buildItemCard),
              const SizedBox(height: 2),
              _buildPaymentInfo(),
              const SizedBox(height: 12),
              _buildTotalCard(),
              const SizedBox(height: 10),
              const Text(
                'Belum ada promo atau potongan harga untuk pemesanan saat ini.',
                style: TextStyle(fontSize: 11.5, color: _inkSoft),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        _buildBottomBar(),
      ],
    );
  }

  Widget _buildAddressCard() {
    final user = Supabase.instance.client.auth.currentUser;
    final nama = _namaController.text.trim().isEmpty
        ? (user?.email ?? 'Pengguna')
        : _namaController.text.trim();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.location_on_rounded,
                  color: Colors.green.shade700,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Alamat Pemesanan',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                ),
              ),
              TextButton(onPressed: _editAlamat, child: const Text('Ubah')),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            nama,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          if (_teleponController.text.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              _teleponController.text.trim(),
              style: const TextStyle(fontSize: 12, color: _inkSoft),
            ),
          ],
          const SizedBox(height: 5),
          Text(
            _alamatController.text.trim().isEmpty
                ? 'Alamat belum diisi'
                : _alamatController.text.trim(),
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: _alamatController.text.trim().isEmpty
                  ? _orangeDark
                  : _inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: _ink,
      ),
    ),
  );

  Widget _buildItemCard(KeranjangItem item) {
    final isMusic = item.pemusikId != null || item.komunitasId != null;
    final hargaBelumAda = item.harga <= 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: SizedBox(
              width: 58,
              height: 58,
              child:
                  item.fotoSanggarUrl != null &&
                      item.fotoSanggarUrl!.trim().isNotEmpty
                  ? Image.network(
                      item.fotoSanggarUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          _placeholder(),
                    )
                  : _placeholder(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.namaSanggar,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isMusic
                      ? 'Pemesanan musik'
                      : 'Paket ${item.jumlahTarian} Tarian',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _orangeDark,
                  ),
                ),
                if (item.tarian.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.tarian.map((t) => t.namaTarian).join(', '),
                    style: const TextStyle(fontSize: 11.5, color: _inkSoft),
                  ),
                ],
                const SizedBox(height: 7),
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      size: 13,
                      color: _inkSoft,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _formatTanggal(item.tanggalAcara),
                        style: const TextStyle(fontSize: 11.5, color: _inkSoft),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 13,
                      color: _inkSoft,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        item.lokasiAcara,
                        style: const TextStyle(fontSize: 11.5, color: _inkSoft),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (hargaBelumAda)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Konfirmasi harga',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _orangeDark,
                    ),
                  ),
                )
              else
                Text(
                  formatRupiah(item.harga),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                    color: _ink,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _placeholder() => Container(
    color: const Color(0xFFFFE3C2),
    child: const Icon(
      Icons.theater_comedy_rounded,
      color: _orangeDark,
      size: 24,
    ),
  );

  Widget _buildPaymentInfo() => Container(
    padding: const EdgeInsets.all(16),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.payments_outlined, color: _orangeDark, size: 21),
            SizedBox(width: 10),
            Text(
              'Metode Pembayaran',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _paymentOption(
          value: 'Bayar di Tempat',
          title: 'Bayar di Tempat',
          subtitle: 'Pembayaran dilakukan saat acara berlangsung.',
          icon: Icons.handshake_outlined,
        ),
        const SizedBox(height: 8),
        _paymentOption(
          value: 'Hubungi Sanggar via WhatsApp',
          title: 'Tanya Pembayaran via WhatsApp',
          subtitle:
              'Hubungi sanggar untuk meminta nomor rekening atau metode pembayaran lainnya.',
          icon: Icons.chat_outlined,
        ),
      ],
    ),
  );

  Widget _paymentOption({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = _metodePembayaran == value;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _metodePembayaran = value),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? Colors.orange.shade50 : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? _orange : Colors.grey.shade200,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? _orangeDark : _inkSoft, size: 22),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.2,
                      height: 1.35,
                      color: _inkSoft,
                    ),
                  ),
                ],
              ),
            ),
            Radio<String>(
              value: value,
              groupValue: _metodePembayaran,
              onChanged: (v) {
                if (v != null) setState(() => _metodePembayaran = v);
              },
              activeColor: _orange,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotalCard() => Container(
    padding: const EdgeInsets.all(16),
    decoration: _cardDecoration(),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Subtotal',
              style: TextStyle(fontSize: 12.5, color: _inkSoft),
            ),
            Text(
              adaHargaMenunggu
                  ? 'Menunggu konfirmasi'
                  : formatRupiah(totalHarga),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const Divider(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Total',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            Text(
              adaHargaMenunggu
                  ? 'Menunggu konfirmasi'
                  : formatRupiah(totalHarga),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: _orangeDark,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _buildNotice() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _cardBorder),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.verified_user_outlined, size: 19, color: Colors.green),
        SizedBox(width: 9),
        Expanded(
          child: Text(
            'Pesanan akan masuk ke Riwayat Pesanan dan menunggu konfirmasi sanggar.',
            style: TextStyle(fontSize: 11.5, height: 1.45, color: _inkSoft),
          ),
        ),
      ],
    ),
  );

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Total Tagihan',
                    style: TextStyle(fontSize: 11.5, color: _inkSoft),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    adaHargaMenunggu
                        ? 'Menunggu konfirmasi'
                        : formatRupiah(totalHarga),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: _orangeDark,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: isCreatingOrder ? null : _buatPesanan,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _orange,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: isCreatingOrder
                      ? const SizedBox(
                          width: 21,
                          height: 21,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Pesan Sekarang',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccess() {
    final orderCode =
        pesananGroup?['order_code']?.toString().trim().isNotEmpty == true
        ? pesananGroup!['order_code'].toString()
        : pesananGroup?['id']?.toString() ?? '-';

    final sudahUpload =
        pesananGroup?['status']?.toString() == 'menunggu_konfirmasi';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(22, 30, 22, 24),
          decoration: _cardDecoration(),
          child: Column(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 44,
                  color: Colors.green.shade700,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Pesanan Berhasil!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Pesananmu sudah tercatat. Pembayaran dapat dilakukan nanti sesuai konfirmasi penyedia jasa.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.5, color: _inkSoft),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: _background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    const Text(
                      'KODE PESANAN',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: _inkSoft,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      orderCode,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: _orangeDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ==================================================
              // BUKTI TRANSFER TETAP ADA
              // ==================================================
              if (sudahUpload)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: Colors.green.shade700,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Bukti transfer sudah diterima. Admin akan mengonfirmasi pesananmu.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                _sectionTitle('BUKTI TRANSFER'),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Kalau sudah melakukan pembayaran, kamu bisa mengunggah bukti transfer di sini.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.45,
                      color: _inkSoft,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: _pilihBuktiTransfer,
                  child: Container(
                    height: 180,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: buktiBytes == null ? _cardBorder : _orange,
                        width: buktiBytes == null ? 1 : 1.6,
                      ),
                    ),
                    child: buktiBytes == null
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: _background,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.upload_file_rounded,
                                  color: _orange,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Ketuk untuk pilih foto bukti transfer',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _inkSoft,
                                ),
                              ),
                            ],
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(17),
                                child: Image.memory(
                                  buktiBytes!,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                right: 10,
                                top: 10,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: buktiBytes == null || isUploading
                        ? null
                        : _uploadBukti,
                    icon: isUploading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_upload_outlined),
                    label: Text(
                      isUploading ? 'Mengunggah...' : 'Kirim Bukti Transfer',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _orange,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      disabledForegroundColor: Colors.grey.shade600,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 18),
              const Text(
                'Pesanan sudah masuk ke Riwayat Pesanan. Kamu bisa kembali ke beranda atau mengunggah bukti pembayaran nanti.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.45, color: _inkSoft),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.popUntil(context, (route) => route.isFirst);
                  },
                  icon: const Icon(Icons.home_rounded),
                  label: const Text(
                    'Kembali ke Beranda',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _orange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
