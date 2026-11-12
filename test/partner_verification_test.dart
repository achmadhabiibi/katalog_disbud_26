import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:katalog_disbud/models/status_partner.dart';
import 'package:katalog_disbud/widgets/kartu_verifikasi_partner.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });
  group('PartnerApplication Model Tests', () {
    test('creates PartnerApplication from Sanggar pending row correctly', () {
      final row = {
        'id': 'sanggar-app-1',
        'status': 'pending',
        'created_at': '2026-11-12T09:20:00Z',
        'sanggar': {
          'id': 'sanggar-1',
          'nama_sanggar': 'Gayatari Nusantara',
        },
        'pic_nama': 'Budi Santoso',
        'pic_telepon': '08123456789',
      };

      final app = PartnerApplication.fromSanggar(row);
      expect(app.tipe, PartnerType.sanggar);
      expect(app.status, PartnerStatus.pending);
      expect(app.isPending, isTrue);
      expect(app.isNone, isFalse);
      expect(app.entityName, 'Gayatari Nusantara');
      expect(app.picNama, 'Budi Santoso');
    });

    test('creates PartnerApplication from Pemusik rejected row with reason', () {
      final row = {
        'id': 'pemusik-app-1',
        'status': 'rejected',
        'created_at': '2026-11-10T14:30:00Z',
        'nama_musisi': 'Grup Gambang Kromong Modern',
        'alasan_penolakan': 'Foto dokumen profil buram dan tidak terbaca.',
      };

      final app = PartnerApplication.fromPemusik(row);
      expect(app.tipe, PartnerType.pemusik);
      expect(app.status, PartnerStatus.rejected);
      expect(app.isRejected, isTrue);
      expect(app.entityName, 'Grup Gambang Kromong Modern');
      expect(app.rejectionReason, 'Foto dokumen profil buram dan tidak terbaca.');
    });

    test('creates PartnerApplication from approved row', () {
      final row = {
        'id': 'pemusik-app-2',
        'status': 'approved',
        'created_at': '2026-11-01T10:00:00Z',
        'nama_musisi': 'Sanggar Gambang Melodi',
      };

      final app = PartnerApplication.fromPemusik(row);
      expect(app.tipe, PartnerType.pemusik);
      expect(app.status, PartnerStatus.approved);
      expect(app.isApproved, isTrue);
    });
  });

  group('KartuVerifikasiPartner Widget Tests', () {
    testWidgets('renders Pending state with warm amber pill and action buttons', (tester) async {
      final app = PartnerApplication(
        tipe: PartnerType.sanggar,
        status: PartnerStatus.pending,
        entityName: 'Gayatari Nusantara',
        createdAt: DateTime(2026, 11, 12, 9, 20),
      );

      bool lihatDetailClicked = false;
      bool hubungiAdminClicked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KartuVerifikasiPartner(
              application: app,
              onLihatDetail: () => lihatDetailClicked = true,
              onHubungiAdmin: () => hubungiAdminClicked = true,
            ),
          ),
        ),
      );

      expect(find.text('PENGAJUAN PENGELOLA SANGGAR'), findsOneWidget);
      expect(find.text('Gayatari Nusantara'), findsOneWidget);
      expect(find.text('Menunggu Verifikasi'), findsOneWidget);
      expect(find.text('Pengajuan Terkirim'), findsOneWidget);
      expect(find.text('Pemeriksaan Dokumen oleh Admin Pusat'), findsOneWidget);
      expect(find.text('Aktivasi Dashboard Pengelola'), findsOneWidget);

      final detailBtn = find.text('Lihat Detail & Dokumen Pengajuan');
      expect(detailBtn, findsOneWidget);
      await tester.tap(detailBtn);
      expect(lihatDetailClicked, isTrue);

      final adminBtn = find.text('Hubungi Admin Pusat');
      expect(adminBtn, findsOneWidget);
      await tester.tap(adminBtn);
      expect(hubungiAdminClicked, isTrue);
    });

    testWidgets('renders Rejected state with admin callout and Perbaiki button', (tester) async {
      final app = PartnerApplication(
        tipe: PartnerType.pemusik,
        status: PartnerStatus.rejected,
        entityName: 'Sanggar Nada Betawi',
        rejectionReason: 'Format dokumen KTP PIC harus jelas.',
        createdAt: DateTime(2026, 11, 11, 8, 0),
      );

      bool perbaikiClicked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KartuVerifikasiPartner(
              application: app,
              onPerbaiki: () => perbaikiClicked = true,
            ),
          ),
        ),
      );

      expect(find.text('PENGAJUAN AKUN PEMUSIK'), findsOneWidget);
      expect(find.text('Sanggar Nada Betawi'), findsOneWidget);
      expect(find.text('Perlu Perbaikan'), findsOneWidget);
      expect(find.text('Catatan dari Admin Pusat:'), findsOneWidget);
      expect(find.text('Format dokumen KTP PIC harus jelas.'), findsOneWidget);

      final perbaikiBtn = find.text('Perbaiki & Ajukan Ulang');
      expect(perbaikiBtn, findsOneWidget);
      await tester.tap(perbaikiBtn);
      expect(perbaikiClicked, isTrue);
    });

    testWidgets('renders Approved state with Dashboard Sanggar button', (tester) async {
      final app = PartnerApplication(
        tipe: PartnerType.sanggar,
        status: PartnerStatus.approved,
        entityName: 'Gayatari Nusantara',
        createdAt: DateTime(2026, 11, 5, 10, 0),
      );

      bool dashboardClicked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KartuVerifikasiPartner(
              application: app,
              onMasukDashboard: () => dashboardClicked = true,
            ),
          ),
        ),
      );

      expect(find.text('Terverifikasi'), findsOneWidget);
      final dashboardBtn = find.text('Masuk ke Dashboard Sanggar');
      expect(dashboardBtn, findsOneWidget);
      await tester.tap(dashboardBtn);
      expect(dashboardClicked, isTrue);
    });
  });
}
