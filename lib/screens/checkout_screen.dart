import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/keranjang_item.dart';
import '../services/keranjang_service.dart';
import '../services/booking_events.dart';
import 'location_picker_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/localized_text.dart';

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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal memuat keranjang', 'Failed to load cart')}: $e',
          ),
        ),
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
      return DateFormat(
        'EEEE, d MMMM y',
        Localizations.localeOf(context).toString(),
      ).format(tanggal);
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
        throw Exception(
          t(
            context,
            'Lokasi acara belum dipilih.',
            'Event location has not been selected.',
          ),
        );
      }

      final result = await _service.checkout(
        alamatPemesan: lokasi,
        lokasiAcara: lokasi,
        metodePembayaran: _metodePembayaran,
      );

      if (!mounted) return;

      setState(() {
        pesananGroup = result;
        isCreatingOrder = false;
      });

      BookingEvents.notifyBookingChanged();
    } catch (e) {
      if (!mounted) return;
      setState(() => isCreatingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal membuat pesanan', 'Failed to create order')}: $e',
          ),
        ),
      );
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
        SnackBar(
          content: Text(
            t(
              context,
              'Bukti transfer terkirim. Menunggu konfirmasi admin.',
              'Transfer proof sent. Waiting for admin confirmation.',
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal mengunggah bukti', 'Failed to upload proof')}: $e',
          ),
        ),
      );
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
        title: Text(
          t(context, 'Checkout', 'Checkout'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: isLoading
          ? Center(child: CircularProgressIndicator(color: _orange))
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
              Text(
                t(context, 'Keranjang masih kosong', 'Your cart is empty'),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                t(
                  context,
                  'Tambahkan pesanan terlebih dahulu sebelum checkout.',
                  'Add an order before checking out.',
                ),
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            children: [
              _sectionTitle(t(context, 'LOKASI ACARA', 'EVENT LOCATION')),
              _buildLocationCard(),
              const SizedBox(height: 16),
              _sectionTitle(
                t(context, 'KONFIRMASI PESANAN', 'ORDER CONFIRMATION'),
              ),
              ...items.map(_buildItemCard),
              const SizedBox(height: 6),
              _buildPaymentInfo(),
              const SizedBox(height: 16),
              _buildNotice(),
            ],
          ),
        ),
        _buildBottomBar(),
      ],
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
                      ? t(context, 'Pemesanan musik', 'Music booking')
                      : t(
                          context,
                          'Paket {n} Tarian',
                          'Dance package ({n} dances)',
                        ).replaceAll('{n}', item.jumlahTarian.toString()),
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
                  child: Text(
                    t(context, 'Konfirmasi harga', 'Price confirmation'),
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
    padding: const EdgeInsets.all(18),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t(context, 'METODE PEMBAYARAN', 'PAYMENT METHOD'),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        const SizedBox(height: 10),
        _paymentOption(
          value: 'Bayar di Tempat',
          icon: Icons.payments_outlined,
          title: t(context, 'Bayar di Tempat', 'Pay on Site'),
          subtitle: t(
            context,
            'Pembayaran dilakukan langsung sesuai kesepakatan dengan sanggar.',
            'Payment will be made directly according to the agreement with the studio.',
          ),
        ),
        const SizedBox(height: 8),
        _paymentOption(
          value: 'Tanya Pembayaran via WhatsApp',
          icon: Icons.chat_outlined,
          title: t(
            context,
            'Tanya Pembayaran via WhatsApp',
            'Ask About Payment via WhatsApp',
          ),
          subtitle: t(
            context,
            'Setelah pesanan dibuat, hubungi sanggar untuk rekening atau metode pembayaran lain.',
            'After the order is created, contact the studio for bank details or other payment methods.',
          ),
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
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _metodePembayaran = value),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: selected ? _background : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? _orange : _cardBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: _orangeDark),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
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
              color: selected ? _orange : Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationCard() {
    final text = _lokasiAcaraController.text.trim();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.location_on_outlined,
                  color: _orangeDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t(context, 'Lokasi Acara', 'Event Location'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text.isEmpty
                ? t(
                    context,
                    'Belum ada lokasi. Pilih lokasi acara di peta.',
                    'No location yet. Choose the event location on the map.',
                  )
                : text,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: text.isEmpty ? _inkSoft : _ink,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pickEventLocation,
              icon: const Icon(Icons.map_outlined),
              label: Text(
                text.isEmpty
                    ? t(
                        context,
                        'Pilih Lokasi di Peta',
                        'Choose Location on Map',
                      )
                    : t(context, 'Ubah Lokasi Acara', 'Change Event Location'),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t(
              context,
              'Lokasi default dari Profil akan otomatis dipakai. Untuk acara di gedung/tempat lain, ubah lokasi di sini.',
              'Your default Profile location will be used automatically. For events at another venue, change the location here.',
            ),
            style: TextStyle(fontSize: 11.5, height: 1.4, color: _inkSoft),
          ),
        ],
      ),
    );
  }

  Widget _buildNotice() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _cardBorder),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.verified_user_outlined,
          size: 19,
          color: Colors.green.shade700,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            t(
              context,
              'Dengan menekan tombol konfirmasi, pesanan akan dibuat dan masuk ke Riwayat Pesanan.',
              'By tapping confirm, the order will be created and added to Order History.',
            ),
            style: TextStyle(fontSize: 11.5, height: 1.45, color: _inkSoft),
          ),
        ),
      ],
    ),
  );

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 15, 20, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  t(context, 'Total Pesanan', 'Order Total'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _inkSoft,
                  ),
                ),
                if (adaHargaMenunggu)
                  Text(
                    t(context, 'Menunggu konfirmasi', 'Awaiting confirmation'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: _orangeDark,
                    ),
                  )
                else
                  Text(
                    formatRupiah(totalHarga),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: _orangeDark,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 13),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: isCreatingOrder
                      ? null
                      : const LinearGradient(
                          colors: [_orange, _orangeDark],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                  color: isCreatingOrder ? Colors.grey.shade300 : null,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: isCreatingOrder ? null : _konfirmasiBayarNanti,
                    child: Center(
                      child: isCreatingOrder
                          ? SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  t(
                                    context,
                                    'Konfirmasi & Bayar Nanti',
                                    'Confirm & Pay Later',
                                  ),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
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
                  color: Colors.orange.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check_rounded, size: 44, color: _orangeDark),
              ),
              const SizedBox(height: 18),
              Text(
                t(context, 'Pesanan Berhasil!', 'Order Successful!'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t(
                  context,
                  'Pesananmu sudah tercatat. Pembayaran dapat dilakukan nanti sesuai konfirmasi penyedia jasa.',
                  'Your order has been recorded. Payment can be made later according to the service provider’s confirmation.',
                ),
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
                    Text(
                      t(context, 'KODE PESANAN', 'ORDER CODE'),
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
              const SizedBox(height: 16),

              // ==================================================
              // LOKASI ACARA TETAP DITAMPILKAN SETELAH CHECKOUT
              // ==================================================
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t(context, 'LOKASI ACARA', 'EVENT LOCATION'),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: _inkSoft,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 18,
                          color: _orangeDark,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _lokasiAcaraController.text.trim().isEmpty
                                ? t(
                                    context,
                                    'Lokasi acara belum tersedia.',
                                    'Event location is not available.',
                                  )
                                : _lokasiAcaraController.text.trim(),
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: _ink,
                            ),
                          ),
                        ),
                      ],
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
                      Expanded(
                        child: Text(
                          t(
                            context,
                            'Bukti transfer sudah diterima. Admin akan mengonfirmasi pesananmu.',
                            'Transfer proof has been received. An admin will confirm your order.',
                          ),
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
                _sectionTitle(t(context, 'BUKTI TRANSFER', 'TRANSFER PROOF')),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    t(
                      context,
                      'Kalau sudah melakukan pembayaran, kamu bisa mengunggah bukti transfer di sini.',
                      'If you have already made the payment, you can upload the transfer proof here.',
                    ),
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
                              Text(
                                t(
                                  context,
                                  'Ketuk untuk pilih foto bukti transfer',
                                  'Tap to choose a transfer proof photo',
                                ),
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
                                  decoration: BoxDecoration(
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
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_upload_outlined),
                    label: Text(
                      isUploading
                          ? t(context, 'Mengunggah...', 'Uploading...')
                          : t(
                              context,
                              'Kirim Bukti Transfer',
                              'Send Transfer Proof',
                            ),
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
              Text(
                t(
                  context,
                  'Pesanan sudah masuk ke Riwayat Pesanan. Kamu bisa kembali ke beranda atau mengunggah bukti pembayaran nanti.',
                  'The order has been added to Order History. You can return home or upload payment proof later.',
                ),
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
                  label: Text(
                    t(context, 'Kembali ke Beranda', 'Back to Home'),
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
