import 'package:flutter/painting.dart';

// ============================================================
// MODEL: STATUS PESANAN (3 TAHAP)
// ============================================================
//
// Riwayat pesanan pelanggan hanya mengenal tiga tahap:
//   1. Menunggu Konfirmasi Sanggar
//   2. Disetujui Sanggar
//   3. Selesai
//
// Nilai mentah di database (pesanan_group.status &
// pesanan_item.status) dipetakan ke tiga tahap itu di sini,
// supaya semua layar memakai pemetaan yang sama:
//   menunggu_pembayaran, menunggu_konfirmasi, pending, ditolak
//                                       -> menungguKonfirmasi
//   dibayar, diterima, dikonfirmasi, confirmed
//                                       -> disetujui
//   selesai, completed (atau semua item selesai)
//                                       -> selesai
// ============================================================

enum StatusPesanan {
  menungguKonfirmasi(
    label: 'Menunggu Konfirmasi Sanggar',
    shortLabel: 'Menunggu',
    description: 'Pesananmu sedang ditinjau oleh sanggar.',
    color: Color(0xFFE87519),
    tint: Color(0xFFFFF3E8),
  ),
  disetujui(
    label: 'Disetujui Sanggar',
    shortLabel: 'Disetujui',
    description: 'Sanggar telah menyetujui pesananmu. Sampai jumpa di acara!',
    color: Color(0xFFC4570F),
    tint: Color(0xFFFDEADB),
  ),
  selesai(
    label: 'Selesai',
    shortLabel: 'Selesai',
    description: 'Acara telah selesai. Bagikan pengalamanmu!',
    color: Color(0xFF8F3F07),
    tint: Color(0xFFF6E4D4),
  );

  const StatusPesanan({
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.color,
    required this.tint,
  });

  final String label;
  final String shortLabel;
  final String description;
  final Color color;
  final Color tint;

  static const _selesai = {'selesai', 'completed'};
  static const _disetujui = {
    'dibayar',
    'diterima',
    'dikonfirmasi',
    'confirmed',
  };

  static StatusPesanan fromGroup(Map<String, dynamic> group) {
    final status = group['status']?.toString().toLowerCase() ?? '';
    if (_selesai.contains(status)) return StatusPesanan.selesai;

    final itemStatuses = List<dynamic>.from(
      group['pesanan_item'] ?? [],
    ).map((item) => item['status']?.toString().toLowerCase() ?? '').toList();
    if (itemStatuses.isNotEmpty && itemStatuses.every(_selesai.contains)) {
      return StatusPesanan.selesai;
    }

    if (_disetujui.contains(status)) return StatusPesanan.disetujui;

    // Semua item sudah disetujui sanggar (keputusan per item, lihat
    // migrasi 20260929000600) meski status group belum berubah.
    if (itemStatuses.isNotEmpty &&
        itemStatuses.every(
          (s) => _disetujui.contains(s) || _selesai.contains(s),
        )) {
      return StatusPesanan.disetujui;
    }
    return StatusPesanan.menungguKonfirmasi;
  }

  /// Semua item ditolak oleh pengelola sanggar (bukan penolakan bukti
  /// transfer oleh admin, yang juga mengubah status group ke ditolak).
  static bool ditolakSanggar(Map<String, dynamic> group) {
    if (buktiDitolak(group)) return false;
    final items = List<dynamic>.from(group['pesanan_item'] ?? []);
    return items.isNotEmpty && items.every(itemDitolakSanggar);
  }

  static bool itemDitolakSanggar(dynamic item) =>
      item['status']?.toString().toLowerCase() == 'ditolak' &&
      item['diputuskan_at'] != null;

  /// Alasan penolakan pertama dari sanggar, bila ada.
  static String? alasanDitolakSanggar(Map<String, dynamic> group) {
    for (final item in List<dynamic>.from(group['pesanan_item'] ?? [])) {
      final alasan = item['catatan_sanggar']?.toString().trim() ?? '';
      if (itemDitolakSanggar(item) && alasan.isNotEmpty) return alasan;
    }
    return null;
  }

