import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/media_ulasan.dart';
import '../services/auth_service.dart' show perubahanAkun;
import '../services/ulasan_publik_service.dart';
import 'media_ulasan_viewer.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// BAGIAN "ULASAN PEMBELI" (HALAMAN SANGGAR & PEMUSIK)
// ============================================================
//
// 1. Ringkasan rating global (rata-rata semua ulasan, sama untuk setiap
//    pengunjung) dengan breakdown bintang 5..1 ala Tokopedia.
// 2. Daftar ulasan pelanggan dalam ListView.builder yang menampilkan
//    nama pelanggan, foto avatar profil, rating, teks, dan media foto/video.
// 3. Tombol tulis ulasan yang dapat digunakan oleh akun yang login
//    (user_id = auth.currentUser!.id) dengan auto-refresh instan
//    dan dukungan sinkronisasi Realtime antar sesi/pengguna.
// ============================================================

class UlasanPublikSection extends StatefulWidget {
  const UlasanPublikSection({
    super.key,
    required this.ringkasan,
    this.memuat = false,
    required this.teksKosong,
    this.sanggarId,
    this.pemusikId,
    this.komunitasId,
    this.namaItem,
    this.onUlasanBerubah,
  });

  final RingkasanUlasan ringkasan;
  final bool memuat;

  /// Contoh: 'Belum ada ulasan untuk sanggar ini.'
  final String teksKosong;

  final String? sanggarId;
  final String? pemusikId;
  final String? komunitasId;
  final String? namaItem;
  final Future<void> Function()? onUlasanBerubah;

  @override
  State<UlasanPublikSection> createState() => _UlasanPublikSectionState();
}

class _UlasanPublikSectionState extends State<UlasanPublikSection> {
  static const _ink = Color(0xFF212121);
  static const _muted = Color(0xFF6D7588);
  static const _garis = Color(0xFFE5E7EB);
  static const _bintang = Color(0xFFFFB800);
  static const _primary = Color(0xFFE0530A);
  static const _pratinjau = 3;

  bool _semua = false;
  RealtimeChannel? _realtimeChannel;

