import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/models/status_pesanan.dart';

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
}
