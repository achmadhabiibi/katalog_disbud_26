import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katalog_disbud/widgets/batas_lebar_aplikasi.dart';

void main() {
  const kunciHalaman = Key('halaman');

  Widget aplikasi() {
    return MaterialApp(
      builder: (context, child) =>
          BatasLebarAplikasi(child: child ?? const SizedBox.shrink()),
      home: const _HalamanBerstatus(key: kunciHalaman),
    );
  }

  Future<void> aturLayar(WidgetTester tester, Size ukuran) async {
    tester.view.physicalSize = ukuran;
    tester.view.devicePixelRatio = 1;
    await tester.pump();
  }

  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets('layar HP tidak berubah: lebar penuh & MediaQuery asli', (
    tester,
  ) async {
    await aturLayar(tester, const Size(390, 844));
    await tester.pumpWidget(aplikasi());

    expect(tester.getSize(find.byType(Scaffold)), const Size(390, 844));
    expect(tester.getTopLeft(find.byType(Scaffold)), Offset.zero);
    final state = tester.state<_HalamanBerstatusState>(
      find.byKey(kunciHalaman),
    );
    expect(state.lebarMediaQuery, 390);
  });

  testWidgets('layar lebar: kolom 1200 di tengah, MediaQuery ikut', (
    tester,
  ) async {
    await aturLayar(tester, const Size(1600, 900));
    await tester.pumpWidget(aplikasi());

    expect(tester.getSize(find.byType(Scaffold)), const Size(1200, 900));
    expect(tester.getTopLeft(find.byType(Scaffold)), const Offset(200, 0));
    final state = tester.state<_HalamanBerstatusState>(
      find.byKey(kunciHalaman),
    );
    expect(state.lebarMediaQuery, 1200);
  });

  testWidgets('dialog ikut berada di dalam kolom', (tester) async {
    await aturLayar(tester, const Size(1600, 900));
    await tester.pumpWidget(aplikasi());

    showDialog<void>(
      context: tester.element(find.byKey(kunciHalaman)),
      builder: (_) => const AlertDialog(content: Text('Halo')),
    );
    await tester.pumpAndSettle();

    final kotak = tester.getRect(find.byType(AlertDialog));
    expect(kotak.left, greaterThanOrEqualTo(200));
    expect(kotak.right, lessThanOrEqualTo(1400));
  });

  testWidgets('melewati batas lebar tidak me-reset state halaman', (
    tester,
  ) async {
    await aturLayar(tester, const Size(800, 900));
    await tester.pumpWidget(aplikasi());
    tester.state<_HalamanBerstatusState>(find.byKey(kunciHalaman)).hitung = 7;

    await aturLayar(tester, const Size(1600, 900));
    await aturLayar(tester, const Size(500, 900));

    expect(
      tester.state<_HalamanBerstatusState>(find.byKey(kunciHalaman)).hitung,
      7,
    );
  });
}

class _HalamanBerstatus extends StatefulWidget {
  const _HalamanBerstatus({super.key});

  @override
  State<_HalamanBerstatus> createState() => _HalamanBerstatusState();
}

class _HalamanBerstatusState extends State<_HalamanBerstatus> {
  int hitung = 0;
  double lebarMediaQuery = 0;

  @override
  Widget build(BuildContext context) {
    lebarMediaQuery = MediaQuery.sizeOf(context).width;
    return const Scaffold(body: SizedBox.expand());
  }
}
