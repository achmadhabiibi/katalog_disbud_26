part of 'riwayat_pesanan_screen.dart';

// ============================================================
// DETAIL PESANAN (TATA LETAK E-COMMERCE)
// ============================================================
//
//   1. Status: badge tahap, No. Pesanan (salin), tanggal transaksi,
//      dan tombol "Lihat Invoice".
//   2. Detail Paket / Produk: dikelompokkan per penyedia (nama toko,
//      gambar mini, judul, varian, jumlah, total harga).
//   3. Info Acara & Lokasi: tanggal, lokasi, nama & kontak pemesan.
//   4. Bantuan & Aksi: chat penyedia, batalkan, pusat bantuan.
//   5. Rincian Pembayaran: subtotal, biaya layanan, diskon, total.
//   6. Bar bawah tetap: aksi utama sesuai tahap pesanan.
//
// Bagian dari riwayat_pesanan_screen.dart (part) supaya tetap memakai
// lembar ulasan, tombol, dan helper yang sama dengan daftar pesanan.
// ============================================================

/// Badge status di Detail Pesanan. Lebih rinci dari [StatusPesanan]:
/// tahap 1 dipecah menjadi Menunggu (belum dibayar) dan Diproses
/// (ditinjau sanggar), ditambah Ditolak dan Dibatalkan.
({String label, String keterangan, Color warna, Color latar}) _badgeDetail(
  Map<String, dynamic> group,
) {
  if (StatusPesanan.dibatalkan(group)) {
    return (
      label: tr('Dibatalkan', 'Cancelled'),
      keterangan: tr(
        'Pesanan ini telah kamu batalkan.',
        'You cancelled this order.',
      ),
      warna: _Ui.inkSoft,
      latar: _Ui.line,
    );
  }
  if (StatusPesanan.ditolakSanggar(group)) {
    return (
      label: tr('Ditolak', 'Rejected'),
      keterangan: tr(
        'Pesanan tidak dapat diterima sanggar. Lihat alasannya di bawah.',
        'The studio could not accept this order. See the reason below.',
      ),
      warna: _Ui.danger,
      latar: _Ui.dangerSoft,
    );
  }

  final statusStr = group['status']?.toString().toLowerCase().trim() ?? '';
  final hasProof = (group['payment_proof_url']?.toString().trim() ??
          group['bukti_transfer_url']?.toString().trim() ??
          '')
      .isNotEmpty;

  if (statusStr == 'waiting_confirmation' ||
      statusStr == 'menunggu_konfirmasi' ||
      hasProof) {
    return (
      label: tr('Menunggu Konfirmasi Sanggar', 'Waiting for Studio Confirmation'),
      keterangan: tr(
        'Bukti transfer telah dikirim dan sedang menunggu konfirmasi dari pihak sanggar.',
        'Payment proof has been sent and is awaiting confirmation from the studio.',
      ),
      warna: _Ui.orange,
      latar: _Ui.orangeSoft,
    );
  }

  final stage = StatusPesanan.fromGroup(group);
  if (StatusPesanan.perluBuktiTransfer(group)) {
    return (
      label: tr('Menunggu', 'Pending'),
      keterangan: tr(
        'Menunggu pembayaran. Unggah bukti transfer agar pesanan diproses.',
        'Awaiting payment. Upload your transfer receipt so the order can be processed.',
      ),
      warna: stage.color,
      latar: stage.tint,
    );
  }
  return (
    label: switch (stage) {
      StatusPesanan.menungguKonfirmasi => tr('Diproses', 'Processing'),
      StatusPesanan.disetujui => tr('Disetujui', 'Approved'),
      StatusPesanan.selesai => tr('Selesai', 'Completed'),
    },
    keterangan: stage.descT,
    warna: stage.color,
    latar: stage.tint,
  );
}

/// Kunci pengelompokan item per penyedia (satu "toko").
String _kunciPenyedia(Map<String, dynamic> item) =>
    item['sanggar_id']?.toString() ??
    item['pemusik_id']?.toString() ??
    item['komunitas_id']?.toString() ??
    _namaProvider(item);

String _fotoPenyedia(Map<String, dynamic> item) => urlFotoValid(
  item['sanggar']?['foto_url'] ??
      item['pemusik']?['foto_url'] ??
      item['komunitas']?['foto_url'],
);

List<String> _tarianItem(Map<String, dynamic> item) =>
    List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
        .map((t) => t['nama_tarian']?.toString() ?? '')
        .where((nama) => nama.isNotEmpty)
        .toList();

String _judulProduk(Map<String, dynamic> item) => item['sanggar'] != null
    ? _labelPaket(item['jumlah_tarian'] ?? _tarianItem(item).length)
    : tr('Layanan Pertunjukan', 'Performance Service');

/// Varian: tarian yang dipilih (sanggar), atau jenis pemusik.
String? _varianProduk(Map<String, dynamic> item) {
  final tarian = _tarianItem(item);
  if (tarian.isNotEmpty) return tarian.join(', ');
  if (item['komunitas'] != null) return tr('Komunitas musik', 'Music group');
  if (item['pemusik'] != null) return tr('Pemusik solo', 'Solo musician');
  return null;
}

/// Harga 0 = harga dari penyedia belum ditetapkan (lihat Checkout).
String _hargaAtauMenyusul(num harga) =>
    harga > 0 ? _rupiah(harga) : tr('Menyusul', 'To follow');

String? _metodeBayar(Map<String, dynamic> group) => CatatanPesanan.labelMetode(
  _itemsOf(group)
      .map((i) => CatatanPesanan.urai(i['catatan']?.toString()))
      .map((c) => c.metodePembayaran)
      .whereType<String>()
      .firstOrNull,
  adaBukti: (group['bukti_transfer_url']?.toString() ?? '').isNotEmpty,
);

/// Rincian pembayaran. Belum ada kolom biaya layanan / voucher: selisih
/// total_harga terhadap jumlah harga item dianggap biaya (bila lebih)
/// atau diskon (bila kurang). Saat ini keduanya selalu 0 (Checkout
/// menulis total = jumlah harga item, biaya layanan gratis).
({num subtotal, num biayaLayanan, num diskon, num total}) _rincianBayar(
  Map<String, dynamic> group,
) {
  final subtotal = _itemsOf(
    group,
  ).fold<num>(0, (jumlah, item) => jumlah + ((item['harga'] as num?) ?? 0));
  final total = (group['total_harga'] as num?) ?? subtotal;
  final selisih = total - subtotal;
  return (
    subtotal: subtotal,
    biayaLayanan: selisih > 0 ? selisih : 0,
    diskon: selisih < 0 ? -selisih : 0,
    total: total,
  );
}

