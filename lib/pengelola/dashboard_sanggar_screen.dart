import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/admin_upload_gambar_sanggar_screen.dart';
import '../admin/edit_sanggar_screen.dart';
import '../admin/kelola_karya_screen.dart';
import '../admin/kelola_paket_sanggar_screen.dart';
import '../admin/kelola_prestasi_screen.dart';
import '../auth/login_screen.dart';
import '../chat/chat_inbox_screen.dart';
import '../models/status_pesanan.dart';
import '../screens/detail_sanggar_screen.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/pesanan_sanggar_service.dart';
import '../services/whatsapp_helper.dart';

// ============================================================
// DASHBOARD PENGELOLA SANGGAR
// ============================================================
//
// Untuk akun mitra sanggar (user_roles.role = 'sanggar'), mis.
// ayodyapala@admin.com -> Ayodya Pala. Sanggar yang dikelola
// selalu diambil dari server (RPC sanggar_kelolaan_saya), bukan
// dari input aplikasi, dan kebijakan RLS membatasi semua
// perubahan ke sanggar itu. Akun pelanggan biasa yang membuka
// layar ini hanya melihat pesan "Akses ditolak".
//
// Pesanan tersinkron real-time (PesananSanggarService): pesanan
// baru dan bukti transfer langsung muncul tanpa memuat ulang.
// ============================================================

class _Ui {
  static const orange = Color(0xFFE87519);
  static const orangeDeep = Color(0xFFB94B0A);
  static const orangeTint = Color(0xFFFFF3E8);
  static const ink = Color(0xFF1F1A16);
  static const inkSoft = Color(0xFF6B625B);
  static const muted = Color(0xFFA39A92);
  static const canvas = Color(0xFFFAF8F6);
  static const line = Color(0xFFEFE9E3);
  static const danger = Color(0xFFB3261E);
  static const dangerTint = Color(0xFFFCEEEE);

  static const shadow = [
    BoxShadow(color: Color(0x0A1F1A16), blurRadius: 20, offset: Offset(0, 6)),
  ];
}

String _rupiah(num value) {
  return NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  ).format(value);
}

/// Warna (teks, latar) tiap keputusan: tiga gradasi jingga, merah
/// tua hanya untuk pesanan yang ditolak.
(Color, Color) _warnaKeputusan(KeputusanSanggar k) => switch (k) {
  KeputusanSanggar.menunggu => (
    StatusPesanan.menungguKonfirmasi.color,
    StatusPesanan.menungguKonfirmasi.tint,
  ),
  KeputusanSanggar.disetujui => (
    StatusPesanan.disetujui.color,
    StatusPesanan.disetujui.tint,
  ),
  KeputusanSanggar.selesai => (
    StatusPesanan.selesai.color,
    StatusPesanan.selesai.tint,
  ),
  KeputusanSanggar.ditolak => (_Ui.danger, _Ui.dangerTint),
};

String _waktuLengkap(DateTime waktu) =>
    DateFormat('EEE, d MMM y · HH:mm', 'id_ID').format(waktu);

String _ringkas(Map<String, dynamic> item) {
  final tarian = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
      .map((t) => t['nama_tarian']?.toString() ?? '')
      .where((nama) => nama.isNotEmpty)
      .toList();
  final paket = 'Paket ${item['jumlah_tarian'] ?? tarian.length} Tarian';
  return tarian.isEmpty ? paket : '$paket · ${tarian.join(', ')}';
}

bool _mendatang(Map<String, dynamic> item) =>
    item.hariAcara != null &&
    !item.sudahLewat &&
    (item.keputusan == KeputusanSanggar.menunggu ||
        item.keputusan == KeputusanSanggar.disetujui);

Future<void> _keluar(BuildContext context) async {
  final ya = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Keluar dari dashboard?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          style: TextButton.styleFrom(foregroundColor: _Ui.inkSoft),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Keluar'),
        ),
      ],
    ),
  );
  if (ya != true || !context.mounted) return;

  await AuthService().logout();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (route) => false,
  );
}

/// Bandingkan dua muatan pesanan untuk notifikasi real-time.
({List<Map<String, dynamic>> baru, List<Map<String, dynamic>> bukti})
_perubahan(List<Map<String, dynamic>> lama, List<Map<String, dynamic>> kini) {
  final statusLama = {for (final i in lama) i.idItem: i.statusMentah};
  const belumBayar = {'menunggu_pembayaran', 'ditolak'};

  return (
    baru: [
      for (final i in kini)
        if (!statusLama.containsKey(i.idItem)) i,
    ],
    bukti: [
      for (final i in kini)
        if (belumBayar.contains(statusLama[i.idItem]) &&
            i.statusMentah == 'menunggu_konfirmasi')
          i,
    ],
  );
}

// ============================================================
// DASHBOARD
// ============================================================

class DashboardSanggarScreen extends StatefulWidget {
  const DashboardSanggarScreen({super.key});

  @override
  State<DashboardSanggarScreen> createState() => _DashboardSanggarScreenState();
}

class _DashboardSanggarScreenState extends State<DashboardSanggarScreen> {
  final _auth = AuthService();

  bool loading = true;
  bool aksesDitolak = false;
  String? alasanDitolak;
  String? errorPesanan;
  String? errorMessage;
  Map<String, dynamic>? sanggar;
  List<Map<String, dynamic>> pesanan = [];

  /// Item yang masuk selama dashboard terbuka (ditandai "BARU").
  final Set<String> _idBaru = {};

  RealtimeChannel? _pesananChannel;
  Timer? _debouncePesanan;
  bool _tersambung = false;

