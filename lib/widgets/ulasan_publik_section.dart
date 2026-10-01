import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import '../models/media_ulasan.dart';
import '../services/ulasan_publik_service.dart';
import 'media_ulasan_viewer.dart';

// ============================================================
// BAGIAN "ULASAN PEMBELI" (HALAMAN SANGGAR & PEMUSIK)
// ============================================================
//
// Ringkasan rating (rata-rata semua ulasan, sama untuk setiap
// pengunjung) dan kartu ulasan dengan foto/video. Media dibaca lewat
// MediaUlasan.dariUlasan (media -> foto_urls -> foto_url), sehingga
// ulasan lama berfoto satu maupun ulasan baru berfoto/berisi video
// tampil lengkap dari URL publik Storage.
// ============================================================

class UlasanPublikSection extends StatefulWidget {
  const UlasanPublikSection({
    super.key,
    required this.ringkasan,
    this.memuat = false,
    required this.teksKosong,
  });

  final RingkasanUlasan ringkasan;
  final bool memuat;

  /// Contoh: 'Belum ada ulasan untuk sanggar ini.'
  final String teksKosong;

  @override
  State<UlasanPublikSection> createState() => _UlasanPublikSectionState();
}

class _UlasanPublikSectionState extends State<UlasanPublikSection> {
  static const _ink = Color(0xFF212121);
  static const _muted = Color(0xFF6D7588);
  static const _garis = Color(0xFFE5E7EB);
  static const _bintang = Color(0xFFFFB800);
  static const _pratinjau = 3;

  bool _semua = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.ringkasan;
    final tampil = _semua ? r.ulasan : r.ulasan.take(_pratinjau).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                t(context, 'Ulasan Pembeli', 'Customer Reviews'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              if (r.ulasan.isNotEmpty)
                Text(
                  '${r.ulasan.length} ${t(context, 'ulasan', 'reviews')}',
                  style: const TextStyle(fontSize: 12.5, color: _muted),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _ringkasanRating(r),
          const SizedBox(height: 10),
          if (widget.memuat && r.ulasan.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (r.ulasan.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                widget.teksKosong,
                style: const TextStyle(color: _muted, fontSize: 12.5),
              ),
            )
          else ...[
            for (final u in tampil) _KartuUlasan(ulasan: u),
            if (r.ulasan.length > tampil.length)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _semua = true),
                  child: Text(
                    '${t(context, 'Lihat Semua Ulasan', 'See All Reviews')} (${r.ulasan.length})',
                    style: const TextStyle(
                      color: Color(0xFFE0530A),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _ringkasanRating(RingkasanUlasan r) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _garis, width: 0.8),
      ),
      child: Row(
        children: [
          Text(
            r.adaRating ? r.rataRata.toStringAsFixed(1) : '–',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Bintang(rating: r.rataRata, ukuran: 16),
                const SizedBox(height: 3),
                Text(
                  r.adaRating
                      ? t(
                          context,
                          'Dari ${r.jumlahRating} rating pembeli',
                          'From ${r.jumlahRating} customer ratings',
                        )
                      : t(context, 'Belum ada rating', 'No ratings yet'),
                  style: const TextStyle(fontSize: 11.5, color: _muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bintang 1..5 (dibulatkan); 0 = semua kosong.
class Bintang extends StatelessWidget {
  const Bintang({super.key, required this.rating, this.ukuran = 15});

  final double rating;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (i) => Icon(
          i < rating.round() ? Icons.star_rounded : Icons.star_border_rounded,
          color: _UlasanPublikSectionState._bintang,
          size: ukuran,
        ),
      ),
    );
  }
}

class _KartuUlasan extends StatelessWidget {
  const _KartuUlasan({required this.ulasan});

  final Map<String, dynamic> ulasan;

  String? _tanggal(BuildContext context) {
    final waktu = DateTime.tryParse('${ulasan['created_at'] ?? ''}');
    if (waktu == null) return null;
    final en = Localizations.localeOf(context).languageCode == 'en';
    try {
      return DateFormat(
        'd MMM y',
        en ? 'en_US' : 'id_ID',
      ).format(waktu.toLocal());
    } catch (_) {
      return '${waktu.day}/${waktu.month}/${waktu.year}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final rating = ((ulasan['rating'] as num?)?.toDouble() ?? 0).clamp(0, 5);
    final teks = ulasan['ulasan']?.toString().trim() ?? '';
    final media = MediaUlasan.dariUlasan(ulasan);
    final tanggal = _tanggal(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _UlasanPublikSectionState._garis, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: const Color(0xFFFFF1E8),
                child: const Icon(
                  Icons.person,
                  size: 16,
                  color: Color(0xFFE0530A),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t(context, 'Pembeli Terverifikasi', 'Verified Customer'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _UlasanPublikSectionState._ink,
                  ),
                ),
              ),
              if (tanggal != null)
                Text(
                  tanggal,
                  style: const TextStyle(
                    fontSize: 11,
                    color: _UlasanPublikSectionState._muted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Bintang(rating: rating.toDouble()),
          if (teks.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              teks,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: _UlasanPublikSectionState._ink,
              ),
            ),
          ],
          if (media.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in media)
                  GestureDetector(
                    onTap: () => bukaMediaUlasan(context, m),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox.square(
                        dimension: 64,
                        child: mediaUlasanJaringan(
                          m,
                          onError: const ColoredBox(
                            color: Color(0xFFF3F4F6),
                            child: Icon(
                              Icons.broken_image_outlined,
                              size: 20,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
