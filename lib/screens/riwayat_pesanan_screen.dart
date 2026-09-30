import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../chat/chat_room_screen.dart';
import '../models/catatan_pesanan.dart';
import '../models/status_pesanan.dart';
import '../services/chat_service.dart';
import '../services/maps_launcher_helper.dart';
import '../services/keranjang_service.dart';
import '../services/whatsapp_helper.dart';

// ============================================================
// RIWAYAT PESANAN
// ============================================================
//
// Menampilkan semua pesanan pelanggan (pesanan_group) dalam
// tiga tahap saja (lihat StatusPesanan):
//   Menunggu Konfirmasi Sanggar -> Disetujui Sanggar -> Selesai
//
// Setelah checkout, pelanggan langsung diarahkan ke sini dengan
// `pesananBaruId` sehingga pesanan barunya ditandai di urutan
// teratas. Pesanan "Selesai" bisa diberi rating & ulasan per item
// (tabel ulasan_pesanan), mirip alur ulasan Tokopedia.
// ============================================================

class _Ui {
  static const orange = Color(0xFFE87519);
  static const orangeDeep = Color(0xFFB94B0A);
  static const orangeSoft = Color(0xFFFFF3E8);
  static const ink = Color(0xFF1F1A16);
  static const inkSoft = Color(0xFF6B625B);
  static const muted = Color(0xFFA39A92);
  static const canvas = Color(0xFFFAF8F6);
  static const line = Color(0xFFEFE9E3);
  static const danger = Color(0xFFB3261E);
  static const dangerSoft = Color(0xFFFCEEEE);

  static const shadow = [
    BoxShadow(color: Color(0x0A1F1A16), blurRadius: 20, offset: Offset(0, 6)),
  ];
}

const _labelRating = [
  '',
  'Sangat Buruk',
  'Buruk',
  'Cukup',
  'Baik',
  'Sangat Baik',
];

// ============================================================
// HELPER
// ============================================================

String _rupiah(num value) {
  return NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  ).format(value);
}

String _formatTanggal(dynamic value, String pattern) {
  final date = value == null ? null : DateTime.tryParse(value.toString());
  if (date == null) return '-';
  return DateFormat(pattern, 'id_ID').format(date.toLocal());
}

List<Map<String, dynamic>> _itemsOf(Map<String, dynamic> group) {
  return List<Map<String, dynamic>>.from(group['pesanan_item'] ?? []);
}

String _namaProvider(Map<String, dynamic> item) {
  return item['sanggar']?['nama_sanggar']?.toString() ??
      item['pemusik']?['nama_musisi']?.toString() ??
      item['komunitas']?['nama_komunitas']?.toString() ??
      'Penyedia';
}

String _ringkasItem(Map<String, dynamic> item) {
  final tarian = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
      .map((t) => t['nama_tarian']?.toString() ?? '')
      .where((nama) => nama.isNotEmpty)
      .toList();

  if (item['sanggar'] != null) {
    final paket = 'Paket ${item['jumlah_tarian'] ?? tarian.length} Tarian';
    return tarian.isEmpty ? paket : '$paket · ${tarian.join(', ')}';
  }
  return tarian.isEmpty ? 'Layanan pertunjukan' : tarian.join(', ');
}

String? _kontakProvider(Map<String, dynamic> item) {
  final provider = item['sanggar'] ?? item['pemusik'] ?? item['komunitas'];
  if (provider == null) return null;
  return WhatsAppHelper.firstAvailable([
    provider['nomor_pic'],
    provider['kontak_wa'],
    provider['nomor_kontak_pic'],
  ]);
}

Future<void> _chatProvider(
  BuildContext context,
  Map<String, dynamic> group,
  Map<String, dynamic> item,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final berhasil = await WhatsAppHelper.open(
    nomor: _kontakProvider(item),
    pesan:
        'Halo ${_namaProvider(item)}, saya ingin menanyakan pesanan '
        '${group['order_code'] ?? ''} untuk acara pada '
        '${_formatTanggal(item['tanggal_acara'], 'd MMMM y')}.',
  );
  if (!berhasil) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('WhatsApp tidak dapat dibuka untuk kontak ini.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

bool _bisaDihubungi(Map<String, dynamic> item) =>
    (item['sanggar_id']?.toString().isNotEmpty ?? false) ||
    _kontakProvider(item) != null;

/// Sanggar: buka chat di aplikasi (dengan draf menyebut kode pesanan).
/// Pemusik/komunitas (belum punya chat): WhatsApp.
Future<void> _hubungiPenyedia(
  BuildContext context,
  Map<String, dynamic> group,
  Map<String, dynamic> item,
) async {
  final sanggarId = item['sanggar_id']?.toString() ?? '';
  if (sanggarId.isEmpty) return _chatProvider(context, group, item);

  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final mulai = await ChatService.mulaiChatSanggar(sanggarId);
    navigator.push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          percakapanId: mulai.percakapanId,
          peran: PeranChat.pelanggan,
          judul: _namaProvider(item),
          fotoUrl: item['sanggar']?['foto_url']?.toString(),
          adaPengelola: mulai.adaPengelola,
          draf:
              'Halo, saya ingin menanyakan pesanan '
              '${group['order_code'] ?? ''}.',
        ),
      ),
    );
  } catch (e) {
    debugPrint('[Chat] Gagal membuka chat dari pesanan: $e');
    messenger.showSnackBar(
      const SnackBar(content: Text('Chat belum dapat dibuka. Coba lagi.')),
    );
  }
}

