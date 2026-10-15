import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';

// ============================================================
// LAPORAN PESANAN (EXPORT CSV ADMIN PUSAT)
// ============================================================
//
// Satu baris per transaksi dari dua sumber:
//   * pesanan_item  -- checkout keranjang (sanggar, pemusik, komunitas);
//                      satu pesanan berisi beberapa vendor menjadi
//                      beberapa baris dengan ID Pesanan yang sama.
//   * booking_sanggar -- sewa jadwal sanggar.
//
// Email pelanggan hanya ada di auth.users, dibaca lewat RPC
// admin_email_pengguna (migrasi 20261013000000). Bila RPC belum
// dipasang, kolom kontak tetap berisi nomor telepon.
//
// CSV ditulis UTF-8 dengan BOM supaya Excel membaca huruf non-ASCII
// dengan benar. Nominal ditulis angka polos agar bisa dijumlahkan.
// ============================================================

enum JenisVendor { sanggar, pemusik, komunitas }

class BarisLaporan {
  const BarisLaporan({
    required this.idPesanan,
    required this.tanggal,
    required this.pelanggan,
    required this.kontak,
    required this.jenis,
    required this.vendor,
    required this.paket,
    required this.nominal,
    required this.status,
  });

  final String idPesanan;
  final DateTime? tanggal;
  final String pelanggan;
  final String kontak;
  final JenisVendor jenis;
  final String vendor;
  final String paket;
  final double nominal;
  final String status;
}

class LaporanPesanan {
  const LaporanPesanan(this.baris);

  /// Terbaru lebih dulu.
  final List<BarisLaporan> baris;

  bool get kosong => baris.isEmpty;
  int get jumlah => baris.length;
  double get totalNominal => baris.fold(0, (s, b) => s + b.nominal);
  int jumlahJenis(JenisVendor jenis) =>
      baris.where((b) => b.jenis == jenis).length;

  /// "laporan-pesanan-2026-10-13.csv" / "order-report-2026-10-13.csv".
  static String namaBerkas(DateTime waktu) =>
      '${tr('laporan-pesanan', 'order-report')}-'
      '${DateFormat('yyyy-MM-dd').format(waktu)}.csv';

  Uint8List keCsv() {
    final buffer = StringBuffer()
      ..write('﻿')
      ..write(
        _baris([
          tr('ID Pesanan', 'Order ID'),
          tr('Tanggal Transaksi', 'Transaction Date'),
          tr('Nama Pelanggan', 'Customer Name'),
          tr('Email / Kontak', 'Email / Contact'),
          tr('Jenis', 'Type'),
          tr('Nama Vendor', 'Vendor Name'),
          tr('Paket Layanan', 'Service Package'),
          tr('Nominal (Rp)', 'Amount (Rp)'),
          tr('Status', 'Status'),
        ]),
      );
    final formatTanggal = DateFormat('yyyy-MM-dd HH:mm');
    for (final b in baris) {
      buffer.write(
        _baris([
          b.idPesanan,
          b.tanggal == null ? '-' : formatTanggal.format(b.tanggal!),
          b.pelanggan,
          b.kontak,
          labelJenis(b.jenis),
          b.vendor,
          b.paket,
          b.nominal.round().toString(),
          b.status,
        ]),
      );
    }
    return Uint8List.fromList(utf8.encode(buffer.toString()));
  }

  static String labelJenis(JenisVendor jenis) => switch (jenis) {
    JenisVendor.sanggar => tr('Sanggar', 'Studio'),
    JenisVendor.pemusik => tr('Pemusik', 'Musician'),
    JenisVendor.komunitas => tr('Komunitas', 'Community'),
  };

  static String _baris(List<String> kolom) =>
      '${kolom.map(_sel).join(',')}\r\n';

