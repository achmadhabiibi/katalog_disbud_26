import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/keranjang_service.dart';
import '../services/whatsapp_helper.dart';

// ============================================================
// RIWAYAT PESANAN
// ============================================================
//
// Menampilkan semua pesanan paket tarian pelanggan (pesanan_group)
// beserta status pembayarannya:
//   menunggu_pembayaran -> belum upload bukti transfer
//   menunggu_konfirmasi -> bukti sudah diupload, tunggu admin
//   dibayar             -> dikonfirmasi admin (centang hijau)
//   ditolak              -> pembayaran ditolak admin
// ============================================================

class RiwayatPesananScreen extends StatefulWidget {
  const RiwayatPesananScreen({super.key});

  @override
  State<RiwayatPesananScreen> createState() => _RiwayatPesananScreenState();
}

class _RiwayatPesananScreenState extends State<RiwayatPesananScreen> {
  static const Color orange = Color(0xFFF57C00);
  static const Color background = Color(0xFFFFFAF4);

  final _service = KeranjangService();
  final _supabase = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> pesananList = [];
  final Set<String> reviewedItemIds = {};
  bool isReviewDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);

    try {
      final data = await _service.getRiwayatPesanan();
      if (!mounted) return;
      setState(() {
        pesananList = data;
        loading = false;
      });
      await _loadReviewedItemIds(data);
      if (mounted) setState(() {});
      _promptForPendingReview();
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat pesanan: $e')));
    }
  }

  Future<void> _loadReviewedItemIds(List<Map<String, dynamic>> orders) async {
    reviewedItemIds.clear();
    final itemIds = orders
        .expand((group) => List<dynamic>.from(group['pesanan_item'] ?? []))
        .map((item) => item['id'])
        .where((id) => id != null)
        .toList();
    if (itemIds.isEmpty) return;

    try {
      final reviews = await _supabase
          .from('ulasan_pesanan')
          .select('pesanan_item_id')
          .inFilter(
            'pesanan_item_id',
            itemIds.map((id) => id.toString()).toList(),
          );
      reviewedItemIds.addAll(
        reviews.map((review) => review['pesanan_item_id'].toString()),
      );
    } catch (e) {
      debugPrint('Gagal memuat status ulasan pesanan: $e');
    }
  }

  void _promptForPendingReview() {
    if (!mounted || isReviewDialogOpen) return;

    Map<String, dynamic>? pendingGroup;
    Map<String, dynamic>? pendingItem;

    for (final group in pesananList) {
      final status = group['status']?.toString().toLowerCase();
      if (status == 'dibayar' || status == 'selesai') {
        final itemList = List<Map<String, dynamic>>.from(
          group['pesanan_item'] ?? [],
        );
        for (final item in itemList) {
          final id = item['id'];
          if (id != null && !reviewedItemIds.contains(id.toString())) {
            pendingGroup = group;
            pendingItem = item;
            break;
          }
        }
      }
      if (pendingItem != null) break;
    }

    if (pendingGroup == null || pendingItem == null) return;

    isReviewDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _showReviewDialog(pendingGroup!, pendingItem!);
      isReviewDialogOpen = false;
      if (mounted) _promptForPendingReview();
    });
  }

  Future<void> _showReviewDialog(
    Map<String, dynamic> group,
    Map<String, dynamic> item,
  ) async {
    final sanggar = item['sanggar'] as Map<String, dynamic>?;
    final pemusik = item['pemusik'] as Map<String, dynamic>?;
    final komunitas = item['komunitas'] as Map<String, dynamic>?;

    final namaProvider =
        sanggar?['nama_sanggar']?.toString() ??
        pemusik?['nama_musisi']?.toString() ??
        komunitas?['nama_komunitas']?.toString() ??
        'Provider';

    final controller = TextEditingController();
    var rating = 5;
    var saving = false;
    Uint8List? fotoBytes;

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              final bottom = MediaQuery.viewInsetsOf(context).bottom;

              return SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(bottom: bottom),
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 620),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(18),
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Bagikan pengalamanmu',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Pesanan dari $namaProvider',
                            style: const TextStyle(color: Colors.black54),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Rating',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: List.generate(5, (index) {
                              final star = index + 1;
                              return Expanded(
                                child: OutlinedButton(
                                  onPressed: saving
                                      ? null
                                      : () =>
                                            setSheetState(() => rating = star),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding: EdgeInsets.zero,
                                    side: BorderSide(
                                      color: star <= rating
                                          ? orange
                                          : Colors.grey.shade300,
                                    ),
                                  ),
                                  child: Text(
                                    '$star',
                                    style: TextStyle(
                                      color: star <= rating
                                          ? orange
                                          : Colors.black54,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: controller,
                            enabled: !saving,
                            maxLines: 4,
                            maxLength: 500,
                            decoration: const InputDecoration(
                              labelText: 'Ulasan',
                              hintText: 'Ceritakan pengalamanmu',
                              border: OutlineInputBorder(),
                              alignLabelWithHint: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: saving
                                ? null
                                : () async {
                                    try {
                                      final file = await ImagePicker()
                                          .pickImage(
                                            source: ImageSource.gallery,
                                            imageQuality: 78,
                                            maxWidth: 1600,
                                            maxHeight: 1600,
                                          );
                                      if (file == null) return;
                                      final bytes = await file.readAsBytes();
                                      if (!context.mounted || bytes.isEmpty) {
                                        return;
                                      }
                                      setSheetState(() => fotoBytes = bytes);
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Gagal memilih foto: $e',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(46),
                              alignment: Alignment.centerLeft,
                            ),
                            child: Text(
                              fotoBytes == null
                                  ? 'Tambahkan foto (opsional)'
                                  : 'Ganti foto',
                            ),
                          ),
                          if (fotoBytes != null) ...[
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 180,
                                ),
                                child: Image.memory(
                                  fotoBytes!,
                                  width: double.infinity,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final text = controller.text.trim();
                                      if (text.isEmpty) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Ulasan wajib diisi.',
                                            ),
                                          ),
                                        );
                                        return;
                                      }

                                      // Capture before async gap
                                      final messenger = ScaffoldMessenger.of(
                                        context,
                                      );

                                      setSheetState(() => saving = true);
                                      try {
                                        String? fotoUrl;
                                        if (fotoBytes != null) {
                                          final user =
                                              _supabase.auth.currentUser;
                                          if (user == null) {
                                            throw Exception(
                                              'Sesi login tidak ditemukan.',
                                            );
                                          }

                                          final path =
                                              '${user.id}/review/pesanan_${item['id']}_'
                                              '${DateTime.now().millisecondsSinceEpoch}.jpg';

                                          await _supabase.storage
                                              .from('bukti_transfer')
                                              .uploadBinary(
                                                path,
                                                fotoBytes!,
                                                fileOptions: const FileOptions(
                                                  contentType: 'image/jpeg',
                                                  upsert: false,
                                                ),
                                              );

                                          fotoUrl = _supabase.storage
                                              .from('bukti_transfer')
                                              .getPublicUrl(path);
                                        }

                                        await _supabase
                                            .from('ulasan_pesanan')
                                            .insert({
                                              'pesanan_item_id': item['id']
                                                  .toString(),
                                              'pesanan_group_id': group['id']
                                                  .toString(),
                                              'user_id': _supabase
                                                  .auth
                                                  .currentUser!
                                                  .id,
                                              'sanggar_id': item['sanggar_id']
                                                  ?.toString(),
                                              'pemusik_id': item['pemusik_id']
                                                  ?.toString(),
                                              'komunitas_id':
                                                  item['komunitas_id']
                                                      ?.toString(),
                                              'rating': rating,
                                              'ulasan': text,
                                              'foto_url': fotoUrl,
                                            });

                                        reviewedItemIds.add(
                                          item['id'].toString(),
                                        );

                                        if (sheetContext.mounted) {
                                          Navigator.of(sheetContext).pop();
                                        }
                                        if (mounted) {
                                          setState(() {});
                                          messenger.showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Ulasan berhasil dikirim.',
                                              ),
                                            ),
                                          );
                                        }
                                      } catch (e) {
                                        if (context.mounted) {
                                          setSheetState(() => saving = false);
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Gagal mengirim ulasan: $e',
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                              child: Text(
                                saving ? 'Mengirim...' : 'Kirim Ulasan',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      controller.dispose();
    }
  }

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  ({String label, Color color, IconData icon}) _statusInfo(String status) {
    switch (status) {
      case 'dibayar':
        return (
          label: 'Dibayar',
          color: Colors.green,
          icon: Icons.check_circle,
        );
      case 'menunggu_konfirmasi':
        return (
          label: 'Menunggu Konfirmasi',
          color: Colors.orange,
          icon: Icons.pending_outlined,
        );
      case 'ditolak':
        return (label: 'Ditolak', color: Colors.red, icon: Icons.cancel);
      default:
        return (
          label: 'Menunggu Pembayaran',
          color: Colors.grey,
          icon: Icons.schedule,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        foregroundColor: Colors.black87,
        title: const Text('Riwayat Pesanan'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : pesananList.isEmpty
          ? _buildKosong()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: pesananList.length,
                itemBuilder: (context, index) => _buildCard(pesananList[index]),
              ),
            ),
    );
  }

  Widget _buildKosong() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.receipt_long_outlined, color: Colors.grey, size: 48),
          SizedBox(height: 12),
          Text('Belum ada pesanan paket tarian'),
        ],
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> group) {
    final status = group['status']?.toString() ?? 'menunggu_pembayaran';
    final info = _statusInfo(status);
    final itemList = List<Map<String, dynamic>>.from(
      group['pesanan_item'] ?? [],
    );

    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _DetailPesananScreen(pesananGroupId: group['id']),
          ),
        );
        _load();
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  group['order_code'] ?? '-',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Row(
                  children: [
                    Icon(info.icon, size: 16, color: info.color),
                    const SizedBox(width: 4),
                    Text(
                      info.label,
                      style: TextStyle(
                        fontSize: 12,
                        color: info.color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              itemList
                  .map(
                    (e) =>
                        e['sanggar']?['nama_sanggar'] ??
                        e['pemusik']?['nama_musisi'] ??
                        e['komunitas']?['nama_komunitas'] ??
                        '-',
                  )
                  .join(', '),
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  DateFormat(
                    'd MMM y, HH:mm',
                    'id_ID',
                  ).format(DateTime.parse(group['created_at'].toString())),
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                Text(
                  formatRupiah((group['total_harga'] as num?) ?? 0),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: orange,
                  ),
                ),
              ],
            ),
            if (status == 'dibayar')
              ...itemList
                  .where((item) {
                    final id = item['id'];
                    return id != null &&
                        !reviewedItemIds.contains(id.toString());
                  })
                  .map(
                    (item) => Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _showReviewDialog(group, item),
                        icon: const Icon(Icons.star_outline, size: 18),
                        label: const Text('Beri ulasan dan rating'),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// DETAIL PESANAN
// ============================================================
//
// Kalau statusnya masih "menunggu_pembayaran", pelanggan bisa
// lanjut upload bukti transfer dari sini juga (bukan cuma dari
// alur checkout langsung).
// ============================================================

class _DetailPesananScreen extends StatefulWidget {
  final String pesananGroupId;

  const _DetailPesananScreen({required this.pesananGroupId});

  @override
  State<_DetailPesananScreen> createState() => _DetailPesananScreenState();
}

class _DetailPesananScreenState extends State<_DetailPesananScreen> {
  static const Color orange = Color(0xFFF57C00);

  final _service = KeranjangService();
  bool loading = true;
  bool isUploading = false;
  Map<String, dynamic>? group;
  Uint8List? buktiBytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);

    try {
      final data = await _service.getPesananGroupDetail(widget.pesananGroupId);
      if (!mounted) return;
      setState(() {
        group = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat detail: $e')));
    }
  }

  String formatRupiah(num value) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  Future<void> _pilihBukti() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() => buktiBytes = bytes);
  }

  Future<void> _uploadBukti() async {
    if (buktiBytes == null || group == null) return;

    setState(() => isUploading = true);

    try {
      await _service.uploadBuktiTransfer(
        pesananGroupId: group!['id'],
        fileBytes: buktiBytes!,
        fileExt: 'jpg',
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Bukti transfer terkirim')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengunggah: $e')));
    } finally {
      if (mounted) setState(() => isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        foregroundColor: Colors.black87,
        title: Text(group?['order_code']?.toString() ?? 'Detail Pesanan'),
      ),
      body: loading || group == null
          ? const Center(child: CircularProgressIndicator(color: orange))
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    final status = group!['status']?.toString() ?? 'menunggu_pembayaran';
    final itemList = List<Map<String, dynamic>>.from(
      group!['pesanan_item'] ?? [],
    );
    final buktiUrl = group!['bukti_transfer_url']?.toString();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ...itemList.map((item) {
          final tarianList = List<Map<String, dynamic>>.from(
            item['pesanan_item_tarian'] ?? [],
          );
          final sanggar = item['sanggar'] as Map<String, dynamic>?;
          final pemusik = item['pemusik'] as Map<String, dynamic>?;
          final komunitas = item['komunitas'] as Map<String, dynamic>?;

          final provider = sanggar ?? pemusik ?? komunitas;
          final namaProvider =
              sanggar?['nama_sanggar']?.toString() ??
              pemusik?['nama_musisi']?.toString() ??
              komunitas?['nama_komunitas']?.toString() ??
              '-';

          final tanggal = DateFormat(
            'EEEE, d MMMM y',
            'id_ID',
          ).format(DateTime.parse(item['tanggal_acara'].toString()));

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  namaProvider,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Paket ${item['jumlah_tarian']} Tarian: '
                  '${tarianList.map((t) => t['nama_tarian']).join(', ')}',
                  style: const TextStyle(fontSize: 12, color: Colors.black87),
                ),
                const SizedBox(height: 6),
                Text(tanggal, style: const TextStyle(fontSize: 12)),
                Text(
                  item['lokasi_acara'] ?? '-',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      formatRupiah((item['harga'] as num?) ?? 0),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (provider != null &&
                        (provider['nomor_pic'] != null ||
                            provider['kontak_wa'] != null ||
                            provider['nomor_kontak_pic'] != null))
                      TextButton.icon(
                        onPressed: () async {
                          await WhatsAppHelper.open(
                            nomor: WhatsAppHelper.firstAvailable([
                              provider['nomor_pic'],
                              provider['kontak_wa'],
                              provider['nomor_kontak_pic'],
                            ]),
                            pesan:
                                'Halo, saya ingin menanyakan pesanan '
                                '${group!['order_code']} untuk '
                                '${item['jumlah_tarian']} item pada $tanggal.',
                          );
                        },
                        icon: Icon(
                          Icons.chat_outlined,
                          size: 16,
                          color: Colors.green.shade700,
                        ),
                        label: Text(
                          'Chat Provider',
                          style: TextStyle(color: Colors.green.shade700),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        }),

        const SizedBox(height: 8),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total Pembayaran'),
                  Text(
                    formatRupiah((group!['total_harga'] as num?) ?? 0),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: orange,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (status == 'ditolak' &&
                  group!['catatan_admin'] != null &&
                  group!['catatan_admin'].toString().trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Alasan ditolak: ${group!['catatan_admin']}',
                    style: const TextStyle(fontSize: 12, color: Colors.red),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        if (status == 'menunggu_pembayaran') ...[
          const Text(
            'Upload Bukti Transfer',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: _pilihBukti,
            child: Container(
              height: 160,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: buktiBytes == null
                  ? const Center(
                      child: Text('Ketuk untuk pilih foto bukti transfer'),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(buktiBytes!, fit: BoxFit.cover),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (buktiBytes == null || isUploading)
                  ? null
                  : _uploadBukti,
              style: ElevatedButton.styleFrom(
                backgroundColor: orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
              child: isUploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Kirim Bukti Transfer'),
            ),
          ),
        ] else if (buktiUrl != null && buktiUrl.isNotEmpty) ...[
          const Text(
            'Bukti Transfer',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              buktiUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                height: 180,
                color: Colors.grey.shade100,
                alignment: Alignment.center,
                child: const Text('Bukti transfer tidak dapat ditampilkan'),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
