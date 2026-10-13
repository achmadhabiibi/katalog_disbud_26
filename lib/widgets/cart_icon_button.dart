import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';

import '../screens/keranjang_screen.dart';
import '../services/keranjang_service.dart';
import '../l10n/localized_text.dart';

// ============================================================
// CART ICON BUTTON
// ============================================================
//
// Ikon keranjang + badge jumlah item, dipakai di beberapa layar
// (detail sanggar, pilih paket, dll) supaya pelanggan selalu
// bisa lihat & lanjut ke keranjang tanpa harus balik ke Profile
// dulu.
//
// Badge mengikuti KeranjangService.jumlahItem; setiap kali jumlahnya
// naik ikon memantul sebentar. Beri GlobalKey bila ikon ini menjadi
// tujuan animasi FlyToCart.
// ============================================================

class CartIconButton extends StatefulWidget {
  final Color? color;
  final bool compact;

  const CartIconButton({super.key, this.color, this.compact = false});

  @override
  State<CartIconButton> createState() => _CartIconButtonState();
}

class _CartIconButtonState extends State<CartIconButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pantul = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  // Membesar cepat, sedikit mengecil, lalu kembali: pantulan halus.
  late final Animation<double> _skala = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.28,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.28,
        end: 0.92,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.92,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
  ]).animate(_pantul);

  int _count = KeranjangService.jumlahItem.value;

  @override
  void initState() {
    super.initState();
    KeranjangService.jumlahItem.addListener(_jumlahBerubah);
    KeranjangService.segarkanJumlahKeranjang();
  }

  @override
  void dispose() {
    KeranjangService.jumlahItem.removeListener(_jumlahBerubah);
    _pantul.dispose();
    super.dispose();
  }

  void _jumlahBerubah() {
    final baru = KeranjangService.jumlahItem.value;
    if (baru > _count) _pantul.forward(from: 0);
    setState(() => _count = baru);
  }

  Future<void> _bukaKeranjang() async {
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk untuk melihat keranjangmu.',
        'Sign in to see your cart.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const KeranjangScreen()),
    );
    KeranjangService.segarkanJumlahKeranjang();
  }

  @override
  Widget build(BuildContext context) {
    final iconColor = widget.color ?? const Color(0xFF1F2937);
    final size = widget.compact ? 18.0 : 22.0;

    return SizedBox(
      width: widget.compact ? 30 : 38,
      height: widget.compact ? 34 : 42,
      child: ScaleTransition(
        scale: _skala,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IconButton(
                onPressed: _bukaKeranjang,
                padding: EdgeInsets.zero,
                splashRadius: 20,
                icon: Icon(
                  Icons.shopping_cart_outlined,
                  color: iconColor,
                  size: size,
                ),
              ),
            ),
            if (_count > 0)
              Positioned(
                right: 1,
                top: 1,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 17,
                      minHeight: 17,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF6B2C),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x40FF6B2C),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    // Angka baru masuk dengan sedikit membesar.
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: animation,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: Text(
                        _count > 9 ? '9+' : '$_count',
                        key: ValueKey(_count > 9 ? 10 : _count),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