void _salinKode(BuildContext context, String kode) {
  Clipboard.setData(ClipboardData(text: kode));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('Kode pesanan $kode disalin'),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Future<void> _lihatFoto(BuildContext context, ImageProvider image) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (dialogContext) => Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: Image(
                  image: image,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Text(
                    'Foto tidak dapat ditampilkan',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: IconButton.filled(
                tooltip: 'Tutup',
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white24,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<Map<String, dynamic>?> _bukaFormUlasan(
  BuildContext context,
  Map<String, dynamic> group,
  Map<String, dynamic> item,
) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _UlasanSheet(group: group, item: item),
  );
}

Future<void> _lihatUlasan(
  BuildContext context,
  Map<String, dynamic> item,
  Map<String, dynamic> ulasan,
) {
  final rating = ((ulasan['rating'] as num?)?.toInt() ?? 0).clamp(0, 5);
  final teks = ulasan['ulasan']?.toString().trim() ?? '';
  final foto = ulasan['foto_url']?.toString() ?? '';

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetHeader(title: 'Ulasanmu'),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ProviderHeading(item: item),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        _Bintang(rating: rating, size: 22),
                        const SizedBox(width: 10),
                        Text(
                          _labelRating[rating],
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _Ui.orangeDeep,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Dikirim ${_formatTanggal(ulasan['created_at'], 'd MMMM y')}',
                      style: const TextStyle(fontSize: 12, color: _Ui.muted),
                    ),
                    if (teks.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        teks,
                        style: const TextStyle(
                          fontSize: 14,
                          color: _Ui.ink,
                          height: 1.6,
                        ),
                      ),
                    ],
                    if (foto.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      GestureDetector(
                        onTap: () =>
                            _lihatFoto(sheetContext, NetworkImage(foto)),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(
                            foto,
                            height: 190,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _buktiBanner(Map<String, dynamic> group) {
  final ditolak = StatusPesanan.buktiDitolak(group);
  final alasan = group['catatan_admin']?.toString().trim() ?? '';

  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: ditolak ? _Ui.dangerSoft : _Ui.orangeSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      ditolak
          ? 'Bukti transfer ditolak${alasan.isNotEmpty ? ': $alasan' : ''}. '
                'Unggah ulang agar sanggar dapat meninjau pesananmu.'
          : 'Unggah bukti transfer agar sanggar dapat meninjau pesananmu.',
      style: TextStyle(
        fontSize: 12.5,
        height: 1.45,
        color: ditolak ? _Ui.danger : _Ui.orangeDeep,
      ),
    ),
  );
}

// ============================================================
// PENYELESAIAN PESANAN
// ============================================================

/// Samakan tampilan dengan RPC selesaikan_pesanan: item yang ditolak
/// sanggar tetap ditolak.
void _tandaiSelesaiLokal(Map<String, dynamic> group) {
  group['status'] = 'selesai';
  for (final item in _itemsOf(group)) {
    if (item['status']?.toString().toLowerCase() == 'ditolak') continue;
    item['status'] = 'selesai';
  }
}

String _pesanGagalSelesai(Object e) => e is PostgrestException
    ? e.message
    : 'Pesanan belum dapat diselesaikan. Coba lagi.';

/// Menyelesaikan pesanan Disetujui yang jadwal acaranya sudah usai
/// (dibandingkan dengan jam perangkat). `groups` diperbarui di tempat;
/// mengembalikan jumlah pesanan yang berhasil diselesaikan.
Future<int> _selesaikanOtomatis(
  KeranjangService service,
  List<Map<String, dynamic>> groups,
  Set<String> gagal,
) async {
  final sekarang = DateTime.now();
  var jumlah = 0;

  for (final group in groups) {
    final id = group['id']?.toString();
    if (id == null || gagal.contains(id)) continue;
    if (!StatusPesanan.perluSelesaiOtomatis(group, sekarang)) continue;

    try {
      await service.selesaikanPesanan(id);
      _tandaiSelesaiLokal(group);
      jumlah++;
    } catch (e) {
      gagal.add(id);
      debugPrint('Penyelesaian otomatis ${group['order_code']} gagal: $e');
    }
  }
  return jumlah;
}

Future<bool> _konfirmasiSelesai(BuildContext context) async {
  final ya = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'Selesaikan pesanan?',
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: _Ui.ink,
        ),
      ),
      content: const Text(
        'Pastikan acara sudah berlangsung. Setelah pesanan selesai, '
        'kamu bisa langsung memberi ulasan.',
        style: TextStyle(fontSize: 13.5, color: _Ui.inkSoft, height: 1.5),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          style: TextButton.styleFrom(foregroundColor: _Ui.inkSoft),
          child: const Text('Batal'),
        ),
        _PrimaryButton(
          label: 'Ya, Selesai',
          compact: true,
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
      ],
    ),
  );
  return ya == true;
}

// ============================================================
// LAYAR RIWAYAT PESANAN
// ============================================================

class RiwayatPesananScreen extends StatefulWidget {
  const RiwayatPesananScreen({super.key, this.pesananBaruId});

  /// Diisi saat datang langsung dari checkout: pesanan ini ditandai
  /// "Baru" di urutan teratas.
  final String? pesananBaruId;

  @override
  State<RiwayatPesananScreen> createState() => _RiwayatPesananScreenState();
}