void _salinTeks(BuildContext context, String teks, String pesan) {
  Clipboard.setData(ClipboardData(text: teks));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(pesan), behavior: SnackBarBehavior.floating),
  );
}

// ============================================================
// HUBUNGI PENYEDIA
// ============================================================

/// Satu item per penyedia yang bisa dihubungi.
List<Map<String, dynamic>> _penyediaBerkontak(Map<String, dynamic> group) {
  final terlihat = <String>{};
  return [
    for (final item in _itemsOf(group))
      if (_bisaDihubungi(item) && terlihat.add(_kunciPenyedia(item))) item,
  ];
}

/// Satu penyedia: langsung buka chat. Beberapa: pilih dulu. Mengembalikan
/// false bila tidak ada penyedia yang bisa dihubungi.
Future<bool> _pilihLaluHubungi(
  BuildContext context,
  Map<String, dynamic> group, {
  String? pesan,
}) async {
  final kontak = _penyediaBerkontak(group);
  if (kontak.isEmpty) return false;
  if (kontak.length == 1) {
    await _hubungiPenyedia(context, group, kontak.first, pesan: pesan);
    return true;
  }

  final pilihan = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in kontak)
              ListTile(
                leading: Icon(
                  item['sanggar'] != null
                      ? Icons.storefront_outlined
                      : Icons.music_note_outlined,
                  color: _Ui.orange,
                ),
                title: Text(
                  _namaProvider(item),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: _Ui.muted,
                ),
                onTap: () => Navigator.pop(sheetContext, item),
              ),
          ],
        ),
      ),
    ),
  );
  if (pilihan != null && context.mounted) {
    await _hubungiPenyedia(context, group, pilihan, pesan: pesan);
  }
  return true;
}

/// Untuk layar di luar Riwayat Pesanan (mis. Pesanan Berhasil): muat
/// pesanan, lalu buka chat penyedianya (sanggar di aplikasi, pemusik
/// lewat WhatsApp) dengan draf [pesan]. Galat ditampilkan di SnackBar.
Future<void> chatPenyediaPesanan(
  BuildContext context,
  String pesananGroupId, {
  String? pesan,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final group = await KeranjangService().getPesananGroupDetail(
      pesananGroupId,
    );
    if (!context.mounted) return;
    if (!await _pilihLaluHubungi(context, group, pesan: pesan)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Kontak penyedia untuk pesanan ini belum tersedia.',
              'No provider contact is available for this order yet.',
            ),
          ),
        ),
      );
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'Chat belum dapat dibuka: ${pesanGalatUmum(e)}',
            'Chat could not be opened: ${pesanGalatUmum(e)}',
          ),
        ),
      ),
    );
  }
}

// ============================================================
// LAYAR DETAIL PESANAN
// ============================================================

class DetailPesananScreen extends StatefulWidget {
  final String pesananGroupId;

  const DetailPesananScreen({
    super.key,
    String? pesananGroupId,
    String? bookingId,
  }) : pesananGroupId = (pesananGroupId ?? bookingId ?? '');

  String get bookingId => pesananGroupId;

  @override
  State<DetailPesananScreen> createState() => _DetailPesananScreenState();
}

class _DetailPesananScreenState extends State<DetailPesananScreen> {
  final _service = KeranjangService();
  final _kunciUnggah = GlobalKey();
  bool loading = true;
  bool isUploading = false;
  String? errorMessage;
  Map<String, dynamic>? group;
  Map<String, Map<String, dynamic>> ulasanByItem = {};
  Uint8List? buktiBytes;
  XFile? _pickedFile;
  bool menyelesaikan = false;
  bool membatalkan = false;

  String? _paymentProofUrl;
  String? _bookingStatus;

  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeDebounce;
  Timer? _jadwalTimer;