  /// Pesanan masih di tahap 1 dan pelanggan perlu (ulang) mengunggah
  /// bukti transfer: belum pernah upload, atau bukti ditolak admin.
  static bool perluBuktiTransfer(Map<String, dynamic> group) {
    if (ditolakSanggar(group)) return false;
    final hasProof = (group['payment_proof_url']?.toString().trim() ??
            group['bukti_transfer_url']?.toString().trim() ??
            '')
        .isNotEmpty;
    if (hasProof) return false;
    final status = group['status']?.toString().toLowerCase().trim() ?? '';
    if (status == 'waiting_confirmation' || status == 'menunggu_konfirmasi') {
      return false;
    }
    return status == 'menunggu_pembayaran' || status == 'ditolak';
  }

  static bool buktiDitolak(Map<String, dynamic> group) =>
      group['status']?.toString().toLowerCase() == 'ditolak';

  /// Dibatalkan pelanggan (RPC batalkan_pesanan). Tetap dipetakan ke
  /// tahap 1 oleh [fromGroup]; layar menampilkannya terpisah.
  static bool dibatalkan(Map<String, dynamic> group) =>
      _batal.contains(group['status']?.toString().trim().toLowerCase() ?? '');

  /// Ejaan lain dari data lama (constraint status pesanan_group dipasang
  /// NOT VALID, jadi baris lama bisa berstatus 'cancelled').
  static const _batal = {'dibatalkan', 'cancelled', 'canceled'};

  /// Status pesanan_group yang masih boleh dibatalkan pelanggan.
  static const _bisaBatal = {
    'menunggu_pembayaran',
    'ditolak',
    'menunggu_konfirmasi',
    'pending',
  };

  /// Pelanggan boleh membatalkan selama pesanan masih menunggu (belum
  /// dibayar, bukti ditolak admin, atau bukti menunggu konfirmasi) dan
  /// belum ada item yang diputuskan sanggar / pemusik. Sama dengan
  /// pemeriksaan RPC batalkan_pesanan (migrasi 20261023000500).
  static bool bisaDibatalkan(Map<String, dynamic> group) {
    if (ditolakSanggar(group)) return false;
    final status = group['status']?.toString().toLowerCase() ?? '';
    if (!_bisaBatal.contains(status)) return false;
    return List<dynamic>.from(group['pesanan_item'] ?? []).every((item) {
      final status = item['status']?.toString().toLowerCase() ?? '';
      return item['diputuskan_at'] == null &&
          !_disetujui.contains(status) &&
          !_selesai.contains(status) &&
          status != 'dikonfirmasi';
    });
  }

  // ============================================================
  // PENYELESAIAN PESANAN (otomatis & manual)
  // ============================================================
  //
  // Jadwal acara diambil dari pesanan_item.tanggal_acara
  // ('YYYY-MM-DD') dan pesanan_item.waktu_acara ('HH:mm:ss') yang
  // diisi pelanggan saat checkout. Pesanan yang sudah Disetujui:
  //   - otomatis Selesai setelah acara terakhirnya usai
  //     (jam mulai + perkiraanDurasiAcara; tanpa jam -> akhir hari),
  //   - boleh diselesaikan manual oleh pelanggan ("Selesai") begitu
  //     acara terakhirnya dimulai (tanpa jam: awal hari acara).
  // ============================================================

  static const perkiraanDurasiAcara = Duration(hours: 3);

  static DateTime? _hariAcara(Map<String, dynamic> item) {
    final tanggal = DateTime.tryParse(item['tanggal_acara']?.toString() ?? '');
    if (tanggal == null) return null;
    return DateTime(tanggal.year, tanggal.month, tanggal.day);
  }

  static Duration? _jamAcara(Map<String, dynamic> item) {
    final jam = RegExp(
      r'^(\d{1,2}):(\d{2})',
    ).firstMatch(item['waktu_acara']?.toString().trim() ?? '');
    if (jam == null) return null;
    return Duration(hours: int.parse(jam[1]!), minutes: int.parse(jam[2]!));
  }

