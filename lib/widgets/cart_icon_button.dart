import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';

import '../screens/keranjang_screen.dart';
import '../services/keranjang_service.dart';

// ============================================================
// CART ICON BUTTON
// ============================================================
//
// Ikon keranjang + badge jumlah item, dipakai di beberapa layar
// (detail sanggar, pilih paket, dll) supaya pelanggan selalu
// bisa lihat & lanjut ke keranjang tanpa harus balik ke Profile
// dulu.
// ============================================================

class CartIconButton extends StatefulWidget {
  final Color? color;
  final bool compact;

  const CartIconButton({super.key, this.color, this.compact = false});

  @override
  State<CartIconButton> createState() => _CartIconButtonState();
}

class _CartIconButtonState extends State<CartIconButton> {
  final _service = KeranjangService();
  int count = 0;

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    try {
      final items = await _service.getKeranjang();
      if (!mounted) return;
      setState(() => count = items.length);
    } catch (_) {
      if (!mounted) return;
      setState(() => count = 0);
    }
  }

  Future<void> _bukaKeranjang() async {
    if (!await pastikanLogin(
      context,
      alasan: 'Masuk untuk melihat keranjangmu.',
    )) {
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const KeranjangScreen()),
    );
    _loadCount();
  }

  @override
  Widget build(BuildContext context) {
    final iconColor = widget.color ?? const Color(0xFF1F2937);
    final size = widget.compact ? 18.0 : 22.0;

    return SizedBox(
      width: widget.compact ? 30 : 38,
      height: widget.compact ? 34 : 42,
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
          if (count > 0)
            Positioned(
              right: 1,
              top: 1,
              child: Container(
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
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
                child: Text(
                  count > 9 ? '9+' : '$count',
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
        ],
      ),
    );
  }
}