class _RiwayatPesananScreenState extends State<RiwayatPesananScreen>
    with WidgetsBindingObserver {
  final _service = KeranjangService();
  bool loading = true;
  String? errorMessage;
  List<Map<String, dynamic>> pesananList = [];
  Map<String, Map<String, dynamic>> ulasanByItem = {};

  /// null = tampilkan semua tahap.
  StatusPesanan? filter;

  /// Pesanan yang sedang diselesaikan manual (tombol loading).
  final Set<String> _sedangDiselesaikan = {};

  /// Pesanan yang gagal diselesaikan otomatis; tidak dicoba ulang
  /// setiap menit selama layar terbuka.
  final Set<String> _gagalOtomatis = {};

  Timer? _jadwalTimer;
  Timer? _realtimeDebounce;
  RealtimeChannel? _realtimeChannel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();

    // Cek jadwal setiap menit: pesanan yang acaranya baru saja usai
    // langsung selesai, dan tombol "Selesai" muncul saat
    // hari acara tiba tanpa perlu memuat ulang.
    _jadwalTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _cekJadwal(),
    );
    _subscribeRealtime();

    if (widget.pesananBaruId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pesanan berhasil dibuat. Pantau statusnya di sini.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      });
    }
  }

  Future<void> _load() async {
    setState(() {
      loading = pesananList.isEmpty;
      errorMessage = null;
    });

    try {
      final data = await _service.getRiwayatPesanan();
      final otomatis = await _selesaikanOtomatis(
        _service,
        data,
        _gagalOtomatis,
      );
      final ulasan = await _muatUlasan(data);
      if (!mounted) return;
      setState(() {
        pesananList = data;
        ulasanByItem = ulasan;
        loading = false;
      });
      if (otomatis > 0) _infoSelesaiOtomatis(otomatis);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        if (pesananList.isEmpty) errorMessage = 'Gagal memuat pesanan: $e';
      });
      if (pesananList.isNotEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memuat pesanan: $e')));
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _jadwalTimer?.cancel();
    _realtimeDebounce?.cancel();
    if (_realtimeChannel != null) {
      Supabase.instance.client.removeChannel(_realtimeChannel!);
    }
    super.dispose();
  }

  /// Kembali ke aplikasi: muat ulang, karena pembaruan real-time bisa
  /// terlewat selama aplikasi di latar belakang.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && !loading) _load();
  }

  /// Muat ulang saat admin/sanggar mengubah status pesanan pelanggan.
  void _subscribeRealtime() {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;

    _realtimeChannel = client
        .channel('riwayat-pesanan-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pesanan_group',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) {
            _realtimeDebounce?.cancel();
            _realtimeDebounce = Timer(const Duration(milliseconds: 400), () {
              if (mounted) _load();
            });
          },
        )
        .subscribe();
  }

  Future<void> _cekJadwal() async {
    if (!mounted || loading) return;
    final jumlah = await _selesaikanOtomatis(
      _service,
      pesananList,
      _gagalOtomatis,
    );
    if (!mounted) return;
    // Selalu render ulang: tombol "Selesai" bergantung pada
    // tanggal hari ini.
    setState(() {});
    if (jumlah > 0) _infoSelesaiOtomatis(jumlah);
  }

  void _infoSelesaiOtomatis(int jumlah) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          jumlah == 1
              ? 'Acaramu telah usai, pesanan otomatis selesai.'
              : '$jumlah pesanan otomatis selesai karena acaranya telah usai.',
        ),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Beri Ulasan',
          textColor: _Ui.orange,
          onPressed: () {
            if (mounted) setState(() => filter = StatusPesanan.selesai);
          },
        ),
      ),
    );
  }

  Future<void> _selesaikanManual(Map<String, dynamic> group) async {
    final id = group['id'].toString();
    if (_sedangDiselesaikan.contains(id)) return;
    if (!await _konfirmasiSelesai(context) || !mounted) return;

    setState(() => _sedangDiselesaikan.add(id));
    try {
      await _service.selesaikanPesanan(id);
      if (!mounted) return;
      setState(() {
        _tandaiSelesaiLokal(group);
        _sedangDiselesaikan.remove(id);
        // Pesanan pindah ke tahap Selesai: ikuti bila sedang menyaring
        // Disetujui, supaya kartunya tidak tiba-tiba hilang.
        if (filter == StatusPesanan.disetujui) filter = StatusPesanan.selesai;
      });

      // Seperti Tokopedia: begitu pesanan selesai, langsung minta ulasan.
      final belumDiulas = _itemsOf(group)
          .where(
            (item) =>
                item['id'] != null &&
                !ulasanByItem.containsKey(item['id'].toString()),
          )
          .firstOrNull;
      if (belumDiulas != null) await _beriUlasan(group, belumDiulas);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sedangDiselesaikan.remove(id));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_pesanGagalSelesai(e))));
    }
  }

  Future<Map<String, Map<String, dynamic>>> _muatUlasan(
    List<Map<String, dynamic>> orders,
  ) async {
    final itemIds = orders
        .expand(_itemsOf)
        .map((item) => item['id']?.toString())
        .whereType<String>()
        .toList();
    try {
      return await _service.getUlasanPesanan(itemIds);
    } catch (e) {
      debugPrint('Gagal memuat ulasan pesanan: $e');
      return {};
    }
  }

  Future<void> _bukaDetail(Map<String, dynamic> group) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _DetailPesananScreen(pesananGroupId: group['id'].toString()),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _beriUlasan(
    Map<String, dynamic> group,
    Map<String, dynamic> item,
  ) async {
    final saved = await _bukaFormUlasan(context, group, item);
    if (saved == null || !mounted) return;
    setState(() => ulasanByItem[item['id'].toString()] = saved);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Terima kasih! Ulasanmu berhasil dikirim.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  int _jumlah(StatusPesanan? status) {
    if (status == null) return pesananList.length;
    return pesananList
        .where((group) => StatusPesanan.fromGroup(group) == status)
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final siap = !loading && errorMessage == null;

    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: _Ui.ink,
        title: const Text(
          'Riwayat Pesanan',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        bottom: siap
            ? PreferredSize(
                preferredSize: const Size.fromHeight(50),
                child: _TabStatus(
                  terpilih: filter,
                  jumlah: _jumlah,
                  onPilih: (s) => setState(() => filter = s),
                ),
              )
            : null,
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: _Ui.orange))
          : errorMessage != null
          ? _PesanKosong(
              judul: 'Pesanan belum dapat dimuat',
              pesan: errorMessage!,
              aksi: 'Coba Lagi',
              onAksi: _load,
            )
          : RefreshIndicator(
              color: _Ui.orange,
              onRefresh: _load,
              child: _buildList(),
            ),
    );
  }

  Widget _buildList() {
    final tampil = filter == null
        ? pesananList
        : pesananList
              .where((group) => StatusPesanan.fromGroup(group) == filter)
              .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 36),
      children: [
        if (pesananList.isEmpty)
          _PesanKosong(
            judul: 'Belum ada pesanan',
            pesan:
                'Pesanan paket tarian dan layanan musik yang kamu buat '
                'akan tampil di sini.',
            aksi: 'Muat Ulang',
            onAksi: _load,
          )
        else if (tampil.isEmpty)
          _PesanKosong(
            judul: 'Tidak ada pesanan',
            pesan: 'Belum ada pesanan dengan status "${filter!.label}".',
            aksi: 'Lihat Semua Pesanan',
            onAksi: () => setState(() => filter = null),
          )
        else
          for (final (i, group) in tampil.indexed) ...[
            if (i > 0) const SizedBox(height: 14),
            _buildCard(group),
          ],
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> group) {
    final stage = StatusPesanan.fromGroup(group);
    final ditolak = StatusPesanan.ditolakSanggar(group);
    final items = _itemsOf(group);
    final kode = group['order_code']?.toString() ?? '-';
    final baru =
        widget.pesananBaruId != null &&
        group['id']?.toString() == widget.pesananBaruId;
    final perluBukti =
        stage == StatusPesanan.menungguKonfirmasi &&
        StatusPesanan.perluBuktiTransfer(group);
    final itemBerkontak = items.where(_bisaDihubungi).firstOrNull;
    final bisaSelesai = StatusPesanan.bisaDiselesaikanManual(
      group,
      DateTime.now(),
    );
    final menyelesaikan = _sedangDiselesaikan.contains(group['id'].toString());

    final penyedia = items.map(_namaProvider).toSet().toList();
    final judul = switch (penyedia.length) {
      0 => 'Pesanan',
      1 => penyedia.first,
      _ => '${penyedia.first} +${penyedia.length - 1} lainnya',
    };

    // Satu aksi utama saja, sesuai tahap pesanan.
    final (String, VoidCallback)? aksi = perluBukti
        ? ('Unggah Bukti', () => _bukaDetail(group))
        : bisaSelesai
        ? ('Selesai', () => _selesaikanManual(group))
        : stage == StatusPesanan.disetujui && itemBerkontak != null
        ? ('Chat', () => _hubungiPenyedia(context, group, itemBerkontak))
        : null;

    final buktiDitolak = StatusPesanan.buktiDitolak(group);
    final alasanBukti = group['catatan_admin']?.toString().trim() ?? '';
    final alasanTolak = StatusPesanan.alasanDitolakSanggar(group);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: baru ? _Ui.orange : _Ui.line,
          width: baru ? 1.2 : 1,
        ),
        boxShadow: _Ui.shadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _bukaDetail(group),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Status (paling atas, paling jelas)
                Row(
                  children: [
                    Flexible(
                      child: _StatusPil(
                        label: ditolak ? 'Ditolak Sanggar' : stage.label,
                        warna: ditolak ? _Ui.danger : stage.color,
                        latar: ditolak ? _Ui.dangerSoft : stage.tint,
                      ),
                    ),
                    if (baru) ...[
                      const SizedBox(width: 10),
                      const Text(
                        'BARU',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: _Ui.orange,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),

                // Penyedia
                Text(
                  judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$kode  ·  Dipesan '
                  '${_formatTanggal(group['created_at'], 'd MMM y')}',
                  style: const TextStyle(fontSize: 12, color: _Ui.muted),
                ),

                // Pemberitahuan sebagai satu baris teks, bukan kotak.
                if (ditolak) ...[
                  const SizedBox(height: 12),
                  _Catatan(
                    alasanTolak == null
                        ? 'Sanggar tidak dapat menerima pesanan ini.'
                        : 'Sanggar tidak dapat menerima pesanan ini: '
                              '$alasanTolak',
                    warna: _Ui.danger,
                  ),
                ] else if (perluBukti) ...[
                  const SizedBox(height: 12),
                  _Catatan(
                    buktiDitolak
                        ? 'Bukti transfer ditolak'
                              '${alasanBukti.isNotEmpty ? ': $alasanBukti' : ''}. '
                              'Unggah ulang agar sanggar dapat meninjau.'
                        : 'Unggah bukti transfer agar sanggar dapat meninjau '
                              'pesananmu.',
                    warna: buktiDitolak ? _Ui.danger : _Ui.orangeDeep,
                  ),
                ] else if (stage == StatusPesanan.disetujui) ...[
                  const SizedBox(height: 10),
                  _JadwalSelesai(group: group),
                ],

                // Item: tanggal acara di kiri, paket & tarian di kanan.
                const SizedBox(height: 18),
                for (final (i, item) in items.indexed) ...[
                  if (i > 0) const SizedBox(height: 16),
                  _buildItem(
                    group,
                    item,
                    stage,
                    tampilkanPenyedia: penyedia.length > 1,
                    tampilkanHarga: items.length > 1,
                    // Beberapa pemesanan dalam satu pesanan bisa diputuskan
                    // terpisah: tampilkan keputusan tiap pemesanan.
                    tampilkanKeputusan:
                        items.length > 1 && stage != StatusPesanan.selesai,
                  ),
                ],

                // Kaki: total, detail, satu aksi utama.
                const SizedBox(height: 18),
                const Divider(height: 1, color: _Ui.line),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Total',
                          style: TextStyle(fontSize: 11.5, color: _Ui.muted),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          _rupiah((group['total_harga'] as num?) ?? 0),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _Ui.ink,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    _TautanDetail(onTap: () => _bukaDetail(group)),
                    if (aksi != null) ...[
                      const SizedBox(width: 12),
                      _PrimaryButton(
                        label: aksi.$1,
                        compact: true,
                        loading: bisaSelesai && menyelesaikan,
                        onPressed: aksi.$2,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItem(
    Map<String, dynamic> group,
    Map<String, dynamic> item,
    StatusPesanan stage, {
    required bool tampilkanPenyedia,
    required bool tampilkanHarga,
    required bool tampilkanKeputusan,
  }) {
    final itemId = item['id']?.toString();
    final ulasan = itemId == null ? null : ulasanByItem[itemId];
    final hari = DateTime.tryParse(item['tanggal_acara']?.toString() ?? '');
    final catatan = CatatanPesanan.urai(item['catatan']?.toString());

    final tarian = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
        .map((t) => t['nama_tarian']?.toString() ?? '')
        .where((nama) => nama.isNotEmpty)
        .join(', ');
    final paket = item['sanggar'] != null
        ? 'Paket ${item['jumlah_tarian'] ?? '-'} Tarian'
        : 'Layanan Pertunjukan';

    final jamTarian = catatan.jamTarian
        .map((j) => j.split('·').last.trim())
        .where((j) => j.isNotEmpty)
        .toList();
    final waktu = item['waktu_acara']?.toString() ?? '';
    final jam = jamTarian.isNotEmpty
        ? '${jamTarian.join(' · ')} WIB'
        : waktu.length >= 5
        ? '${waktu.substring(0, 5)} WIB'
        : null;
    final keterangan = [?jam, ?catatan.tujuanAcara].join('  ·  ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _KolomTanggal(hari: hari),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tampilkanPenyedia) ...[
                    Text(
                      _namaProvider(item),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _Ui.orangeDeep,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    paket,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: _Ui.ink,
                    ),
                  ),
                  if (tarian.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      tarian,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: _Ui.inkSoft,
                        height: 1.4,
                      ),
                    ),
                  ],
                  if (keterangan.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      keterangan,
                      style: const TextStyle(fontSize: 12.5, color: _Ui.muted),
                    ),
                  ],
                  if (tampilkanKeputusan) ...[
                    const SizedBox(height: 6),
                    _KeputusanSingkat(item: item),
                  ],
                ],
              ),
            ),
            if (tampilkanHarga) ...[
              const SizedBox(width: 12),
              Text(
                _rupiah((item['harga'] as num?) ?? 0),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: _Ui.inkSoft,
                ),
              ),
            ],
          ],
        ),
        if (stage == StatusPesanan.selesai && itemId != null) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 58),
            child: ulasan != null
                ? _UlasanRingkas(
                    ulasan: ulasan,
                    onTap: () => _lihatUlasan(context, item, ulasan),
                  )
                : _AjakanUlasan(
                    nama: _namaProvider(item),
                    onTap: () => _beriUlasan(group, item),
                  ),
          ),
        ],
      ],
    );
  }
}