  static DateTime? _akhirAcara(Map<String, dynamic> item) {
    final hari = _hariAcara(item);
    if (hari == null) return null;

    final jam = _jamAcara(item);
    if (jam == null) return hari.add(const Duration(days: 1));
    return hari.add(jam).add(perkiraanDurasiAcara);
  }

  /// Jam mulai acara; tanpa jam, awal hari acara.
  static DateTime? _mulaiAcara(Map<String, dynamic> item) {
    final hari = _hariAcara(item);
    if (hari == null) return null;
    return hari.add(_jamAcara(item) ?? Duration.zero);
  }

  static DateTime? _terakhir(
    Map<String, dynamic> group,
    DateTime? Function(Map<String, dynamic>) ambil,
  ) {
    final items = List<Map<String, dynamic>>.from(group['pesanan_item'] ?? []);
    if (items.isEmpty) return null;

    DateTime? terakhir;
    for (final item in items) {
      final waktu = ambil(item);
      // Tanpa tanggal acara, jadwal tidak bisa dipastikan.
      if (waktu == null) return null;
      if (terakhir == null || waktu.isAfter(terakhir)) terakhir = waktu;
    }
    return terakhir;
  }

  /// Kapan pesanan Disetujui otomatis menjadi Selesai.
  static DateTime? jadwalSelesaiOtomatis(Map<String, dynamic> group) =>
      _terakhir(group, _akhirAcara);

  /// Ambil tanggal acara (event_date) dari pesanan atau item-itemnya.
  static DateTime? tanggalAcara(Map<String, dynamic> group) {
    // 1. Cek langsung di group atau booking
    final direct = group['event_date'] ?? group['tanggal_acara'];
    if (direct != null) {
      final d = DateTime.tryParse(direct.toString());
      if (d != null) {
        final waktuStr = (group['event_time'] ?? group['waktu_acara'])?.toString().trim();
        if (waktuStr != null && waktuStr.isNotEmpty) {
          final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(waktuStr);
          if (m != null) {
            return DateTime(d.year, d.month, d.day, int.parse(m[1]!), int.parse(m[2]!));
          }
        }
        return d;
      }
    }

    // 2. Cek dari pesanan_item
    final items = List<dynamic>.from(group['pesanan_item'] ?? []);
    DateTime? latest;
    for (final item in items) {
      if (item is Map) {
        final itemMap = Map<String, dynamic>.from(item);
        final raw = itemMap['tanggal_acara'] ?? itemMap['event_date'];
        if (raw != null) {
          final d = DateTime.tryParse(raw.toString());
          if (d != null) {
            final waktuStr = itemMap['waktu_acara']?.toString().trim();
            DateTime candidate = d;
            if (waktuStr != null && waktuStr.isNotEmpty) {
              final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(waktuStr);
              if (m != null) {
                candidate = DateTime(d.year, d.month, d.day, int.parse(m[1]!), int.parse(m[2]!));
              }
            }
            if (latest == null || candidate.isAfter(latest)) {
              latest = candidate;
            }
          }
        }
      }
    }
    return latest ?? _terakhir(group, _mulaiAcara);
  }

  /// Penjaga ketat: apakah pesanan berstatus menunggu konfirmasi.
  /// Pesanan yang menunggu konfirmasi TIDAK PERNAH boleh diselesaikan manual
  /// atau otomatis sampai diverifikasi oleh admin/sanggar.
  static bool isWaitingConfirmation(Map<String, dynamic> group) {
    final status = group['status']?.toString().toLowerCase().trim() ?? '';
    final bookingStatus = group['booking_status']?.toString().toLowerCase().trim() ?? '';
    final hasProof = (group['payment_proof_url']?.toString().trim() ??
            group['bukti_transfer_url']?.toString().trim() ??
            '')
        .isNotEmpty;

    if (status == 'waiting_confirmation' ||
        status == 'menunggu_konfirmasi' ||
        bookingStatus == 'waiting_confirmation' ||
        bookingStatus == 'menunggu_konfirmasi') {
      return true;
    }

    // Jika bukti transfer ada tetapi status belum disetujui atau selesai
    if (hasProof &&
        status != 'dibayar' &&
        status != 'diterima' &&
        status != 'dikonfirmasi' &&
        status != 'confirmed' &&
        status != 'approved' &&
        status != 'selesai' &&
        status != 'completed') {
      return true;
    }

    return false;
  }

