import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/status_pesanan.dart';
import '../services/pesanan_pemusik_service.dart';
import '../services/pesanan_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../utils/harga.dart';
import '../utils/pesan_galat.dart';
import '../widgets/dashboard_ui.dart';
import 'dashboard_sanggar_screen.dart'
    show
        FormTolakPesanan,
        PenampilBuktiTransfer,
        TombolKeputusanPesanan,
        TombolKonfirmasiLunas,
        konfirmasiLunasDialog;

// ============================================================
// PESANAN & BOOKING PEMUSIK
// ============================================================
//
// Dibuka dari Dashboard Pemusik. Pengelola pemusik melihat pesanan
// untuk pemusiknya, memeriksa bukti bayar, lalu menyetujui / menolak
// pesanan yang menunggu (RPC putuskan_pesanan_pemusik), sama dengan
// pengelola sanggar. Komponen keputusan & bukti dipakai bersama
// Dashboard Sanggar.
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

  /// Item yang sedang disetujui / ditolak (tombolnya dinonaktifkan).
  final Set<String> _memproses = {};

  @override
  void initState() {
    super.initState();
    _muat();
  }

  void _info(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(pesan)));
  }

  // ------------------------------------------------------------
  // Keputusan
  // ------------------------------------------------------------

  Future<void> _setujui(Map<String, dynamic> item) async {
    if (item.isExpired ||
        (item.mulaiAcara != null && item.mulaiAcara!.isBefore(DateTime.now()))) {
      _info(
        tr(
          'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
          'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
        ),
      );
      return;
    }
    final tanpaBukti = item.buktiUrl == null;
    final tanggal = item.hariAcara == null
        ? tr('acara ini', 'this event')
        : DateFormat('EEEE, d MMMM y', lokalTanggal).format(item.hariAcara!);

    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Setujui pesanan ini?', 'Approve this order?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Pesanan ${item.kodePesanan} dari '
                    '${item['nama_pemesan'] ?? 'pelanggan'} untuk $tanggal '
                    'akan dikonfirmasi dan pelanggan langsung melihat '
                    'status "Disetujui".',
                'Order ${item.kodePesanan} from '
                    '${item['nama_pemesan'] ?? 'the customer'} for $tanggal '
                    'will be confirmed and the customer will immediately see '
                    'the status "Approved".',
              ),
            ),
            if (tanpaBukti) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.orangeTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  tr(
                    'Pelanggan belum mengunggah bukti transfer.',
                    'The customer has not uploaded a transfer receipt yet.',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.orangeDeep,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Setujui', 'Approve')),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;
    await _putuskan(item, setuju: true);
  }

  Future<void> _tolak(Map<String, dynamic> item) async {
    final alasan = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FormTolakPesanan(item: item),
    );
    if (alasan == null || !mounted) return;
    await _putuskan(item, setuju: false, alasan: alasan);
  }

  Future<void> _putuskan(
    Map<String, dynamic> item, {
    required bool setuju,
    String? alasan,
  }) async {
    final id = item.idItem;
    setState(() => _memproses.add(id));
    try {
      await PesananPemusikService.putuskan(
        itemId: id,
        setuju: setuju,
        alasan: alasan,
      );
      if (!mounted) return;

      // Segarkan dari server, lalu pastikan keputusan benar-benar
      // tercatat sebelum menyatakannya berhasil.
      await _muat();
      if (!mounted) return;
      final diServer = pesanan.where((i) => i.idItem == id).firstOrNull;
      if (galat == null &&
          diServer != null &&
          diServer.keputusan == KeputusanSanggar.menunggu) {
        _info(
          tr(
            'Keputusan belum tercatat di server. Coba lagi.',
            'The decision was not recorded on the server. Please try again.',
          ),
        );
        return;
      }
      _info(
        setuju
            ? tr('Pesanan berhasil disetujui', 'Order approved successfully')
            : tr('Pesanan berhasil ditolak', 'Order rejected successfully'),
      );
    } on PostgrestException catch (e) {
      debugPrint('[PesananPemusik] putuskan gagal: ${e.message} (${e.code})');
      _info(
        e.code == 'PGRST202'
            ? tr(
                'Fitur persetujuan belum aktif di server. Hubungi admin.',
                'The approval feature is not active on the server yet. '
                    'Contact the admin.',
              )
            : e.message,
      );
      // Mis. "sudah diputuskan" dari perangkat lain: samakan tampilan.
      await _muat();
    } on TimeoutException {
      _info(
        tr(
          'Server tidak merespons. Periksa koneksi, lalu coba lagi.',
          'The server is not responding. Check your connection, then try '
              'again.',
        ),
      );
      await _muat();
    } catch (e) {
      _info(
        tr(
          'Keputusan belum tersimpan: ${pesanGalatUmum(e)}',
          'The decision was not saved: ${pesanGalatUmum(e)}',
        ),
      );
    } finally {
      if (mounted) setState(() => _memproses.remove(id));
    }
  }

  /// "Konfirmasi Pembayaran Lunas" (Bayar di Tempat): setelah ini
  /// pelanggan bisa menyelesaikan pesanan lalu memberi ulasan.
  Future<void> _konfirmasiLunas(Map<String, dynamic> item) async {
    final groupId = item['pesanan_group_id']?.toString();
    if (groupId == null || !await konfirmasiLunasDialog(context, item)) return;
    if (!mounted) return;

    final id = item.idItem;
    setState(() => _memproses.add(id));
    try {
      await PesananSanggarService.konfirmasiLunas(groupId);
      await _muat();
      _info(
        tr(
          'Pembayaran ${item.kodePesanan} dicatat lunas',
          'Payment for ${item.kodePesanan} marked as paid',
        ),
      );
    } on PostgrestException catch (e) {
      _info(
        e.code == 'PGRST202'
            ? tr(
                'Konfirmasi lunas belum aktif di server. Hubungi admin.',
                'Payment confirmation is not active on the server yet. '
                    'Contact the admin.',
              )
            : e.message,
      );
    } catch (e) {
      _info(
        tr(
          'Pembayaran belum tercatat: ${pesanGalatUmum(e)}',
          'The payment was not recorded: ${pesanGalatUmum(e)}',
        ),
      );
    } finally {
      if (mounted) setState(() => _memproses.remove(id));
    }
  }

  void _lihatBukti(Map<String, dynamic> item) {
    final url = item.buktiUrl;
    if (url == null) return;
    Navigator.push(
      context,
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, _, _) => PenampilBuktiTransfer(item: item, url: url),
        transitionsBuilder: (_, animasi, _, child) =>
            FadeTransition(opacity: animasi, child: child),
      ),
    );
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
                        _KartuPesanan(
                          item: item,
                          memproses: _memproses.contains(item.idItem),
                          onSetujui: () => _setujui(item),
                          onTolak: () => _tolak(item),
                          onLihatBukti: () => _lihatBukti(item),
                          onKonfirmasiLunas: () => _konfirmasiLunas(item),
                        ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
              ),
            ),
    );
  }
}