// ============================================================
// DETAIL PESANAN
// ============================================================
//
// Selama pesanan masih di tahap "Menunggu Konfirmasi Sanggar"
// dan bukti transfer belum ada / ditolak, pelanggan bisa
// (ulang) mengunggah bukti transfer dari sini.
// ============================================================

class _DetailPesananScreen extends StatefulWidget {
  final String pesananGroupId;

  const _DetailPesananScreen({required this.pesananGroupId});

  @override
  State<_DetailPesananScreen> createState() => _DetailPesananScreenState();
}

class _DetailPesananScreenState extends State<_DetailPesananScreen> {
  final _service = KeranjangService();
  bool loading = true;
  bool isUploading = false;
  String? errorMessage;
  Map<String, dynamic>? group;
  Map<String, Map<String, dynamic>> ulasanByItem = {};
  Uint8List? buktiBytes;
  bool menyelesaikan = false;

  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeDebounce;

  @override
  void initState() {
    super.initState();
    _load();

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
              // bukti atau menyelesaikan pesanan.
              if (mounted && !isUploading && !menyelesaikan) _load();
            });
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _realtimeDebounce?.cancel();
    if (_realtimeChannel != null) {
      Supabase.instance.client.removeChannel(_realtimeChannel!);
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = group == null;
      errorMessage = null;
    });

    try {
      final data = await _service.getPesananGroupDetail(widget.pesananGroupId);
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
        ulasanByItem = ulasan;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        if (group == null) errorMessage = 'Gagal memuat detail: $e';
      });
      if (group != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memuat detail: $e')));
      }
    }
  }

  Future<void> _pilihBukti() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      setState(() => buktiBytes = bytes);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memilih foto: $e')));
    }
  }

  Future<void> _uploadBukti() async {
    if (buktiBytes == null || group == null) return;

    setState(() => isUploading = true);

    try {
      await _service.uploadBuktiTransfer(
        pesananGroupId: group!['id'].toString(),
        fileBytes: buktiBytes!,
        fileExt: 'jpg',
      );
      buktiBytes = null;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bukti transfer terkirim. Menunggu konfirmasi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengunggah: $e')));
    } finally {
      if (mounted) setState(() => isUploading = false);
    }
  }

  Future<void> _selesaikanManual() async {
    final g = group;
    if (g == null || menyelesaikan) return;
    if (!await _konfirmasiSelesai(context) || !mounted) return;

    setState(() => menyelesaikan = true);
    try {
      await _service.selesaikanPesanan(g['id'].toString());
      if (!mounted) return;
      setState(() {
        _tandaiSelesaiLokal(g);
        menyelesaikan = false;
      });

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

  Future<void> _beriUlasan(Map<String, dynamic> item) async {
    final saved = await _bukaFormUlasan(context, group!, item);
    if (saved == null || !mounted) return;
    setState(() => ulasanByItem[item['id'].toString()] = saved);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Terima kasih! Ulasanmu berhasil dikirim.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: _Ui.ink,
        title: const Text(
          'Detail Pesanan',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: _Ui.orange))
          : group == null
          ? _PesanKosong(
              judul: 'Detail belum dapat dimuat',
              pesan: errorMessage ?? 'Detail pesanan tidak ditemukan.',
              aksi: 'Coba Lagi',
              onAksi: _load,
            )
          : RefreshIndicator(
              color: _Ui.orange,
              onRefresh: _load,
              child: _buildBody(),
            ),
    );
  }

  Widget _buildBody() {
    final g = group!;
    final stage = StatusPesanan.fromGroup(g);
    final items = _itemsOf(g);
    final kode = g['order_code']?.toString() ?? '-';
    final perluBukti =
        stage == StatusPesanan.menungguKonfirmasi &&
        StatusPesanan.perluBuktiTransfer(g);
    final buktiUrl = g['bukti_transfer_url']?.toString() ?? '';
    final total = (g['total_harga'] as num?) ?? 0;
    final jadwalSelesai = stage == StatusPesanan.disetujui
        ? StatusPesanan.jadwalSelesaiOtomatis(g)
        : null;
    final ditolakSanggar = StatusPesanan.ditolakSanggar(g);
    final metode = items
        .map((i) => CatatanPesanan.urai(i['catatan']?.toString()))
        .map((c) => c.metodePembayaran)
        .whereType<String>()
        .firstOrNull;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        // ── Status ──
        _Kartu(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ditolakSanggar ? 'Ditolak Sanggar' : stage.label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ditolakSanggar ? _Ui.danger : stage.color,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                ditolakSanggar
                    ? 'Pesanan tidak dapat diterima sanggar. Lihat alasannya di bawah.'
                    : stage.description,
                style: const TextStyle(
                  fontSize: 13,
                  color: _Ui.inkSoft,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              _StatusTracker(stage: stage),
              const Divider(height: 36, color: _Ui.line),
              _BarisInfo(
                label: 'No. Pesanan',
                nilai: kode,
                tebal: true,
                aksi: _AksiTeks(
                  label: 'Salin',
                  onTap: () => _salinKode(context, kode),
                ),
              ),
              _BarisInfo(
                label: 'Tanggal Pembelian',
                nilai: _formatTanggal(g['created_at'], 'd MMMM y, HH:mm'),
              ),
              if (jadwalSelesai != null)
                _BarisInfo(
                  label: 'Selesai Otomatis',
                  nilai: DateFormat(
                    'd MMMM y, HH:mm',
                    'id_ID',
                  ).format(jadwalSelesai),
                ),
              if (StatusPesanan.bisaDiselesaikanManual(g, DateTime.now())) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: _PrimaryButton(
                    label: 'Selesai',
                    loading: menyelesaikan,
                    onPressed: _selesaikanManual,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (perluBukti) ...[const SizedBox(height: 12), _buktiBanner(g)],
        if (StatusPesanan.ditolakSanggar(g)) ...[
          const SizedBox(height: 12),
          _banerDitolakSanggar(g),
        ],

        // ── Detail per penyedia ──
        for (final item in items) ...[
          const SizedBox(height: 14),
          _buildItemCard(g, item, stage),
        ],

        // ── Pembayaran ──
        const SizedBox(height: 14),
        _Kartu(
          judul: 'Rincian Pembayaran',
          child: Column(
            children: [
              _BarisHarga(label: 'Metode Pembayaran', nilai: metode ?? '—'),
              _BarisHarga(
                label: 'Total Harga (${items.length} item)',
                nilai: _rupiah(total),
              ),
              const Divider(height: 26, color: _Ui.line),
              _BarisHarga(
                label: 'Total Pembayaran',
                nilai: _rupiah(total),
                utama: true,
              ),
            ],
          ),
        ),

        // ── Bukti transfer ──
        if (perluBukti) ...[
          const SizedBox(height: 14),
          _Kartu(
            judul: StatusPesanan.buktiDitolak(g)
                ? 'Unggah Ulang Bukti Transfer'
                : 'Unggah Bukti Transfer',
            child: _buildUploadBukti(),
          ),
        ] else if (buktiUrl.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Kartu(
            judul: 'Bukti Transfer',
            aksi: _AksiTeks(
              label: 'Perbesar',
              onTap: () => _lihatFoto(context, NetworkImage(buktiUrl)),
            ),
            child: GestureDetector(
              onTap: () => _lihatFoto(context, NetworkImage(buktiUrl)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  buktiUrl,
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    height: 200,
                    color: _Ui.canvas,
                    alignment: Alignment.center,
                    child: const Text(
                      'Bukti transfer tidak dapat ditampilkan',
                      style: TextStyle(color: _Ui.muted),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildItemCard(
    Map<String, dynamic> g,
    Map<String, dynamic> item,
    StatusPesanan stage,
  ) {
    final itemId = item['id']?.toString();
    final ulasan = itemId == null ? null : ulasanByItem[itemId];
    final waktu = item['waktu_acara']?.toString().trim() ?? '';
    final lokasi = item['lokasi_acara']?.toString().trim() ?? '';
    final catatan = CatatanPesanan.urai(item['catatan']?.toString());
    final tarian = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
        .map((t) => t['nama_tarian']?.toString() ?? '')
        .where((nama) => nama.isNotEmpty)
        .toList();
    final jam = catatan.jamTarian.isNotEmpty
        ? catatan.jamTarian.join('\n')
        : (waktu.length >= 5 ? '${waktu.substring(0, 5)} WIB' : '—');

    return _Kartu(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Penyedia + chat
          Row(
            children: [
              Expanded(
                child: Text(
                  _namaProvider(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (_bisaDihubungi(item)) ...[
                const SizedBox(width: 12),
                _TombolPil(
                  label: 'Chat',
                  onTap: () => _hubungiPenyedia(context, g, item),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          // Produk
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _Ui.canvas,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item['sanggar'] != null
                            ? 'Paket ${item['jumlah_tarian'] ?? tarian.length} Tarian'
                            : 'Layanan Pertunjukan',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _Ui.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _rupiah((item['harga'] as num?) ?? 0),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _Ui.ink,
                      ),
                    ),
                  ],
                ),
                if (tarian.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final nama in tarian)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: _Ui.line),
                          ),
                          child: Text(
                            nama,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _Ui.inkSoft,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          if (_keputusanItem(item) case final keputusan?) ...[
            const SizedBox(height: 12),
            keputusan,
          ],

          // Info acara
          const SizedBox(height: 18),
          const Text(
            'INFO ACARA',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: _Ui.muted,
            ),
          ),
          const SizedBox(height: 8),
          if (catatan.tujuanAcara case final tujuan?)
            _BarisInfo(label: 'Tujuan', nilai: tujuan),
          _BarisInfo(
            label: 'Tanggal',
            nilai: _formatTanggal(item['tanggal_acara'], 'EEEE, d MMMM y'),
          ),
          _BarisInfo(label: 'Jam Tampil', nilai: jam),
          _BarisInfo(
            label: 'Lokasi',
            nilai: lokasi.isNotEmpty ? lokasi : '—',
            aksi: lokasi.isEmpty
                ? null
                : _AksiTeks(
                    label: 'Peta',
                    onTap: () => MapsLauncherHelper.openMapByQuery(
                      context: context,
                      query: lokasi,
                      label: 'Lokasi acara',
                    ),
                  ),
          ),
          _BarisInfo(
            label: 'Catatan',
            nilai: catatan.catatan ?? '—',
            redup: catatan.catatan == null,
          ),

          if (stage == StatusPesanan.selesai && itemId != null) ...[
            const SizedBox(height: 14),
            if (ulasan != null)
              _UlasanRingkas(
                ulasan: ulasan,
                onTap: () => _lihatUlasan(context, item, ulasan),
              )
            else
              _AjakanUlasan(
                nama: _namaProvider(item),
                onTap: () => _beriUlasan(item),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildUploadBukti() {
    return Column(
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
                ? const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Pilih foto bukti transfer',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _Ui.orangeDeep,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Ketuk untuk memilih dari galeri',
                        style: TextStyle(fontSize: 12, color: _Ui.muted),
                      ),
                    ],
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Image.memory(
                      buktiBytes!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  ),
          ),
        ),
        if (buktiBytes != null) ...[
          const SizedBox(height: 8),
          const Text(
            'Ketuk gambar untuk mengganti foto',
            style: TextStyle(fontSize: 12, color: _Ui.muted),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(
            label: 'Kirim Bukti Transfer',
            loading: isUploading,
            onPressed: buktiBytes == null ? null : _uploadBukti,
          ),
        ),
      ],
    );
  }
}

// ============================================================
// FORM ULASAN (Tokopedia-style)
// ============================================================

class _UlasanSheet extends StatefulWidget {
  const _UlasanSheet({required this.group, required this.item});

  final Map<String, dynamic> group;
  final Map<String, dynamic> item;

  @override
  State<_UlasanSheet> createState() => _UlasanSheetState();
}

class _UlasanSheetState extends State<_UlasanSheet> {
  static const _sorotanPositif = [
    'Penampilan memukau',
    'Tepat waktu',
    'Kostum menawan',
    'Pelayanan ramah',
    'Sesuai deskripsi',
  ];
  static const _sorotanNegatif = [
    'Kurang tepat waktu',
    'Komunikasi lambat',
    'Tidak sesuai deskripsi',
    'Kostum kurang rapi',
  ];

  final _service = KeranjangService();
  final _controller = TextEditingController();
  final Set<String> _sorotan = {};
  int _rating = 0;
  Uint8List? _foto;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setRating(int value) {
    setState(() {
      if ((_rating >= 4) != (value >= 4)) _sorotan.clear();
      _rating = value;
      _error = null;
    });
  }

  Future<void> _pilihFoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 78,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      setState(() => _foto = bytes);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal memilih foto: $e');
    }
  }

  Future<void> _kirim() async {
    final teks = [
      if (_sorotan.isNotEmpty) _sorotan.join(' · '),
      _controller.text.trim(),
    ].where((t) => t.isNotEmpty).join('\n');

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final saved = await _service.kirimUlasanPesanan(
        group: widget.group,
        item: widget.item,
        rating: _rating,
        ulasan: teks,
        fotoBytes: _foto,
      );
      if (!mounted) return;
      Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal mengirim ulasan: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final pilihanSorotan = _rating >= 4 ? _sorotanPositif : _sorotanNegatif;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetHeader(title: 'Beri Ulasan', enabled: !_saving),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ProviderHeading(item: widget.item),
                      const SizedBox(height: 28),

                      // ── Rating bintang ──
                      const Center(
                        child: Text(
                          'Bagaimana kepuasanmu?',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: _Ui.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(5, (index) {
                          final star = index + 1;
                          final active = star <= _rating;
                          return IconButton(
                            tooltip: _labelRating[star],
                            onPressed: _saving ? null : () => _setRating(star),
                            iconSize: 42,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            icon: AnimatedScale(
                              scale: active ? 1 : 0.88,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutBack,
                              child: Icon(
                                Icons.star_rounded,
                                color: active ? _Ui.orange : _Ui.line,
                              ),
                            ),
                          );
                        }),
                      ),
                      Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            _rating == 0
                                ? 'Ketuk bintang untuk menilai'
                                : _labelRating[_rating],
                            key: ValueKey(_rating),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _rating == 0
                                  ? FontWeight.w400
                                  : FontWeight.w700,
                              color: _rating == 0 ? _Ui.muted : _Ui.orangeDeep,
                            ),
                          ),
                        ),
                      ),

                      // ── Sorotan cepat ──
                      if (_rating > 0) ...[
                        const SizedBox(height: 26),
                        _FieldLabel(
                          _rating >= 4
                              ? 'Apa yang bikin kamu puas?'
                              : 'Apa yang perlu ditingkatkan?',
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final label in pilihanSorotan)
                              _buildSorotanChip(label),
                          ],
                        ),
                      ],

                      // ── Foto ──
                      const SizedBox(height: 26),
                      const _FieldLabel('Foto (opsional)'),
                      Row(
                        children: [
                          _buildFotoTile(),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Text(
                              'Foto acaramu membantu pelanggan lain '
                              'melihat pengalaman nyata.',
                              style: TextStyle(
                                fontSize: 12,
                                color: _Ui.inkSoft,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),

                      // ── Teks ulasan ──
                      const SizedBox(height: 26),
                      const _FieldLabel('Tulis ulasan'),
                      TextField(
                        controller: _controller,
                        enabled: !_saving,
                        minLines: 4,
                        maxLines: 6,
                        maxLength: 500,
                        textCapitalization: TextCapitalization.sentences,
                        cursorColor: _Ui.orange,
                        style: const TextStyle(fontSize: 14, height: 1.45),
                        decoration: InputDecoration(
                          hintText:
                              'Ceritakan pengalamanmu: penampilan, ketepatan '
                              'waktu, pelayanan...',
                          hintStyle: const TextStyle(
                            fontSize: 13,
                            color: _Ui.muted,
                          ),
                          filled: true,
                          fillColor: _Ui.canvas,
                          contentPadding: const EdgeInsets.all(14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: _Ui.line),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: _Ui.line),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: _Ui.orange,
                              width: 1.3,
                            ),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _Ui.dangerSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _Ui.danger,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _Ui.line)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: _PrimaryButton(
                    label: _rating == 0 ? 'Pilih Rating Dulu' : 'Kirim Ulasan',
                    loading: _saving,
                    onPressed: _rating == 0 ? null : _kirim,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSorotanChip(String label) {
    final selected = _sorotan.contains(label);

    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: _saving
          ? null
          : (value) => setState(() {
              value ? _sorotan.add(label) : _sorotan.remove(label);
            }),
      backgroundColor: Colors.white,
      selectedColor: _Ui.orangeSoft,
      side: BorderSide(color: selected ? _Ui.orange : _Ui.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(40)),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: selected ? _Ui.orangeDeep : _Ui.inkSoft,
      ),
    );
  }

  Widget _buildFotoTile() {
    if (_foto == null) {
      return InkWell(
        onTap: _saving ? null : _pilihFoto,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: _Ui.orangeSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _Ui.orange.withValues(alpha: 0.4)),
          ),
          alignment: Alignment.center,
          child: const Text(
            '+ Foto',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _Ui.orangeDeep,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _lihatFoto(context, MemoryImage(_foto!)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(_foto!, fit: BoxFit.cover),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _saving ? null : () => setState(() => _foto = null),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

/// Status pesanan: pil berona dengan titik dan label tebal.
class _StatusPil extends StatelessWidget {
  const _StatusPil({
    required this.label,
    required this.warna,
    required this.latar,
  });

  final String label;
  final Color warna;
  final Color latar;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Titik(warna: warna),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: warna,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keputusan satu pemesanan di kartu, saat satu pesanan berisi
/// beberapa pemesanan yang diputuskan terpisah.
class _KeputusanSingkat extends StatelessWidget {
  const _KeputusanSingkat({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final status = item['status']?.toString().toLowerCase() ?? '';
    final pihak = item['sanggar'] != null ? 'sanggar' : 'penyedia';
    final alasan = item['catatan_sanggar']?.toString().trim() ?? '';

    // 'ditolak' tanpa diputuskan_at = bukti transfer ditolak admin
    // (sudah dijelaskan di tingkat pesanan), bukan penolakan sanggar.
    final (String teks, Color warna) = StatusPesanan.itemDitolakSanggar(item)
        ? (
            alasan.isEmpty ? 'Ditolak $pihak' : 'Ditolak $pihak: $alasan',
            _Ui.danger,
          )
        : const {'diterima', 'dikonfirmasi', 'confirmed'}.contains(status)
        ? ('Disetujui $pihak', StatusPesanan.disetujui.color)
        : ('Menunggu konfirmasi $pihak', _Ui.muted);

    return Text(
      teks,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        height: 1.4,
        color: warna,
      ),
    );
  }
}

class _Titik extends StatelessWidget {
  const _Titik({required this.warna});

  final Color warna;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
    );
  }
}

/// Pemberitahuan singkat di kartu: teks berwarna dengan titik penanda.
class _Catatan extends StatelessWidget {
  const _Catatan(this.teks, {required this.warna});

  final String teks;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _Titik(warna: warna),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            teks,
            style: TextStyle(fontSize: 12.5, height: 1.45, color: warna),
          ),
        ),
      ],
    );
  }
}

/// Tanggal acara sebagai teks bertumpuk: hari, tanggal, bulan.
class _KolomTanggal extends StatelessWidget {
  const _KolomTanggal({required this.hari});

  final DateTime? hari;

  @override
  Widget build(BuildContext context) {
    final h = hari;
    const kecil = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
      color: _Ui.muted,
    );

    return SizedBox(
      width: 44,
      child: h == null
          ? const Text('—', style: TextStyle(fontSize: 20, color: _Ui.muted))
          : Column(
              children: [
                Text(
                  DateFormat('EEE', 'id_ID').format(h).toUpperCase(),
                  style: kecil,
                ),
                Text(
                  '${h.day}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    color: _Ui.ink,
                  ),
                ),
                Text(
                  DateFormat('MMM', 'id_ID').format(h).toUpperCase(),
                  style: kecil,
                ),
              ],
            ),
    );
  }
}

