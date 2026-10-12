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
//
// Ditampilkan sebagai KPI "Pesanan Masuk Hari Ini" (KartuKpi +
// LencanaLive, widgets/dashboard_ui.dart).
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