  // Hanya pembeli dengan pesanan/booking selesai di penyedia ini yang
  // boleh menulis ulasan. Diperiksa ulang saat akun berganti.
  Future<bool>? _cekKelayakan;
  bool _bolehUlas = false;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _langgananRealtime();
    _periksaKelayakan();
    _authSub = perubahanAkun().listen(
      (_) => _periksaKelayakan(),
      onError: (Object e) => debugPrint('[UlasanPublik] auth error: $e'),
    );
  }

  Future<bool> _periksaKelayakan() {
    final cek = UlasanPublikService.bolehMengulas(
      sanggarId: widget.sanggarId,
      pemusikId: widget.pemusikId,
      komunitasId: widget.komunitasId,
    );
    _cekKelayakan = cek;
    cek.then((boleh) {
      // Abaikan hasil pemeriksaan lama bila akun sudah berganti lagi.
      if (mounted && identical(_cekKelayakan, cek) && boleh != _bolehUlas) {
        setState(() => _bolehUlas = boleh);
      }
    });
    return cek;
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    _authSub?.cancel();
    super.dispose();
  }

  void _langgananRealtime() {
    if (widget.onUlasanBerubah == null) return;
    try {
      _realtimeChannel = UlasanPublikService.langgananRealtime(
        onBerubah: () {
          if (mounted && widget.onUlasanBerubah != null) {
            widget.onUlasanBerubah!();
          }
        },
      );
    } catch (e) {
      debugPrint('[UlasanPublik] Realtime subscription error: $e');
    }
  }

  Future<void> _bukaDialogTulisUlasan() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Silakan masuk / login terlebih dahulu untuk menulis ulasan.',
              'Please log in first to write a review.',
            ),
          ),
          backgroundColor: _primary,
        ),
      );
      return;
    }

    final boleh = await (_cekKelayakan ?? _periksaKelayakan());
    if (!mounted) return;
    if (!boleh) {
      final sanggar = widget.sanggarId != null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            sanggar
                ? t(
                    context,
                    'Ulasan hanya dapat diberikan oleh pembeli yang telah '
                        'menyelesaikan pesanan di sanggar ini.',
                    'Reviews can only be written by customers who have '
                        'completed a booking with this studio.',
                  )
                : t(
                    context,
                    'Ulasan hanya dapat diberikan oleh pembeli yang telah '
                        'menyelesaikan pesanan di pemusik ini.',
                    'Reviews can only be written by customers who have '
                        'completed a booking with this musician.',
                  ),
          ),
        ),
      );
      return;
    }

    final reviewController = TextEditingController();
    var rating = 5;
    var isSaving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  const Icon(
                    Icons.rate_review_outlined,
                    color: _primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t(context, 'Tulis Ulasan', 'Write a Review'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.namaItem != null &&
                        widget.namaItem!.isNotEmpty) ...[
                      Text(
                        widget.namaItem!,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(5, (index) {
                          final star = index + 1;
                          return IconButton(
                            tooltip: tr('$star bintang', '$star stars'),
                            onPressed: isSaving
                                ? null
                                : () => setDialogState(() => rating = star),
                            icon: Icon(
                              star <= rating
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: _bintang,
                              size: 34,
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: reviewController,
                      enabled: !isSaving,
                      maxLines: 4,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText: t(
                          context,
                          'Ceritakan pengalamanmu (kualitas tarian, kostum, ketepatan waktu)...',
                          'Share your experience (performance quality, costumes, punctuality)...',
                        ),
                        hintStyle: const TextStyle(
                          color: _muted,
                          fontSize: 12.5,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: _garis),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: _primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: Text(
                    t(context, 'Batal', 'Cancel'),
                    style: const TextStyle(color: _muted),
                  ),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final teks = reviewController.text.trim();
                          if (teks.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  t(
                                    context,
                                    'Ulasan tidak boleh kosong.',
                                    'Review cannot be empty.',
                                  ),
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          try {
                            await UlasanPublikService.tambahUlasan(
                              sanggarId: widget.sanggarId,
                              pemusikId: widget.pemusikId,
                              komunitasId: widget.komunitasId,
                              rating: rating,
                              ulasan: teks,
                            );

                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    t(
                                      this.context,
                                      'Terima kasih! Ulasanmu berhasil dikirim.',
                                      'Thank you! Your review has been submitted.',
                                    ),
                                  ),
                                  backgroundColor: const Color(0xFF16A34A),
                                ),
                              );
                              widget.onUlasanBerubah?.call();
                            }
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    tr(
                                      'Gagal mengirim ulasan: ${pesanGalatUmum(e)}',
                                      'Failed to send review: ${pesanGalatUmum(e)}',
                                    ),
                                  ),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    isSaving
                        ? t(context, 'Mengirim...', 'Submitting...')
                        : t(context, 'Kirim Ulasan', 'Submit Review'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    reviewController.dispose();
  }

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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t(context, 'Ulasan Pembeli', 'Customer Reviews'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    r.adaRating
                        ? '${r.ulasan.length} ${t(context, 'ulasan dari pembeli', 'reviews from customers')}'
                        : t(context, 'Belum ada ulasan', 'No reviews yet'),
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _bukaDialogTulisUlasan,
                icon: const Icon(Icons.edit_outlined, size: 14),
                label: Text(
                  t(context, 'Tulis Ulasan', 'Write Review'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                // Belum memenuhi syarat: tampak redup, tetapi tetap bisa
                // diketuk untuk menjelaskan alasannya.
                style: OutlinedButton.styleFrom(
                  foregroundColor: _bolehUlas ? _primary : _muted,
                  side: BorderSide(
                    color: _bolehUlas ? _primary : _garis,
                    width: 1,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ringkasanRating(r),
          const SizedBox(height: 12),
          if (widget.memuat && r.ulasan.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _primary,
                  ),
                ),
              ),
            )
          else if (r.ulasan.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _garis),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.rate_review_outlined,
                    color: _muted,
                    size: 32,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.teksKosong,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted, fontSize: 12.5),
                  ),
                ],
              ),
            )
          else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tampil.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                return _KartuUlasan(ulasan: tampil[index]);
              },
            ),
            if (r.ulasan.length > tampil.length)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: TextButton(
                    onPressed: () => setState(() => _semua = true),
                    child: Text(
                      '${t(context, 'Lihat Semua Ulasan', 'See All Reviews')} (${r.ulasan.length})',
                      style: const TextStyle(
                        color: _primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// Breakdown rating gaya Tokopedia: Skor besar di kiri, bar distribusi di kanan
  Widget _ringkasanRating(RingkasanUlasan r) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _garis, width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Skor rating utama
          Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      r.adaRating ? r.rataRata.toStringAsFixed(1) : '0.0',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      '/ 5.0',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Bintang(rating: r.rataRata, ukuran: 16),
                const SizedBox(height: 4),
                Text(
                  r.adaRating
                      ? '${r.jumlahRating} ${t(context, 'rating', 'ratings')}'
                      : t(context, 'Belum ada rating', 'No ratings yet'),
                  style: const TextStyle(fontSize: 11, color: _muted),
                ),
              ],
            ),
          ),

          // Garis pemisah vertikal
          Container(
            height: 80,
            width: 1,
            color: _garis,
            margin: const EdgeInsets.symmetric(horizontal: 12),
          ),

          // Breakdown bar per bintang (5..1) ala Tokopedia
          Expanded(
            flex: 6,
            child: Column(
              children: [
                for (int star = 5; star >= 1; star--)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 13,
                          color: _bintang,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '$star',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: r.persentaseBintang(star),
                              backgroundColor: const Color(0xFFE5E7EB),
                              color: _bintang,
                              minHeight: 5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${r.distribusi[star] ?? 0}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: _muted,
                            ),
                          ),
                        ),
                      ],
                    ),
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

  String _namaPengguna(BuildContext context) {
    final raw =
        ulasan['user_name']?.toString().trim() ??
        ulasan['nama_user']?.toString().trim();
    if (raw != null && raw.isNotEmpty) return raw;
    return t(context, 'Pembeli Terverifikasi', 'Verified Customer');
  }

  String? _avatarUrl() {
    final url = ulasan['avatar_url']?.toString().trim();
    return (url != null && url.isNotEmpty) ? url : null;
  }

  @override
  Widget build(BuildContext context) {
    final rating = ((ulasan['rating'] as num?)?.toDouble() ?? 0).clamp(0, 5);
    final teks = ulasan['ulasan']?.toString().trim() ?? '';
    final media = MediaUlasan.dariUlasan(ulasan);
    final tanggal = _tanggal(context);
    final nama = _namaPengguna(context);
    final avatar = _avatarUrl();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _UlasanPublikSectionState._garis, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Avatar pembeli
              CircleAvatar(
                radius: 15,
                backgroundColor: const Color(0xFFFFF1E8),
                // Avatar 30 dp: cache disk + decode kecil.
                backgroundImage: avatar != null
                    ? ResizeImage(
                        CachedNetworkImageProvider(avatar),
                        width: (30 * MediaQuery.devicePixelRatioOf(context))
                            .ceil(),
                      )
                    : null,
                child: avatar == null
                    ? Text(
                        nama.isNotEmpty ? nama[0].toUpperCase() : 'U',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _UlasanPublikSectionState._primary,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nama,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _UlasanPublikSectionState._ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        const Icon(
                          Icons.verified,
                          size: 11,
                          color: Color(0xFF16A34A),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          t(context, 'Pembeli Terverifikasi', 'Verified Buyer'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: Color(0xFF16A34A),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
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
          const SizedBox(height: 8),
          Bintang(rating: rating.toDouble(), ukuran: 14),
          if (teks.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              teks,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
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
