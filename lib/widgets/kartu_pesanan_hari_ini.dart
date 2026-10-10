import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/booking_service.dart';

// ============================================================
// "PESANAN HARI INI" (DASHBOARD ADMIN PUSAT & PENGELOLA SANGGAR)
// ============================================================
//
// PesananHariIni menyimpan jumlah yang hidup: dimuat sekali, bertambah
// setiap INSERT pesanan baru (Realtime), dimuat ulang saat langganan
// tersambung (ulang) agar pesanan yang terlewat ikut terhitung, dan
// kembali dihitung saat berganti hari. Pemiliknya (State dashboard)
// wajib memanggil dispose() untuk melepas channel Realtime.
// ============================================================

class PesananHariIni extends ChangeNotifier {
  /// Tanpa [sanggarId]: semua pesanan (Admin Pusat).
  PesananHariIni({this.sanggarId}) {
    _muat();
    _channel = _service.dengarPesananBaru(
      sanggarId: sanggarId,
      onPesananBaru: _tambah,
      onStatus: _ubahStatus,
    );
    _jadwalkanGantiHari();
  }

  final String? sanggarId;
  final _service = BookingService();
  RealtimeChannel? _channel;
  Timer? _gantiHari;
  bool _dibuang = false;

  /// Naik setiap pesanan baru masuk; lihat [_muat].
  int _versi = 0;

  /// null = belum dimuat (atau gagal dimuat).
  int? jumlah;
  bool tersambung = false;

  static bool _hariIni(DateTime waktu) {
    final now = DateTime.now();
    return waktu.year == now.year &&
        waktu.month == now.month &&
        waktu.day == now.day;
  }

  Future<void> _muat() async {
    final versi = _versi;
    try {
      final hasil = await _service.getJumlahPesananHariIni(
        sanggarId: sanggarId,
      );
      if (_dibuang) return;
      // Pesanan masuk selama memuat: hasil mungkin belum memuatnya,
      // jadi hitung ulang alih-alih menimpa angka yang sudah naik.
      if (versi != _versi) {
        _muat();
        return;
      }
      jumlah = hasil;
      notifyListeners();
    } catch (e) {
      debugPrint('[PesananHariIni] gagal dimuat: $e');
    }
  }

  void _tambah(DateTime? dibuat) {
    if (_dibuang || (dibuat != null && !_hariIni(dibuat))) return;
    _versi++;
    jumlah = (jumlah ?? 0) + 1;
    notifyListeners();
  }

  void _ubahStatus(bool aktif) {
    if (_dibuang) return;
    if (aktif) _muat();
    if (aktif == tersambung) return;
    tersambung = aktif;
    notifyListeners();
  }

  void _jadwalkanGantiHari() {
    final now = DateTime.now();
    final besok = DateTime(now.year, now.month, now.day + 1);
    _gantiHari = Timer(besok.difference(now) + const Duration(seconds: 1), () {
      jumlah = 0;
      notifyListeners();
      _muat();
      _jadwalkanGantiHari();
    });
  }

  @override
  void dispose() {
    _dibuang = true;
    _gantiHari?.cancel();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }
}

class KartuPesananHariIni extends StatelessWidget {
  const KartuPesananHariIni({
    super.key,
    required this.data,
    required this.keterangan,
    this.aksen = const Color(0xFFB85D19),
    this.tinta = const Color(0xFF1C1917),
    this.redup = const Color(0xFF6B645C),
    this.garis = const Color(0xFFE8E2D9),
  });

  final PesananHariIni data;

  /// Contoh: 'Checkout dari semua sanggar & pemusik'.
  final String keterangan;

  final Color aksen;
  final Color tinta;
  final Color redup;
  final Color garis;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: garis),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      // Hanya kartu ini yang dibangun ulang saat angkanya berubah.
      child: ListenableBuilder(
        listenable: data,
        builder: (context, _) => Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: aksen.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.receipt_long_rounded, color: aksen, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Pesanan Hari Ini',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tinta,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _LencanaLive(aktif: data.tersambung, redup: redup),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    keterangan,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: redup, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, animasi) => ScaleTransition(
                scale: animasi,
                child: FadeTransition(opacity: animasi, child: child),
              ),
              child: Text(
                data.jumlah?.toString() ?? '–',
                key: ValueKey(data.jumlah),
                style: TextStyle(
                  color: aksen,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LencanaLive extends StatelessWidget {
  const _LencanaLive({required this.aktif, required this.redup});

  final bool aktif;
  final Color redup;

  static const _hijau = Color(0xFF15803D);

  @override
  Widget build(BuildContext context) {
    final warna = aktif ? _hijau : redup;
    return Tooltip(
      message: aktif
          ? 'Pesanan baru langsung terhitung'
          : 'Menghubungkan pembaruan otomatis',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            Text(
              aktif ? 'LIVE' : 'MENYAMBUNG',
              style: TextStyle(
                color: warna,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