/// Saringan tahap sebagai tab teks bergaris bawah.
class _TabStatus extends StatelessWidget {
  const _TabStatus({
    required this.terpilih,
    required this.jumlah,
    required this.onPilih,
  });

  final StatusPesanan? terpilih;
  final int Function(StatusPesanan?) jumlah;
  final ValueChanged<StatusPesanan?> onPilih;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _Ui.line)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final s in <StatusPesanan?>[null, ...StatusPesanan.values])
            InkWell(
              onTap: () => onPilih(s),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: s == terpilih ? _Ui.orange : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s?.shortLabel ?? 'Semua',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: s == terpilih
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: s == terpilih ? _Ui.ink : _Ui.inkSoft,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(width: 7),
                    // Angka penghitung: jingga pada tab yang terpilih.
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      constraints: const BoxConstraints(minWidth: 22),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: s == terpilih ? _Ui.orange : _Ui.line,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        jumlah(s) > 99 ? '99+' : '${jumlah(s)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          height: 1,
                          color: s == terpilih ? Colors.white : _Ui.inkSoft,
                        ),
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
}

/// Isyarat "Detail ›" di kaki kartu.
class _TautanDetail extends StatelessWidget {
  const _TautanDetail({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(4, 6, 0, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Detail',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _Ui.orange,
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: _Ui.orange),
          ],
        ),
      ),
    );
  }
}

