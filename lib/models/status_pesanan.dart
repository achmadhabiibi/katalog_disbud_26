import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/booking_events.dart';
import 'catatan_pesanan.dart';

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

  /// Pesanan telah kedaluwarsa karena melewati batas waktu pembayaran
  /// (24 jam / 6 jam sebelum acara) atau batas konfirmasi sanggar (24 jam / lewat waktu acara).
  static bool isExpired(Map<String, dynamic> group) {
    final status = group['status']?.toString().toLowerCase().trim() ?? '';
    final bookingStatus =
        group['booking_status']?.toString().toLowerCase().trim() ?? '';
    if (status == 'expired' || bookingStatus == 'expired') return true;

    final items = group['pesanan_item'];
    if (items is List && items.isNotEmpty) {
      final validItems = items.where((it) {
        if (it is! Map) return false;
        final s = it['status']?.toString().toLowerCase().trim() ?? '';
        return s.isNotEmpty && s != 'ditolak';
      }).toList();
      if (validItems.isNotEmpty &&
          validItems.every((it) =>
              (it as Map)['status']?.toString().toLowerCase().trim() == 'expired')) {
        return true;
      }
    }
    return false;
  }

  /// Pesanan masih di tahap 1 dan pelanggan perlu (ulang) mengunggah
  /// bukti transfer: belum pernah upload, atau bukti ditolak admin.
  static bool perluBuktiTransfer(Map<String, dynamic> group) {
    if (isExpired(group)) return false;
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
    if (isExpired(group)) return false;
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
    if (isExpired(group)) return false;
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
    if (isExpired(group)) return false;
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
    if (isExpired(group)) return false;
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
    if (isExpired(group)) return false;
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
    if (isExpired(group)) return false;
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
  // AUTO-EXPIRATION & PAST-EVENT APPROVAL GUARDS
  // ============================================================

  /// Mengambil tanggal dan jam mulai acara paling awal dari pesanan atau item-itemnya.
  static DateTime? waktuMulaiAcara(Map<String, dynamic> groupOrItem) {
    // 1. Jika input adalah pesanan_item langsung
    if (groupOrItem.containsKey('tanggal_acara') || groupOrItem.containsKey('event_date')) {
      final itemWaktu = _ekstrakWaktuMulaiItem(groupOrItem);
      if (itemWaktu != null) return itemWaktu;
    }

    // 2. Jika input adalah pesanan_group yang memiliki daftar pesanan_item
    final rawItems = groupOrItem['pesanan_item'];
    if (rawItems is List && rawItems.isNotEmpty) {
      DateTime? earliest;
      for (final it in rawItems) {
        if (it is Map) {
          final itemTime = _ekstrakWaktuMulaiItem(Map<String, dynamic>.from(it));
          if (itemTime != null) {
            if (earliest == null || itemTime.isBefore(earliest)) {
              earliest = itemTime;
            }
          }
        }
      }
      if (earliest != null) return earliest;
    }

    return null;
  }

  static DateTime? _ekstrakWaktuMulaiItem(Map<String, dynamic> item) {
    final rawDate = item['tanggal_acara'] ?? item['event_date'];
    if (rawDate == null) return null;
    final date = DateTime.tryParse(rawDate.toString())?.toLocal();
    if (date == null) return null;

    final hari = DateTime(date.year, date.month, date.day);

    int? parseMenit(String teks) {
      final cocok = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(teks.trim());
      if (cocok == null) return null;
      return int.parse(cocok[1]!) * 60 + int.parse(cocok[2]!);
    }

    final catatanStr = item['catatan']?.toString();
    final jamTarian = catatanStr != null
        ? CatatanPesanan.urai(catatanStr).jamTarian
        : const <String>[];

    final kandidatMenit = [
      ...jamTarian.map((j) => j.split('·').last),
      (item['waktu_acara'] ?? item['event_time'])?.toString() ?? '',
    ].map(parseMenit).whereType<int>().toList();

    if (kandidatMenit.isNotEmpty) {
      final awal = kandidatMenit.reduce((a, b) => a < b ? a : b);
      return hari.add(Duration(minutes: awal));
    }

    return hari;
  }

  /// Mengevaluasi apakah pesanan memenuhi kriteria Rule A atau Rule B.
  static bool evaluateAutoExpiration(
    Map<String, dynamic> order, [
    DateTime? waktuSekarang,
  ]) {
    final status = order['status']?.toString().toLowerCase().trim() ?? '';
    final bookingStatus =
        order['booking_status']?.toString().toLowerCase().trim() ?? '';

    // Sudah expired, dibatalkan, ditolak, disetujui, atau selesai -> tidak di-expire lagi
    if (status == 'expired' || bookingStatus == 'expired') return false;
    if (status == 'dibatalkan' ||
        status == 'cancelled' ||
        status == 'canceled' ||
        status == 'ditolak' ||
        status == 'rejected' ||
        status == 'dibayar' ||
        status == 'diterima' ||
        status == 'disetujui' ||
        status == 'confirmed' ||
        status == 'approved' ||
        status == 'selesai' ||
        status == 'completed') {
      return false;
    }

    final now = (waktuSekarang ?? DateTime.now()).toLocal();
    final eventDateTime = waktuMulaiAcara(order);

    final hasProof = (order['payment_proof_url']?.toString().trim() ??
            order['bukti_transfer_url']?.toString().trim() ??
            '')
        .isNotEmpty;

    final isWaiting = !isExpired(order) &&
        (status == 'waiting_confirmation' ||
            status == 'menunggu_konfirmasi' ||
            bookingStatus == 'waiting_confirmation' ||
            bookingStatus == 'menunggu_konfirmasi' ||
            hasProof);

    final isPending = !isWaiting &&
        (status == 'pending' ||
            status == 'menunggu_pembayaran' ||
            bookingStatus == 'pending' ||
            bookingStatus == 'menunggu_pembayaran' ||
            !hasProof);

    // Rule A (Unpaid / pending):
    // Expire if DateTime.now() is more than 24 hours past created_at
    // OR within 6 hours of event_date (whichever comes first).
    if (isPending) {
      final createdAtRaw = order['created_at'];
      final createdAt =
          DateTime.tryParse(createdAtRaw?.toString() ?? '')?.toLocal();

      final past24HoursCreated = createdAt != null &&
          now.isAfter(createdAt.add(const Duration(hours: 24)));

      final within6HoursOfEvent = eventDateTime != null &&
          now.isAfter(eventDateTime.subtract(const Duration(hours: 6)));

      if (past24HoursCreated || within6HoursOfEvent) {
        return true;
      }
    }

    // Rule B (Unconfirmed / waiting_confirmation):
    // Expire if DateTime.now() is more than 24 hours past proof submission (updated_at)
    // OR past the event_date / start time.
    if (isWaiting) {
      final proofTimeRaw = order['bukti_diunggah_at'] ??
          order['updated_at'] ??
          order['created_at'];
      final proofTime =
          DateTime.tryParse(proofTimeRaw?.toString() ?? '')?.toLocal();

      final past24HoursProof = proofTime != null &&
          now.isAfter(proofTime.add(const Duration(hours: 24)));

      final pastEventStart =
          eventDateTime != null && now.isAfter(eventDateTime);

      if (past24HoursProof || pastEventStart) {
        return true;
      }
    }

    return false;
  }

  /// Lazy Auto-Expiration:
  /// Evaluasi seluruh pesanan pada dataList, ubah status in-memory menjadi 'expired',
  /// dan perbarui Supabase pada tabel bookings dan pesanan_group.
  static Future<void> prosesAutoExpiration(
    List<Map<String, dynamic>> dataList, [
    DateTime? waktuSekarang,
  ]) async {
    if (dataList.isEmpty) return;

    final now = waktuSekarang ?? DateTime.now();
    final nowIso = now.toIso8601String();
    final expiredGroupIds = <String>{};

    for (final data in dataList) {
      final isItem =
          data.containsKey('pesanan_group') && data['pesanan_group'] is Map;
      final group = isItem
          ? Map<String, dynamic>.from(data['pesanan_group'] as Map)
          : data;

      if (isItem && !group.containsKey('pesanan_item')) {
        group['pesanan_item'] = [data];
      }

      if (evaluateAutoExpiration(group, now)) {
        // 1. Update status in-memory
        group['status'] = 'expired';
        if (group.containsKey('booking_status')) {
          group['booking_status'] = 'expired';
        }
        if (group['pesanan_item'] is List) {
          for (final it in group['pesanan_item']) {
            if (it is Map) {
              it['status'] = 'expired';
            }
          }
        }
        if (isItem) {
          data['status'] = 'expired';
          if (data['pesanan_group'] is Map) {
            (data['pesanan_group'] as Map)['status'] = 'expired';
          }
        }

        final groupId = (group['id'] ?? data['pesanan_group_id'])?.toString();
        final bookingId = group['booking_id']?.toString();

        if (groupId != null &&
            groupId.isNotEmpty &&
            !expiredGroupIds.contains(groupId)) {
          expiredGroupIds.add(groupId);

          // 2. Eksekusi Supabase update (pesanan_group & bookings)
          try {
            final client = Supabase.instance.client;
            await client.from('pesanan_group').update({
              'status': 'expired',
              'updated_at': nowIso,
            }).eq('id', groupId);

            final targetBookingId =
                (bookingId != null && bookingId.isNotEmpty) ? bookingId : groupId;
            await client.from('bookings').update({
              'status': 'expired',
              'updated_at': nowIso,
            }).eq('id', targetBookingId);

            await client.from('pesanan_item').update({
              'status': 'expired',
            }).eq('pesanan_group_id', groupId).neq('status', 'ditolak');

            BookingEvents.notifyStatusPesanan(groupId, 'expired');
          } catch (e) {
            debugPrint('[AutoExpire] Supabase update gagal ($groupId): $e');
          }
        }
      }
    }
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
