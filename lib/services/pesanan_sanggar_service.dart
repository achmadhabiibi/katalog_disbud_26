import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/catatan_pesanan.dart';
import '../models/status_pesanan.dart';
import 'bukti_transfer.dart';
import '../l10n/localized_text.dart';

// ============================================================
// PESANAN UNTUK PENGELOLA SANGGAR
// ============================================================
//
// Satu baris = satu pesanan_item milik sanggar (beserta
// pesanan_group-nya). Query selalu difilter sanggar_id, dan RLS
// memastikan pengelola hanya bisa membaca sanggarnya sendiri.
//
// Real-time (migrasi 20260929000500_realtime_pesanan):
//   pesanan_item  INSERT/UPDATE, filter sanggar_id -> pesanan baru
//   pesanan_group UPDATE -> bukti transfer / konfirmasi admin
// pesanan_group dibuat sebelum item-nya, jadi event INSERT group tidak
// sampai ke pengelola; sinyal pesanan baru adalah INSERT item.
// ============================================================

class PesananSanggarService {
  static SupabaseClient get _db => Supabase.instance.client;

  static Future<List<Map<String, dynamic>>> muat(String sanggarId) async {
    final data = await _db
        .from('pesanan_item')
        .select(
          // pesanan_group(*): kolom baru (bukti_diunggah_at, confirmed_at)
          // ikut bila ada, tanpa membuat query gagal bila belum dimigrasi.
          '*, pesanan_group(*), pesanan_item_tarian(nama_tarian)',
        )
        .eq('sanggar_id', sanggarId);
    final hasil = List<Map<String, dynamic>>.from(data)
      // Dibatalkan pelanggan sebelum diputuskan: tidak perlu ditinjau.
      ..removeWhere((item) => item.statusMentah == 'dibatalkan');
    // Bukti transfer di bucket privat: path -> signed URL.
    await BuktiTransfer.tandatangani([
      for (final item in hasil)
        if (item['pesanan_group'] case final Map<String, dynamic> group) group,
    ], 'bukti_transfer_url');

    // Evaluasi lazy auto-expiration (Rule A & Rule B)
    try {
      await StatusPesanan.prosesAutoExpiration(hasil);
    } catch (e) {
      debugPrint('[PesananSanggar] Auto-expiration evaluation (non-blocking): $e');
    }

    return hasil;
  }

  /// [pemakai] membedakan langganan dari layar berbeda.
  static RealtimeChannel dengar({
    required String pemakai,
    required String sanggarId,
    required VoidCallback onBerubah,
    void Function(bool tersambung)? onStatus,
  }) {
    return _db
        .channel('pesanan-sanggar-$pemakai-$sanggarId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_item',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'sanggar_id',
            value: sanggarId,
          ),
          callback: (p) {
            debugPrint('[PesananSanggar] pesanan_item ${p.eventType.name}');
            onBerubah();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'pesanan_group',
          callback: (p) {
            debugPrint('[PesananSanggar] pesanan_group update');
            onBerubah();
          },
        )
        .subscribe((status, error) {
          onStatus?.call(status == RealtimeSubscribeStatus.subscribed);
          debugPrint(
            '[PesananSanggar] realtime $pemakai: ${status.name}'
            '${error != null ? ' ($error)' : ''}',
          );
        });
  }

  /// Setujui atau tolak item pesanan (RPC putuskan_pesanan_sanggar,
  /// migrasi 20260930000100). Status pesanan pelanggan ikut diperbarui.
  ///
  /// Mengembalikan status item yang dicatat server: 'diterima' atau
  /// 'ditolak' (nilai yang sama dengan yang dibaca [PesananSanggarX.keputusan]).
  static Future<String> putuskan({
    required String itemId,
    required bool setuju,
    String? alasan,
  }) async {
    debugPrint('[PesananSanggar] putuskan $itemId setuju=$setuju');
    // Batas waktu: tombol tidak boleh menggantung bila jaringan macet.
    final hasil = await _db
        .rpc(
          'putuskan_pesanan_sanggar',
          params: {'p_item': itemId, 'p_setuju': setuju, 'p_alasan': alasan},
        )
        .timeout(const Duration(seconds: 20));
    debugPrint('[PesananSanggar] putuskan $itemId -> $hasil');
    return hasil?.toString() ?? '';
  }