/// Catatan keputusan sanggar pada satu item (null bila belum diputuskan
/// sanggar). Berguna saat satu pesanan berisi beberapa sanggar.
Widget? _keputusanItem(Map<String, dynamic> item) {
  final waktu = DateTime.tryParse(
    item['diputuskan_at']?.toString() ?? '',
  )?.toLocal();
  if (waktu == null) return null;

  final ditolak = StatusPesanan.itemDitolakSanggar(item);
  final alasan = item['catatan_sanggar']?.toString().trim() ?? '';
  final jam = DateFormat('d MMM y, HH:mm', 'id_ID').format(waktu);

  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: ditolak ? _Ui.dangerSoft : _Ui.orangeSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      ditolak
          ? 'Ditolak sanggar · $jam${alasan.isEmpty ? '' : '\nAlasan: $alasan'}'
          : 'Disetujui sanggar · $jam',
      style: TextStyle(
        fontSize: 12.5,
        height: 1.45,
        fontWeight: FontWeight.w600,
        color: ditolak ? _Ui.danger : _Ui.orangeDeep,
      ),
    ),
  );
}

/// Pemberitahuan pesanan yang ditolak sanggar, beserta alasannya.
Widget _banerDitolakSanggar(Map<String, dynamic> group) {
  final alasan = StatusPesanan.alasanDitolakSanggar(group);
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: _Ui.dangerSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      alasan == null
          ? 'Sanggar tidak dapat menerima pesanan ini.'
          : 'Sanggar tidak dapat menerima pesanan ini: $alasan',
      style: const TextStyle(fontSize: 12.5, height: 1.45, color: _Ui.danger),
    ),
  );
}

