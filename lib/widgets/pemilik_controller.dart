import 'package:flutter/widgets.dart';

// ============================================================
// PEMILIK CONTROLLER (untuk dialog/bottom sheet)
// ============================================================
//
// Controller yang dibuat di fungsi pembuka dialog tidak boleh
// di-dispose tepat setelah `await showDialog(...)`: Future itu selesai
// saat dialog di-pop, padahal TextField masih hidup selama animasi
// tutup. Bila keyboard masih terbuka, TextField menyentuh controller
// yang sudah di-dispose ("TextEditingController was used after being
// disposed").
//
// Bungkus isi dialog dengan widget ini: controller di-dispose saat
// dialog benar-benar dilepas dari tree. Baca nilai controller
// langsung setelah `await showDialog(...)`, sebelum await berikutnya.
// ============================================================

class PemilikController extends StatefulWidget {
  const PemilikController({
    super.key,
    required this.controllers,
    required this.child,
  });

  final List<ChangeNotifier> controllers;
  final Widget child;

  @override
  State<PemilikController> createState() => _PemilikControllerState();
}

class _PemilikControllerState extends State<PemilikController> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
