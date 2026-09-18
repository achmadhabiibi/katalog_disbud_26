import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/keranjang_item.dart';
import '../services/keranjang_service.dart';
import '../services/booking_events.dart';
import 'location_picker_screen.dart';
import '../services/whatsapp_helper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  List<Map<String, String>> _kontakSanggarSetelahCheckout = [];

  final _lokasiAcaraController = TextEditingController();
  String _metodePembayaran = 'Bayar di Tempat';
  double? _lokasiLatitude;
  double? _lokasiLongitude;

  @override
  void initState() {
    super.initState();
    _loadProfileLocation();
    _load();
  }

  void _loadProfileLocation() {
    final metadata = Supabase.instance.client.auth.currentUser?.userMetadata;
    final lokasi = metadata?['lokasi_default'];

    if (lokasi is Map) {
      _lokasiAcaraController.text = lokasi['alamat']?.toString() ?? '';
      _lokasiLatitude = double.tryParse(lokasi['latitude']?.toString() ?? '');
      _lokasiLongitude = double.tryParse(lokasi['longitude']?.toString() ?? '');
    }
  }

  Future<void> _pickEventLocation() async {
    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialAddress: _lokasiAcaraController.text.trim().isEmpty
              ? null
              : _lokasiAcaraController.text.trim(),
          initialLatitude: _lokasiLatitude,
          initialLongitude: _lokasiLongitude,
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      _lokasiAcaraController.text = result.address;
      _lokasiLatitude = result.latitude;
      _lokasiLongitude = result.longitude;
    });
  }

  Future<void> _load() async {
    setState(() => isLoading = true);
    try {
      final data = await _service.getKeranjang();
      if (!mounted) return;
      setState(() {
        items = data;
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

  Future<void> _konfirmasiBayarNanti() async {
    if (items.isEmpty || isCreatingOrder) return;

    setState(() => isCreatingOrder = true);

    try {
      // checkout() membuat pesanan dari seluruh isi keranjang,
      // lalu mengosongkan keranjang. Pembayaran tidak dilakukan
      // di aplikasi pada tahap ini.
      final lokasi = _lokasiAcaraController.text.trim();
      if (lokasi.isEmpty) {
        throw Exception('Lokasi acara belum dipilih.');
      }

      final result = await _service.checkout(
        alamatPemesan: lokasi,
        lokasiAcara: lokasi,
        metodePembayaran: _metodePembayaran,
      );

      if (!mounted) return;

      final kontakUnik = <String, Map<String, String>>{};
      for (final item in items) {
        final nomor = item.kontakSanggar?.trim() ?? '';
        final nama = item.namaSanggar.trim().isEmpty
            ? 'Sanggar'
            : item.namaSanggar.trim();
        if (nomor.isNotEmpty) {
          kontakUnik[nomor] = {'nama': nama, 'nomor': nomor};
        }
      }

      setState(() {
        pesananGroup = result;
        _kontakSanggarSetelahCheckout = kontakUnik.values.toList();
        isCreatingOrder = false;
      });

      BookingEvents.notifyBookingChanged();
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
  void dispose() {
    _lokasiAcaraController.dispose();
    super.dispose();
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
                size: 56,
                color: Colors.grey.shade400,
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
            padding: EdgeInsets.zero,
            children: [
              _buildLocationCard(),
              const SizedBox(height: 8),
              _buildOrderSection(),
              const SizedBox(height: 8),
              _buildPaymentInfo(),
              const SizedBox(height: 100),
            ],
          ),
        ),
        _buildBottomBar(),
      ],
    );
  }

  Widget _buildOrderSection() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pesanan',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          ...items.map(_buildItemCard),
        ],
      ),
    );
  }

  Widget _buildItemCard(KeranjangItem item) {
    final isMusic = item.pemusikId != null || item.komunitasId != null;
    final hargaBelumAda = item.harga <= 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 72,
              height: 72,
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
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
                    color: _orangeDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (item.tarian.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.tarian.map((t) => t.namaTarian).join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _inkSoft),
                  ),
                ],
                const SizedBox(height: 7),
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 13,
                      color: Colors.grey.shade600,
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
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (hargaBelumAda)
            const Text(
              'Konfirmasi harga',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: _orangeDark,
              ),
            )
          else
            Text(
              formatRupiah(item.harga),
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 14,
                color: _ink,
              ),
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
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Metode pembayaran',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            Text(
              'Pilih',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _orangeDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _paymentOption(
          value: 'Bayar di Tempat',
          icon: Icons.payments_outlined,
          title: 'Bayar di Tempat',
          subtitle: 'Pembayaran dilakukan langsung kepada sanggar.',
        ),
        const SizedBox(height: 8),
        _paymentOption(
          value: 'Tanya Pembayaran via WhatsApp',
          icon: Icons.chat_outlined,
          title: 'Tanya Pembayaran via WhatsApp',
          subtitle: 'Hubungi sanggar untuk rekening atau metode pembayaran.',
        ),
      ],
    ),
  );

  Widget _paymentOption({
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = _metodePembayaran == value;

    return InkWell(
      onTap: () => setState(() => _metodePembayaran = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
        ),
        child: Row(
          children: [
            Icon(icon, color: _ink, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: _inkSoft,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? _orange : Colors.grey.shade400,
              size: 25,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationCard() {
    final text = _lokasiAcaraController.text.trim();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Lokasi acara',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: _pickEventLocation,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.location_on, color: Colors.green.shade600, size: 23),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        text.isEmpty
                            ? 'Lokasi acara belum dipilih'
                            : 'Lokasi acara',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        text.isEmpty
                            ? 'Pilih lokasi acara menggunakan peta'
                            : text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: text.isEmpty ? _inkSoft : Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: Colors.grey.shade600),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: _pickEventLocation,
              style: OutlinedButton.styleFrom(
                foregroundColor: _ink,
                side: BorderSide(color: Colors.grey.shade300),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                text.isEmpty ? 'Pilih Lokasi di Peta' : 'Ubah Lokasi di Peta',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotice() => const SizedBox.shrink();

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: _ink,
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final bool disabled =
        isCreatingOrder ||
        items.isEmpty ||
        _lokasiAcaraController.text.trim().isEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Total tagihan',
                    style: TextStyle(fontSize: 12.5, color: _ink),
                  ),
                  const SizedBox(height: 2),
                  if (adaHargaMenunggu)
                    const Text(
                      'Menunggu konfirmasi',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _orangeDark,
                      ),
                    )
                  else
                    Text(
                      formatRupiah(totalHarga),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: _orangeDark,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 178,
              height: 50,
              child: ElevatedButton(
                onPressed: disabled ? null : _konfirmasiBayarNanti,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _orange,
                  disabledBackgroundColor: Colors.grey.shade300,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.grey.shade600,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                child: isCreatingOrder
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _metodePembayaran == 'Bayar di Tempat'
                            ? 'Konfirmasi Pesanan'
                            : 'Lanjutkan Pesanan',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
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

              if (_kontakSanggarSetelahCheckout.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _orange.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hubungi Sanggar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Untuk meminta nomor rekening dan konfirmasi pembayaran, hubungi sanggar langsung melalui WhatsApp.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: _inkSoft,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ..._kontakSanggarSetelahCheckout.map((kontak) {
                        final nama = kontak['nama'] ?? 'Sanggar';
                        final nomor = kontak['nomor'];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: OutlinedButton(
                              onPressed: () async {
                                await WhatsAppHelper.open(
                                  nomor: nomor,
                                  pesan:
                                      'Halo $nama, saya baru saja membuat pesanan ${orderCode}. Mohon diinformasikan nomor rekening dan tata cara pembayaran untuk pesanan saya. Terima kasih.',
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _orange,
                                side: const BorderSide(color: _orange),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: Text('Hubungi $nama via WhatsApp'),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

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