/// Kapan pesanan Disetujui otomatis selesai (jadwal acara + durasi).
class _JadwalSelesai extends StatelessWidget {
  const _JadwalSelesai({required this.group});

  final Map<String, dynamic> group;

  @override
  Widget build(BuildContext context) {
    final jadwal = StatusPesanan.jadwalSelesaiOtomatis(group);
    if (jadwal == null) return const SizedBox.shrink();

    return Text.rich(
      TextSpan(
        text: 'Selesai otomatis  ',
        style: const TextStyle(color: _Ui.muted),
        children: [
          TextSpan(
            text: DateFormat('EEE, d MMM y · HH:mm', 'id_ID').format(jadwal),
            style: const TextStyle(
              color: _Ui.inkSoft,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      style: const TextStyle(fontSize: 12.5),
    );
  }
}

/// Indikator tahap lengkap di halaman detail: titik + label.
class _StatusTracker extends StatelessWidget {
  const _StatusTracker({required this.stage});

  final StatusPesanan stage;

  @override
  Widget build(BuildContext context) {
    const steps = StatusPesanan.values;
    final current = stage.index;

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                width: i == current ? 14 : 10,
                height: i == current ? 14 : 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= current ? _Ui.orange : Colors.white,
                  border: Border.all(
                    color: i <= current ? _Ui.orange : _Ui.line,
                    width: 1.5,
                  ),
                  boxShadow: i == current
                      ? [
                          BoxShadow(
                            color: _Ui.orange.withValues(alpha: 0.25),
                            blurRadius: 0,
                            spreadRadius: 4,
                          ),
                        ]
                      : null,
                ),
              ),
              if (i < steps.length - 1)
                Expanded(
                  child: Container(
                    height: 2,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: _Ui.line,
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: i < current ? 1 : 0),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => FractionallySizedBox(
                        widthFactor: value,
                        child: Container(color: _Ui.orange),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < steps.length; i++)
              Expanded(
                child: Text(
                  steps[i].shortLabel,
                  textAlign: i == 0
                      ? TextAlign.start
                      : i == steps.length - 1
                      ? TextAlign.end
                      : TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: i == current
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: i <= current ? _Ui.ink : _Ui.muted,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: compact ? 36 : 48,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: _Ui.orange,
          foregroundColor: Colors.white,
          disabledBackgroundColor: loading
              ? _Ui.orange
              : _Ui.orange.withValues(alpha: 0.35),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 10 : 12),
          ),
          textStyle: TextStyle(
            fontSize: compact ? 12.5 : 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class _OutlineButton extends StatelessWidget {
  const _OutlineButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: _Ui.ink,
          side: const BorderSide(color: _Ui.line, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// Ajakan ulasan: satu baris teks + tautan, tanpa kotak berwarna.
class _AjakanUlasan extends StatelessWidget {
  const _AjakanUlasan({required this.nama, required this.onTap});

  final String nama;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Bagaimana pengalamanmu dengan $nama?',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: _Ui.inkSoft,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(width: 10),
        _AksiTeks(label: 'Beri ulasan', onTap: onTap),
      ],
    );
  }
}

/// Ulasan yang sudah dikirim: bintang + cuplikan + "Lihat".
class _UlasanRingkas extends StatelessWidget {
  const _UlasanRingkas({required this.ulasan, required this.onTap});

  final Map<String, dynamic> ulasan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rating = ((ulasan['rating'] as num?)?.toInt() ?? 0).clamp(0, 5);
    final teks = ulasan['ulasan']?.toString().trim() ?? '';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            _Bintang(rating: rating, size: 14),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                teks.isNotEmpty ? teks : 'Ulasan terkirim',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Lihat',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _Ui.orange,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bintang extends StatelessWidget {
  const _Bintang({required this.rating, this.size = 16});

  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (index) => Icon(
          Icons.star_rounded,
          size: size,
          color: index < rating ? _Ui.orange : _Ui.line,
        ),
      ),
    );
  }
}

class _ProviderHeading extends StatelessWidget {
  const _ProviderHeading({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _namaProvider(item),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _Ui.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _ringkasItem(item),
          style: const TextStyle(
            fontSize: 13,
            color: _Ui.inkSoft,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.title, this.enabled = true});

  final String title;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: _Ui.line,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: _Ui.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tutup',
                onPressed: enabled ? () => Navigator.pop(context) : null,
                icon: const Icon(Icons.close_rounded),
                color: _Ui.inkSoft,
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _Ui.line),
      ],
    );
  }
}