class _KartuPesanan extends StatelessWidget {
  const _KartuPesanan({
    required this.item,
    required this.memproses,
    required this.onSetujui,
    required this.onTolak,
    required this.onLihatBukti,
    required this.onKonfirmasiLunas,
  });

  final Map<String, dynamic> item;
  final bool memproses;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;
  final VoidCallback onLihatBukti;
  final VoidCallback onKonfirmasiLunas;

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

          if (item.buktiUrl != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onLihatBukti,
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text(tr('Lihat Bukti Bayar', 'View Payment Receipt')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.orangeDeep,
                  side: const BorderSide(color: AppColors.line),
                  minimumSize: const Size(0, 42),
                ),
              ),
            ),
          ],

          // Keputusan pengelola
          if (item.isExpired ||
              (item.mulaiAcara != null &&
                  item.mulaiAcara!.isBefore(DateTime.now()))) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200, width: 1),
              ),
              child: Text(
                tr(
                  'Waktu pelaksanaan acara telah berlalu atau batas konfirmasi 1x24 jam telah habis. Pesanan otomatis kedaluwarsa.',
                  'The event time has passed or the 24-hour confirmation limit has expired. The order is automatically expired.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ),
          ] else if (item.keputusan == KeputusanSanggar.menunggu) ...[
            const SizedBox(height: 12),
            TombolKeputusanPesanan(
              memproses: memproses,
              onSetujui: onSetujui,
              onTolak: onTolak,
              labelTolak: tr('Tolak Pesanan', 'Reject Order'),
            ),
          ] else if (item.perluKonfirmasiLunas) ...[
            const SizedBox(height: 12),
            TombolKonfirmasiLunas(
              memproses: memproses,
              onPressed: onKonfirmasiLunas,
            ),
          ] else if (item.keputusan == KeputusanSanggar.ditolak &&
              item.alasanTolak != null) ...[
            const SizedBox(height: 10),
            Text(
              tr('Alasan: ${item.alasanTolak}', 'Reason: ${item.alasanTolak}'),
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.inkSoft,
                height: 1.4,
              ),
            ),
          ],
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
