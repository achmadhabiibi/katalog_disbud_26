import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../widgets/tombol_gradien.dart';

// ============================================================
// 11. TOKOPEDIA STICKY BOTTOM ACTION BAR
// ============================================================
//
// Kiri  : ikon Chat polos (tanpa bingkai), lebar tetap 44.
// Tengah: + Keranjang -> pilih paket & tarian, simpan ke keranjang.
// Kanan : Pesan Tarian -> pilih paket & tarian, lalu langsung ke
//         checkout untuk pesanan itu saja.
// Dua tombol aksi berbagi sisa lebar (5 : 6) dengan FittedBox,
// jadi teks mengecil (bukan overflow) di layar sempit.
// Pendaftaran kursus lewat tombol "Daftar" di tiap kartu kursus.
// ============================================================

class SanggarBottomBar extends StatelessWidget {
  const SanggarBottomBar({
    super.key,
    required this.membukaChat,
    required this.onChat,
    required this.onKeranjang,
    required this.onPesan,
  });

  /// Ruang chat sedang dibuka: ikon chat diganti spinner & dinonaktifkan.
  final bool membukaChat;

  final VoidCallback onChat;
  final VoidCallback onKeranjang;
  final VoidCallback onPesan;

  static const Color _jingga = Color(0xFFE0530A);
  static const Color _slate = Color(0xFF1F2937);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: Color(0xFFE5E7EB), width: 0.8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 12, 8),
          child: Row(
            children: [
              // 1. Chat: ikon polos slate, tanpa bingkai; spinner saat
              //    ruang chat sedang dibuka.
              IconButton(
                tooltip: tr('Chat dengan sanggar', 'Chat with the studio'),
                onPressed: membukaChat ? null : onChat,
                style: IconButton.styleFrom(
                  foregroundColor: _slate,
                  highlightColor: _slate.withValues(alpha: 0.08),
                  fixedSize: const Size(44, 44),
                  minimumSize: const Size(44, 44),
                  padding: EdgeInsets.zero,
                ),
                icon: membukaChat
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _slate,
                        ),
                      )
                    : const Icon(Icons.chat_bubble_outline_rounded, size: 24),
              ),
              const SizedBox(width: 6),

              // 2. + Keranjang: garis & teks jingga.
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: onKeranjang,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _jingga,
                      side: const BorderSide(color: _jingga, width: 1.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        tr('+ Keranjang', '+ Cart'),
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // 3. Pesan Tarian (utama): pilih tarian -> checkout.
              Expanded(
                flex: 6,
                child: TombolGradien(
                  onPressed: onPesan,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tr('Pesan Tarian', 'Order Dance'),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 13.5,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
