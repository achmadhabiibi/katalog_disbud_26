import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/guest_profile_view.dart';

void main() {
  testWidgets('GuestProfileView renders clean editorial welcome and partner cards',
      (tester) async {
    bool loginPressed = false;
    bool registerPressed = false;
    bool partnerPressed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GuestProfileView(
            onLogin: () => loginPressed = true,
            onRegister: () => registerPressed = true,
            onPartnerRegister: () => partnerPressed = true,
          ),
        ),
      ),
    );

    // Verify Card 1 editorial micro-label, heading, and subtitle
    expect(find.text('KATALOG DISBUD · DKI JAKARTA'), findsOneWidget);
    expect(find.text('Masuk ke Akun Anda'), findsOneWidget);
    expect(
      find.text(
        'Kelola pemesanan pertunjukan tari dan musik, pantau status pembayaran, serta simpan riwayat acara Anda.',
      ),
      findsOneWidget,
    );

    // Verify Action Buttons
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Daftar Akun Baru'), findsOneWidget);

    // Verify Card 2 partner onboarding card
    expect(find.text('MITRA & PENGELOLA'), findsOneWidget);
    expect(find.text('Punya Sanggar Tari atau Grup Musik?'), findsOneWidget);
    expect(
      find.text(
        'Daftarkan profil sanggar atau pemusik Anda agar tampil di katalog resmi Dinas Kebudayaan dan menerima pesanan langsung.',
      ),
      findsOneWidget,
    );
    expect(find.text('Daftar sebagai Pengelola'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);

    // Verify old pastel boxes and banners are NOT present
    expect(find.text('Pemesanan Mudah'), findsNothing);
    expect(find.text('Katalog Lengkap'), findsNothing);
    expect(find.text('Ulasan Asli'), findsNothing);

    // Test button taps
    await tester.tap(find.text('Masuk'));
    await tester.pump();
    expect(loginPressed, isTrue);

    await tester.tap(find.text('Daftar Akun Baru'));
    await tester.pump();
    expect(registerPressed, isTrue);

    await tester.tap(find.text('Daftar sebagai Pengelola'));
    await tester.pump();
    expect(partnerPressed, isTrue);
  });

  testWidgets('GuestProfileView respects maxWidth constraint and responsive padding',
      (tester) async {
    // Mobile Viewport (400px wide)
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GuestProfileView(),
        ),
      ),
    );

    final constrainedBoxFinder = find.byType(ConstrainedBox);
    expect(constrainedBoxFinder, findsWidgets);

    final constrainedBox = tester.widget<ConstrainedBox>(
      find.ancestor(
        of: find.byType(ListView),
        matching: find.byType(ConstrainedBox),
      ),
    );
    expect(constrainedBox.constraints.maxWidth, 560);

    // Mobile horizontal padding should be 20.0
    final listViewMobile = tester.widget<ListView>(find.byType(ListView));
    expect(
      (listViewMobile.padding as EdgeInsets).left,
      20.0,
    );

    // Tablet/Desktop Viewport (900px wide)
    tester.view.physicalSize = const Size(900, 800);
    await tester.pump();

    final listViewDesktop = tester.widget<ListView>(find.byType(ListView));
    expect(
      (listViewDesktop.padding as EdgeInsets).left,
      32.0,
    );
  });
}