  /// "Konfirmasi Pembayaran Lunas" untuk pesanan Bayar di Tempat (RPC
  /// konfirmasi_lunas_pesanan, migrasi 20261024000000). Dipakai pengelola
  /// sanggar dan pemusik; server memeriksa item disetujui milik akun ini.
  static Future<void> konfirmasiLunas(String pesananGroupId) async {
    debugPrint('[Pesanan] konfirmasi lunas $pesananGroupId');
    await _db
        .rpc('konfirmasi_lunas_pesanan', params: {'p_group': pesananGroupId})
        .timeout(const Duration(seconds: 20));
  }

  static Future<void> berhenti(RealtimeChannel? channel) async {
    if (channel != null) await _db.removeChannel(channel);
  }
}

// ============================================================
// BANTUAN TAMPILAN
// ============================================================

/// Keputusan atas satu item pesanan, dari sisi pengelola sanggar.
enum KeputusanSanggar {
  // "Menunggu Keputusan": yang ditunggu adalah keputusan pengelola,
  // bukan konfirmasi pihak lain.
  menunggu('Menunggu Keputusan', 'Awaiting Decision', 'Menunggu', 'Waiting'),
  disetujui('Disetujui', 'Approved', 'Disetujui', 'Approved'),
  ditolak('Ditolak', 'Rejected', 'Ditolak', 'Rejected'),
  selesai('Selesai', 'Completed', 'Selesai', 'Completed');

  const KeputusanSanggar(
    this._labelId,
    this._labelEn,
    this._pendekId,
    this._pendekEn,
  );

  final String _labelId, _labelEn, _pendekId, _pendekEn;

  String get label => tr(_labelId, _labelEn);
  String get labelPendek => tr(_pendekId, _pendekEn);
}

extension PesananSanggarX on Map<String, dynamic> {
  Map<String, dynamic> get _group =>
      this['pesanan_group'] as Map<String, dynamic>? ?? const {};

  String get idItem => this['id'].toString();
  String get kodePesanan => _group['order_code']?.toString() ?? '-';
  String get statusMentah => _group['status']?.toString() ?? '';

  bool get isExpired =>
      this['status']?.toString().toLowerCase().trim() == 'expired' ||
      statusMentah.toLowerCase().trim() == 'expired';

  StatusPesanan get tahap => StatusPesanan.fromGroup({
    'status': _group['status'],
    'pesanan_item': [this],
  });

  /// Status dari sisi pengelola (per item, termasuk ditolak & kedaluwarsa).
  ///
  /// Item yang ditolak/kedaluwarsa tidak lagi menunggu keputusan pengelola.
  KeputusanSanggar get keputusan {
    if (isExpired) return KeputusanSanggar.ditolak;
    final item = this['status']?.toString().toLowerCase() ?? '';
    final group = statusMentah.toLowerCase();
    if (item == 'ditolak') return KeputusanSanggar.ditolak;
    if (const {'selesai', 'completed'}.contains(item) ||
        const {'selesai', 'completed'}.contains(group)) {
      return KeputusanSanggar.selesai;
    }
    if (const {'diterima', 'dikonfirmasi', 'confirmed'}.contains(item) ||
        group == 'dibayar') {
      return KeputusanSanggar.disetujui;
    }
    return KeputusanSanggar.menunggu;
  }

  String? get buktiUrl {
    final url = _group['bukti_transfer_url']?.toString().trim() ?? '';
    return url.isEmpty ? null : url;
  }

  String? get alasanTolak {
    final alasan = this['catatan_sanggar']?.toString().trim() ?? '';
    return alasan.isEmpty ? null : alasan;
  }

