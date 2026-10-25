import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/app_localizations.dart';
import '../services/keranjang_service.dart';
import '../services/kontak_profil.dart';
import '../services/whatsapp_helper.dart';
import '../widgets/tombol_gradien.dart';
import 'upload_bukti_booking_screen.dart';
import '../l10n/localized_text.dart';
import '../utils/image_compress_helper.dart';
import '../utils/pesan_galat.dart';

class BookingSayaScreen extends StatefulWidget {
  const BookingSayaScreen({super.key});

  @override
  State<BookingSayaScreen> createState() => _BookingSayaScreenState();
}

class _BookingSayaScreenState extends State<BookingSayaScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  static const Color bg = Color(0xFFFFFAF4);
  static const Color orange = Color(0xFFF27A00);
  static const Color darkOrange = Color(0xFFD95F00);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  bool isLoading = true;
  String? errorMessage;

  List<Map<String, dynamic>> bookings = [];
  final Set<String> reviewedBookingIds = {};
  final Map<String, Map<String, dynamic>> reviewsByBookingId = {};
  bool isReviewDialogOpen = false;

  @override
  void initState() {
    super.initState();
    loadBookings();
  }

  // ============================================================
  // LOAD BOOKINGS
  // ============================================================

  Future<void> loadBookings() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = AppLocalizations.of(
          context,
        ).translate('bookingLoginRequired');
      });

      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    // ----------------------------------------------------------
    // QUERY DENGAN JOIN
    // ----------------------------------------------------------

    try {
      final data = await supabase
          .from('booking_sanggar')
          .select('''
            *,
            sanggar:sanggar_id (*),
            jadwal:jadwal_id (*)
          ''')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      if (!mounted) return;

      await _loadReviewedBookingIds(List<Map<String, dynamic>>.from(data));
      if (!mounted) return;

      setState(() {
        bookings = List<Map<String, dynamic>>.from(data);
        isLoading = false;
      });

      _promptForPendingReview();

      return;
    } catch (e) {
      debugPrint('Gagal memuat booking dengan join: $e');
    }

    // ----------------------------------------------------------
    // FALLBACK TANPA JOIN
    // ----------------------------------------------------------

    try {
      final data = await supabase
          .from('booking_sanggar')
          .select('*')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      if (!mounted) return;

      await _loadReviewedBookingIds(List<Map<String, dynamic>>.from(data));
      if (!mounted) return;

      setState(() {
        bookings = List<Map<String, dynamic>>.from(data);
        isLoading = false;
      });

      _promptForPendingReview();
    } catch (e) {
      debugPrint('Gagal memuat booking fallback: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = AppLocalizations.of(
          context,
        ).translate('bookingLoadFailed');
      });
    }
  }

  Future<void> _loadReviewedBookingIds(
    List<Map<String, dynamic>> loadedBookings,
  ) async {
    reviewedBookingIds.clear();
    reviewsByBookingId.clear();

    final bookingIds = loadedBookings
        .map((booking) => booking['id'])
        .where((id) => id != null)
        .toList();

    if (bookingIds.isEmpty) return;

    try {
      final reviews = await supabase
          .from('ulasan_booking')
          .select('booking_id, foto_url')
          .inFilter(
            'booking_id',
            bookingIds.map((id) => id.toString()).toList(),
          );

      for (final review in reviews) {
        final bookingId = review['booking_id'].toString();
        reviewedBookingIds.add(bookingId);
        reviewsByBookingId[bookingId] = Map<String, dynamic>.from(review);
      }
    } catch (e) {
      // Tabel ulasan mungkin belum dibuat pada project Supabase lama.
      debugPrint('Gagal memuat status ulasan: $e');
    }
  }

  void _promptForPendingReview() {
    if (!mounted || isReviewDialogOpen) return;

    Map<String, dynamic>? pendingReview;
    for (final booking in bookings) {
      final status = booking['status']?.toString().toLowerCase();
      final id = booking['id'];
      if ((status == 'completed' || status == 'selesai') &&
          id != null &&
          !reviewedBookingIds.contains(id.toString())) {
        pendingReview = booking;
        break;
      }
    }

    if (pendingReview == null) return;

    isReviewDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _showReviewDialog(pendingReview!);
      isReviewDialogOpen = false;
      if (mounted) _promptForPendingReview();
    });
  }

  Future<void> _showReviewDialog(Map<String, dynamic> booking) async {
    final sanggar = _mapValue(booking['sanggar']);
    final namaSanggar =
        sanggar['nama_sanggar']?.toString() ?? tr('Sanggar', 'Studio');
    final reviewController = TextEditingController();
    var rating = 5;
    var isSaving = false;
    Uint8List? fotoBytes;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(tr('Bagikan pengalamanmu', 'Share your experience')),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(
                        'Bagaimana penampilan $namaSanggar?',
                        'How was $namaSanggar\'s performance?',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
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
                            color: Colors.amber.shade700,
                            size: 34,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: reviewController,
                      enabled: !isSaving,
                      maxLines: 4,
                      maxLength: 500,
                      decoration: InputDecoration(
                        labelText: tr('Ulasan', 'Review'),
                        hintText: tr(
                          'Contoh: Makasih, penampilannya terbaik dan meriah!',
                          'Example: Thank you, the performance was great and lively!',
                        ),
                        hintStyle: const TextStyle(color: Colors.grey),
                        helperText: tr(
                          'Ceritakan acara atau pengalamanmu bersama sanggar.',
                          'Tell us about your event or experience with the studio.',
                        ),
                        helperStyle: const TextStyle(color: Colors.grey),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: isSaving
                          ? null
                          : () async {
                              try {
                                final file = await ImagePicker().pickImage(
                                  source: ImageSource.gallery,
                                  imageQuality: 85,
                                );
                                if (file == null) return;
                                final bytes = await file.readAsBytes();
                                if (!context.mounted || bytes.isEmpty) return;
                                setDialogState(() => fotoBytes = bytes);
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        tr(
                                          'Gagal memilih foto: ${pesanGalatUmum(e)}',
                                          'Failed to pick photo: ${pesanGalatUmum(e)}',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(
                        fotoBytes == null
                            ? tr(
                                'Tambahkan foto sanggar (opsional)',
                                'Add a studio photo (optional)',
                              )
                            : tr('Ganti foto sanggar', 'Change studio photo'),
                      ),
                    ),
                    if (fotoBytes != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          fotoBytes!,
                          height: 120,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          // Decode selebar layar, bukan resolusi kamera.
                          cacheWidth:
                              (MediaQuery.sizeOf(context).width *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .ceil(),
                          errorBuilder: (_, error, _) => SizedBox(
                            height: 120,
                            child: Center(
                              child: Text(
                                tr(
                                  'Foto tidak dapat ditampilkan',
                                  'Photo cannot be displayed',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TombolGradien(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final review = reviewController.text.trim();
                          if (review.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  tr(
                                    'Ulasan wajib diisi.',
                                    'Review is required.',
                                  ),
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          try {
                            String? fotoUrl;
                            if (fotoBytes != null) {
                              final uid = supabase.auth.currentUser!.id;
                              final fileName =
                                  'review_${booking['id']}_'
                                  '${DateTime.now().millisecondsSinceEpoch}.jpg';
                              final storagePath = '$uid/review/$fileName';
                              // Foto ulasan tampil publik: bucket media
                              // ulasan, bukan bukti_transfer (privat).
                              const bucket = KeranjangService.bucketMediaUlasan;
                              // Bukan gambar -> GambarTidakValid; selain
                              // itu JPEG <= 1 MB, sesuai label contentType.
                              final jpeg =
                                  await ImageCompressHelper.compressImage(
                                    fotoBytes!,
                                  );
                              await supabase.storage
                                  .from(bucket)
                                  .uploadBinary(
                                    storagePath,
                                    jpeg,
                                    fileOptions: const FileOptions(
                                      contentType: 'image/jpeg',
                                      upsert: false,
                                    ),
                                  )
                                  .timeout(
                                    const Duration(seconds: 30),
                                    onTimeout: () => throw Exception(
                                      tr(
                                        'Upload foto terlalu lama. Periksa koneksi internet dan Storage Supabase.',
                                        'Photo upload took too long. Check your internet connection and Supabase Storage.',
                                      ),
                                    ),
                                  );
                              fotoUrl = supabase.storage
                                  .from(bucket)
                                  .getPublicUrl(storagePath);
                            }
                            final curUser = supabase.auth.currentUser;
                            final meta = curUser?.userMetadata;
                            final uName =
                                KontakProfil.nama ??
                                meta?['nama']?.toString().trim() ??
                                meta?['name']?.toString().trim() ??
                                meta?['full_name']?.toString().trim() ??
                                curUser?.email?.split('@').first ??
                                'Pengguna';
                            final avUrl =
                                meta?['avatar_url']?.toString().trim() ??
                                meta?['picture']?.toString().trim() ??
                                '';

                            try {
                              if (curUser != null) {
                                await supabase.from('profiles').upsert({
                                  'id': curUser.id,
                                  'user_name': uName,
                                  'avatar_url': avUrl,
                                  'updated_at': DateTime.now()
                                      .toIso8601String(),
                                });
                              }
                            } catch (_) {}

                            final ulasanMap = <String, dynamic>{
                              'booking_id': booking['id'],
                              'user_id': curUser!.id,
                              'sanggar_id': booking['sanggar_id'],
                              'rating': rating,
                              'ulasan': review,
                              'foto_url': fotoUrl,
                              'user_name': uName,
                              'avatar_url': avUrl,
                            };
                            try {
                              await supabase
                                  .from('ulasan_booking')
                                  .insert(ulasanMap);
                            } catch (_) {
                              ulasanMap.remove('user_name');
                              ulasanMap.remove('avatar_url');
                              await supabase
                                  .from('ulasan_booking')
                                  .insert(ulasanMap);
                            }

                            reviewedBookingIds.add(booking['id'].toString());
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    tr(
                                      'Terima kasih atas ulasanmu.',
                                      'Thank you for your review.',
                                    ),
                                  ),
                                ),
                              );
                              setState(() {});
                            }
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    tr(
                                      'Gagal mengirim ulasan: ${pesanGalatUmum(e)}',
                                      'Failed to send review: ${pesanGalatUmum(e)}',
                                    ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  child: Text(
                    isSaving
                        ? tr('Mengirim...', 'Sending...')
                        : tr('Kirim Ulasan', 'Send Review'),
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

  // ============================================================
  // FORMAT RUPIAH
  // ============================================================

  String formatRupiah(dynamic value) {
    final number = double.tryParse(value?.toString() ?? '') ?? 0;

    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(number);
  }

  // ============================================================
  // FORMAT TANGGAL
  // ============================================================

  String formatTanggal(dynamic value) {
    if (value == null) {
      return '-';
    }

    try {
      final date = DateTime.parse(value.toString());

      return DateFormat('dd MMMM yyyy', lokalTanggal).format(date);
    } catch (_) {
      return value.toString();
    }
  }

  String formatTanggalRingkas(dynamic value) {
    if (value == null) {
      return '-';
    }

    try {
      final date = DateTime.parse(value.toString());

      return DateFormat('dd MMM yyyy, HH:mm', lokalTanggal).format(date);
    } catch (_) {
      return value.toString();
    }
  }

  // ============================================================
  // FORMAT JAM
  // ============================================================

  String formatJam(dynamic value) {
    if (value == null) {
      return '-';
    }

    final jam = value.toString();

    if (jam.length >= 5) {
      return jam.substring(0, 5);
    }

    return jam;
  }

  // ============================================================
  // STATUS LABEL
  // ============================================================

  String statusLabel(String status) {
    final normalized = status.toLowerCase();
    final l10n = AppLocalizations.of(context);

    switch (normalized) {
      case 'pending':
        return l10n.translate('bookingWaiting');

      case 'confirmed':
        return l10n.translate('bookingConfirmed');

      case 'approved':
        return l10n.translate('bookingApproved');

      case 'process':
        return tr('Sedang Diproses', 'In Progress');

      case 'rejected':
        return l10n.translate('bookingRejected');

      case 'cancelled':
      case 'canceled':
        return l10n.translate('bookingCancelled');

      case 'completed':
        return l10n.translate('bookingCompleted');

      default:
        return status;
    }
  }

  // ============================================================
  // STATUS COLOR
  // ============================================================

  Color statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'confirmed':
      case 'approved':
      case 'completed':
        return const Color(0xFF2E7D32);

      case 'process':
        return orange;

      case 'rejected':
        return const Color(0xFFC62828);

      case 'cancelled':
      case 'canceled':
        return Colors.grey;

      default:
        return orange;
    }
  }

  // ============================================================
  // STATUS ICON
  // ============================================================

  IconData statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'confirmed':
      case 'approved':
        return Icons.check_circle_rounded;

      case 'process':
        return Icons.play_circle_fill_rounded;

      case 'completed':
        return Icons.verified_rounded;

      case 'rejected':
        return Icons.cancel_rounded;

      case 'cancelled':
      case 'canceled':
        return Icons.block_rounded;

      default:
        return Icons.hourglass_top_rounded;
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: bg,

      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,

        title: Text(
          l10n.translate('bookingTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800, color: textDark),
        ),

        actions: [
          IconButton(
            onPressed: isLoading ? null : loadBookings,
            icon: const Icon(Icons.refresh_rounded, color: textDark),
          ),
        ],
      ),

      body: _buildBody(context),
    );
  }

  // ============================================================
  // BODY
  // ============================================================

  Widget _buildBody(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (isLoading) {
      return const Center(child: CircularProgressIndicator(color: orange));
    }

    if (errorMessage != null) {
      return RefreshIndicator(
        color: orange,
        onRefresh: loadBookings,

        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),

          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.7,

              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),

                  child: Column(
                    mainAxisSize: MainAxisSize.min,

                    children: [
                      Container(
                        width: 80,
                        height: 80,

                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),

                        child: const Icon(
                          Icons.error_outline_rounded,
                          size: 38,
                          color: Colors.red,
                        ),
                      ),

                      const SizedBox(height: 18),

                      Text(
                        errorMessage!,
                        textAlign: TextAlign.center,

                        style: const TextStyle(
                          color: textDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      const SizedBox(height: 20),

                      SizedBox(
                        width: 160,
                        height: 46,

                        child: FilledButton(
                          onPressed: loadBookings,

                          style: FilledButton.styleFrom(
                            backgroundColor: orange,

                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),

                          child: Text(
                            tr('Coba Lagi', 'Try Again'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (bookings.isEmpty) {
      return RefreshIndicator(
        color: orange,
        onRefresh: loadBookings,

        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(18),

          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.65,

              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  children: [
                    Container(
                      width: 90,
                      height: 90,

                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            orange.withValues(alpha: 0.16),
                            orange.withValues(alpha: 0.06),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                      ),

                      child: const Icon(
                        Icons.calendar_month_rounded,
                        color: orange,
                        size: 42,
                      ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      l10n.translate('bookingEmpty'),

                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: textDark,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      l10n.translate('bookingEmptySubtitle'),
                      textAlign: TextAlign.center,

                      style: const TextStyle(
                        color: textGrey,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: orange,
      onRefresh: loadBookings,

      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),

        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),

        itemCount: bookings.length,

        itemBuilder: (context, index) {
          return _bookingCard(context, bookings[index]);
        },
      ),
    );
  }

  // ============================================================
  // BOOKING CARD
  // ============================================================

  Widget _bookingCard(BuildContext context, Map<String, dynamic> booking) {
    final l10n = AppLocalizations.of(context);

    final sanggar = _mapValue(booking['sanggar']);
    final jadwal = _mapValue(booking['jadwal']);

    final namaSanggar =
        sanggar['nama_sanggar']?.toString() ??
        booking['nama_sanggar']?.toString() ??
        booking['nama_pemesan']?.toString() ??
        tr('Sanggar', 'Studio');

    final fotoUrl = sanggar['foto_url']?.toString() ?? '';

    final grade = sanggar['grade']?.toString() ?? '';

    final tanggal = jadwal['tanggal'] ?? booking['tanggal_booking'];

    final jamMulai = jadwal['jam_mulai'] ?? booking['jam_mulai_booking'];

    final jamSelesai = jadwal['jam_selesai'] ?? booking['jam_selesai_booking'];

    final paket =
        (jadwal['nama_paket'] ?? jadwal['paket'] ?? booking['nama_paket'])
            ?.toString();

    final harga =
        booking['total_harga'] ??
        booking['harga_disepakati'] ??
        booking['harga_usulan'] ??
        jadwal['harga'];

    final status = booking['status']?.toString() ?? 'pending';

    final createdAt = booking['created_at'];

    return Container(
      margin: const EdgeInsets.only(bottom: 16),

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(22),

        border: Border.all(color: const Color(0xFFECE4DC)),

        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),

      clipBehavior: Clip.antiAlias,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          // ======================================================
          // FOTO + STATUS
          // ======================================================
          Stack(
            children: [
              SizedBox(
                height: 130,
                width: double.infinity,

                child: fotoUrl.isNotEmpty
                    ? GambarJaringan(fotoUrl, saatGagal: _imagePlaceholder())
                    : _imagePlaceholder(),
              ),

              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,

                      colors: [
                        Colors.black.withValues(alpha: 0.0),
                        Colors.black.withValues(alpha: 0.35),
                      ],
                    ),
                  ),
                ),
              ),

              // STATUS
              Positioned(
                top: 12,
                right: 12,

                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),

                  decoration: BoxDecoration(
                    color: statusColor(status),
                    borderRadius: BorderRadius.circular(20),

                    boxShadow: [
                      BoxShadow(
                        color: statusColor(status).withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),

                  child: Row(
                    mainAxisSize: MainAxisSize.min,

                    children: [
                      Icon(statusIcon(status), color: Colors.white, size: 13),

                      const SizedBox(width: 5),

                      Text(
                        statusLabel(status),

                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // NAMA SANGGAR
              Positioned(
                left: 14,
                bottom: 12,
                right: 90,

                child: Text(
                  namaSanggar,

                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,

                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,

                    shadows: [
                      Shadow(
                        color: Colors.black38,
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),

              // GRADE
              if (grade.isNotEmpty)
                Positioned(
                  left: 14,
                  top: 12,

                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),

                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),

                      borderRadius: BorderRadius.circular(8),
                    ),

                    child: Text(
                      'Grade $grade',

                      style: const TextStyle(
                        color: darkOrange,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          // ======================================================
          // DETAIL BOOKING
          // ======================================================
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                if (createdAt != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),

                    child: Text(
                      tr(
                        'Dipesan ${formatTanggalRingkas(createdAt)}',
                        'Booked ${formatTanggalRingkas(createdAt)}',
                      ),

                      style: const TextStyle(
                        color: textGrey,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),

                _infoRow(
                  Icons.calendar_month_rounded,
                  l10n.translate('bookingDate'),
                  formatTanggal(tanggal),
                ),

                const SizedBox(height: 10),

                _infoRow(
                  Icons.access_time_rounded,
                  l10n.translate('bookingTime'),

                  (jamMulai == null && jamSelesai == null)
                      ? '-'
                      : '${formatJam(jamMulai)} - ${formatJam(jamSelesai)}',
                ),

                if (paket != null && paket.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),

                  _infoRow(
                    Icons.inventory_2_rounded,
                    l10n.translate('bookingPackage'),
                    paket,
                  ),
                ],

                // DURASI
                if (booking['durasi_menit'] != null) ...[
                  const SizedBox(height: 10),

                  _infoRow(
                    Icons.timer_outlined,
                    tr('Durasi', 'Duration'),
                    tr(
                      '${booking['durasi_menit']} menit',
                      '${booking['durasi_menit']} min',
                    ),
                  ),
                ],

                // TEMPAT
                if (booking['tempat_booking'] != null &&
                    booking['tempat_booking'].toString().trim().isNotEmpty) ...[
                  const SizedBox(height: 10),

                  _infoRow(
                    Icons.location_on_outlined,
                    tr('Tempat', 'Venue'),
                    booking['tempat_booking'].toString(),
                  ),
                ],

                const SizedBox(height: 16),

                Container(height: 1, color: const Color(0xFFF2ECE4)),

                const SizedBox(height: 16),

                // =================================================
                // TRACKING BOOKING
                // =================================================
                Text(
                  tr('Status Pemesanan', 'Booking Status'),

                  style: const TextStyle(
                    color: textDark,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 14),

                _tracking(status),

                const SizedBox(height: 18),

                Container(height: 1, color: const Color(0xFFF2ECE4)),

                const SizedBox(height: 14),

                // HARGA
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,

                  children: [
                    Text(
                      l10n.translate('bookingPrice'),

                      style: const TextStyle(
                        color: textGrey,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const Spacer(),

                    Text(
                      formatRupiah(harga),

                      style: const TextStyle(
                        color: darkOrange,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),

                // =================================================
                // PEMBAYARAN
                // =================================================
                _buildPembayaranSection(context, booking, status),

                if (status.toLowerCase() == 'completed' ||
                    status.toLowerCase() == 'selesai')
                  _buildReviewSummary(booking),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewSummary(Map<String, dynamic> booking) {
    final review = reviewsByBookingId[booking['id'].toString()];
    if (review == null) return const SizedBox.shrink();

    final rating = int.tryParse(review['rating']?.toString() ?? '') ?? 0;
    final text = review['ulasan']?.toString() ?? '';
    final fotoUrl = review['foto_url']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFE0A3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Ulasan kamu', 'Your review'),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: textDark,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              ...List.generate(
                5,
                (index) => Icon(
                  index < rating
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  size: 19,
                  color: Colors.amber.shade700,
                ),
              ),
              const SizedBox(width: 6),
              Text('$rating/5', style: const TextStyle(color: textGrey)),
            ],
          ),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(text, style: const TextStyle(color: textDark, height: 1.35)),
          ],
          if (fotoUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 150,
                width: double.infinity,
                child: GambarJaringan(fotoUrl),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // PEMBAYARAN
  // ============================================================

  Widget _buildPembayaranSection(
    BuildContext context,
    Map<String, dynamic> booking,
    String status,
  ) {
    final normalizedStatus = status.toLowerCase();

    if (normalizedStatus == 'rejected' ||
        normalizedStatus == 'cancelled' ||
        normalizedStatus == 'canceled') {
      return const SizedBox.shrink();
    }

    final paymentStatus = booking['payment_status']?.toString() ?? 'unpaid';
    final bookingId = booking['id'];
    final sanggar = _mapValue(booking['sanggar']);
    final nomorPic = WhatsAppHelper.firstAvailable([
      sanggar['nomor_pic'],
      sanggar['whatsapp_url'],
    ]);
    final adaNomorPic = nomorPic != null && nomorPic.trim().isNotEmpty;
    final contactButton = OutlinedButton.icon(
      onPressed: !adaNomorPic
          ? null
          : () => WhatsAppHelper.open(
              nomor: nomorPic,
              pesan:
                  'Halo, saya ingin menanyakan pembayaran booking '
                  '${sanggar['nama_sanggar'] ?? 'sanggar'} (ID: $bookingId).',
            ),
      icon: const Icon(Icons.chat_outlined, size: 18),
      label: Text(
        adaNomorPic
            ? tr('Hubungi Sanggar via WhatsApp', 'Contact Studio via WhatsApp')
            : tr(
                'Nomor WhatsApp belum tersedia',
                'WhatsApp number not available yet',
              ),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.green.shade700,
        side: BorderSide(color: Colors.green.shade200),
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );

    if (paymentStatus == 'paid') {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 18),
            const SizedBox(width: 6),
            Text(
              tr('Sudah dibayar', 'Paid'),
              style: const TextStyle(
                color: Colors.green,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    if (paymentStatus == 'pending') {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          children: [
            const Icon(Icons.pending_outlined, color: Colors.orange, size: 18),
            const SizedBox(width: 6),
            Text(
              tr(
                'Bukti transfer terkirim - menunggu konfirmasi admin',
                'Transfer receipt sent - awaiting admin confirmation',
              ),
              style: const TextStyle(
                color: Colors.orange,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    if (bookingId == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          SizedBox(width: double.infinity, child: contactButton),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        UploadBuktiBookingScreen(bookingId: bookingId),
                  ),
                ).then((_) => loadBookings());
              },
              icon: const Icon(Icons.upload_file, size: 18),
              label: Text(
                tr('Upload Bukti Transfer', 'Upload Transfer Receipt'),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: orange,
                side: const BorderSide(color: orange),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TRACKING
  // ============================================================

  Widget _tracking(String status) {
    final normalized = status.toLowerCase();

    final isRejected = normalized == 'rejected';

    final isCancelled = normalized == 'cancelled' || normalized == 'canceled';

    // ----------------------------------------------------------
    // DITOLAK
    // ----------------------------------------------------------

    if (isRejected) {
      return _TrackingStep(
        icon: Icons.close_rounded,
        title: tr('Booking ditolak', 'Booking rejected'),
        active: true,
        color: Colors.red,
      );
    }

    // ----------------------------------------------------------
    // DIBATALKAN
    // ----------------------------------------------------------

    if (isCancelled) {
      return _TrackingStep(
        icon: Icons.cancel_outlined,
        title: tr('Booking dibatalkan', 'Booking cancelled'),
        active: true,
        color: Colors.grey,
      );
    }

    // ----------------------------------------------------------
    // STATUS NORMAL
    // ----------------------------------------------------------

    final confirmed =
        normalized == 'confirmed' ||
        normalized == 'approved' ||
        normalized == 'process' ||
        normalized == 'completed';

    final process = normalized == 'process' || normalized == 'completed';

    final completed = normalized == 'completed';

    return Column(
      children: [
        _TrackingStep(
          icon: Icons.receipt_long_outlined,
          title: tr('Permintaan dibuat', 'Request created'),
          active: true,
        ),

        _TrackingStep(
          icon: Icons.admin_panel_settings_outlined,
          title: tr('Menunggu konfirmasi admin', 'Awaiting admin confirmation'),
          active: true,
        ),

        _TrackingStep(
          icon: Icons.verified_outlined,
          title: tr('Dikonfirmasi', 'Confirmed'),
          active: confirmed,
        ),

        _TrackingStep(
          icon: Icons.play_circle_outline,
          title: tr('Sedang diproses', 'In progress'),
          active: process,
          color: process ? orange : null,
        ),

        _TrackingStep(
          icon: Icons.done_all_rounded,
          title: tr('Selesai', 'Completed'),
          active: completed,
          color: completed ? Colors.green : null,
        ),
      ],
    );
  }

  // ============================================================
  // IMAGE PLACEHOLDER
  // ============================================================

  Widget _imagePlaceholder() {
    return Container(
      color: const Color(0xFFF2E8DA),

      child: const Center(
        child: Icon(Icons.theater_comedy_rounded, color: orange, size: 38),
      ),
    );
  }

  // ============================================================
  // INFO ROW
  // ============================================================

  Widget _infoRow(IconData icon, String title, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Container(
          width: 30,
          height: 30,

          decoration: BoxDecoration(
            color: orange.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(9),
          ),

          child: Icon(icon, size: 15, color: orange),
        ),

        const SizedBox(width: 10),

        Text('$title  ', style: const TextStyle(color: textGrey, fontSize: 12)),

        Expanded(
          child: Text(
            value,

            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // MAP HELPER
  // ============================================================

  Map<String, dynamic> _mapValue(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }
}

// ==================================================================
// TRACKING STEP WIDGET
// ==================================================================

class _TrackingStep extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool active;
  final Color? color;

  const _TrackingStep({
    required this.icon,
    required this.title,
    required this.active,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = color ?? const Color(0xFFF27A00);

    final inactiveColor = Colors.grey.shade300;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          // ICON
          Container(
            width: 38,
            height: 38,

            decoration: BoxDecoration(
              color: active
                  ? activeColor.withValues(alpha: 0.12)
                  : Colors.grey.withValues(alpha: 0.08),

              shape: BoxShape.circle,

              border: Border.all(
                color: active ? activeColor : inactiveColor,

                width: active ? 1.5 : 1,
              ),
            ),

            child: Icon(
              icon,
              size: 19,

              color: active ? activeColor : Colors.grey.shade400,
            ),
          ),

          const SizedBox(width: 12),

          // TEXT
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 9),

              child: Text(
                title,

                style: TextStyle(
                  fontSize: 13,

                  fontWeight: active ? FontWeight.w800 : FontWeight.w500,

                  color: active
                      ? const Color(0xFF2D2925)
                      : Colors.grey.shade500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