class _PesanKosong extends StatelessWidget {
  const _PesanKosong({
    required this.judul,
    required this.pesan,
    required this.aksi,
    required this.onAksi,
  });

  final String judul;
  final String pesan;
  final String aksi;
  final VoidCallback onAksi;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 56, 40, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              judul,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _Ui.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              pesan,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: _Ui.inkSoft,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 22),
            _OutlineButton(label: aksi, onPressed: onAksi),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: _Ui.ink,
        ),
      ),
    );
  }
}

/// Kartu bagian halaman detail: judul di kiri, aksi opsional di kanan.
class _Kartu extends StatelessWidget {
  const _Kartu({required this.child, this.judul, this.aksi});

  final Widget child;
  final String? judul;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _Ui.line),
        boxShadow: _Ui.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (judul != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    judul!,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                ?aksi,
              ],
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

/// Baris kunci–nilai: label tetap di kiri, nilai rata kiri di
/// sampingnya, aksi (Salin, Peta, …) di ujung kanan.
class _BarisInfo extends StatelessWidget {
  const _BarisInfo({
    required this.label,
    required this.nilai,
    this.aksi,
    this.tebal = false,
    this.redup = false,
  });

  final String label;
  final String nilai;
  final Widget? aksi;
  final bool tebal;
  final bool redup;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 124,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: _Ui.inkSoft,
                height: 1.45,
              ),
            ),
          ),
          Expanded(
            child: Text(
              nilai,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: tebal ? FontWeight.w800 : FontWeight.w600,
                color: redup ? _Ui.muted : _Ui.ink,
                height: 1.45,
                letterSpacing: tebal ? 0.2 : 0,
              ),
            ),
          ),
          if (aksi != null) ...[const SizedBox(width: 10), aksi!],
        ],
      ),
    );
  }
}

/// Baris nominal: label di kiri, angka rata kanan.
class _BarisHarga extends StatelessWidget {
  const _BarisHarga({
    required this.label,
    required this.nilai,
    this.utama = false,
  });

  final String label;
  final String nilai;
  final bool utama;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: utama ? 14.5 : 13,
                fontWeight: utama ? FontWeight.w700 : FontWeight.w400,
                color: utama ? _Ui.ink : _Ui.inkSoft,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            nilai,
            style: TextStyle(
              fontSize: utama ? 18 : 13.5,
              fontWeight: utama ? FontWeight.w800 : FontWeight.w600,
              color: utama ? _Ui.orangeDeep : _Ui.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Aksi teks ringkas berwarna aksen (Salin, Peta, Perbesar).
class _AksiTeks extends StatelessWidget {
  const _AksiTeks({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _Ui.orange,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}

/// Tombol pil bergaris aksen (mis. "Chat" di samping nama penyedia).
class _TombolPil extends StatelessWidget {
  const _TombolPil({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: _Ui.orangeDeep,
        side: const BorderSide(color: _Ui.orange, width: 1.2),
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }
}