  DateTime? _waktu(dynamic nilai) =>
      DateTime.tryParse(nilai?.toString() ?? '')?.toLocal();

  DateTime? get buktiDiunggahPada => _waktu(_group['bukti_diunggah_at']);
  DateTime? get dikonfirmasiPada => _waktu(_group['confirmed_at']);
  DateTime? get diputuskanPada => _waktu(this['diputuskan_at']);

  /// Bayar di Tempat / tunai / transfer langsung: tanpa bukti transfer.
  bool get bayarDiTempat => buktiUrl == null;

  /// Pembayaran Bayar di Tempat sudah dikonfirmasi lunas penyedia.
  DateTime? get lunasPada => _waktu(_group['lunas_at']);

  /// Tombol "Konfirmasi Pembayaran Lunas": pesanan Bayar di Tempat yang
  /// sudah disetujui penyedia ini dan belum lunas. Kolom lunas_at belum
  /// ada (migrasi 20261024000000 belum dijalankan): tombol disembunyikan.
  bool get perluKonfirmasiLunas =>
      _group.containsKey('lunas_at') &&
      bayarDiTempat &&
      lunasPada == null &&
      keputusan == KeputusanSanggar.disetujui;

  /// Keadaan pembayaran yang mudah dibaca pengelola.
  String get statusPembayaran => switch (statusMentah) {
    _ when lunasPada != null => tr(
      'Lunas · dibayar di tempat',
      'Paid in full · paid on site',
    ),
    'menunggu_pembayaran' => tr('Belum dibayar', 'Unpaid'),
    'menunggu_konfirmasi' when buktiUrl != null => tr(
      'Bukti transfer diunggah',
      'Transfer receipt uploaded',
    ),
    'menunggu_konfirmasi' => tr('Bayar di tempat', 'Pay on site'),
    'dibayar' when perluKonfirmasiLunas => tr(
      'Bayar di tempat · belum lunas',
      'Pay on site · not yet paid',
    ),
    'dibayar' => tr('Terkonfirmasi', 'Confirmed'),
    'ditolak' => tr('Bukti ditolak admin', 'Receipt rejected by admin'),
    'expired' => tr('Kedaluwarsa', 'Expired'),
    'selesai' ||
    'completed' => tr('Lunas · pesanan selesai', 'Paid · order completed'),
    _ => statusMentah.isEmpty ? '—' : statusMentah,
  };

  /// Waktu pelanggan memesan: created_at item, atau pesanan_group-nya.
  DateTime? get dipesanPada => DateTime.tryParse(
    (this['created_at'] ?? _group['created_at'])?.toString() ?? '',
  )?.toLocal();

  /// Tanggal + jam tampil paling awal, untuk mengurutkan jadwal. Tanpa
  /// jam, acara ditaruh di akhir harinya.
  DateTime? get mulaiAcara {
    final hari = hariAcara;
    if (hari == null) return null;

    int? menit(String teks) {
      final cocok = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(teks.trim());
      if (cocok == null) return null;
      return int.parse(cocok[1]!) * 60 + int.parse(cocok[2]!);
    }

    final semua = [
      ...catatanTerurai.jamTarian.map((j) => j.split('·').last),
      this['waktu_acara']?.toString() ?? '',
    ].map(menit).whereType<int>();
    final awal = semua.isEmpty ? null : semua.reduce((a, b) => a < b ? a : b);

    return hari.add(Duration(minutes: awal ?? 24 * 60 - 1));
  }

  /// Hari acara (tanpa jam).
  DateTime? get hariAcara {
    final t = DateTime.tryParse(this['tanggal_acara']?.toString() ?? '');
    return t == null ? null : DateTime(t.year, t.month, t.day);
  }

  CatatanPesanan get catatanTerurai =>
      CatatanPesanan.urai(this['catatan']?.toString());