  @override
  void initState() {
    super.initState();
    _load();

    // Tombol "Selesaikan Pesanan" aktif sendiri saat jam acara tiba.
    _jadwalTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });

    // Sanggar menyetujui / menolak saat halaman ini terbuka: status
    // langsung berubah tanpa perlu kembali ke daftar.
    _realtimeChannel = Supabase.instance.client
        .channel('detail-pesanan-${widget.pesananGroupId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'pesanan_group',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.pesananGroupId,
          ),
          callback: (_) {
            _realtimeDebounce?.cancel();
            _realtimeDebounce = Timer(const Duration(milliseconds: 400), () {
              // Jangan menimpa layar saat pelanggan sedang mengunggah
              // bukti, menyelesaikan, atau membatalkan pesanan.
              if (mounted && !isUploading && !menyelesaikan && !membatalkan) {
                _load();
              }
            });
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _jadwalTimer?.cancel();
    _realtimeDebounce?.cancel();
    if (_realtimeChannel != null) {
      Supabase.instance.client.removeChannel(_realtimeChannel!);
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      loading = group == null;
      errorMessage = null;
    });

    try {
      final supabase = Supabase.instance.client;
      Map<String, dynamic> data;

      try {
        data = await _service.getPesananGroupDetail(widget.pesananGroupId);
      } catch (groupErr) {
        debugPrint('[DetailPesanan] Ambil pesanan_group gagal ($groupErr), mencoba tabel bookings...');
        final bRow = await supabase
            .from('bookings')
            .select('*, sanggar(*)')
            .eq('id', widget.pesananGroupId)
            .single();
        data = Map<String, dynamic>.from(bRow);
      }

      // Cek apakah ada record dan payment_proof_url di tabel bookings
      try {
        final bData = await supabase
            .from('bookings')
            .select('payment_proof_url, status')
            .eq('id', widget.pesananGroupId)
            .maybeSingle();

        if (bData != null) {
          final pUrl = bData['payment_proof_url']?.toString().trim();
          if (pUrl != null && pUrl.isNotEmpty) {
            data['payment_proof_url'] = pUrl;
            data['bukti_transfer_url'] = pUrl;
          }
          final bStatus = bData['status']?.toString().trim();
          if (bStatus != null && bStatus.isNotEmpty) {
            data['booking_status'] = bStatus;
            if (bStatus == 'waiting_confirmation') {
              data['status'] = 'waiting_confirmation';
            }
          }
        }
      } catch (bErr) {
        debugPrint('[DetailPesanan] Cek data bookings: $bErr');
      }

      // Pastikan kedua key tersinkronisasi jika salah satu terisi
      final pUrl = data['payment_proof_url']?.toString().trim() ?? '';
      final bUrl = data['bukti_transfer_url']?.toString().trim() ?? '';
      if (pUrl.isNotEmpty && bUrl.isEmpty) {
        data['bukti_transfer_url'] = pUrl;
      } else if (bUrl.isNotEmpty && pUrl.isEmpty) {
        data['payment_proof_url'] = bUrl;
      }

      await _selesaikanOtomatis(_service, [data], {});
      Map<String, Map<String, dynamic>> ulasan = {};
      try {
        ulasan = await _service.getUlasanPesanan(
          _itemsOf(
            data,
          ).map((item) => item['id']?.toString()).whereType<String>().toList(),
        );
      } catch (e) {
        debugPrint('Gagal memuat ulasan pesanan: $e');
      }
      if (!mounted) return;
      setState(() {
        group = data;
        _paymentProofUrl = data['payment_proof_url']?.toString().trim() ??
            data['bukti_transfer_url']?.toString().trim();
        _bookingStatus = data['status']?.toString().trim();
        ulasanByItem = ulasan;
        loading = false;
      });
      // Detail pesanan sedang dilihat: status terbarunya tidak perlu
      // ber-badge (termasuk perubahan oleh pelanggan sendiri, mis. kirim
      // bukti transfer atau batalkan).
      await PesananDilihat.siapkan([data], lengkap: false);
      final tahap = PesananDilihat.tahap(data);
      if (tahap != null) await PesananDilihat.tandai([data], {tahap});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        if (group == null) {
          errorMessage = tr(
            'Gagal memuat detail: ${pesanGalatUmum(e)}',
            'Failed to load details: ${pesanGalatUmum(e)}',
          );
        }
      });
      if (group != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Gagal memuat detail: ${pesanGalatUmum(e)}',
                'Failed to load details: ${pesanGalatUmum(e)}',
              ),
            ),
          ),
        );
      }
    }
  }

  // ============================================================
  // PEMBAYARAN (BUKTI TRANSFER)
  // ============================================================

  Future<void> _pilihBukti() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      debugPrint('[DetailPesanan] Bukti dipilih: ${bytes.length} bytes, file: ${file.name}');
      if (!mounted || bytes.isEmpty) return;
      setState(() {
        _pickedFile = file;
        buktiBytes = bytes;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal memilih foto: ${pesanGalatUmum(e)}',
              'Failed to choose photo: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  /// "Bayar Sekarang": tampilkan kartu unggah bukti, lalu pilih foto.
  Future<void> _bayarSekarang() async {
    final kartu = _kunciUnggah.currentContext;
    if (kartu != null) {
      await Scrollable.ensureVisible(
        kartu,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignment: 0.1,
      );
    }
    await _pilihBukti();
  }

  Future<void> _uploadBukti() async {
    try {
      if (_pickedFile == null && buktiBytes == null) return;
      if (group == null) return;

      setState(() => isUploading = true);

      final bookingId = widget.pesananGroupId;
      debugPrint('[DetailPesanan] Memulai upload bukti transfer untuk bookingId: $bookingId');

      final supabase = Supabase.instance.client;

      // Get raw bytes for cross-platform support (Web & Mobile)
      final Uint8List fileBytes = _pickedFile != null
          ? await _pickedFile!.readAsBytes()
          : buktiBytes!;
      final String rawExt = _pickedFile != null && _pickedFile!.name.contains('.')
          ? _pickedFile!.name.split('.').last.toLowerCase()
          : 'jpg';
      final String fileExt = rawExt == 'jpeg' ? 'jpg' : rawExt;
      final String fileName = 'proof_${bookingId}_${DateTime.now().millisecondsSinceEpoch}.$fileExt';

      final String contentType = (fileExt == 'png' || fileExt == 'webp')
          ? 'image/$fileExt'
          : 'image/jpeg';

      // Upload binary bytes to Supabase Storage Bucket 'payment-proofs'
      await supabase.storage.from('payment-proofs').uploadBinary(
        fileName,
        fileBytes,
        fileOptions: FileOptions(
          upsert: true,
          contentType: contentType,
        ),
      );

      final String storagePath = fileName;
      final String publicUrl = supabase.storage.from('payment-proofs').getPublicUrl(storagePath);

      // Log user ID vs booking/group user_id for RLS diagnostics
      final currentUserId = supabase.auth.currentUser?.id;
      final bookingUserId = group?['user_id']?.toString();
      debugPrint('[DetailPesanan] Current Supabase User: $currentUserId, Record user_id: $bookingUserId');

      // Execute updates to BOTH Supabase tables in parallel:
      try {
        await Future.wait([
          // Update 1: bookings table
          supabase.from('bookings').update({
            'payment_proof_url': publicUrl,
            'status': 'waiting_confirmation',
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', widget.bookingId),

          // Update 2: pesanan_group table (Match by booking_id or id)
          supabase.from('pesanan_group').update({
            'bukti_transfer_url': publicUrl,
            'payment_proof_url': publicUrl,
            'status': 'waiting_confirmation',
            'updated_at': DateTime.now().toIso8601String(),
          }).or('booking_id.eq.${widget.bookingId},id.eq.${widget.bookingId}'),
        ]);
      } catch (parallelErr) {
        debugPrint('[DetailPesanan] Parallel update error: $parallelErr, retrying with fallback...');
        // Fallback update on individual tables
        try {
          await supabase.from('bookings').update({
            'payment_proof_url': publicUrl,
            'status': 'waiting_confirmation',
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', widget.bookingId);
        } catch (e) {
          debugPrint('[DetailPesanan] Fallback bookings update: $e');
        }

        try {
          await supabase.from('pesanan_group').update({
            'bukti_transfer_url': publicUrl,
            'payment_proof_url': publicUrl,
            'status': 'waiting_confirmation',
            'updated_at': DateTime.now().toIso8601String(),
          }).or('booking_id.eq.${widget.bookingId},id.eq.${widget.bookingId}');
        } catch (e) {
          debugPrint('[DetailPesanan] Fallback pesanan_group .or update: $e');
          try {
            await supabase.from('pesanan_group').update({
              'bukti_transfer_url': publicUrl,
              'status': 'waiting_confirmation',
            }).eq('id', widget.bookingId);
          } catch (_) {
            try {
              await supabase.from('pesanan_group').update({
                'bukti_transfer_url': publicUrl,
                'status': 'menunggu_konfirmasi',
              }).eq('id', widget.bookingId);
            } catch (_) {}
          }
        }
      }

      // State Synchronization: Notify booking events with waiting_confirmation and buktiUrl
      BookingEvents.notifyStatusPesanan(
        widget.bookingId,
        'waiting_confirmation',
        buktiUrl: publicUrl,
      );

      // Update local state
      setState(() {
        _paymentProofUrl = publicUrl;
        _bookingStatus = 'waiting_confirmation';
        if (group != null) {
          group!['payment_proof_url'] = publicUrl;
          group!['bukti_transfer_url'] = publicUrl;
          group!['status'] = 'waiting_confirmation';
        }
        buktiBytes = null;
        _pickedFile = null;
        isUploading = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bukti transfer berhasil dikirim!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('UPLOAD_ERROR: $e');
      if (mounted) {
        setState(() => isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengirim bukti: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ============================================================
  // AKSI PESANAN
  // ============================================================

  Future<void> _selesaikanManual() async {
    final g = group;
    if (g == null || menyelesaikan) return;
    if (!await _konfirmasiSelesai(context) || !mounted) return;

    setState(() => menyelesaikan = true);
    try {
      await _service.selesaikanPesanan(g['id'].toString());
      unawaited(
        LayananNotifikasi.acaraSelesai(
          g['id'].toString(),
          kode: g['order_code']?.toString(),
          penyedia: LayananNotifikasi.labelPenyedia(g),
        ),
      );
      if (!mounted) return;
      setState(() {
        _tandaiSelesaiLokal(g);
        menyelesaikan = false;
      });
      _infoBerhasilSelesai(context);

      final belumDiulas = _itemsOf(g)
          .where(
            (item) =>
                item['id'] != null &&
                !ulasanByItem.containsKey(item['id'].toString()),
          )
          .firstOrNull;
      if (belumDiulas != null) await _beriUlasan(belumDiulas);
    } catch (e) {
      if (!mounted) return;
      setState(() => menyelesaikan = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_pesanGagalSelesai(e))));
    }
  }

  Future<void> _batalkan() async {
    final g = group;
    if (g == null || membatalkan) return;

    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          tr('Batalkan Pesanan?', 'Cancel Order?'),
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: _Ui.ink,
          ),
        ),
        content: Text(
          tr(
            'Yakin ingin membatalkan pesanan ini? Pesanan '
                '${g['order_code'] ?? ''} tidak dapat dilanjutkan lagi.',
            'Are you sure you want to cancel this order? Order '
                '${g['order_code'] ?? ''} cannot be resumed.',
          ),
          style: const TextStyle(
            fontSize: 13.5,
            color: _Ui.inkSoft,
            height: 1.5,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: _Ui.inkSoft),
            child: Text(tr('Kembali', 'Back')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: _Ui.danger),
            child: Text(tr('Ya, Batalkan', 'Yes, Cancel')),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;

    setState(() => membatalkan = true);
    try {
      await _service.batalkanPesanan(g['id'].toString());
      buktiBytes = null;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Pesanan dibatalkan', 'Order cancelled')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is PostgrestException ? e.message : pesanGalatUmum(e),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => membatalkan = false);
    }
  }

  Future<void> _beriUlasan(Map<String, dynamic> item) async {
    final saved = await _bukaFormUlasan(context, group!, item);
    if (saved == null || !mounted) return;
    setState(() => ulasanByItem[item['id'].toString()] = saved);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'Terima kasih! Ulasan dan foto penampilan telah berhasil dikirim.',
            'Thank you! Your review and performance photos have been submitted.',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _labelTanya(List<Map<String, dynamic>> kontak) =>
      kontak.isNotEmpty && kontak.every((item) => item['sanggar'] == null)
      ? tr('Tanya Pemusik', 'Ask Musician')
      : tr('Tanya Sanggar', 'Ask Studio');

  Future<void> _tanyaPenyedia() async {
    final g = group;
    if (g != null) await _pilihLaluHubungi(context, g);
  }

  void _bukaInvoice() {
    final g = group;
    if (g == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _InvoiceScreen(group: g)),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pop(context, true);
      },
      child: Scaffold(
        backgroundColor: _Ui.canvas,
        appBar: AppBar(
          backgroundColor: _Ui.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: _Ui.ink,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context, true),
          ),
          title: Text(
            tr('Detail Pesanan', 'Order Details'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator(color: _Ui.orange))
            : group == null
            ? _PesanKosong(
                judul: tr(
                  'Detail belum dapat dimuat',
                  'Details could not be loaded',
                ),
                pesan:
                    errorMessage ??
                    tr(
                      'Detail pesanan tidak ditemukan.',
                      'Order details not found.',
                    ),
                aksi: tr('Coba Lagi', 'Try Again'),
                onAksi: _load,
              )
            : RefreshIndicator(
                color: _Ui.orange,
                onRefresh: _load,
                child: KembaliKeAtas(child: _buildBody()),
              ),
        bottomNavigationBar: group == null ? null : _buildBarBawah(group!),
      ),
    );
  }

  /// Item pertama yang belum diulas (item yang ditolak sanggar tidak
  /// perlu diulas).
  Map<String, dynamic>? _belumDiulas(Map<String, dynamic> g) {
    if (StatusPesanan.fromGroup(g) != StatusPesanan.selesai) return null;
    return _itemsOf(g)
        .where(
          (item) =>
              item['id'] != null &&
              item['status']?.toString().toLowerCase() != 'ditolak' &&
              !ulasanByItem.containsKey(item['id'].toString()),
        )
        .firstOrNull;
  }

  Widget _banerMenungguKonfirmasi() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _Ui.orange.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.access_time_rounded,
            color: _Ui.orangeDeep,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tr(
                'Menunggu Konfirmasi Sanggar',
                'Waiting for Studio Confirmation',
              ),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _Ui.orangeDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badgeMenungguKonfirmasiBar() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _Ui.orange.withValues(alpha: 0.3)),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.access_time_rounded,
            color: _Ui.orangeDeep,
            size: 18,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              tr(
                'Menunggu Konfirmasi Sanggar',
                'Waiting for Studio Confirmation',
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _Ui.orangeDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final g = group!;
    final dibatalkan = StatusPesanan.dibatalkan(g);
    final paymentProofUrl = _paymentProofUrl ??
        g['payment_proof_url']?.toString().trim() ??
        g['bukti_transfer_url']?.toString().trim() ??
        '';
    final hasProof = paymentProofUrl.isNotEmpty;
    final statusStr = _bookingStatus?.toLowerCase().trim() ??
        g['status']?.toString().toLowerCase().trim() ??
        '';
    final isWaitingConfirmation = statusStr == 'waiting_confirmation' ||
        statusStr == 'menunggu_konfirmasi' ||
        hasProof;
    final perluBukti =
        !hasProof && !isWaitingConfirmation && StatusPesanan.perluBuktiTransfer(g);

    // Item per penyedia, urutan kemunculan dipertahankan.
    final perPenyedia = <String, List<Map<String, dynamic>>>{};
    for (final item in _itemsOf(g)) {
      perPenyedia.putIfAbsent(_kunciPenyedia(item), () => []).add(item);
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildStatus(g),
        if (isWaitingConfirmation && !dibatalkan) ...[
          const SizedBox(height: 12),
          _banerMenungguKonfirmasi(),
        ] else if (perluBukti) ...[
          const SizedBox(height: 12),
          _buktiBanner(g),
        ],
        if (StatusPesanan.ditolakSanggar(g)) ...[
          const SizedBox(height: 12),
          _banerDitolakSanggar(g),
        ],

        // ── Detail Paket / Produk ──
        for (final items in perPenyedia.values) ...[
          const SizedBox(height: 14),
          _buildPenyedia(g, items),
        ],

        // ── Info Acara & Lokasi ──
        const SizedBox(height: 14),
        _buildInfoAcara(g),

        // ── Bantuan & Aksi ──
        const SizedBox(height: 14),
        _buildBantuan(g),

        // ── Rincian Pembayaran ──
        const SizedBox(height: 14),
        _buildPembayaran(g),

        // ── Bukti transfer ──
        if (hasProof && !dibatalkan) ...[
          const SizedBox(height: 14),
          _buildBuktiTerkirim(paymentProofUrl),
        ] else if (perluBukti) ...[
          const SizedBox(height: 14),
          _Kartu(
            key: _kunciUnggah,
            judul: StatusPesanan.buktiDitolak(g)
                ? tr(
                    'Unggah Ulang Bukti Transfer',
                    'Re-upload Transfer Receipt',
                  )
                : tr('Unggah Bukti Transfer', 'Upload Transfer Receipt'),
            child: _buildUploadBukti(g),
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------
  // 1. Status
  // ------------------------------------------------------------

  Widget _buildStatus(Map<String, dynamic> g) {
    final badge = _badgeDetail(g);
    final stage = StatusPesanan.fromGroup(g);
    final kode = g['order_code']?.toString() ?? '-';
    final berjalan =
        !StatusPesanan.dibatalkan(g) && !StatusPesanan.ditolakSanggar(g);
    final jadwalSelesai = berjalan && stage == StatusPesanan.disetujui
        ? StatusPesanan.jadwalSelesaiOtomatis(g)
        : null;

    return _Kartu(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Badge di kiri, "Lihat Invoice" rata dengan tepi kanan kartu.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _StatusPil(
                    label: badge.label,
                    warna: badge.warna,
                    latar: badge.latar,
                  ),
                ),
              ),
              _TombolPil(
                label: tr('Lihat Invoice', 'View Invoice'),
                onTap: _bukaInvoice,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            badge.keterangan,
            style: const TextStyle(
              fontSize: 13,
              color: _Ui.inkSoft,
              height: 1.45,
            ),
          ),
          if (berjalan) ...[
            const SizedBox(height: 20),
            _StatusTracker(stage: stage),
          ],
          const Divider(height: 32, color: _Ui.line),
          _BarisInfo(
            label: tr('No. Pesanan', 'Order ID'),
            nilai: kode,
            tebal: true,
            aksi: _IkonSalin(onTap: () => _salinKode(context, kode)),
          ),
          _BarisInfo(
            label: tr('Tanggal Transaksi', 'Transaction Date'),
            nilai: _formatTanggal(g['created_at'], 'd MMMM y, HH:mm'),
          ),
          if (jadwalSelesai != null)
            _BarisInfo(
              label: tr('Selesai Otomatis', 'Auto-completes'),
              nilai: DateFormat(
                'd MMMM y, HH:mm',
                _lokal,
              ).format(jadwalSelesai),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // 2. Detail Paket / Produk (per penyedia)
  // ------------------------------------------------------------

  Widget _buildPenyedia(
    Map<String, dynamic> g,
    List<Map<String, dynamic>> items,
  ) {
    final pertama = items.first;
    final stage = StatusPesanan.fromGroup(g);
    final total = items.fold<num>(
      0,
      (jumlah, item) => jumlah + ((item['harga'] as num?) ?? 0),
    );

    return _Kartu(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Nama "toko" + chat
          Row(
            children: [
              Expanded(
                child: Text(
                  _namaProvider(pertama),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: _Ui.ink,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (_bisaDihubungi(pertama)) ...[
                const SizedBox(width: 12),
                _TombolPil(
                  label: 'Chat',
                  onTap: () => _hubungiPenyedia(context, g, pertama),
                ),
              ],
            ],
          ),
          const Divider(height: 26, color: _Ui.line),

          for (final (i, item) in items.indexed) ...[
            if (i > 0) const SizedBox(height: 16),
            _buildProduk(item),
            if (_keputusanItem(item) case final keputusan?) ...[
              const SizedBox(height: 10),
              keputusan,
            ],
            if (stage == StatusPesanan.selesai && item['id'] != null)
              _buildUlasanItem(item),
          ],

          const Divider(height: 26, color: _Ui.line),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Total Harga', 'Total Price'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _Ui.inkSoft,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                _hargaAtauMenyusul(total),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: _Ui.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProduk(Map<String, dynamic> item) {
    final varian = _varianProduk(item);
    final foto = _fotoPenyedia(item);
    final harga = (item['harga'] as num?) ?? 0;
    final cadangan = Container(
      color: _Ui.orangeSoft,
      alignment: Alignment.center,
      child: Icon(
        item['sanggar'] != null
            ? Icons.theater_comedy_outlined
            : Icons.music_note_outlined,
        color: _Ui.orange,
        size: 28,
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 68,
            height: 68,
            child: foto.isEmpty
                ? cadangan
                : GambarJaringan(foto, latar: _Ui.canvas, saatGagal: cadangan),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _judulProduk(item),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _Ui.ink,
                  height: 1.3,
                ),
              ),
              if (varian != null) ...[
                const SizedBox(height: 4),
                Text(
                  varian,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: _Ui.inkSoft,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                '1 × ${_hargaAtauMenyusul(harga)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _Ui.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUlasanItem(Map<String, dynamic> item) {
    final ulasan = ulasanByItem[item['id'].toString()];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ulasan != null
          ? _UlasanRingkas(
              ulasan: ulasan,
              onTap: () => _lihatUlasan(context, item, ulasan),
            )
          : _AjakanUlasan(
              nama: _namaProvider(item),
              onTap: () => _beriUlasan(item),
            ),
    );
  }

  // ------------------------------------------------------------
  // 3. Info Acara & Lokasi
  // ------------------------------------------------------------

  Widget _buildInfoAcara(Map<String, dynamic> g) {
    final items = _itemsOf(g);

    return _Kartu(
      judul: tr('Info Acara & Lokasi', 'Event & Location'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(height: 28, color: _Ui.line),
            // Beberapa pemesanan: beri judul agar jelas acara yang mana.
            if (items.length > 1) ...[
              Text(
                '${_namaProvider(item)} · ${_judulProduk(item)}'.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: _Ui.muted,
                ),
              ),
              const SizedBox(height: 6),
            ],
            ..._barisAcara(item),
          ],
        ],
      ),
    );
  }

  List<Widget> _barisAcara(Map<String, dynamic> item) {
    final waktu = item['waktu_acara']?.toString().trim() ?? '';
    final lokasi = item['lokasi_acara']?.toString().trim() ?? '';
    final nama = item['nama_pemesan']?.toString().trim() ?? '';
    final nomor = item['nomor_telepon']?.toString().trim() ?? '';
    final catatan = CatatanPesanan.urai(item['catatan']?.toString());
    final jam = catatan.jamTarian.isNotEmpty
        ? catatan.jamTarian.join('\n')
        : (waktu.length >= 5 ? '${waktu.substring(0, 5)} WIB' : null);

    return [
      _BarisIkon(
        icon: Icons.event_outlined,
        label: tr('Tanggal Acara', 'Event Date'),
        nilai: [
          _formatTanggal(item['tanggal_acara'], 'EEEE, d MMMM y'),
          ?jam,
        ].join('\n'),
      ),
      _BarisIkon(
        icon: Icons.place_outlined,
        label: tr('Lokasi Acara', 'Venue'),
        nilai: [
          lokasi.isNotEmpty ? lokasi : '—',
          if (catatan.patokanLokasi case final patokan?)
            tr('Patokan: $patokan', 'Landmark: $patokan'),
        ].join('\n'),
        redup: lokasi.isEmpty,
        aksi: lokasi.isEmpty
            ? null
            : _AksiTeks(
                label: tr('Peta', 'Map'),
                onTap: () => MapsLauncherHelper.openMapByQuery(
                  context: context,
                  query: lokasi,
                  label: tr('Lokasi acara', 'Event location'),
                ),
              ),
      ),
      _BarisIkon(
        icon: Icons.person_outline_rounded,
        label: tr('Nama Pemesan', 'Client Name'),
        nilai: nama.isNotEmpty ? nama : '—',
        redup: nama.isEmpty,
      ),
      _BarisIkon(
        icon: Icons.phone_outlined,
        label: tr('Nomor Kontak', 'Contact Number'),
        nilai: nomor.isNotEmpty ? nomor : '—',
        redup: nomor.isEmpty,
        aksi: nomor.isEmpty
            ? null
            : _IkonSalin(
                onTap: () => _salinTeks(
                  context,
                  nomor,
                  tr('Nomor kontak disalin', 'Contact number copied'),
                ),
              ),
      ),
      if (catatan.penanggungJawabLokasi case final pj?)
        _BarisIkon(
          icon: Icons.badge_outlined,
          label: tr('Kontak Lokasi', 'Site Contact'),
          nilai: pj,
        ),
      if (catatan.tujuanAcara case final tujuan?)
        _BarisIkon(
          icon: Icons.celebration_outlined,
          label: tr('Tujuan Acara', 'Event Purpose'),
          nilai: tujuan,
        ),
      if (catatan.catatan case final teks?)
        _BarisIkon(
          icon: Icons.sticky_note_2_outlined,
          label: tr('Catatan', 'Notes'),
          nilai: teks,
        ),
    ];
  }

  // ------------------------------------------------------------
  // 4. Bantuan & Aksi
  // ------------------------------------------------------------

  Widget _buildBantuan(Map<String, dynamic> g) {
    final kontak = _penyediaBerkontak(g);
    final bisaBatal =
        !StatusPesanan.dibatalkan(g) && StatusPesanan.bisaDibatalkan(g);

    return _Kartu(
      judul: tr('Bantuan & Aksi', 'Help & Actions'),
      child: Column(
        children: [
          if (kontak.isNotEmpty)
            _TileAksi(
              icon: Icons.chat_bubble_outline_rounded,
              judul: tr('Chat Sanggar / Pemusik', 'Chat Studio / Musician'),
              subjudul: kontak.map(_namaProvider).join(', '),
              onTap: _tanyaPenyedia,
            ),
          _TileAksi(
            icon: Icons.support_agent,
            judul: tr('Pusat Bantuan', 'Help Center'),
            subjudul: tr(
              'Pertanyaan seputar pesanan dan aplikasi',
              'Questions about orders and the app',
            ),
            onTap: () => bukaPusatBantuan(context),
          ),
          // Selama pesanan masih menunggu & belum diputuskan penyedia.
          if (bisaBatal) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: membatalkan ? null : _batalkan,
                icon: membatalkan
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _Ui.danger,
                        ),
                      )
                    : const Icon(Icons.cancel_outlined, size: 18),
                label: Text(tr('Batalkan Pesanan', 'Cancel Order')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _Ui.danger,
                  side: const BorderSide(color: _Ui.danger, width: 1.2),
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'Bisa dibatalkan selama pesanan belum diputuskan penyedia.',
                'Can be cancelled until the provider has decided on it.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, color: _Ui.inkSoft),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // 5. Rincian Pembayaran
  // ------------------------------------------------------------

  Widget _buildPembayaran(Map<String, dynamic> g) {
    final rincian = _rincianBayar(g);
    final jumlahItem = _itemsOf(g).length;

    return _Kartu(
      judul: tr('Rincian Pembayaran', 'Payment Details'),
      child: Column(
        children: [
          _BarisHarga(
            label: tr('Metode Pembayaran', 'Payment Method'),
            nilai: _metodeBayar(g) ?? '—',
          ),
          const Divider(height: 22, color: _Ui.line),
          _BarisHarga(
            label: tr(
              'Subtotal Paket ($jumlahItem item)',
              'Package Subtotal ($jumlahItem ${jumlahItem == 1 ? 'item' : 'items'})',
            ),
            nilai: _hargaAtauMenyusul(rincian.subtotal),
          ),
          _BarisHarga(
            label: tr('Biaya Layanan', 'Service Fee'),
            nilai: rincian.biayaLayanan > 0
                ? _rupiah(rincian.biayaLayanan)
                : tr('Gratis', 'Free'),
          ),
          _BarisHarga(
            label: tr('Voucher / Diskon', 'Voucher / Discount'),
            nilai: rincian.diskon > 0 ? '-${_rupiah(rincian.diskon)}' : '—',
          ),
          const Divider(height: 26, color: _Ui.line),
          _BarisHarga(
            label: tr('Total Belanja', 'Total Purchase'),
            nilai: _hargaAtauMenyusul(rincian.total),
            utama: true,
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // Bukti transfer
  // ------------------------------------------------------------

  Widget _buildUploadBukti(Map<String, dynamic> g) {
    final kontak = _penyediaBerkontak(g);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: isUploading ? null : _pilihBukti,
          child: Container(
            height: 180,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: buktiBytes == null
                    ? _Ui.orange.withValues(alpha: 0.4)
                    : _Ui.line,
                width: 1.2,
              ),
            ),
            child: buktiBytes == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.add_photo_alternate_outlined,
                        color: _Ui.orange,
                        size: 30,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr(
                          'Pilih foto bukti transfer',
                          'Choose a transfer receipt photo',
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _Ui.orangeDeep,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr(
                          'Ketuk untuk memilih dari galeri',
                          'Tap to choose from gallery',
                        ),
                        style: const TextStyle(fontSize: 12, color: _Ui.muted),
                      ),
                    ],
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: GambarMemori(buktiBytes!),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          buktiBytes == null
              ? tr(
                  'Transfer sesuai Total Belanja, lalu unggah buktinya di sini.',
                  'Transfer the Total Purchase amount, then upload the receipt here.',
                )
              : tr(
                  'Ketuk gambar untuk mengganti foto, lalu tekan Kirim Bukti Transfer.',
                  'Tap the image to change the photo, then press Send Transfer Receipt.',
                ),
          style: const TextStyle(fontSize: 12, color: _Ui.muted, height: 1.4),
        ),
        // Nomor rekening belum tersimpan di aplikasi (lihat Checkout).
        if (kontak.isNotEmpty) ...[
          const SizedBox(height: 8),
          _AksiTeks(
            label: tr(
              'Tanya nomor rekening via chat',
              'Ask for bank details via chat',
            ),
            onTap: _tanyaPenyedia,
          ),
        ],
      ],
    );
  }

  Widget _buildBuktiTerkirim(String buktiUrl) {
    return _Kartu(
      judul: tr('Bukti Transfer', 'Transfer Receipt'),
      aksi: _AksiTeks(
        label: tr('Perbesar', 'Enlarge'),
        onTap: () =>
            lihatFotoLayarPenuh(context, fotoLayarPenuh(context, buktiUrl)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _Ui.orange.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  size: 16,
                  color: _Ui.orangeDeep,
                ),
                const SizedBox(width: 6),
                Text(
                  tr(
                    'Bukti Transfer Terkirim - Menunggu Konfirmasi',
                    'Transfer Receipt Sent - Waiting Confirmation',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _Ui.orangeDeep,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () =>
                lihatFotoLayarPenuh(context, fotoLayarPenuh(context, buktiUrl)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 220,
                width: double.infinity,
                child: Image.network(
                  buktiUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: _Ui.canvas,
                    alignment: Alignment.center,
                    child: Text(
                      tr(
                        'Bukti transfer tidak dapat ditampilkan',
                        'Transfer receipt cannot be displayed',
                      ),
                      style: const TextStyle(color: _Ui.muted),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // 6. Bar bawah
  // ------------------------------------------------------------

  /// Aksi utama sesuai tahap; null bila tidak ada aksi.
  Widget? _buildBarBawah(Map<String, dynamic> g) {
    final kontak = _penyediaBerkontak(g);
    final stage = StatusPesanan.fromGroup(g);
    final tanya = kontak.isEmpty
        ? null
        : _OutlineButton(label: _labelTanya(kontak), onPressed: _tanyaPenyedia);

    Widget? sekunder;
    Widget? utama;
    String? petunjuk;

    final statusStr = _bookingStatus?.toLowerCase().trim() ??
        g['status']?.toString().toLowerCase().trim() ??
        '';
    final hasProof = (_paymentProofUrl?.trim() ??
            g['payment_proof_url']?.toString().trim() ??
            g['bukti_transfer_url']?.toString().trim() ??
            '')
        .isNotEmpty;
    final isWaitingConfirmation = statusStr == 'waiting_confirmation' ||
        statusStr == 'menunggu_konfirmasi' ||
        hasProof;

    if (StatusPesanan.dibatalkan(g) || StatusPesanan.ditolakSanggar(g)) {
      sekunder = tanya;
    } else if (hasProof || isWaitingConfirmation) {
      // Gantikan tombol aksi dengan static badge Menunggu Konfirmasi Sanggar
      sekunder = tanya;
      utama = _badgeMenungguKonfirmasiBar();
    } else if (StatusPesanan.perluBuktiTransfer(g)) {
      sekunder = StatusPesanan.bisaDibatalkan(g)
          ? _OutlineButton(
              label: tr('Batalkan Pesanan', 'Cancel Order'),
              onPressed: membatalkan || isUploading ? null : _batalkan,
            )
          : tanya;
      utama = buktiBytes == null
          ? _PrimaryButton(
              label: tr('Bayar Sekarang', 'Pay Now'),
              onPressed: membatalkan ? null : _bayarSekarang,
            )
          : _PrimaryButton(
              label: tr('Kirim Bukti Transfer', 'Send Receipt'),
              loading: isUploading,
              onPressed: membatalkan ? null : _uploadBukti,
            );
    } else if (stage == StatusPesanan.menungguKonfirmasi) {
      sekunder = tanya;
    } else if (stage == StatusPesanan.disetujui) {
      final bisaSelesai = StatusPesanan.bisaDiselesaikanManual(
        g,
        DateTime.now(),
      );
      sekunder = tanya;
      utama = _PrimaryButton(
        label: tr('Selesaikan Pesanan', 'Complete Order'),
        loading: menyelesaikan,
        onPressed: bisaSelesai ? _selesaikanManual : null,
      );
      if (!bisaSelesai) {
        petunjuk = StatusPesanan.sudahLunas(g)
            ? tr(
                'Dapat diselesaikan setelah acara dimulai',
                'Can be completed after the event starts',
              )
            : tr(
                'Menunggu penyedia mengonfirmasi pembayaran lunas',
                'Waiting for the provider to confirm full payment',
              );
      }
    } else {
      final belumDiulas = _belumDiulas(g);
      sekunder = tanya;
      if (belumDiulas != null) {
        utama = _PrimaryButton(
          label: tr('Beri Ulasan', 'Write a Review'),
          onPressed: () => _beriUlasan(belumDiulas),
        );
      }
    }

    if (sekunder == null && utama == null) return null;

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _Ui.line)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F1F1A16),
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (petunjuk != null) ...[
                Text(
                  petunjuk,
                  style: const TextStyle(fontSize: 12, color: _Ui.muted),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  if (sekunder != null) Expanded(child: sekunder),
                  if (sekunder != null && utama != null)
                    const SizedBox(width: 10),
                  if (utama != null) Expanded(child: utama),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// INVOICE
// ============================================================

class _InvoiceScreen extends StatelessWidget {
  const _InvoiceScreen({required this.group});

  final Map<String, dynamic> group;

  String get _kode => group['order_code']?.toString() ?? '-';

  /// Pemesan dari item pertama yang mengisinya.
  ({String nama, String nomor}) get _pemesan {
    String ambil(String kolom) =>
        _itemsOf(group)
            .map((item) => item[kolom]?.toString().trim() ?? '')
            .where((teks) => teks.isNotEmpty)
            .firstOrNull ??
        '—';
    return (nama: ambil('nama_pemesan'), nomor: ambil('nomor_telepon'));
  }

  String _teksInvoice() {
    final rincian = _rincianBayar(group);
    final pemesan = _pemesan;
    final baris = StringBuffer()
      ..writeln('INVOICE $_kode')
      ..writeln(
        '${tr('Tanggal', 'Date')}: ${_formatTanggal(group['created_at'], 'd MMMM y, HH:mm')}',
      )
      ..writeln('${tr('Status', 'Status')}: ${_badgeDetail(group).label}')
      ..writeln(
        '${tr('Pemesan', 'Client')}: ${pemesan.nama} (${pemesan.nomor})',
      )
      ..writeln();
    for (final item in _itemsOf(group)) {
      baris
        ..writeln('${_namaProvider(item)} — ${_judulProduk(item)}')
        ..writeln(
          '  ${_formatTanggal(item['tanggal_acara'], 'd MMMM y')} · '
          '1 × ${_hargaAtauMenyusul((item['harga'] as num?) ?? 0)}',
        );
    }
    baris
      ..writeln()
      ..writeln(
        '${tr('Subtotal Paket', 'Package Subtotal')}: ${_hargaAtauMenyusul(rincian.subtotal)}',
      )
      ..writeln(
        '${tr('Biaya Layanan', 'Service Fee')}: ${rincian.biayaLayanan > 0 ? _rupiah(rincian.biayaLayanan) : tr('Gratis', 'Free')}',
      );
    if (rincian.diskon > 0) {
      baris.writeln(
        '${tr('Voucher / Diskon', 'Voucher / Discount')}: -${_rupiah(rincian.diskon)}',
      );
    }
    baris.write(
      '${tr('Total Belanja', 'Total Purchase')}: ${_hargaAtauMenyusul(rincian.total)}',
    );
    return baris.toString();
  }

  Future<void> _bagikan(BuildContext context) async {
    final kotak = context.findRenderObject();
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: _teksInvoice(),
          subject: 'Invoice $_kode',
          // Wajib di iPad: posisi asal lembar bagikan.
          sharePositionOrigin: kotak is RenderBox
              ? kotak.localToGlobal(Offset.zero) & kotak.size
              : null,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Invoice gagal dibagikan: ${pesanGalatUmum(e)}',
              'Could not share the invoice: ${pesanGalatUmum(e)}',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rincian = _rincianBayar(group);
    final pemesan = _pemesan;
    final badge = _badgeDetail(group);

    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: _Ui.ink,
        title: const Text(
          'Invoice',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          Builder(
            builder: (tombolContext) => IconButton(
              tooltip: tr('Bagikan', 'Share'),
              icon: const Icon(Icons.share_outlined),
              onPressed: () => _bagikan(tombolContext),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _Kartu(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'INVOICE',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                              color: _Ui.orangeDeep,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _kode,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: _Ui.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _StatusPil(
                      label: badge.label,
                      warna: badge.warna,
                      latar: badge.latar,
                    ),
                  ],
                ),
                const Divider(height: 30, color: _Ui.line),
                _BarisInfo(
                  label: tr('Diterbitkan untuk', 'Issued to'),
                  nilai: '${pemesan.nama}\n${pemesan.nomor}',
                ),
                _BarisInfo(
                  label: tr('Tanggal Pembelian', 'Purchase Date'),
                  nilai: _formatTanggal(group['created_at'], 'd MMMM y, HH:mm'),
                ),
                _BarisInfo(
                  label: tr('Metode Pembayaran', 'Payment Method'),
                  nilai: _metodeBayar(group) ?? '—',
                ),
                const Divider(height: 30, color: _Ui.line),
                Text(
                  tr('RINCIAN PESANAN', 'ORDER ITEMS'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: _Ui.muted,
                  ),
                ),
                const SizedBox(height: 10),
                for (final item in _itemsOf(group))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _judulProduk(item),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: _Ui.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_namaProvider(item)} · '
                                '${_formatTanggal(item['tanggal_acara'], 'd MMM y')}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _Ui.inkSoft,
                                ),
                              ),
                              if (_varianProduk(item) case final varian?)
                                Text(
                                  varian,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _Ui.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '1 × ${_hargaAtauMenyusul((item['harga'] as num?) ?? 0)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _Ui.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 30, color: _Ui.line),
                _BarisHarga(
                  label: tr('Subtotal Paket', 'Package Subtotal'),
                  nilai: _hargaAtauMenyusul(rincian.subtotal),
                ),
                _BarisHarga(
                  label: tr('Biaya Layanan', 'Service Fee'),
                  nilai: rincian.biayaLayanan > 0
                      ? _rupiah(rincian.biayaLayanan)
                      : tr('Gratis', 'Free'),
                ),
                _BarisHarga(
                  label: tr('Voucher / Diskon', 'Voucher / Discount'),
                  nilai: rincian.diskon > 0
                      ? '-${_rupiah(rincian.diskon)}'
                      : '—',
                ),
                const Divider(height: 26, color: _Ui.line),
                _BarisHarga(
                  label: tr('Total Belanja', 'Total Purchase'),
                  nilai: _hargaAtauMenyusul(rincian.total),
                  utama: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            tr(
              'Invoice ini dibuat otomatis oleh Katalog Disbud dan sah tanpa tanda tangan.',
              'This invoice is generated automatically by Katalog Disbud and is valid without a signature.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, color: _Ui.muted),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// KOMPONEN DETAIL
// ============================================================

/// Ikon salin kecil (No. Pesanan, nomor kontak).
class _IkonSalin extends StatelessWidget {
  const _IkonSalin({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Tooltip(
          message: tr('Salin', 'Copy'),
          child: const Icon(Icons.copy_rounded, size: 17, color: _Ui.orange),
        ),
      ),
    );
  }
}

/// Baris info berikon: label kecil di atas nilai, aksi di kanan.
class _BarisIkon extends StatelessWidget {
  const _BarisIkon({
    required this.icon,
    required this.label,
    required this.nilai,
    this.aksi,
    this.redup = false,
  });

  final IconData icon;
  final String label;
  final String nilai;
  final Widget? aksi;
  final bool redup;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _Ui.orangeSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: _Ui.orange),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: _Ui.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  nilai,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: redup ? _Ui.muted : _Ui.ink,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          if (aksi != null) ...[const SizedBox(width: 10), aksi!],
        ],
      ),
    );
  }
}

/// Baris aksi di kartu Bantuan & Aksi.
class _TileAksi extends StatelessWidget {
  const _TileAksi({
    required this.icon,
    required this.judul,
    required this.subjudul,
    required this.onTap,
  });

  final IconData icon;
  final String judul;
  final String subjudul;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 22, color: _Ui.orange),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _Ui.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subjudul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _Ui.inkSoft),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _Ui.muted),
          ],
        ),
      ),
    );
  }
}