  /// Apakah pesanan berstatus disetujui (approved / dibayar).
  static bool isApproved(Map<String, dynamic> group) {
    if (isWaitingConfirmation(group)) return false;
    final status = group['status']?.toString().toLowerCase().trim() ?? '';
    if (status == 'selesai' || status == 'completed') return false;
    if (status == 'ditolak' || status == 'dibatalkan' || status == 'cancelled') {
      return false;
    }

    if (status == 'approved' ||
        status == 'dibayar' ||
        status == 'diterima' ||
        status == 'dikonfirmasi' ||
        status == 'confirmed') {
      return true;
    }

    return fromGroup(group) == StatusPesanan.disetujui;
  }

  /// Syarat menampilkan tombol "Selesaikan Pesanan":
  /// order.status == 'approved' (Disetujui) AND event_date <= DateTime.now().
  /// Penjaga ketat: waiting_confirmation TIDAK PERNAH bisa diselesaikan.
  static bool bisaSelesaikanPesanan(
    Map<String, dynamic> group, [
    DateTime? now,
  ]) {
    if (isWaitingConfirmation(group)) return false;
    if (!isApproved(group)) return false;

    final eventDate = tanggalAcara(group);
    if (eventDate == null) return false;

    final current = now ?? DateTime.now();
    return !eventDate.isAfter(current);
  }

  /// Fallback Auto-Completion (System Rule):
  /// order.status == 'approved' AND event_date telah lewat lebih dari 3 hari (H+3).
  static bool perluSelesaiHPlus3(
    Map<String, dynamic> group, [
    DateTime? now,
  ]) {
    if (isWaitingConfirmation(group)) return false;
    if (!isApproved(group)) return false;

    final eventDate = tanggalAcara(group);
    if (eventDate == null) return false;

    final current = now ?? DateTime.now();
    final batasH3 = eventDate.add(const Duration(days: 3));
    return batasH3.isBefore(current);
  }

  static bool perluSelesaiOtomatis(
    Map<String, dynamic> group,
    DateTime sekarang,
  ) {
    if (isWaitingConfirmation(group)) return false;
    if (perluSelesaiHPlus3(group, sekarang)) return true;
    if (fromGroup(group) != StatusPesanan.disetujui) return false;
    if (!sudahLunas(group)) return false;
    final jadwal = jadwalSelesaiOtomatis(group);
    return jadwal != null && !sekarang.isBefore(jadwal);
  }

  /// Pelanggan boleh menekan "Selesai" setelah pembayarannya lunas dan
  /// acara terakhirnya dimulai (sama dengan pemeriksaan RPC
  /// selesaikan_pesanan).
  static bool bisaDiselesaikanManual(
    Map<String, dynamic> group,
    DateTime sekarang,
  ) {
    return bisaSelesaikanPesanan(group, sekarang);
  }

  // ============================================================
  // PEMBAYARAN (migrasi 20261024000000_bayar_di_tempat_lunas)
  // ============================================================

  /// Tanpa bukti transfer: dibayar langsung ke penyedia (Bayar di Tempat
  /// / tunai / transfer langsung).
  static bool bayarDiTempat(Map<String, dynamic> group) =>
      (group['bukti_transfer_url']?.toString().trim() ?? '').isEmpty;

  /// Pembayaran lunas: bukti transfer yang sudah disetujui, atau Bayar
  /// di Tempat yang dikonfirmasi lunas penyedia (lunas_at). Tanpa kolom
  /// lunas_at (migrasi belum dijalankan): seperti dulu, disetujui = lunas.
  static bool sudahLunas(Map<String, dynamic> group) {
    if (group['lunas_at'] != null) return true;
    if (fromGroup(group) == StatusPesanan.menungguKonfirmasi) return false;
    if (!group.containsKey('lunas_at')) return true;
    return !bayarDiTempat(group);
  }
}
