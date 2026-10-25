import 'package:flutter/material.dart';

import '../../l10n/localized_text.dart';
import '../../widgets/gambar_jaringan.dart';
import 'gaya_sanggar.dart';

// ============================================================
// 3. OFFICIAL MERCHANT CARD (Tokopedia Store Badge)
// ============================================================

class SanggarKartuMerchant extends StatelessWidget {
  const SanggarKartuMerchant({
    super.key,
    required this.nama,
    required this.logoUrl,
    required this.namaPic,
    required this.onBukaLogo,
    required this.onChat,
  });

  final String nama;

  /// URL logo (sudah di-trim); kosong = logo cadangan, tidak bisa diketuk.
  final String logoUrl;

  /// Nama ketua / PIC; kosong = tampilkan kota.
  final String namaPic;

  final VoidCallback onBukaLogo;

  /// Chat langsung dengan pengelola sanggar (in-app).
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: PaletSanggar.border, width: 0.8),
        ),
        child: Row(
          children: [
            // Logo / Avatar with Verified Tick
            Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  onTap: logoUrl.isNotEmpty ? onBukaLogo : null,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      width: 48,
                      height: 48,
                      color: const Color(0xFFF3F4F6),
                      child: logoUrl.isNotEmpty
                          ? GambarJaringan(
                              logoUrl,
                              saatGagal: const LogoCadangan(
                                latar: Colors.white,
                              ),
                            )
                          : const LogoCadangan(latar: Colors.white),
                    ),
                  ),
                ),
                const Positioned(
                  bottom: -2,
                  right: -2,
                  child: Icon(
                    Icons.check_circle,
                    size: 16,
                    color: PaletSanggar.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),

            // Store Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: PaletSanggar.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    namaPic.isNotEmpty
                        ? tr('Ketua: $namaPic', 'Leader: $namaPic')
                        : tr('Kota Depok', 'Depok City'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PaletSanggar.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 12,
                        color: PaletSanggar.primary,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          tr('Terverifikasi & Aktif', 'Verified & Active'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: PaletSanggar.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            OutlinedButton.icon(
              onPressed: onChat,
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 14),
              label: const Text('Chat'),
              style: OutlinedButton.styleFrom(
                foregroundColor: PaletSanggar.primary,
                side: const BorderSide(color: PaletSanggar.primary, width: 1),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
