import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

// ============================================================
// KEMBALI KE ATAS (BACK-TO-TOP)
// ============================================================
//
// Bungkus isi halaman yang bisa digulir:
//
//   body: KembaliKeAtas(child: ListView(...))
//
// Tombol bulat putih berpanah jingga muncul di kanan bawah setelah
// halaman digulir lebih dari [ambang] piksel, dan menggulir kembali
// ke atas dengan halus saat diketuk. Karena diletakkan di `body`,
// tombol selalu berada di atas bottomNavigationBar / bilah aksi.
//
// Tidak perlu ScrollController di tiap halaman: posisi gulir dibaca
// dari ScrollNotification milik daftar vertikal di dalamnya (daftar
// horizontal seperti carousel diabaikan), sehingga juga bekerja di
// balik RefreshIndicator, CustomScrollView, atau TabBarView. Bila
// halaman sudah punya ScrollController sendiri, berikan lewat
// [controller].
// ============================================================

class KembaliKeAtas extends StatefulWidget {
  const KembaliKeAtas({
    super.key,
    required this.child,
    this.controller,
    this.ambang = 300,
    this.jarakBawah = 16,
  });

  final Widget child;
  final ScrollController? controller;
  final double ambang;

  /// Jarak tombol dari tepi bawah isi halaman.
  final double jarakBawah;

  @override
  State<KembaliKeAtas> createState() => _KembaliKeAtasState();
}

class _KembaliKeAtasState extends State<KembaliKeAtas> {
  static const _oranye = Color(0xFFE0530A);

  bool _tampil = false;
  ScrollPosition? _posisi;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_dariController);
  }

  @override
  void didUpdateWidget(KembaliKeAtas old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_dariController);
      widget.controller?.addListener(_dariController);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_dariController);
    super.dispose();
  }

  void _dariController() {
    final c = widget.controller!;
    if (c.hasClients) _perbarui(c.offset);
  }

  // ScrollMetricsNotification juga dibaca: daftar baru (ganti tab /
  // filter) mengirimnya saat pertama tampil di posisi 0, sehingga
  // tombol ikut hilang walau belum ada gulir.
  bool _dariNotifikasi(Notification n) {
    final (metrics, konteks) = switch (n) {
      ScrollNotification(:final metrics, :final context) => (metrics, context),
      ScrollMetricsNotification(:final metrics, :final context) => (
        metrics,
        context,
      ),
      _ => (null, null),
    };
    if (metrics == null ||
        widget.controller != null ||
        metrics.axis != Axis.vertical) {
      return false;
    }
    if (konteks != null) {
      _posisi = Scrollable.maybeOf(konteks)?.position ?? _posisi;
    }
    _perbarui(metrics.pixels);
    return false;
  }

  void _perbarui(double offset) {
    final tampil = offset > widget.ambang;
    if (tampil != _tampil) setState(() => _tampil = tampil);
  }

  void _keAtas() {
    const durasi = Duration(milliseconds: 500);
    const kurva = Curves.easeOutCubic;

    final c = widget.controller;
    if (c != null && c.hasClients) {
      c.animateTo(0, duration: durasi, curve: kurva);
    } else if (_posisi case final p? when p.hasPixels) {
      p.animateTo(0, duration: durasi, curve: kurva);
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<Notification>(
      onNotification: _dariNotifikasi,
      child: Stack(
        children: [
          Positioned.fill(child: widget.child),
          Positioned(
            right: 16,
            // Lewati area gestur/home indicator bila tidak ada bilah
            // bawah (Scaffold sudah menghapus padding ini bila ada).
            bottom: widget.jarakBawah + MediaQuery.paddingOf(context).bottom,
            child: IgnorePointer(
              ignoring: !_tampil,
              child: AnimatedOpacity(
                opacity: _tampil ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: AnimatedScale(
                  scale: _tampil ? 1 : 0.6,
                  duration: const Duration(milliseconds: 260),
                  curve: _tampil ? Curves.easeOutBack : Curves.easeIn,
                  child: _Tombol(onTap: _keAtas),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tombol extends StatelessWidget {
  const _Tombol({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: t(context, 'Kembali ke atas', 'Back to top'),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFE5E7EB)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: const Icon(
              Icons.keyboard_arrow_up_rounded,
              size: 26,
              color: _KembaliKeAtasState._oranye,
            ),
          ),
        ),
      ),
    );
  }
}
