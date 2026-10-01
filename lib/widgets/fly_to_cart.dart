import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../screens/keranjang_screen.dart';
import '../services/keranjang_service.dart';

// ============================================================
// FLY TO CART
// ============================================================
//
// Animasi "terbang ke keranjang" ala Tokopedia/Shopee: gambar kecil
// meluncur melengkung dari tombol "+ Keranjang" ke CartIconButton di
// App Bar. Saat mendarat, jumlah keranjang dinaikkan sehingga ikon
// memantul dan badge bertambah, lalu disegarkan dari server.
//
// Pemakaian:
//   final _tombolKey = GlobalKey();   // pada tombol tambah
//   final _keranjangKey = GlobalKey(); // pada CartIconButton
//   await FlyToCart.terbang(context, dari: _tombolKey, ke: _keranjangKey);
//   tampilkanToastKeranjang(context);
// ============================================================

class FlyToCart {
  FlyToCart._();

  static const _durasi = Duration(milliseconds: 760);

  /// Selesai saat item mendarat. Bila salah satu posisi tidak bisa
  /// dihitung (layar sudah ditutup, ikon tidak tampil), animasi
  /// dilewati dan jumlah keranjang tetap dinaikkan.
  static Future<void> terbang(
    BuildContext context, {
    required GlobalKey dari,
    required GlobalKey ke,
    Widget? gambar,
  }) async {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
    final awal = _pusat(dari, overlayBox);
    final akhir = _pusat(ke, overlayBox);

    if (overlay != null && awal != null && akhir != null) {
      final selesai = Completer<void>();
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _Penerbang(
          awal: awal,
          akhir: akhir,
          durasi: _durasi,
          onMendarat: () {
            entry.remove();
            if (!selesai.isCompleted) selesai.complete();
          },
          child: gambar ?? const _GambarBawaan(),
        ),
      );
      overlay.insert(entry);
      await selesai.future;
    }

    // Item sudah tersimpan sebelum animasi dimulai: naikkan badge
    // sekarang (ikon memantul), lalu cocokkan dengan server.
    KeranjangService.jumlahItem.value++;
    unawaited(KeranjangService.segarkanJumlahKeranjang());
  }

  /// Gambar mini bulat untuk [terbang] dari URL foto produk; ikon
  /// tas belanja bila tidak ada foto atau foto gagal dimuat.
  static Widget gambarBulat(String? url) {
    final bersih = url?.trim() ?? '';
    if (bersih.isEmpty) return const _GambarBawaan();

    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.network(
          bersih,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _GambarBawaan(),
        ),
      ),
    );
  }

  static Offset? _pusat(GlobalKey key, RenderBox? overlayBox) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize || overlayBox == null) {
      return null;
    }
    return box.localToGlobal(
      box.size.center(Offset.zero),
      ancestor: overlayBox,
    );
  }
}

/// Toast bawah setelah item masuk keranjang, dengan aksi langsung ke
/// keranjang. Navigator diambil sekarang supaya aksi tetap jalan
/// walau layar pemanggil sudah ditutup.
void tampilkanToastKeranjang(BuildContext context) {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        backgroundColor: const Color(0xFF1F2937),
        elevation: 4,
        duration: const Duration(seconds: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: Color(0xFF22C55E),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 15,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t(
                  context,
                  'Berhasil ditambahkan ke keranjang',
                  'Added to cart',
                ),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: t(context, 'Lihat Keranjang', 'View Cart'),
          textColor: const Color(0xFFFF9A3D),
          onPressed: () {
            navigator.push(
              MaterialPageRoute(builder: (_) => const KeranjangScreen()),
            );
          },
        ),
      ),
    );
}

class _Penerbang extends StatefulWidget {
  const _Penerbang({
    required this.awal,
    required this.akhir,
    required this.durasi,
    required this.onMendarat,
    required this.child,
  });

  final Offset awal;
  final Offset akhir;
  final Duration durasi;
  final VoidCallback onMendarat;
  final Widget child;

  @override
  State<_Penerbang> createState() => _PenerbangState();
}

class _PenerbangState extends State<_Penerbang>
    with SingleTickerProviderStateMixin {
  static const _ukuran = 46.0;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.durasi,
  );
  late final Animation<double> _jalur = CurvedAnimation(
    parent: _c,
    curve: Curves.easeInOutCubic,
  );

  // Titik kendali kurva: di atas titik awal, setinggi tujuan, sehingga
  // item naik dulu lalu menyapu ke ikon keranjang.
  late final Offset _kendali = Offset(
    widget.awal.dx + (widget.akhir.dx - widget.awal.dx) * 0.15,
    math.min(widget.awal.dy, widget.akhir.dy) - 40,
  );

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onMendarat);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Offset _titik(double t) {
    // Kurva Bezier kuadrat awal -> kendali -> akhir.
    final u = 1 - t;
    return widget.awal * (u * u) +
        _kendali * (2 * u * t) +
        widget.akhir * (t * t);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _jalur.value;
          final posisi = _titik(t);
          // Muncul sedikit membesar, lalu mengecil masuk ke keranjang.
          final skala = t < 0.15
              ? 0.6 + (t / 0.15) * 0.5
              : 1.1 - (t - 0.15) / 0.85 * 0.8;
          final opasitas = t > 0.85 ? 1 - (t - 0.85) / 0.15 * 0.6 : 1.0;

          return Stack(
            children: [
              Positioned(
                left: posisi.dx - _ukuran / 2,
                top: posisi.dy - _ukuran / 2,
                width: _ukuran,
                height: _ukuran,
                child: Opacity(
                  opacity: opasitas.clamp(0.0, 1.0),
                  child: Transform.scale(scale: skala, child: child),
                ),
              ),
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _GambarBawaan extends StatelessWidget {
  const _GambarBawaan();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFF7A00),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF7A00).withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.shopping_bag_outlined,
        size: 22,
        color: Colors.white,
      ),
    );
  }
}
