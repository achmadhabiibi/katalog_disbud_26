import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/models/status_pesanan.dart';
import 'package:katalog_disbud/services/pesanan_dilihat.dart';

Map<String, dynamic> _pesanan({
  String status = 'dibayar',
  required List<Map<String, dynamic>> items,
}) => {'status': status, 'pesanan_item': items};

void main() {
  group('StatusPesanan.fromGroup', () {
    test('memetakan status database ke tiga tahap', () {
      expect(
        StatusPesanan.fromGroup(_pesanan(status: 'ditolak', items: [])),
        StatusPesanan.menungguKonfirmasi,
      );
      expect(
        StatusPesanan.fromGroup(_pesanan(status: 'dibayar', items: [])),
        StatusPesanan.disetujui,
      );
      expect(
        StatusPesanan.fromGroup(_pesanan(status: 'selesai', items: [])),
        StatusPesanan.selesai,
      );
    });
  });

  group('keputusan sanggar', () {
    test('semua item disetujui sanggar -> Disetujui', () {
      final pesanan = _pesanan(
        status: 'menunggu_konfirmasi',
        items: [
          {'status': 'diterima', 'diputuskan_at': '2026-09-29T10:00:00Z'},
        ],
      );
      expect(StatusPesanan.fromGroup(pesanan), StatusPesanan.disetujui);
    });

    test('sebagian masih menunggu -> tetap Menunggu', () {
      final pesanan = _pesanan(
        status: 'menunggu_konfirmasi',
        items: [
          {'status': 'diterima'},
          {'status': 'pending'},
        ],
      );
      expect(
        StatusPesanan.fromGroup(pesanan),
        StatusPesanan.menungguKonfirmasi,
      );
    });

    test('semua item ditolak sanggar terdeteksi, tanpa ajakan unggah', () {
      final pesanan = _pesanan(
        status: 'menunggu_pembayaran',
        items: [
          {
            'status': 'ditolak',
            'diputuskan_at': '2026-09-29T10:00:00Z',
            'catatan_sanggar': 'Jadwal sudah penuh',
          },
        ],
      );
      expect(StatusPesanan.ditolakSanggar(pesanan), isTrue);
      expect(StatusPesanan.alasanDitolakSanggar(pesanan), 'Jadwal sudah penuh');
      expect(StatusPesanan.perluBuktiTransfer(pesanan), isFalse);
    });

    test('penolakan bukti oleh admin bukan penolakan sanggar', () {
      final pesanan = _pesanan(
        status: 'ditolak',
        items: [
          {'status': 'ditolak'},
        ],
      );
      expect(StatusPesanan.ditolakSanggar(pesanan), isFalse);
      expect(StatusPesanan.perluBuktiTransfer(pesanan), isTrue);
    });
  });

  group('penyelesaian otomatis', () {
    final pesanan = _pesanan(
      items: [
        {'tanggal_acara': '2026-09-28', 'waktu_acara': '19:00:00'},
        {'tanggal_acara': '2026-09-29', 'waktu_acara': '10:30:00'},
      ],
    );

    test('jadwal = acara terakhir + perkiraan durasi', () {
      expect(
        StatusPesanan.jadwalSelesaiOtomatis(pesanan),
        DateTime(2026, 9, 29, 13, 30),
      );
    });

    test('baru selesai setelah jadwal lewat', () {
      expect(
        StatusPesanan.perluSelesaiOtomatis(
          pesanan,
          DateTime(2026, 9, 29, 13, 29),
        ),
        isFalse,
      );
      expect(
        StatusPesanan.perluSelesaiOtomatis(
          pesanan,
          DateTime(2026, 9, 29, 13, 30),
        ),
        isTrue,
      );
    });

    test('tanpa jam acara, selesai di akhir hari acara', () {
      final tanpaJam = _pesanan(
        items: [
          {'tanggal_acara': '2026-09-29', 'waktu_acara': null},
        ],
      );
      expect(
        StatusPesanan.jadwalSelesaiOtomatis(tanpaJam),
        DateTime(2026, 9, 30),
      );
    });

    test('hanya pesanan Disetujui yang diselesaikan otomatis', () {
      final menunggu = _pesanan(
        status: 'menunggu_konfirmasi',
        items: [
          {'tanggal_acara': '2026-01-01', 'waktu_acara': '10:00:00'},
        ],
      );
      expect(
        StatusPesanan.perluSelesaiOtomatis(menunggu, DateTime(2026, 9, 29)),
        isFalse,
      );
    });

    test('tanpa tanggal acara, tidak ada jadwal otomatis', () {
      final tanpaTanggal = _pesanan(
        items: [
          {'tanggal_acara': null},
        ],
      );
      expect(StatusPesanan.jadwalSelesaiOtomatis(tanpaTanggal), isNull);
    });
  });

  group('penyelesaian manual', () {
    final pesanan = _pesanan(
      items: [
        {'tanggal_acara': '2026-09-29', 'waktu_acara': '19:00:00'},
      ],
    );

    test('tersedia setelah jam acara dimulai', () {
      expect(
        StatusPesanan.bisaDiselesaikanManual(
          pesanan,
          DateTime(2026, 9, 29, 18, 59),
        ),
        isFalse,
      );
      expect(
        StatusPesanan.bisaDiselesaikanManual(
          pesanan,
          DateTime(2026, 9, 29, 19),
        ),
        isTrue,
      );
    });

    test('tanpa jam acara, tersedia mulai hari acara', () {
      final tanpaJam = _pesanan(
        items: [
          {'tanggal_acara': '2026-09-29', 'waktu_acara': null},
        ],
      );
      expect(
        StatusPesanan.bisaDiselesaikanManual(
          tanpaJam,
          DateTime(2026, 9, 28, 23, 59),
        ),
        isFalse,
      );
      expect(
        StatusPesanan.bisaDiselesaikanManual(tanpaJam, DateTime(2026, 9, 29)),
        isTrue,
      );
    });

    test('tidak tersedia sebelum disetujui sanggar', () {
      final menunggu = _pesanan(
        status: 'menunggu_konfirmasi',
        items: [
          {'tanggal_acara': '2026-09-01', 'waktu_acara': '10:00:00'},
        ],
      );
      expect(
        StatusPesanan.bisaDiselesaikanManual(menunggu, DateTime(2026, 9, 29)),
        isFalse,
      );
    });

    test('tidak tersedia untuk pesanan yang sudah selesai', () {
      final selesai = _pesanan(
        status: 'selesai',
        items: [
          {'tanggal_acara': '2026-09-29'},
        ],
      );
      expect(
        StatusPesanan.bisaDiselesaikanManual(selesai, DateTime(2026, 9, 30)),
        isFalse,
      );
    });
  });

  group('Auto-Expiration Logic & Guards', () {
    final now = DateTime(2026, 11, 12, 10, 0, 0);

    test('Rule A: Expire unpaid order if > 24 hours past created_at', () {
      final order = {
        'status': 'pending',
        'created_at': now.subtract(const Duration(hours: 25)).toIso8601String(),
        'pesanan_item': [
          {'tanggal_acara': '2026-11-20', 'waktu_acara': '19:00:00'},
        ],
      };
      expect(StatusPesanan.evaluateAutoExpiration(order, now), isTrue);
    });

    test('Rule A: Expire unpaid order if within 6 hours of event_date', () {
      final order = {
        'status': 'pending',
        'created_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
        'pesanan_item': [
          {'tanggal_acara': '2026-11-12', 'waktu_acara': '14:00:00'}, // acara 4 jam lagi (< 6 jam)
        ],
      };
      expect(StatusPesanan.evaluateAutoExpiration(order, now), isTrue);
    });

    test('Rule A: Do NOT expire unpaid order if < 24h created and > 6h before event', () {
      final order = {
        'status': 'pending',
        'created_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
        'pesanan_item': [
          {'tanggal_acara': '2026-11-12', 'waktu_acara': '20:00:00'}, // acara 10 jam lagi (> 6 jam)
        ],
      };
      expect(StatusPesanan.evaluateAutoExpiration(order, now), isFalse);
    });

    test('Rule B: Expire unconfirmed order if > 24 hours past proof upload', () {
      final order = {
        'status': 'waiting_confirmation',
        'bukti_diunggah_at': now.subtract(const Duration(hours: 25)).toIso8601String(),
        'bukti_transfer_url': 'https://example.com/proof.jpg',
        'pesanan_item': [
          {'tanggal_acara': '2026-11-20', 'waktu_acara': '19:00:00'},
        ],
      };
      expect(StatusPesanan.evaluateAutoExpiration(order, now), isTrue);
    });

    test('Rule B: Expire unconfirmed order if event_date / start time has passed', () {
      final order = {
        'status': 'waiting_confirmation',
        'bukti_diunggah_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
        'bukti_transfer_url': 'https://example.com/proof.jpg',
        'pesanan_item': [
          {'tanggal_acara': '2026-11-12', 'waktu_acara': '09:00:00'}, // acara dimulai 1 jam lalu
        ],
      };
      expect(StatusPesanan.evaluateAutoExpiration(order, now), isTrue);
    });

    test('Rule B: Do NOT expire unconfirmed order if < 24h upload and event is in future', () {
      final order = {
        'status': 'waiting_confirmation',
        'bukti_diunggah_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
        'bukti_transfer_url': 'https://example.com/proof.jpg',
        'pesanan_item': [
          {'tanggal_acara': '2026-11-12', 'waktu_acara': '19:00:00'}, // acara nanti malam
        ],
      };
      expect(StatusPesanan.evaluateAutoExpiration(order, now), isFalse);
    });

    test('isExpired detects status = expired correctly', () {
      final order = {'status': 'expired'};
      expect(StatusPesanan.isExpired(order), isTrue);
    });

    test('PesananDilihat.tahap returns null for expired orders (hidden from 4 tabs)', () {
      final order = {
        'status': 'expired',
        'pesanan_item': [
          {'tanggal_acara': '2026-11-12'},
        ],
      };
      expect(PesananDilihat.tahap(order), isNull);
    });

    test('perluBuktiTransfer and bisaDibatalkan return false for expired orders', () {
      final order = {
        'status': 'expired',
        'pesanan_item': [
          {'tanggal_acara': '2026-11-12'},
        ],
      };
      expect(StatusPesanan.perluBuktiTransfer(order), isFalse);
      expect(StatusPesanan.bisaDibatalkan(order), isFalse);
    });
  });
}
