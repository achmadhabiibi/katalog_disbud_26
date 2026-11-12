import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/status_pesanan.dart';

// ============================================================
// PEMBARUAN STATUS PESANAN YANG BELUM DILIHAT (badge Transaksi)
// ============================================================
//
// Badge merah di kartu Transaksi (Profil) dan tab Riwayat Pesanan
// menghitung pesanan yang statusnya BERUBAH sejak terakhir dilihat,
// bukan jumlah total pesanan per tahap.
//
// Disimpan di perangkat (SharedPreferences, per akun): untuk tiap
// pesanan_group, "tanda" status yang terakhir dilihat
// ('<tahap>:<status group>'). Pesanan dianggap baru bila tandanya kini
// berbeda, mis. Menunggu -> Disetujui, Disetujui -> Selesai, atau bukti
// transfer ditolak admin. Tidak ada kolom is_read di server: tabel
// pesanan dijaga trigger dan pelanggan hanya boleh mengirim bukti.
//
// Pertama kali dipakai di sebuah akun, semua pesanan yang ada dicatat
// sebagai sudah dilihat, jadi pesanan lama tidak tiba-tiba ber-badge.
// ============================================================

/// Kelompok pesanan di kartu Transaksi Profil.
/// Juga tab Riwayat Pesanan. Pesanan dibatalkan / ditolak penyedia
/// tidak masuk tahap mana pun (hanya di tab Semua).
enum TahapTransaksi {
  belumBayar('Belum Bayar', 'Unpaid'),
  menunggu('Menunggu', 'Waiting'),
  disetujui('Disetujui', 'Approved'),
  selesai('Selesai', 'Completed');

  const TahapTransaksi(this._labelId, this._labelEn);

  final String _labelId, _labelEn;

  String get label => tr(_labelId, _labelEn);
}

class PesananDilihat {
  PesananDilihat._();

  /// Naik setiap kali ada pesanan yang ditandai dilihat; layar dengan
  /// badge membangun ulang hitungannya.
  static final versi = ValueNotifier<int>(0);

  static String? _uid;
  static Map<String, String> _dilihat = {};

  static String _kunci(String uid) => 'pesanan_dilihat_$uid';

  /// Tahap [group] di kartu Transaksi; null = tidak dihitung (ditolak
  /// sanggar / dibatalkan / kedaluwarsa). Sama dengan pemetaan Riwayat Pesanan.
  static TahapTransaksi? tahap(Map<String, dynamic> group) {
    if (StatusPesanan.isExpired(group) ||
        StatusPesanan.ditolakSanggar(group) ||
        StatusPesanan.dibatalkan(group)) {
      return null;
    }
    if (StatusPesanan.perluBuktiTransfer(group)) {
      return TahapTransaksi.belumBayar;
    }
    return switch (StatusPesanan.fromGroup(group)) {
      StatusPesanan.menungguKonfirmasi => TahapTransaksi.menunggu,
      StatusPesanan.disetujui => TahapTransaksi.disetujui,
      StatusPesanan.selesai => TahapTransaksi.selesai,
    };
  }

  /// Tahap yang tampil di tab Riwayat Pesanan [tab]; null = Semua.
  static Set<TahapTransaksi> tahapDiTab(TahapTransaksi? tab) =>
      tab == null ? TahapTransaksi.values.toSet() : {tab};

  static String? _tanda(Map<String, dynamic> group) {
    final t = tahap(group);
    if (t == null) return null;
    final status = group['status']?.toString().toLowerCase() ?? '';
    return '${t.name}:$status';
  }

  /// Muat catatan akun yang sedang login. [groups] (semua pesanan akun)
  /// menjadi patokan awal bila akun ini belum punya catatan.
  ///
  /// [lengkap] false (mis. Detail Pesanan, satu pesanan saja): bila
  /// catatan belum ada, tidak membuat patokan dari daftar yang tidak
  /// lengkap; tunggu Profil / Riwayat yang memuat semua pesanan.
  static Future<void> siapkan(
    List<Map<String, dynamic>> groups, {
    bool lengkap = true,
  }) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) {
      _uid = null;
      _dilihat = {};
      return;
    }
    if (_uid == uid) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final mentah = prefs.getString(_kunci(uid));
      if (mentah == null) {
        if (!lengkap) return;
        // Patokan awal: semua pesanan yang ada dianggap sudah dilihat.
        _dilihat = {for (final g in groups) g['id'].toString(): ?_tanda(g)};
        _uid = uid;
        await _simpan();
        return;
      }
      final data = jsonDecode(mentah);
      _dilihat = data is Map
          ? data.map((k, v) => MapEntry(k.toString(), v.toString()))
          : {};
      _uid = uid;
    } catch (e) {
      debugPrint('[PesananDilihat] Gagal memuat: $e');
      _uid = uid;
      _dilihat = {};
    }
  }

  /// Status [group] berubah sejak terakhir dilihat.
  static bool baru(Map<String, dynamic> group) {
    if (_uid == null) return false;
    final tanda = _tanda(group);
    return tanda != null && _dilihat[group['id'].toString()] != tanda;
  }

  /// Jumlah pesanan baru per tahap.
  static Map<TahapTransaksi, int> hitung(List<Map<String, dynamic>> groups) {
    final hasil = {for (final t in TahapTransaksi.values) t: 0};
    for (final g in groups) {
      if (!baru(g)) continue;
      final t = tahap(g)!;
      hasil[t] = hasil[t]! + 1;
    }
    return hasil;
  }

  /// Tandai pesanan [groups] di [tahapDilihat] sebagai sudah dilihat;
  /// badge langsung hilang (lewat [versi]).
  static Future<void> tandai(
    Iterable<Map<String, dynamic>> groups,
    Set<TahapTransaksi> tahapDilihat,
  ) async {
    if (_uid == null) return;
    var berubah = false;
    for (final g in groups) {
      final t = tahap(g);
      if (t == null || !tahapDilihat.contains(t) || !baru(g)) continue;
      _dilihat[g['id'].toString()] = _tanda(g)!;
      berubah = true;
    }
    if (!berubah) return;
    versi.value++;
    await _simpan();
  }

  static Future<void> _simpan() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunci(uid), jsonEncode(_dilihat));
    } catch (e) {
      debugPrint('[PesananDilihat] Gagal menyimpan: $e');
    }
  }
}
