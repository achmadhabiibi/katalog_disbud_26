import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import 'gambar_jaringan.dart';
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
//   tampilkanToastKeranjang(context); // toast putih di bawah App Bar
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
      // Foto produk yang sama sudah ada di cache disk dari kartunya,
      // jadi animasi tidak mengunduh ulang.
      child: ClipOval(
        child: GambarJaringan(bersih, saatGagal: const _GambarBawaan()),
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

// ============================================================
// TOAST KERANJANG
// ============================================================
//
// Toast putih mengambang tepat di bawah App Bar (dekat ikon keranjang
// tempat item mendarat): meluncur turun sambil memudar, bertahan
// sebentar, lalu naik kembali. Bisa diusap ke atas untuk menutup.
// Dipasang di overlay root sehingga tetap tampil walau layar
// pemanggil ditutup; navigator diambil sekarang untuk alasan yang
// sama.
// ============================================================

OverlayEntry? _toastAktif;

/// [denganAksi] false bila pelanggan memang sedang diarahkan ke
/// keranjang (tombol "Lihat" jadi tidak berguna).
void tampilkanToastKeranjang(BuildContext context, {bool denganAksi = true}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  // Teks dihitung sekarang: context pemanggil bisa sudah tidak aktif
  // saat overlay dibangun ulang.
  final pesan = t(
    context,
    'Berhasil ditambahkan ke keranjang',
    'Added to cart',
  );
  final labelAksi = denganAksi ? t(context, 'Lihat', 'View') : null;

  _toastAktif?.remove();
  _toastAktif = null;

  late final OverlayEntry entry;
  void tutup() {
    if (_toastAktif == entry) _toastAktif = null;
    if (entry.mounted) entry.remove();
  }

  entry = OverlayEntry(
    builder: (_) => _ToastKeranjang(
      pesan: pesan,
      labelAksi: labelAksi,
      onAksi: () => navigator.push(
        MaterialPageRoute(builder: (_) => const KeranjangScreen()),
      ),
      onSelesai: tutup,
    ),
  );
  _toastAktif = entry;
  overlay.insert(entry);
}

class _ToastKeranjang extends StatefulWidget {
  const _ToastKeranjang({
    required this.pesan,
    required this.labelAksi,
    required this.onAksi,
    required this.onSelesai,
  });

  final String pesan;
  final String? labelAksi;
  final VoidCallback onAksi;
  final VoidCallback onSelesai;

  @override
  State<_ToastKeranjang> createState() => _ToastKeranjangState();
}

class _ToastKeranjangState extends State<_ToastKeranjang>
    with SingleTickerProviderStateMixin {
  static const _tampil = Duration(milliseconds: 3200);

  static const _oranye = Color(0xFFE0530A);
  static const _teks = Color(0xFF1F2937);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _kurva = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<Offset> _geser = Tween(
    begin: const Offset(0, -0.6),
    end: Offset.zero,
  ).animate(_kurva);

  Timer? _timer;
  bool _menutup = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _timer = Timer(_tampil, _tutup);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  Future<void> _tutup() async {
    if (_menutup) return;
    _menutup = true;
    _timer?.cancel();
    if (mounted) await _c.reverse();
    widget.onSelesai();
  }

  void _lihat() {
    widget.onAksi();
    _tutup();
  }

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top + kToolbarHeight + 8;

    return Positioned(
      top: atas,
      left: 16,
      right: 16,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: FadeTransition(
            opacity: _kurva,
            child: SlideTransition(
              position: _geser,
              child: GestureDetector(
                // Usap ke atas untuk menutup lebih cepat.
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) < -100) _tutup();
                },
                child: Semantics(
                  liveRegion: true,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Container(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        10,
                        widget.labelAksi == null ? 16 : 6,
                        10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFF0F0F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: const BoxDecoration(
                              color: Color(0xFFDCFCE7),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              widget.pesan,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.3,
                                fontWeight: FontWeight.w600,
                                color: _teks,
                              ),
                            ),
                          ),
                          if (widget.labelAksi != null) ...[
                            const SizedBox(width: 4),
                            TextButton(
                              onPressed: _lihat,
                              style: TextButton.styleFrom(
                                foregroundColor: _oranye,
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              child: Text(widget.labelAksi!),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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