  /// "19:00 WIB", atau beberapa jam tampil: "19:00 · 20:30 WIB".
  String get jamTampil {
    final jamTarian = catatanTerurai.jamTarian
        .map((j) => j.split('·').last.trim())
        .where((j) => j.isNotEmpty)
        .toList();
    if (jamTarian.isNotEmpty) return '${jamTarian.join(' · ')} WIB';

    final waktu = this['waktu_acara']?.toString() ?? '';
    return waktu.length >= 5
        ? '${waktu.substring(0, 5)} WIB'
        : tr('Jam belum diatur', 'Time not set');
  }

  bool get sudahLewat {
    final mulai = mulaiAcara;
    if (mulai != null) return mulai.isBefore(DateTime.now());
    final hari = hariAcara;
    if (hari == null) return false;
    final kini = DateTime.now();
    return hari.isBefore(DateTime(kini.year, kini.month, kini.day));
  }
}

/// "Hari ini", "Besok", "3 hari lagi", "Kemarin", "5 hari lalu".
String labelRelatifHari(DateTime hari) {
  final kini = DateTime.now();
  final hariIni = DateTime(kini.year, kini.month, kini.day);
  final selisih = hari.difference(hariIni).inDays;
  return switch (selisih) {
    0 => tr('Hari ini', 'Today'),
    1 => tr('Besok', 'Tomorrow'),
    -1 => tr('Kemarin', 'Yesterday'),
    > 1 => tr('$selisih hari lagi', 'In $selisih days'),
    _ => tr('${-selisih} hari lalu', '${-selisih} days ago'),
  };
}

/// "Baru saja", "12 mnt lalu", "3 jam lalu", "Kemarin", "4 hari lalu",
/// lalu tanggal ("12 Okt"). Untuk waktu pesanan dibuat.
String labelDipesan(DateTime waktu, {DateTime? sekarang}) {
  final kini = sekarang ?? DateTime.now();
  final selisih = kini.difference(waktu);
  if (selisih.inMinutes < 1) return tr('Baru saja', 'Just now');
  if (selisih.inHours < 1) {
    return tr('${selisih.inMinutes} mnt lalu', '${selisih.inMinutes} min ago');
  }

  final hariIni = DateTime(kini.year, kini.month, kini.day);
  final hari = DateTime(waktu.year, waktu.month, waktu.day);
  final hariLalu = hariIni.difference(hari).inDays;
  if (hariLalu == 0) {
    return tr('${selisih.inHours} jam lalu', '${selisih.inHours} hr ago');
  }
  if (hariLalu == 1) return tr('Kemarin', 'Yesterday');
  if (hariLalu < 7) return tr('$hariLalu hari lalu', '$hariLalu days ago');
  return DateFormat(
    waktu.year == kini.year ? 'd MMM' : 'd MMM y',
    lokalTanggal,
  ).format(waktu);
}

/// Urutan jadwal: acara mendatang dari tanggal & jam terdekat, lalu
/// acara yang sudah lewat dari yang terbaru.
int urutanJadwal(Map<String, dynamic> a, Map<String, dynamic> b) {
  final ma = a.mulaiAcara;
  final mb = b.mulaiAcara;

  // Tanpa tanggal acara: taruh paling bawah.
  if (ma == null || mb == null) {
    if (ma == mb) return 0;
    return ma == null ? 1 : -1;
  }

  final lewatA = a.sudahLewat;
  final lewatB = b.sudahLewat;
  if (lewatA != lewatB) return lewatA ? 1 : -1;

  // Mendatang: terdekat dulu. Sudah lewat: terbaru dulu.
  return lewatA ? mb.compareTo(ma) : ma.compareTo(mb);
}

/// Urutan pesanan terbaru: waktu pesan (created_at) terbaru dulu.
int urutanTerbaru(Map<String, dynamic> a, Map<String, dynamic> b) {
  final da = a.dipesanPada;
  final db = b.dipesanPada;
  if (da == null || db == null) {
    if (da == db) return 0;
    return da == null ? 1 : -1;
  }
  return db.compareTo(da);
}