  /// Kutip bila perlu (RFC 4180) dan cegah teks diawali =, +, -, @
  /// dibaca sebagai rumus spreadsheet (nomor telepon tetap utuh).
  static String _sel(String nilai) {
    var v = nilai;
    if (v.length > 1 &&
        '=+-@'.contains(v[0]) &&
        !RegExp(r'^[+-]?[\d\s().-]+$').hasMatch(v)) {
      v = "'$v";
    }
    if (v.contains(RegExp(r'[",\r\n]'))) {
      v = '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }
}

class LaporanPesananService {
  LaporanPesananService._();

  static SupabaseClient get _db => Supabase.instance.client;
  static const _halaman = 500;

  static Future<LaporanPesanan> muat() async {
    final hasil = await Future.wait([_semuaPesanan(), _semuaBooking()]);
    final pesanan = hasil[0];
    final booking = hasil[1];

    final email = await _emailPengguna({
      for (final g in pesanan)
        if (g['user_id'] != null) g['user_id'].toString(),
      for (final b in booking)
        if (b['user_id'] != null) b['user_id'].toString(),
    });

    String kontak(Object? userId, Object? telepon) {
      final bagian = [
        email[userId?.toString()],
        telepon?.toString().trim(),
      ].whereType<String>().where((s) => s.isNotEmpty);
      return bagian.isEmpty ? '-' : bagian.join(' / ');
    }

    final baris = <BarisLaporan>[];

    for (final group in pesanan) {
      final groupStatus = group['status']?.toString();
      for (final raw in group['pesanan_item'] as List? ?? const []) {
        final item = Map<String, dynamic>.from(raw as Map);
        final jenis = jenisItem(item);
        baris.add(
          BarisLaporan(
            idPesanan:
                group['order_code']?.toString() ?? group['id'].toString(),
            tanggal: _tanggal(group['created_at']),
            pelanggan: _teks(item['nama_pemesan']),
            kontak: kontak(
              group['user_id'] ?? item['user_id'],
              item['nomor_telepon'],
            ),
            jenis: jenis,
            vendor: namaVendor(item),
            paket: paketItem(item),
            nominal: _angka(item['harga']),
            status: labelStatus(_statusItem(item, groupStatus)),
          ),
        );
      }
    }

    for (final b in booking) {
      final paket = b['jadwal']?['nama_paket']?.toString().trim() ?? '';
      final status = b['status']?.toString().trim() ?? '';
      baris.add(
        BarisLaporan(
          idPesanan: b['id'].toString(),
          tanggal: _tanggal(b['created_at']),
          pelanggan: _teks(b['nama_pemesan']),
          kontak: kontak(b['user_id'], b['nomor_telepon']),
          jenis: JenisVendor.sanggar,
          vendor: _teks(b['sanggar']?['nama_sanggar']),
          paket: paket.isEmpty ? tr('Sewa Sanggar', 'Studio Rental') : paket,
          nominal: _angka(b['total_harga']),
          status: labelStatus(
            status.isEmpty ? b['admin_status']?.toString() : status,
          ),
        ),
      );
    }

    baris.sort(
      (a, b) => (b.tanggal ?? DateTime(0)).compareTo(a.tanggal ?? DateTime(0)),
    );
    return LaporanPesanan(baris);
  }

  /// Label status seragam untuk pesanan & booking.
  static String labelStatus(String? status) =>
      switch (status?.trim().toLowerCase() ?? '') {
        'menunggu_pembayaran' => tr('Menunggu Pembayaran', 'Awaiting Payment'),
        'menunggu_konfirmasi' => tr(
          'Menunggu Konfirmasi',
          'Awaiting Confirmation',
        ),
        '' || 'pending' || 'menunggu' => tr('Menunggu', 'Pending'),
        'dibayar' => tr('Dibayar', 'Paid'),
        'diterima' ||
        'dikonfirmasi' ||
        'disetujui' ||
        'confirmed' ||
        'accepted' => tr('Dikonfirmasi', 'Confirmed'),
        'process' || 'processing' || 'proses' => tr('Diproses', 'In Process'),
        'selesai' || 'completed' || 'finished' => tr('Selesai', 'Completed'),
        'ditolak' || 'rejected' => tr('Ditolak', 'Rejected'),
        'dibatalkan' || 'cancelled' => tr('Dibatalkan', 'Cancelled'),
        final lain => lain,
      };

  // ------------------------------------------------------------
  // Sumber data
  // ------------------------------------------------------------

  static Future<List<Map<String, dynamic>>> _semuaPesanan() => _perHalaman(
    (dari, sampai) => _db
        .from('pesanan_group')
        .select('id, order_code, user_id, status, created_at, $pilihItem')
        .order('created_at', ascending: false)
        .order('id')
        .range(dari, sampai),
  );

  static Future<List<Map<String, dynamic>>> _semuaBooking() => _perHalaman(
    (dari, sampai) => _db
        .from('booking_sanggar')
        .select(
          'id, user_id, nama_pemesan, nomor_telepon, status, admin_status, '
          'total_harga, created_at, '
          'sanggar:sanggar_id(nama_sanggar), '
          'jadwal:jadwal_id(nama_paket)',
        )
        .order('created_at', ascending: false)
        .order('id')
        .range(dari, sampai),
  );

  /// Ambil per halaman supaya tidak terpotong batas baris PostgREST.
  static Future<List<Map<String, dynamic>>> _perHalaman(
    Future<List<Map<String, dynamic>>> Function(int dari, int sampai) ambil,
  ) async {
    final semua = <Map<String, dynamic>>[];
    for (var dari = 0; ; dari += _halaman) {
      final rows = await ambil(dari, dari + _halaman - 1);
      semua.addAll(rows);
      if (rows.length < _halaman) break;
    }
    return semua;
  }

  /// user_id -> email. Kosong bila RPC belum dipasang atau gagal.
  static Future<Map<String, String>> _emailPengguna(Set<String> ids) async {
    final hasil = <String, String>{};
    final daftar = ids.toList();
    try {
      for (var i = 0; i < daftar.length; i += 1000) {
        final rows = await _db.rpc(
          'admin_email_pengguna',
          params: {
            'ids': daftar.sublist(i, (i + 1000).clamp(0, daftar.length)),
          },
        );
        for (final r in rows as List) {
          final email = r['email']?.toString() ?? '';
          if (email.isNotEmpty) hasil[r['id'].toString()] = email;
        }
      }
    } catch (e) {
      debugPrint('[Laporan] Email pelanggan tidak dimuat: $e');
    }
    return hasil;
  }

  // ------------------------------------------------------------
  // Bantuan
  // ------------------------------------------------------------

  /// Embed pesanan_item beserta nama vendor, karya pemusik & tarian;
  /// dipakai [jenisItem], [namaVendor] dan [paketItem].
  static const pilihItem =
      'pesanan_item(*, '
      'sanggar(nama_sanggar), '
      'pemusik(nama_musisi), '
      'komunitas:komunitas_pemusik(nama_komunitas), '
      'karya:pemusik_karya_id(judul_karya), '
      'pesanan_item_tarian(nama_tarian))';

  static JenisVendor jenisItem(Map<String, dynamic> item) =>
      item['sanggar_id'] != null
      ? JenisVendor.sanggar
      : item['pemusik_id'] != null
      ? JenisVendor.pemusik
      : JenisVendor.komunitas;

  static String namaVendor(Map<String, dynamic> item) =>
      _teks(switch (jenisItem(item)) {
        JenisVendor.sanggar => item['sanggar']?['nama_sanggar'],
        JenisVendor.pemusik => item['pemusik']?['nama_musisi'],
        JenisVendor.komunitas => item['komunitas']?['nama_komunitas'],
      });

  /// "Paket 3 Tarian (Jaipong, Saman, Piring)", atau judul karya untuk
  /// pemusik/komunitas.
  static String paketItem(Map<String, dynamic> item) {
    if (jenisItem(item) != JenisVendor.sanggar) {
      final judul = item['karya']?['judul_karya']?.toString().trim() ?? '';
      return judul.isEmpty ? tr('Jasa Musik', 'Music Service') : judul;
    }
    final jumlah = item['jumlah_tarian'];
    final tarian = [
      for (final t in item['pesanan_item_tarian'] as List? ?? const [])
        t['nama_tarian']?.toString().trim() ?? '',
    ].where((t) => t.isNotEmpty).join(', ');
    final paket = jumlah == null
        ? tr('Paket Tarian', 'Dance Package')
        : tr('Paket $jumlah Tarian', '$jumlah-Dance Package');
    return tarian.isEmpty ? paket : '$paket ($tarian)';
  }

  /// Item ditolak / selesai memakai statusnya sendiri; selain itu
  /// mengikuti tahap pembayaran pesanan (group).
  static String? _statusItem(Map<String, dynamic> item, String? group) {
    final status = item['status']?.toString().toLowerCase() ?? '';
    const final_ = {'ditolak', 'selesai', 'completed'};
    if (final_.contains(status)) return status;
    if ((group ?? '').isNotEmpty) return group;
    return status;
  }

  static String _teks(Object? nilai) {
    final v = nilai?.toString().trim() ?? '';
    return v.isEmpty ? '-' : v;
  }

  static double _angka(Object? nilai) => switch (nilai) {
    num n => n.toDouble(),
    String s => double.tryParse(s) ?? 0,
    _ => 0,
  };

  static DateTime? _tanggal(Object? nilai) =>
      DateTime.tryParse(nilai?.toString() ?? '')?.toLocal();
}
