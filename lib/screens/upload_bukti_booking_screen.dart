import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../services/booking_payment_service.dart';
import '../services/whatsapp_helper.dart';

// ============================================================
// UPLOAD BUKTI BOOKING (SEWA SANGGAR)
// ============================================================
//
// Dipakai untuk booking sewa sanggar via jadwal (bukan paket
// tarian). Pelanggan upload bukti transfer, statusnya berubah
// jadi "menunggu konfirmasi admin" dengan tanda centang.
// ============================================================

class UploadBuktiBookingScreen extends StatefulWidget {
  final dynamic bookingId;

  const UploadBuktiBookingScreen({super.key, required this.bookingId});

  @override
  State<UploadBuktiBookingScreen> createState() =>
      _UploadBuktiBookingScreenState();
}

class _UploadBuktiBookingScreenState extends State<UploadBuktiBookingScreen> {
  static const Color _orange = Color(0xFFF57C00);
  static const Color _background = Color(0xFFFFFAF4);

  final _service = BookingPaymentService();

  bool isLoading = true;
  bool isUploading = false;
  Map<String, dynamic>? booking;
  Uint8List? buktiBytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => isLoading = true);

    try {
      final data = await _service.getBookingDetail(widget.bookingId);
      if (!mounted) return;
      setState(() {
        booking = data;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat booking: $e')));
    }
  }

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  Future<void> _pilihBukti() async {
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
    if (buktiBytes == null || booking == null) return;

    setState(() => isUploading = true);

    try {
      await _service.uploadBuktiBooking(
        bookingId: widget.bookingId,
        fileBytes: buktiBytes!,
        fileExt: 'jpg',
      );

      await _load();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bukti transfer terkirim. Menunggu konfirmasi admin.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengunggah bukti: $e')));
    } finally {
      if (mounted) setState(() => isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        foregroundColor: Colors.black87,
        title: const Text('Upload Bukti Transfer'),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : booking == null
          ? const Center(child: Text('Booking tidak ditemukan'))
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    final paymentStatus = booking!['payment_status']?.toString() ?? 'unpaid';
    final sudahUpload = paymentStatus != 'unpaid' && paymentStatus != 'failed';
    final sudahDikonfirmasi = paymentStatus == 'paid';
    final namaSanggar =
        (booking!['sanggar'] as Map<String, dynamic>?)?['nama_sanggar']
            ?.toString() ??
        '-';
    final fotoSanggar =
        (booking!['sanggar'] as Map<String, dynamic>?)?['foto_url']
            ?.toString() ??
        '';
    final totalHarga = (booking!['total_harga'] as num?) ?? 0;
    final buktiUrl = booking!['payment_reference']?.toString();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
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
                  Expanded(
                    child: Text(
                      namaSanggar,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (sudahDikonfirmasi)
                    const Icon(
                      Icons.check_circle,
                      color: Colors.green,
                      size: 22,
                    )
                  else if (sudahUpload)
                    const Icon(
                      Icons.pending_outlined,
                      color: Colors.orange,
                      size: 22,
                    )
                  else
                    const Icon(Icons.schedule, color: Colors.grey, size: 22),
                ],
              ),
              if (fotoSanggar.isNotEmpty) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    fotoSanggar,
                    height: 130,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return Container(
                        height: 130,
                        color: Colors.grey.shade100,
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(color: _orange),
                      );
                    },
                    errorBuilder: (_, _, _) => Container(
                      height: 130,
                      color: Colors.grey.shade100,
                      alignment: Alignment.center,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                sudahDikonfirmasi
                    ? 'Pembayaran sudah dikonfirmasi admin'
                    : sudahUpload
                    ? 'Bukti transfer terkirim - menunggu konfirmasi admin'
                    : 'Menunggu pembayaran',
                style: TextStyle(
                  fontSize: 12,
                  color: sudahDikonfirmasi
                      ? Colors.green.shade700
                      : Colors.grey,
                ),
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total Transfer'),
                  Text(
                    formatRupiah(totalHarga),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: _orange,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        _buildWhatsAppCard(),

        const SizedBox(height: 20),

        if (!sudahUpload) ...[
          const Text(
            'Bukti Transfer',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: _pilihBukti,
            child: Container(
              height: 180,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: buktiBytes == null
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.upload_file, color: Colors.grey, size: 32),
                          SizedBox(height: 8),
                          Text('Ketuk untuk pilih foto bukti transfer'),
                        ],
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(buktiBytes!, fit: BoxFit.cover),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (buktiBytes == null || isUploading)
                  ? null
                  : _uploadBukti,
              icon: isUploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check),
              label: Text(
                isUploading ? 'Mengunggah...' : 'Kirim Bukti Transfer',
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
        ] else if (buktiUrl != null && buktiUrl.isNotEmpty) ...[
          const Text(
            'Bukti Transfer',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              buktiUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                height: 180,
                color: Colors.grey.shade100,
                alignment: Alignment.center,
                child: const Text('Bukti transfer tidak dapat ditampilkan'),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildWhatsAppCard() {
    final sanggar = booking!['sanggar'] as Map<String, dynamic>?;
    final nomorPic = WhatsAppHelper.firstAvailable([
      sanggar?['nomor_pic'],
      sanggar?['whatsapp_url'],
    ]);
    final namaSanggar = sanggar?['nama_sanggar']?.toString() ?? 'sanggar';
    final adaNomor = nomorPic != null && nomorPic.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Untuk pembayaran, silakan hubungi WhatsApp sanggar terlebih dahulu.',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: !adaNomor
                  ? null
                  : () => WhatsAppHelper.open(
                      nomor: nomorPic,
                      pesan:
                          'Halo, saya ingin menanyakan pembayaran booking '
                          '$namaSanggar (ID: ${widget.bookingId}).',
                    ),
              icon: const Icon(Icons.chat_outlined),
              label: Text(
                adaNomor
                    ? 'Hubungi $namaSanggar'
                    : 'Nomor WhatsApp belum tersedia',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.green.shade700,
                side: BorderSide(color: Colors.green.shade300),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