  /// Pesan pelanggan yang belum dibaca; diperbarui real-time.
  int chatBelumDibaca = 0;
  RealtimeChannel? _chatChannel;

  String get _sanggarId => sanggar!['id'].toString();
  String get _nama => sanggar?['nama_sanggar']?.toString() ?? 'Sanggar';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debouncePesanan?.cancel();
    PesananSanggarService.berhenti(_pesananChannel);
    ChatService.berhenti(_chatChannel);
    super.dispose();
  }

  static void _log(String pesan) => debugPrint('[DashboardSanggar] $pesan');

  static String _detail(Object e) => e is PostgrestException
      ? '${e.message} (code ${e.code}${e.hint != null ? ', ${e.hint}' : ''})'
      : e.toString();

  Future<void> _load() async {
    setState(() {
      loading = sanggar == null;
      errorMessage = null;
    });

    try {
      final cek = await _auth.cekPengelolaSanggar();
      final kelolaan = cek.sanggar;
      if (kelolaan == null) {
        _log('Akses ditolak: ${cek.alasan}');
        if (!mounted) return;
        setState(() {
          aksesDitolak = true;
          alasanDitolak = cek.alasan;
          loading = false;
        });
        return;
      }

      final id = kelolaan['id'].toString();
      _log('Memuat profil sanggar $id');
      final row = await Supabase.instance.client
          .from('sanggar')
          .select()
          .eq('id', id)
          .single();

      if (!mounted) return;
      setState(() {
        sanggar = Map<String, dynamic>.from(row);
        aksesDitolak = false;
        loading = false;
      });

      await _muatPesanan(beriTahu: false);
      _dengarPesanan(id);

      await _hitungChat(id);
      _chatChannel ??= ChatService.dengarPercakapan(
        pemakai: 'dashboard',
        kolom: 'sanggar_id',
        nilai: id,
        onBerubah: () => _hitungChat(id),
      );
    } catch (e) {
      _log('Dashboard gagal dimuat: ${_detail(e)}');
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = 'Dashboard gagal dimuat: ${_detail(e)}';
      });
    }
  }

  /// Pesanan dimuat terpisah: bila gagal (mis. kebijakan RLS pesanan
  /// belum dipasang), menu kelola tetap bisa dipakai.
  Future<void> _muatPesanan({bool beriTahu = true}) async {
    if (sanggar == null) return;
    try {
      final kini = await PesananSanggarService.muat(_sanggarId);
      _log('Pesanan dimuat: ${kini.length} item');
      if (!mounted) return;

      final ubah = _perubahan(pesanan, kini);
      setState(() {
        if (beriTahu) _idBaru.addAll(ubah.baru.map((i) => i.idItem));
        pesanan = kini;
        errorPesanan = null;
      });
      if (beriTahu) _beriTahu(ubah.baru, ubah.bukti);
    } catch (e) {
      _log('Pesanan gagal dimuat: ${_detail(e)}');
      if (mounted) {
        setState(() => errorPesanan = 'Pesanan gagal dimuat: ${_detail(e)}');
      }
    }
  }

  void _dengarPesanan(String id) {
    if (_pesananChannel != null) return;
    _pesananChannel = PesananSanggarService.dengar(
      pemakai: 'dashboard',
      sanggarId: id,
      onStatus: (tersambung) {
        if (mounted && tersambung != _tersambung) {
          setState(() => _tersambung = tersambung);
        }
      },
      onBerubah: () {
        _debouncePesanan?.cancel();
        _debouncePesanan = Timer(
          const Duration(milliseconds: 500),
          _muatPesanan,
        );
      },
    );
  }

  void _beriTahu(
    List<Map<String, dynamic>> baru,
    List<Map<String, dynamic>> bukti,
  ) {
    if (!mounted || (baru.isEmpty && bukti.isEmpty)) return;

    final String teks;
    if (baru.length == 1) {
      final i = baru.first;
      teks =
          'Pesanan baru dari ${i['nama_pemesan'] ?? 'pelanggan'} · '
          '${DateFormat('EEE, d MMM', 'id_ID').format(i.hariAcara ?? DateTime.now())}';
    } else if (baru.length > 1) {
      teks = '${baru.length} pesanan baru masuk';
    } else {
      teks =
          '${bukti.first['nama_pemesan'] ?? 'Pemesan'} mengunggah bukti transfer';
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(teks),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(label: 'Lihat', onPressed: _bukaPesanan),
        ),
      );
  }

  Future<void> _hitungChat(String sanggarId) async {
    try {
      final jumlah = await ChatService.belumDibacaSanggar(sanggarId);
      if (mounted) setState(() => chatBelumDibaca = jumlah);
    } catch (e) {
      _log('Hitung chat belum dibaca gagal: ${_detail(e)}');
    }
  }

  Future<void> _buka(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  void _bukaPesanan([SaringanPesanan saringan = SaringanPesanan.semua]) {
    _buka(
      PesananSanggarMasukScreen(
        sanggarId: _sanggarId,
        namaSanggar: _nama,
        saringanAwal: saringan,
        idBaru: _idBaru,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        automaticallyImplyLeading: false,
        actions: [
          if (!loading && !aksesDitolak && errorMessage == null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(child: _IndikatorSinkron(aktif: _tersambung)),
            ),
          TextButton(
            onPressed: () => _keluar(context),
            child: const Text('Keluar'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: _Ui.orange))
          : aksesDitolak
          ? _Kosong(
              judul: 'Akses ditolak',
              pesan:
                  'Dashboard ini khusus pengelola sanggar mitra. Akun ini '
                  'tidak terdaftar sebagai pengelola sanggar.'
                  '${kDebugMode && alasanDitolak != null ? '\n\n$alasanDitolak' : ''}',
              aksi: 'Keluar',
              onAksi: () => _keluar(context),
            )
          : errorMessage != null
          ? _Kosong(
              judul: 'Terjadi kendala',
              pesan: errorMessage!,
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
    final alamat = sanggar?['alamat_sanggar']?.toString().trim() ?? '';

    final jadwal = pesanan.where(_mendatang).toList()..sort(urutanJadwal);
    final terbaru = List.of(pesanan)
      ..sort(
        (a, b) => (b.dipesanPada ?? DateTime(2000)).compareTo(
          a.dipesanPada ?? DateTime(2000),
        ),
      );

    int jumlah(KeputusanSanggar k) =>
        pesanan.where((item) => item.keputusan == k).length;
    final perluDiputuskan = jumlah(KeputusanSanggar.menunggu);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
      children: [
        // ── Kepala ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DASHBOARD PENGELOLA',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                  color: _Ui.orangeDeep,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _nama,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: _Ui.ink,
                  letterSpacing: -0.6,
                  height: 1.15,
                ),
              ),
              if (alamat.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  alamat,
                  style: const TextStyle(
                    fontSize: 13,
                    color: _Ui.inkSoft,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),

        // ── Perlu keputusan ──
        if (perluDiputuskan > 0) ...[
          _AjakanTinjau(
            jumlah: perluDiputuskan,
            onTap: () => _bukaPesanan(SaringanPesanan.menunggu),
          ),
          const SizedBox(height: 12),
        ],

        // ── Ringkasan ──
        Row(
          children: [
            for (final k in const [
              KeputusanSanggar.menunggu,
              KeputusanSanggar.disetujui,
              KeputusanSanggar.selesai,
            ]) ...[
              if (k != KeputusanSanggar.menunggu) const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  jumlah: jumlah(k),
                  label: k.labelPendek,
                  warna: _warnaKeputusan(k).$1,
                  onTap: () => _bukaPesanan(SaringanPesanan.dariKeputusan(k)),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _ChatTile(
          belumDibaca: chatBelumDibaca,
          onTap: () => _buka(ChatInboxScreen(sanggarId: _sanggarId)),
        ),

        // ── Jadwal tampil ──
        _JudulBagian(
          'Jadwal Tampil Berikutnya',
          aksi: jadwal.isEmpty ? null : 'Lihat Jadwal',
          onAksi: () => _bukaPesanan(SaringanPesanan.mendatang),
        ),
        _Kartu(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: jadwal.isEmpty
              ? _TeksKosong(
                  errorPesanan ?? 'Belum ada jadwal tampil mendatang.',
                )
              : Column(
                  children: [
                    for (var i = 0; i < jadwal.length && i < 3; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _Ui.line),
                      _BarisJadwal(
                        item: jadwal[i],
                        baru: _idBaru.contains(jadwal[i].idItem),
                        onTap: () => _bukaPesanan(SaringanPesanan.mendatang),
                      ),
                    ],
                  ],
                ),
        ),

        // ── Pesanan terbaru ──
        _JudulBagian(
          'Pesanan Terbaru',
          aksi: pesanan.isEmpty ? null : 'Lihat Semua',
          onAksi: _bukaPesanan,
        ),
        _Kartu(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: terbaru.isEmpty
              ? _TeksKosong(errorPesanan ?? 'Belum ada pesanan masuk.')
              : Column(
                  children: [
                    for (var i = 0; i < terbaru.length && i < 3; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _Ui.line),
                      _BarisJadwal(
                        item: terbaru[i],
                        baru: _idBaru.contains(terbaru[i].idItem),
                        onTap: _bukaPesanan,
                      ),
                    ],
                  ],
                ),
        ),

        // ── Kelola ──
        const _JudulBagian('Kelola Sanggar'),
        _Kartu(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _MenuRow(
                judul: 'Profil Sanggar',
                keterangan: 'Nama, alamat, kontak, dan deskripsi',
                onTap: () => _buka(
                  EditSanggarScreen(sanggar: sanggar!, bolehUbahGrade: false),
                ),
              ),
              _MenuRow(
                judul: 'Tarian & Karya',
                keterangan: 'Katalog tarian yang bisa dipesan',
                onTap: () => _buka(
                  KelolaKaryaScreen(sanggarId: _sanggarId, namaSanggar: _nama),
                ),
              ),
              _MenuRow(
                judul: 'Paket Harga',
                keterangan: 'Harga paket 1, 2, dan 3 tarian',
                onTap: () => _buka(
                  KelolaPaketSanggarScreen(
                    sanggarId: _sanggarId,
                    namaSanggar: _nama,
                  ),
                ),
              ),
              _MenuRow(
                judul: 'Foto & Galeri',
                keterangan: 'Foto profil, galeri, dan foto tarian',
                onTap: () => _buka(
                  AdminUploadGambarSanggarScreen(
                    sanggarId: _sanggarId,
                    namaSanggar: _nama,
                  ),
                ),
              ),
              _MenuRow(
                judul: 'Prestasi',
                keterangan: 'Penghargaan dan pencapaian sanggar',
                onTap: () => _buka(
                  KelolaPrestasiScreen(
                    sanggarId: _sanggarId,
                    namaSanggar: _nama,
                  ),
                ),
              ),
              _MenuRow(
                judul: 'Lihat Halaman Publik',
                keterangan: 'Tampilan sanggar di katalog pelanggan',
                terakhir: true,
                onTap: () => _buka(DetailSanggarScreen(sanggarId: _sanggarId)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================
// PESANAN & JADWAL
// ============================================================
//
// Daftar lengkap pesanan untuk sanggar ini, tersinkron real-time.
// Diurutkan seperti agenda: acara terdekat di atas, acara yang sudah
// lewat di bawah. Pengelola bisa melihat bukti transfer dan
// menyetujui / menolak pesanan (RPC putuskan_pesanan_sanggar).
// ============================================================

enum SaringanPesanan {
  semua('Semua'),
  mendatang('Mendatang'),
  menunggu('Menunggu'),
  disetujui('Disetujui'),
  ditolak('Ditolak'),
  selesai('Selesai');

  const SaringanPesanan(this.label);

  final String label;

  static SaringanPesanan dariKeputusan(KeputusanSanggar k) => switch (k) {
    KeputusanSanggar.menunggu => SaringanPesanan.menunggu,
    KeputusanSanggar.disetujui => SaringanPesanan.disetujui,
    KeputusanSanggar.ditolak => SaringanPesanan.ditolak,
    KeputusanSanggar.selesai => SaringanPesanan.selesai,
  };

  bool cocok(Map<String, dynamic> item) => switch (this) {
    SaringanPesanan.semua => true,
    SaringanPesanan.mendatang => _mendatang(item),
    SaringanPesanan.menunggu => item.keputusan == KeputusanSanggar.menunggu,
    SaringanPesanan.disetujui => item.keputusan == KeputusanSanggar.disetujui,
    SaringanPesanan.ditolak => item.keputusan == KeputusanSanggar.ditolak,
    SaringanPesanan.selesai => item.keputusan == KeputusanSanggar.selesai,
  };
}

class PesananSanggarMasukScreen extends StatefulWidget {
  const PesananSanggarMasukScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
    this.saringanAwal = SaringanPesanan.semua,
    this.idBaru = const {},
  });

  final String sanggarId;
  final String namaSanggar;
  final SaringanPesanan saringanAwal;

  /// Item yang ditandai "BARU" (dibagi dengan dashboard).
  final Set<String> idBaru;

  @override
  State<PesananSanggarMasukScreen> createState() =>
      _PesananSanggarMasukScreenState();
}

class _PesananSanggarMasukScreenState extends State<PesananSanggarMasukScreen> {
  bool loading = true;
  String? errorMessage;
  List<Map<String, dynamic>> pesanan = [];
  late SaringanPesanan saringan = widget.saringanAwal;
  late final Set<String> _idBaru = {...widget.idBaru};

  /// Item yang sedang disetujui / ditolak (tombol menampilkan loading).
  final Set<String> _memproses = {};

  RealtimeChannel? _channel;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load(awal: true);
    _channel = PesananSanggarService.dengar(
      pemakai: 'daftar',
      sanggarId: widget.sanggarId,
      onBerubah: () {
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 500), _load);
      },
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    PesananSanggarService.berhenti(_channel);
    super.dispose();
  }

  Future<void> _load({bool awal = false}) async {
    setState(() {
      loading = pesanan.isEmpty && awal;
      errorMessage = null;
    });
    try {
      final data = await PesananSanggarService.muat(widget.sanggarId);
      if (!mounted) return;
      final ubah = _perubahan(pesanan, data);
      setState(() {
        if (!awal) _idBaru.addAll(ubah.baru.map((i) => i.idItem));
        pesanan = data..sort(urutanJadwal);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = 'Pesanan gagal dimuat: $e';
      });
    }
  }

  void _info(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  Future<void> _hubungi(Map<String, dynamic> item) async {
    final tanggal = item.hariAcara == null
        ? ''
        : DateFormat('d MMMM y', 'id_ID').format(item.hariAcara!);
    final berhasil = await WhatsAppHelper.open(
      nomor: item['nomor_telepon']?.toString(),
      pesan:
          'Halo ${item['nama_pemesan'] ?? ''}, kami dari ${widget.namaSanggar} '
          'terkait pesanan ${item.kodePesanan} untuk acara $tanggal.',
    );
    if (!berhasil) _info('Nomor pemesan tidak dapat dibuka di WhatsApp.');
  }

  // ------------------------------------------------------------
  // Keputusan
  // ------------------------------------------------------------

  Future<void> _setujui(Map<String, dynamic> item) async {
    final tanpaBukti =
        item.buktiUrl == null && item.statusMentah == 'menunggu_pembayaran';
    final tanggal = item.hariAcara == null
        ? 'acara ini'
        : DateFormat('EEEE, d MMMM y', 'id_ID').format(item.hariAcara!);

    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Setujui pesanan ini?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pesanan ${item.kodePesanan} dari '
              '${item['nama_pemesan'] ?? 'pelanggan'} untuk $tanggal akan '
              'dikonfirmasi. Pelanggan langsung melihat status '
              '"Disetujui Sanggar".',
            ),
            if (tanpaBukti) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _Ui.orangeTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Pelanggan belum mengunggah bukti transfer.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _Ui.orangeDeep,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: _Ui.inkSoft),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Setujui'),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;
    await _putuskan(item, setuju: true);
  }

  Future<void> _tolak(Map<String, dynamic> item) async {
    final alasan = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FormTolak(item: item),
    );
    if (alasan == null || !mounted) return;
    await _putuskan(item, setuju: false, alasan: alasan);
  }

  Future<void> _putuskan(
    Map<String, dynamic> item, {
    required bool setuju,
    String? alasan,
  }) async {
    final id = item.idItem;
    setState(() => _memproses.add(id));
    try {
      await PesananSanggarService.putuskan(
        itemId: id,
        setuju: setuju,
        alasan: alasan,
      );
      await _load();
      _info(
        setuju
            ? 'Pesanan disetujui. Pelanggan sudah melihat perubahannya.'
            : 'Pesanan ditolak. Pelanggan menerima alasanmu.',
      );
    } on PostgrestException catch (e) {
      debugPrint('[PesananSanggar] putuskan gagal: ${e.message}');
      _info(e.message);
    } catch (e) {
      debugPrint('[PesananSanggar] putuskan gagal: $e');
      _info('Keputusan belum tersimpan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _memproses.remove(id));
    }
  }

  // ------------------------------------------------------------
  // Detail & bukti
  // ------------------------------------------------------------

  void _lihatBukti(Map<String, dynamic> item) {
    final url = item.buktiUrl;
    if (url == null) return;
    Navigator.push(
      context,
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, _, _) => _PenampilBukti(item: item, url: url),
        transitionsBuilder: (_, animasi, _, child) =>
            FadeTransition(opacity: animasi, child: child),
      ),
    );
  }

  void _bukaDetail(Map<String, dynamic> item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _DetailPesanan(
        item: item,
        onLihatBukti: () => _lihatBukti(item),
        onHubungi: () => _hubungi(item),
        onSetujui: () {
          Navigator.pop(sheetContext);
          _setujui(item);
        },
        onTolak: () {
          Navigator.pop(sheetContext);
          _tolak(item);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tampil = pesanan.where(saringan.cocok).toList();
    final indeksLewat = tampil.indexWhere((i) => i.sudahLewat);

    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        title: const Text('Pesanan & Jadwal'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: _Ui.orange))
          : errorMessage != null
          ? _Kosong(
              judul: 'Terjadi kendala',
              pesan: errorMessage!,
              aksi: 'Coba Lagi',
              onAksi: _load,
            )
          : RefreshIndicator(
              color: _Ui.orange,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 4, bottom: 36),
                children: [
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final s in SaringanPesanan.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _FilterPill(
                              label: s.label,
                              jumlah: pesanan.where(s.cocok).length,
                              selected: saringan == s,
                              onTap: () => setState(() => saringan = s),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (tampil.isEmpty)
                    _Kosong(
                      judul: 'Tidak ada pesanan',
                      pesan: saringan == SaringanPesanan.semua
                          ? 'Belum ada pesanan untuk ${widget.namaSanggar}. '
                                'Pesanan baru akan muncul di sini secara otomatis.'
                          : 'Belum ada pesanan pada kategori '
                                '"${saringan.label}".',
                      aksi: 'Muat Ulang',
                      onAksi: _load,
                    )
                  else
                    for (var i = 0; i < tampil.length; i++) ...[
                      if (i == indeksLewat && i > 0)
                        const _PemisahDaftar('Acara yang sudah lewat'),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: _KartuPesanan(
                          item: tampil[i],
                          baru: _idBaru.contains(tampil[i].idItem),
                          memproses: _memproses.contains(tampil[i].idItem),
                          onDetail: () => _bukaDetail(tampil[i]),
                          onLihatBukti: () => _lihatBukti(tampil[i]),
                          onHubungi: () => _hubungi(tampil[i]),
                          onSetujui: () => _setujui(tampil[i]),
                          onTolak: () => _tolak(tampil[i]),
                        ),
                      ),
                    ],
                ],
              ),
            ),
    );
  }
}

// ============================================================
// KOMPONEN JADWAL
// ============================================================

/// Ubin kalender: hari, tanggal, bulan.
class _UbinTanggal extends StatelessWidget {
  const _UbinTanggal({
    required this.hari,
    this.redup = false,
    this.besar = false,
  });

  final DateTime? hari;
  final bool redup;
  final bool besar;

  @override
  Widget build(BuildContext context) {
    final h = hari;
    return Container(
      width: besar ? 62 : 54,
      padding: EdgeInsets.symmetric(vertical: besar ? 10 : 8),
      decoration: BoxDecoration(
        color: redup ? _Ui.canvas : _Ui.orangeTint,
        borderRadius: BorderRadius.circular(besar ? 16 : 14),
        border: redup ? Border.all(color: _Ui.line) : null,
      ),
      child: h == null
          ? const Center(
              child: Text(
                '—',
                style: TextStyle(fontSize: 18, color: _Ui.muted),
              ),
            )
          : Column(
              children: [
                Text(
                  DateFormat('EEE', 'id_ID').format(h).toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: redup ? _Ui.muted : _Ui.orangeDeep,
                  ),
                ),
                Text(
                  '${h.day}',
                  style: TextStyle(
                    fontSize: besar ? 24 : 21,
                    fontWeight: FontWeight.w800,
                    color: redup ? _Ui.inkSoft : _Ui.ink,
                    height: 1.15,
                  ),
                ),
                Text(
                  DateFormat('MMM', 'id_ID').format(h).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _Ui.inkSoft,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Baris ringkas jadwal/pesanan di dashboard.
class _BarisJadwal extends StatelessWidget {
  const _BarisJadwal({
    required this.item,
    required this.baru,
    required this.onTap,
  });

  final Map<String, dynamic> item;
  final bool baru;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hari = item.hariAcara;
    final lewat = item.sudahLewat;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            _UbinTanggal(hari: hari, redup: lewat),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.jamTampil,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _Ui.ink,
                          ),
                        ),
                      ),
                      if (hari != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          labelRelatifHari(hari),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: lewat ? _Ui.muted : _Ui.orangeDeep,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item['nama_pemesan']?.toString() ?? 'Pemesan',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _Ui.ink,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _ringkas(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _BadgeStatus(keputusan: item.keputusan, ringkas: true),
                if (baru) ...[const SizedBox(height: 6), const _TagBaru()],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu pesanan lengkap di layar Pesanan & Jadwal.
class _KartuPesanan extends StatelessWidget {
  const _KartuPesanan({
    required this.item,
    required this.baru,
    required this.memproses,
    required this.onDetail,
    required this.onLihatBukti,
    required this.onHubungi,
    required this.onSetujui,
    required this.onTolak,
  });

  final Map<String, dynamic> item;
  final bool baru;
  final bool memproses;
  final VoidCallback onDetail;
  final VoidCallback onLihatBukti;
  final VoidCallback onHubungi;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  @override
  Widget build(BuildContext context) {
    final nomor = item['nomor_telepon']?.toString().trim() ?? '';
    final lokasi = item['lokasi_acara']?.toString().trim() ?? '';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: baru ? _Ui.orange : _Ui.line,
          width: baru ? 1.3 : 1,
        ),
        boxShadow: _Ui.shadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onDetail,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _KepalaJadwal(item: item, baru: baru),
                const Divider(height: 32, color: _Ui.line),

                // Pemesan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['nama_pemesan']?.toString() ?? 'Pemesan',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: _Ui.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _ringkas(item),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _Ui.inkSoft,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (nomor.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      _AksiTeks(label: 'Hubungi', onTap: onHubungi),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                _Info(label: 'Lokasi', value: lokasi.isNotEmpty ? lokasi : '—'),
                const SizedBox(height: 14),

                // Pembayaran
                _StripPembayaran(item: item, onLihatBukti: onLihatBukti),
                const SizedBox(height: 16),

                // Kode, harga, keputusan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        item.kodePesanan,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _Ui.inkSoft,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    Text(
                      _rupiah((item['harga'] as num?) ?? 0),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _Ui.orangeDeep,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _KakiKeputusan(
                  item: item,
                  memproses: memproses,
                  onSetujui: onSetujui,
                  onTolak: onTolak,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ubin tanggal + jam tampil + status, dipakai kartu & lembar detail.
class _KepalaJadwal extends StatelessWidget {
  const _KepalaJadwal({required this.item, this.baru = false});

  final Map<String, dynamic> item;
  final bool baru;

  @override
  Widget build(BuildContext context) {
    final hari = item.hariAcara;
    final lewat = item.sudahLewat;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _UbinTanggal(hari: hari, redup: lewat, besar: true),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _BadgeStatus(keputusan: item.keputusan),
                  if (baru) ...[const SizedBox(width: 8), const _TagBaru()],
                ],
              ),
              const SizedBox(height: 10),
              Text(
                item.jamTampil,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: _Ui.ink,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                hari == null
                    ? 'Tanggal acara belum diatur'
                    : '${DateFormat('EEEE, d MMMM y', 'id_ID').format(hari)}'
                          ' · ${labelRelatifHari(hari)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: lewat ? _Ui.muted : _Ui.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Ringkasan pembayaran: gambar mini bukti transfer + status.
class _StripPembayaran extends StatelessWidget {
  const _StripPembayaran({required this.item, required this.onLihatBukti});

  final Map<String, dynamic> item;
  final VoidCallback onLihatBukti;

  @override
  Widget build(BuildContext context) {
    final url = item.buktiUrl;
    final diunggah = item.buktiDiunggahPada;
    final metode = item.catatanTerurai.metodePembayaran;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _Ui.canvas,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          if (url != null) ...[
            GestureDetector(
              onTap: onLihatBukti,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  url,
                  width: 52,
                  height: 52,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      Container(width: 52, height: 52, color: _Ui.line),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.statusPembayaran,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _Ui.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    ?metode,
                    if (diunggah != null)
                      'diunggah ${DateFormat('d MMM, HH:mm', 'id_ID').format(diunggah)}',
                  ].join(' · ').ifEmpty('Metode pembayaran belum tercatat'),
                  style: const TextStyle(fontSize: 12, color: _Ui.inkSoft),
                ),
              ],
            ),
          ),
          if (url != null) ...[
            const SizedBox(width: 10),
            _AksiTeks(label: 'Lihat Bukti', onTap: onLihatBukti),
          ],
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String pengganti) => isEmpty ? pengganti : this;
}

/// Tombol Setujui / Tolak, atau ringkasan keputusan yang sudah diambil.
class _KakiKeputusan extends StatelessWidget {
  const _KakiKeputusan({
    required this.item,
    required this.memproses,
    required this.onSetujui,
    required this.onTolak,
  });

  final Map<String, dynamic> item;
  final bool memproses;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  @override
  Widget build(BuildContext context) {
    final keputusan = item.keputusan;
    final waktu = item.diputuskanPada ?? item.dikonfirmasiPada;

    if (keputusan == KeputusanSanggar.menunggu) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: memproses ? null : onTolak,
              style: OutlinedButton.styleFrom(
                foregroundColor: _Ui.danger,
                side: const BorderSide(color: _Ui.line, width: 1.2),
              ),
              child: const Text('Tolak Pesanan'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ElevatedButton(
              onPressed: memproses ? null : onSetujui,
              style: ElevatedButton.styleFrom(
                disabledBackgroundColor: _Ui.orange,
              ),
              child: memproses
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Setujui Pesanan'),
            ),
          ),
        ],
      );
    }

    final (warna, latar) = _warnaKeputusan(keputusan);
    final judul = switch (keputusan) {
      KeputusanSanggar.disetujui => 'Pesanan disetujui',
      KeputusanSanggar.ditolak => 'Pesanan ditolak',
      _ => 'Pesanan selesai',
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            waktu == null ? judul : '$judul · ${_waktuLengkap(waktu)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: warna,
            ),
          ),
          if (keputusan == KeputusanSanggar.ditolak &&
              item.alasanTolak != null) ...[
            const SizedBox(height: 3),
            Text(
              'Alasan: ${item.alasanTolak}',
              style: TextStyle(fontSize: 12.5, color: warna, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _BadgeStatus extends StatelessWidget {
  const _BadgeStatus({required this.keputusan, this.ringkas = false});

  final KeputusanSanggar keputusan;
  final bool ringkas;

  @override
  Widget build(BuildContext context) {
    final (warna, latar) = _warnaKeputusan(keputusan);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: ringkas ? 8 : 10, vertical: 5),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            ringkas ? keputusan.labelPendek : keputusan.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: warna,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ajakan di dashboard saat ada pesanan yang menunggu keputusan.
class _AjakanTinjau extends StatelessWidget {
  const _AjakanTinjau({required this.jumlah, required this.onTap});

  final int jumlah;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _Ui.orangeTint,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$jumlah pesanan menunggu keputusanmu',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _Ui.orangeDeep,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Periksa bukti transfer, lalu setujui atau tolak.',
                      style: TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Tinjau',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _Ui.orangeDeep,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _Ui.orange,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// LEMBAR DETAIL, FORM TOLAK, PENAMPIL BUKTI
// ============================================================

class _DetailPesanan extends StatelessWidget {
  const _DetailPesanan({
    required this.item,
    required this.onLihatBukti,
    required this.onHubungi,
    required this.onSetujui,
    required this.onTolak,
  });

  final Map<String, dynamic> item;
  final VoidCallback onLihatBukti;
  final VoidCallback onHubungi;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  @override
  Widget build(BuildContext context) {
    final catatan = item.catatanTerurai;
    final lokasi = item['lokasi_acara']?.toString().trim() ?? '';
    final nomor = item['nomor_telepon']?.toString().trim() ?? '';
    final url = item.buktiUrl;
    final tarian = List<dynamic>.from(item['pesanan_item_tarian'] ?? [])
        .map((t) => t['nama_tarian']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');

    String waktu(DateTime? t) => t == null ? '—' : _waktuLengkap(t);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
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
              padding: const EdgeInsets.fromLTRB(22, 10, 10, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Detail Pesanan',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _Ui.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
                children: [
                  _KepalaJadwal(item: item),
                  const _JudulDetail('Pemesan'),
                  _BarisDetail('Nama', item['nama_pemesan']?.toString() ?? '—'),
                  _BarisDetail(
                    'WhatsApp',
                    nomor.isEmpty ? '—' : nomor,
                    aksi: nomor.isEmpty
                        ? null
                        : _AksiTeks(label: 'Hubungi', onTap: onHubungi),
                  ),
                  const _JudulDetail('Rincian Pesanan'),
                  _BarisDetail('No. Pesanan', item.kodePesanan),
                  _BarisDetail(
                    'Paket',
                    'Paket ${item['jumlah_tarian'] ?? '-'} Tarian',
                  ),
                  if (tarian.isNotEmpty) _BarisDetail('Tarian', tarian),
                  _BarisDetail('Lokasi', lokasi.isEmpty ? '—' : lokasi),
                  _BarisDetail('Catatan', catatan.catatan ?? '—'),
                  const _JudulDetail('Pembayaran'),
                  _BarisDetail('Metode', catatan.metodePembayaran ?? '—'),
                  _BarisDetail('Status', item.statusPembayaran),
                  _BarisDetail(
                    'Total',
                    _rupiah((item['harga'] as num?) ?? 0),
                    tebal: true,
                  ),
                  _BarisDetail('Dipesan', waktu(item.dipesanPada)),
                  _BarisDetail('Bukti diunggah', waktu(item.buktiDiunggahPada)),
                  if (item.dikonfirmasiPada != null)
                    _BarisDetail('Dikonfirmasi', waktu(item.dikonfirmasiPada)),
                  if (item.diputuskanPada != null)
                    _BarisDetail(
                      item.keputusan == KeputusanSanggar.ditolak
                          ? 'Ditolak'
                          : 'Disetujui',
                      waktu(item.diputuskanPada),
                    ),
                  if (item.alasanTolak != null)
                    _BarisDetail('Alasan', item.alasanTolak!),
                  const _JudulDetail('Bukti Transfer'),
                  if (url == null)
                    const Text(
                      'Pelanggan belum mengunggah bukti transfer.',
                      style: TextStyle(fontSize: 13, color: _Ui.inkSoft),
                    )
                  else
                    GestureDetector(
                      onTap: onLihatBukti,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(
                          url,
                          height: 220,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            height: 120,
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
                ],
              ),
            ),
            if (item.keputusan == KeputusanSanggar.menunggu)
              Container(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _Ui.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onTolak,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _Ui.danger,
                        ),
                        child: const Text('Tolak Pesanan'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: onSetujui,
                        child: const Text('Setujui Pesanan'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _JudulDetail extends StatelessWidget {
  const _JudulDetail(this.judul);

  final String judul;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        judul.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
          color: _Ui.muted,
        ),
      ),
    );
  }
}

class _BarisDetail extends StatelessWidget {
  const _BarisDetail(this.label, this.nilai, {this.aksi, this.tebal = false});

  final String label;
  final String nilai;
  final Widget? aksi;
  final bool tebal;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: _Ui.inkSoft),
            ),
          ),
          Expanded(
            child: Text(
              nilai,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: tebal ? FontWeight.w800 : FontWeight.w600,
                color: tebal ? _Ui.orangeDeep : _Ui.ink,
                height: 1.45,
              ),
            ),
          ),
          if (aksi != null) ...[const SizedBox(width: 10), aksi!],
        ],
      ),
    );
  }
}

/// Lembar alasan penolakan (wajib diisi).
class _FormTolak extends StatefulWidget {
  const _FormTolak({required this.item});

  final Map<String, dynamic> item;

  @override
  State<_FormTolak> createState() => _FormTolakState();
}

class _FormTolakState extends State<_FormTolak> {
  static const _pilihan = [
    'Jadwal sudah penuh',
    'Lokasi di luar jangkauan',
    'Bukti transfer tidak valid',
    'Paket tidak tersedia',
  ];

  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alasan = _controller.text.trim();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _Ui.line,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Tolak pesanan',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.item.kodePesanan} · '
                  '${widget.item['nama_pemesan'] ?? 'Pemesan'}. '
                  'Alasan ini ditampilkan kepada pelanggan.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: _Ui.inkSoft,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in _pilihan)
                      ChoiceChip(
                        label: Text(p),
                        selected: alasan == p,
                        onSelected: (_) {
                          _controller.text = p;
                          _controller.selection = TextSelection.collapsed(
                            offset: p.length,
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _controller,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 300,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Tulis alasan penolakan',
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: alasan.isEmpty
                        ? null
                        : () => Navigator.pop(context, alasan),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _Ui.danger,
                      disabledBackgroundColor: _Ui.danger.withValues(
                        alpha: 0.35,
                      ),
                    ),
                    child: const Text('Tolak Pesanan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bukti transfer layar penuh (bisa di-zoom).
class _PenampilBukti extends StatelessWidget {
  const _PenampilBukti({required this.item, required this.url});

  final Map<String, dynamic> item;
  final String url;

  @override
  Widget build(BuildContext context) {
    final diunggah = item.buktiDiunggahPada;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Tutup',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Bukti Transfer',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              [
                item.kodePesanan,
                if (diunggah != null) _waktuLengkap(diunggah),
              ].join(' · '),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text(
              'Bukti transfer tidak dapat ditampilkan',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

class _TagBaru extends StatelessWidget {
  const _TagBaru();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: _Ui.orangeDeep,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'BARU',
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Titik status sinkronisasi real-time di bilah atas.
class _IndikatorSinkron extends StatelessWidget {
  const _IndikatorSinkron({required this.aktif});

  final bool aktif;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: aktif
          ? 'Pesanan baru muncul otomatis'
          : 'Menghubungkan pembaruan otomatis',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: aktif ? _Ui.orangeTint : Colors.white,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: aktif ? _Ui.orangeTint : _Ui.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: aktif ? _Ui.orange : _Ui.muted,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              aktif ? 'Langsung' : 'Menghubungkan',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: aktif ? _Ui.orangeDeep : _Ui.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PemisahDaftar extends StatelessWidget {
  const _PemisahDaftar(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: _Ui.muted,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider(color: _Ui.line)),
        ],
      ),
    );
  }
}

// ============================================================
// KOMPONEN UMUM
// ============================================================

class _Kartu extends StatelessWidget {
  const _Kartu({required this.child, this.padding = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _Ui.line),
        boxShadow: _Ui.shadow,
      ),
      child: child,
    );
  }
}

class _TeksKosong extends StatelessWidget {
  const _TeksKosong(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 13, color: _Ui.inkSoft, height: 1.45),
      ),
    );
  }
}

class _JudulBagian extends StatelessWidget {
  const _JudulBagian(this.judul, {this.aksi, this.onAksi});

  final String judul;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 28, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              judul,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _Ui.ink,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (aksi != null)
            TextButton(
              onPressed: onAksi,
              style: TextButton.styleFrom(
                foregroundColor: _Ui.orange,
                visualDensity: VisualDensity.compact,
              ),
              child: Text(aksi!),
            ),
        ],
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.belumDibaca, required this.onTap});

  final int belumDibaca;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final baru = belumDibaca > 0;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: baru ? _Ui.orange : _Ui.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Chat Pelanggan',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _Ui.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      baru
                          ? '$belumDibaca pesan belum dibaca'
                          : 'Balas pertanyaan pelanggan secara langsung',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: baru ? _Ui.orangeDeep : _Ui.inkSoft,
                        fontWeight: baru ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (baru)
                Container(
                  constraints: const BoxConstraints(minWidth: 26),
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _Ui.orangeDeep,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(
                    belumDibaca > 99 ? '99+' : '$belumDibaca',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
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

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.jumlah,
    required this.label,
    required this.warna,
    required this.onTap,
  });

  final int jumlah;
  final String label;
  final Color warna;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _Ui.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$jumlah',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: warna,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _Ui.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.terakhir = false,
  });

  final String judul;
  final String keterangan;
  final VoidCallback onTap;
  final bool terakhir;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          border: terakhir
              ? null
              : const Border(bottom: BorderSide(color: _Ui.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              judul,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: _Ui.ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              keterangan,
              style: const TextStyle(fontSize: 12.5, color: _Ui.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.jumlah,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int jumlah;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? _Ui.orange : Colors.white,
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: selected ? _Ui.orange : _Ui.line),
        ),
        child: Text.rich(
          TextSpan(
            text: label,
            children: [
              TextSpan(
                text: '  $jumlah',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: selected
                      ? Colors.white.withValues(alpha: 0.8)
                      : _Ui.muted,
                ),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : _Ui.ink,
          ),
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: _Ui.inkSoft),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _Ui.ink,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Kosong extends StatelessWidget {
  const _Kosong({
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
            OutlinedButton(onPressed: onAksi, child: Text(aksi)),
          ],
        ),
      ),
    );
  }
}
