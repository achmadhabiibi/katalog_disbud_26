import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import '../models/status_pesanan.dart';
import '../services/pesanan_pemusik_service.dart';
import '../services/pesanan_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../utils/harga.dart';
import '../utils/pesan_galat.dart';
import '../widgets/dashboard_ui.dart';

// ============================================================
// PESANAN & BOOKING PEMUSIK (baca saja)
// ============================================================
//
// Dibuka dari Dashboard Pemusik. Pengelola pemusik melihat pesanan
// untuk pemusiknya; konfirmasi pembayaran & status tetap wewenang
// Admin Pusat (Admin > Booking Pemusik), sama dengan pengelola sanggar.
// ============================================================

/// Warna (teks, latar) tiap keputusan; merah hanya untuk yang ditolak.
(Color, Color) warnaKeputusanPemusik(KeputusanSanggar k) => switch (k) {
  KeputusanSanggar.menunggu => (
    StatusPesanan.menungguKonfirmasi.color,
    StatusPesanan.menungguKonfirmasi.tint,
  ),
  KeputusanSanggar.disetujui => (
    StatusPesanan.disetujui.color,
    StatusPesanan.disetujui.tint,
  ),
  KeputusanSanggar.selesai => (
    StatusPesanan.selesai.color,
    StatusPesanan.selesai.tint,
  ),
  KeputusanSanggar.ditolak => (AppColors.danger, const Color(0xFFFCEEEE)),
};

class PesananPemusikScreen extends StatefulWidget {
  const PesananPemusikScreen({
    super.key,
    required this.pemusikId,
    required this.namaPemusik,
    this.saringanAwal,
  });

  final String pemusikId;
  final String namaPemusik;

  /// null = semua pesanan.
  final KeputusanSanggar? saringanAwal;

  @override
  State<PesananPemusikScreen> createState() => _PesananPemusikScreenState();
}

class _PesananPemusikScreenState extends State<PesananPemusikScreen> {
  bool loading = true;
  String? galat;
  List<Map<String, dynamic>> pesanan = [];
  late KeputusanSanggar? saringan = widget.saringanAwal;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    if (!mounted) return;
    setState(() {
      loading = pesanan.isEmpty;
      galat = null;
    });
    try {
      final data = await PesananPemusikService.muat(widget.pemusikId);
      if (!mounted) return;
      setState(() {
        pesanan = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        galat = pesanGalatUmum(e);
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tampil = saringan == null
        ? pesanan
        : pesanan.where((i) => i.keputusan == saringan).toList();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        title: Text(
          tr('Pesanan & Booking', 'Orders & Bookings'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.orange),
            )
          : RefreshIndicator(
              color: AppColors.orange,
              onRefresh: _muat,
              child: LayoutBuilder(
                builder: (context, box) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: paddingDashboard(box.maxWidth, atas: 4, bawah: 40),
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: PilihanSegmen<KeputusanSanggar?>(
                        pilihan: const [null, ...KeputusanSanggar.values],
                        terpilih: saringan,
                        label: (k) {
                          final jumlah = k == null
                              ? pesanan.length
                              : pesanan.where((i) => i.keputusan == k).length;
                          return '${k?.labelPendek ?? tr('Semua', 'All')} '
                              '($jumlah)';
                        },
                        onPilih: (k) => setState(() => saringan = k),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (galat != null)
                      _Info(
                        ikon: Icons.cloud_off_rounded,
                        teks: tr(
                          'Pesanan gagal dimuat: $galat',
                          'Orders failed to load: $galat',
                        ),
                      )
                    else if (tampil.isEmpty)
                      _Info(
                        ikon: Icons.inbox_outlined,
                        teks: pesanan.isEmpty
                            ? tr(
                                'Belum ada pesanan untuk ${widget.namaPemusik}.',
                                'No orders for ${widget.namaPemusik} yet.',
                              )
                            : tr(
                                'Tidak ada pesanan dengan status ini.',
                                'No orders with this status.',
                              ),
                      )
                    else
                      for (final item in tampil) ...[
                        _KartuPesanan(item: item),
                        const SizedBox(height: 10),
                      ],
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        'Konfirmasi pembayaran dan perubahan status pesanan '
                            'dilakukan Admin Dinas.',
                        'Payment confirmation and order status changes are '
                            'handled by the Culture Office admin.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _KartuPesanan extends StatelessWidget {
  const _KartuPesanan({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final karya = item['karya'] as Map<String, dynamic>?;
    final judul = karya?['judul_karya']?.toString().trim() ?? '';
    final (warna, latar) = warnaKeputusanPemusik(item.keputusan);
    final hari = item.hariAcara;
    final harga = hargaValid(item['harga']);
    final lokasi = item['lokasi_acara']?.toString().trim() ?? '';
    final telepon = item['nomor_telepon']?.toString().trim() ?? '';
    final dipesan = item.dipesanPada;

    return KartuDashboard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  judul.isEmpty
                      ? tr('Jasa pemusik', 'Musician service')
                      : judul,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: latar,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  item.keputusan.labelPendek,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: warna,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${item['nama_pemesan'] ?? tr('Pemesan', 'Booker')}'
            '${item.kodePesanan == '-' ? '' : ' · ${item.kodePesanan}'}',
            style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 10),
          _Baris(
            Icons.event_rounded,
            hari == null
                ? tr('Tanggal acara belum diatur', 'Event date not set')
                : '${DateFormat('EEE, d MMM y', lokalTanggal).format(hari)}'
                      ' · ${item.jamTampil}',
          ),
          if (lokasi.isNotEmpty) _Baris(Icons.place_outlined, lokasi),
          if (telepon.isNotEmpty) _Baris(Icons.phone_outlined, telepon),
          _Baris(Icons.payments_outlined, item.statusPembayaran),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  dipesan == null
                      ? ''
                      : tr(
                          'Dipesan ${labelDipesan(dipesan)}',
                          'Booked ${labelDipesan(dipesan)}',
                        ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
              Text(
                harga == null
                    ? tr('Harga dikonfirmasi', 'Price to confirm')
                    : IndonesianCurrencyFormatter.format(harga),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.orangeDeep,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Baris extends StatelessWidget {
  const _Baris(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 15, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(fontSize: 12.5, color: AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    return KartuDashboard(
      child: Column(
        children: [
          Icon(ikon, size: 36, color: AppColors.muted),
          const SizedBox(height: 10),
          Text(
            teks,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.inkSoft,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
