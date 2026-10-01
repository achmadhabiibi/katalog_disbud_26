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
import '../models/kursus_sanggar.dart';
import '../models/status_pesanan.dart';
import '../screens/detail_sanggar_screen.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/kursus_sanggar_service.dart';
import '../services/pesanan_sanggar_service.dart';
import '../services/whatsapp_helper.dart';
import '../widgets/tombol_gradien.dart';
import 'kelola_kursus_screen.dart';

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
  List<KursusSanggar> kursus = [];
  String? errorKursus;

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

      await Future.wait([_muatPesanan(beriTahu: false), _muatKursus()]);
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

  /// Kelas dimuat terpisah seperti pesanan: bila tabel kursus belum
  /// dimigrasi, bagian lain dashboard tetap berjalan.
  Future<void> _muatKursus() async {
    if (sanggar == null) return;
    try {
      final data = await KursusSanggarService.muat(_sanggarId);
      _log('Kursus dimuat: ${data.length} kelas');
      if (!mounted) return;
      setState(() {
        kursus = data;
        errorKursus = null;
      });
    } catch (e) {
      _log('Kursus gagal dimuat: ${_detail(e)}');
      if (mounted) {
        setState(() => errorKursus = 'Kelas gagal dimuat: ${_detail(e)}');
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

  void _bukaPesanan({
    TampilanPesanan tampilan = TampilanPesanan.terbaru,
    SaringanPesanan saringan = SaringanPesanan.semua,
  }) {
    _buka(
      PesananSanggarMasukScreen(
        sanggarId: _sanggarId,
        namaSanggar: _nama,
        tampilanAwal: tampilan,
        saringanAwal: saringan,
        idBaru: _idBaru,
      ),
    );
  }

  void _bukaKursus({bool tambah = false}) {
    _buka(
      KelolaKursusScreen(
        sanggarId: _sanggarId,
        namaSanggar: _nama,
        langsungTambah: tambah,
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

    // Dua sudut pandang berbeda atas data yang sama:
    //   Jadwal Berikutnya  acara mendatang, tanggal & jam tampil terdekat
    //   Pesanan Terbaru    semua pesanan, waktu pesan (created_at) terbaru
    final jadwal = pesanan.where(_mendatang).toList()..sort(urutanJadwal);
    final terbaru = List.of(pesanan)..sort(urutanTerbaru);

    int jumlah(KeputusanSanggar k) =>
        pesanan.where((item) => item.keputusan == k).length;
    final perluDiputuskan = jumlah(KeputusanSanggar.menunggu);

    final daftarKursus = [
      ...kursus.where((k) => k.isAktif),
      ...kursus.where((k) => !k.isAktif),
    ];

    Widget daftarRingkas(
      List<Map<String, dynamic>> data,
      String kosong,
      Widget Function(Map<String, dynamic> item, bool baru) baris,
    ) {
      return _Kartu(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: data.isEmpty
            ? _TeksKosong(errorPesanan ?? kosong)
            : Column(
                children: [
                  for (var i = 0; i < data.length && i < 3; i++) ...[
                    if (i > 0) const Divider(height: 1, color: _Ui.line),
                    baris(data[i], _idBaru.contains(data[i].idItem)),
                  ],
                ],
              ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
      children: [
        // ── Kepala ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Dashboard Sanggar',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _Ui.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _nama,
                style: const TextStyle(
                  fontSize: 26,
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
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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
        const SizedBox(height: 26),

        // ── Perlu keputusan ──
        if (perluDiputuskan > 0) ...[
          _AjakanTinjau(
            jumlah: perluDiputuskan,
            onTap: () => _bukaPesanan(saringan: SaringanPesanan.menunggu),
          ),
          const SizedBox(height: 12),
        ],

        // ── Ringkasan: status pesanan + chat dalam satu permukaan ──
        _Ringkasan(
          jumlah: jumlah,
          chatBelumDibaca: chatBelumDibaca,
          onStatus: (k) =>
              _bukaPesanan(saringan: SaringanPesanan.dariKeputusan(k)),
          onChat: () => _buka(ChatInboxScreen(sanggarId: _sanggarId)),
        ),

        // ── Jadwal tampil ──
        _JudulBagian(
          'Jadwal Berikutnya',
          aksi: jadwal.isEmpty ? null : 'Lihat semua',
          onAksi: () => _bukaPesanan(tampilan: TampilanPesanan.jadwal),
        ),
        daftarRingkas(
          jadwal,
          'Belum ada jadwal tampil mendatang.',
          (item, baru) => _BarisJadwal(
            item: item,
            baru: baru,
            onTap: () => _bukaPesanan(tampilan: TampilanPesanan.jadwal),
          ),
        ),

        // ── Pesanan terbaru ──
        _JudulBagian(
          'Pesanan Terbaru',
          aksi: pesanan.isEmpty ? null : 'Lihat semua',
          onAksi: _bukaPesanan,
        ),
        daftarRingkas(
          terbaru,
          'Belum ada pesanan masuk.',
          (item, baru) =>
              _BarisTerbaru(item: item, baru: baru, onTap: _bukaPesanan),
        ),

        // ── Kursus & latihan ──
        _JudulBagian(
          'Kursus & Latihan',
          aksi: kursus.isEmpty ? null : 'Kelola',
          onAksi: _bukaKursus,
        ),
        if (kursus.isEmpty)
          _Kartu(
            child: errorKursus != null
                ? _TeksKosong(errorKursus!)
                : _AjakanKursus(onTambah: () => _bukaKursus(tambah: true)),
          )
        else
          _Kartu(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              children: [
                for (final (i, k) in daftarKursus.take(3).indexed) ...[
                  if (i > 0) const Divider(height: 1, color: _Ui.line),
                  _BarisKursus(kursus: k, onTap: _bukaKursus),
                ],
                if (daftarKursus.length > 3) ...[
                  const Divider(height: 1, color: _Ui.line),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: _AksiTeks(
                        label: 'Lihat semua ${daftarKursus.length} kelas',
                        onTap: _bukaKursus,
                      ),
                    ),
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
// Daftar lengkap pesanan untuk sanggar ini, tersinkron real-time,
// dalam dua tampilan yang sengaja dipisah:
//
//   Pesanan Terbaru  urut waktu pesan (created_at) terbaru di atas,
//                    dikelompokkan per hari pesan; saring per status
//   Jadwal Tampil    agenda per tanggal acara (tanggal & jam), tanpa
//                    pesanan yang ditolak; yang sudah lewat di bawah
//
// Pengelola bisa melihat bukti transfer dan menyetujui / menolak
// pesanan (RPC putuskan_pesanan_sanggar).
// ============================================================

enum TampilanPesanan {
  terbaru('Pesanan Terbaru'),
  jadwal('Jadwal Tampil');

  const TampilanPesanan(this.label);

  final String label;
}

/// Saringan status di tampilan Pesanan Terbaru.
enum SaringanPesanan {
  semua('Semua'),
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
    this.tampilanAwal = TampilanPesanan.terbaru,
    this.saringanAwal = SaringanPesanan.semua,
    this.idBaru = const {},
  });

  final String sanggarId;
  final String namaSanggar;
  final TampilanPesanan tampilanAwal;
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
  late TampilanPesanan tampilan = widget.tampilanAwal;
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
        pesanan = data;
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

  void _info(String teks, {SnackBarAction? aksi}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks), action: aksi));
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
      if (!mounted) return;

      // Langsung terlihat: kartu pindah dari "Menunggu" dan penghitung
      // berubah tanpa menunggu muat ulang.
      setState(() {
        item['status'] = setuju ? 'diterima' : 'ditolak';
        item['diputuskan_at'] = DateTime.now().toUtc().toIso8601String();
        if (alasan != null) item['catatan_sanggar'] = alasan;
      });

      // Segarkan dari server, lalu pastikan keputusan benar-benar
      // tercatat di sana sebelum menyatakannya berhasil.
      await _load();
      if (!mounted) return;
      final diServer = pesanan.where((i) => i.idItem == id).firstOrNull;
      if (errorMessage == null &&
          diServer != null &&
          diServer.keputusan == KeputusanSanggar.menunggu) {
        debugPrint(
          '[PesananSanggar] keputusan $id tidak tercatat: '
          'item=${diServer['status']} group=${diServer.statusMentah}',
        );
        _info(
          'Keputusan belum tercatat di server '
          '(status: ${diServer['status'] ?? 'kosong'}). Coba lagi.',
        );
        return;
      }

      final tujuan = setuju
          ? SaringanPesanan.disetujui
          : SaringanPesanan.ditolak;
      _info(
        setuju ? 'Pesanan berhasil disetujui' : 'Pesanan berhasil ditolak',
        aksi: SnackBarAction(
          label: 'Lihat',
          onPressed: () {
            if (!mounted) return;
            setState(() {
              tampilan = TampilanPesanan.terbaru;
              saringan = tujuan;
            });
          },
        ),
      );
    } on PostgrestException catch (e) {
      debugPrint(
        '[PesananSanggar] putuskan gagal: ${e.message} (code ${e.code})',
      );
      _info(
        e.code == 'PGRST202'
            ? 'Fitur persetujuan belum aktif di server. Hubungi admin.'
            : e.message,
      );
      // Mis. "sudah diputuskan" dari perangkat lain: samakan tampilan.
      await _load();
    } on TimeoutException {
      debugPrint('[PesananSanggar] putuskan $id: server tidak merespons');
      _info('Server tidak merespons. Periksa koneksi, lalu coba lagi.');
      await _load();
    } catch (e) {
      debugPrint('[PesananSanggar] putuskan gagal: $e');
      _info('Keputusan belum tersimpan: $e');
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

  Widget _baris(Map<String, dynamic> item, {required bool tampilkanTanggal}) {
    return _BarisPesanan(
      item: item,
      baru: _idBaru.contains(item.idItem),
      memproses: _memproses.contains(item.idItem),
      tampilkanTanggal: tampilkanTanggal,
      onDetail: () => _bukaDetail(item),
      onLihatBukti: () => _lihatBukti(item),
      onSetujui: () => _setujui(item),
      onTolak: () => _tolak(item),
    );
  }

  /// Satu permukaan berisi beberapa pesanan, dipisah garis rambut.
  Widget _grup(
    List<Map<String, dynamic>> grup, {
    required bool tampilkanTanggal,
  }) {
    return _Kartu(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (j, item) in grup.indexed) ...[
            if (j > 0)
              const Divider(
                height: 1,
                indent: 18,
                endIndent: 18,
                color: _Ui.line,
              ),
            _baris(item, tampilkanTanggal: tampilkanTanggal),
          ],
        ],
      ),
    );
  }

  /// Pesanan Terbaru: dikelompokkan per hari pesan, terbaru di atas.
  /// Tiap baris menampilkan tanggal acaranya sendiri.
  List<Widget> _daftarTerbaru(List<Map<String, dynamic>> tampil) {
    final hasil = <Widget>[];
    var i = 0;
    while (i < tampil.length) {
      final d = tampil[i].dipesanPada;
      final hari = d == null ? null : DateTime(d.year, d.month, d.day);
      final grup = <Map<String, dynamic>>[];
      while (i < tampil.length) {
        final di = tampil[i].dipesanPada;
        final hi = di == null ? null : DateTime(di.year, di.month, di.day);
        if (hi != hari) break;
        grup.add(tampil[i]);
        i++;
      }
      hasil
        ..add(
          _KepalaKelompok(
            judul: hari == null
                ? 'Waktu pesan tidak tercatat'
                : 'Dipesan ${_labelHariPesan(hari).toLowerCase()}',
            keterangan: '${grup.length} pesanan',
          ),
        )
        ..add(_grup(grup, tampilkanTanggal: true));
    }
    return hasil;
  }

  /// Jadwal Tampil: agenda per tanggal acara; yang lewat diberi pemisah.
  List<Widget> _daftarJadwal(List<Map<String, dynamic>> tampil) {
    final hasil = <Widget>[];
    var sudahAdaPemisah = false;
    var i = 0;

    while (i < tampil.length) {
      final hari = tampil[i].hariAcara;
      final lewat = tampil[i].sudahLewat;
      final grup = <Map<String, dynamic>>[];
      while (i < tampil.length &&
          tampil[i].hariAcara == hari &&
          tampil[i].sudahLewat == lewat) {
        grup.add(tampil[i]);
        i++;
      }

      if (lewat && !sudahAdaPemisah && hasil.isNotEmpty) {
        hasil.add(const _PemisahDaftar('Acara yang sudah lewat'));
        sudahAdaPemisah = true;
      }

      hasil
        ..add(_KepalaTanggal(hari: hari, lewat: lewat))
        ..add(_grup(grup, tampilkanTanggal: false));
    }
    return hasil;
  }

  /// Pesanan yang akan / sudah tampil: bertanggal dan tidak ditolak.
  bool _masukJadwal(Map<String, dynamic> item) =>
      item.hariAcara != null && item.keputusan != KeputusanSanggar.ditolak;

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> tampil;
    final List<Widget> isi;
    final String pesanKosong;

    if (tampilan == TampilanPesanan.terbaru) {
      tampil = pesanan.where(saringan.cocok).toList()..sort(urutanTerbaru);
      isi = _daftarTerbaru(tampil);
      pesanKosong = saringan == SaringanPesanan.semua
          ? 'Belum ada pesanan untuk ${widget.namaSanggar}. '
                'Pesanan baru akan muncul di sini secara otomatis.'
          : 'Belum ada pesanan berstatus "${saringan.label}".';
    } else {
      tampil = pesanan.where(_masukJadwal).toList()..sort(urutanJadwal);
      isi = _daftarJadwal(tampil);
      pesanKosong =
          'Belum ada jadwal tampil. Pesanan yang disetujui atau masih '
          'menunggu akan tersusun di sini menurut tanggal acaranya.';
    }

    final jumlahMendatang = pesanan.where(_mendatang).length;

    return Scaffold(
      backgroundColor: _Ui.canvas,
      appBar: AppBar(
        backgroundColor: _Ui.canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Pesanan & Jadwal'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: _TabTeks<TampilanPesanan>(
            pilihan: TampilanPesanan.values,
            label: (t) => t.label,
            jumlah: (t) =>
                t == TampilanPesanan.terbaru ? pesanan.length : jumlahMendatang,
            terpilih: tampilan,
            rata: true,
            onPilih: (t) => setState(() => tampilan = t),
          ),
        ),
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
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: ListView(
                  key: ValueKey((tampilan, saringan)),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                  children: [
                    if (tampilan == TampilanPesanan.terbaru)
                      _PilihanStatus(
                        pilihan: SaringanPesanan.values,
                        jumlah: (s) => pesanan.where(s.cocok).length,
                        terpilih: saringan,
                        onPilih: (s) => setState(() => saringan = s),
                      )
                    else
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                        child: Text(
                          'Disusun menurut tanggal & jam tampil. Pesanan yang '
                          'ditolak tidak ditampilkan.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: _Ui.muted,
                            height: 1.45,
                          ),
                        ),
                      ),
                    if (tampil.isEmpty)
                      _Kosong(
                        judul: tampilan == TampilanPesanan.terbaru
                            ? 'Tidak ada pesanan'
                            : 'Tidak ada jadwal',
                        pesan: pesanKosong,
                        aksi: 'Muat Ulang',
                        onAksi: _load,
                      )
                    else
                      ...isi,
                  ],
                ),
              ),
            ),
    );
  }
}

/// "Hari ini", "Kemarin", lalu "Senin, 28 September" (+tahun bila beda).
String _labelHariPesan(DateTime hari) {
  final kini = DateTime.now();
  final hariIni = DateTime(kini.year, kini.month, kini.day);
  final selisih = hariIni.difference(hari).inDays;
  if (selisih == 0) return 'Hari ini';
  if (selisih == 1) return 'Kemarin';
  return DateFormat(
    hari.year == kini.year ? 'EEEE, d MMMM' : 'EEEE, d MMMM y',
    'id_ID',
  ).format(hari);
}

// ============================================================
// KOMPONEN JADWAL & PESANAN
// ============================================================
//
// Prinsip: satu permukaan per kelompok, teks yang tersusun rapi
// sebagai pengganti kotak-kotak; jingga hanya untuk hal yang perlu
// perhatian (menunggu keputusan, pesanan baru, tombol Setujui).
// ============================================================

/// Baris ringkas jadwal/pesanan di dashboard: kolom tanggal berupa
/// teks (tanpa ubin), pemesan, jam & paket, lalu status.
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
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            SizedBox(
              width: 42,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hari == null ? '—' : '${hari.day}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      color: lewat ? _Ui.muted : _Ui.ink,
                    ),
                  ),
                  if (hari != null)
                    Text(
                      DateFormat('MMM', 'id_ID').format(hari).toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: _Ui.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (baru) ...[
                        const _TitikBaru(),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        child: Text(
                          item['nama_pemesan']?.toString() ?? 'Pemesan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _Ui.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.jamTampil} · ${_ringkas(item)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _Status(keputusan: item.keputusan, ringkas: true),
          ],
        ),
      ),
    );
  }
}

/// Baris "Pesanan Terbaru": yang ditonjolkan kapan pelanggan memesan,
/// sedangkan tanggal acara menjadi keterangan.
class _BarisTerbaru extends StatelessWidget {
  const _BarisTerbaru({
    required this.item,
    required this.baru,
    required this.onTap,
  });

  final Map<String, dynamic> item;
  final bool baru;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dipesan = item.dipesanPada;
    final hari = item.hariAcara;
    final acara = hari == null
        ? 'Tanggal acara belum diatur'
        : 'Acara ${DateFormat('EEE, d MMM', 'id_ID').format(hari)}';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (baru) ...[
                        const _TitikBaru(),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        child: Text(
                          item['nama_pemesan']?.toString() ?? 'Pemesan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _Ui.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$acara · ${_ringkas(item)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  dipesan == null ? '—' : labelDipesan(dipesan),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _Ui.muted,
                  ),
                ),
                const SizedBox(height: 5),
                _Status(keputusan: item.keputusan, ringkas: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kepala kelompok tanggal di daftar Pesanan & Jadwal.
class _KepalaTanggal extends StatelessWidget {
  const _KepalaTanggal({required this.hari, required this.lewat});

  final DateTime? hari;
  final bool lewat;

  @override
  Widget build(BuildContext context) {
    final h = hari;
    final tahunIni = h != null && h.year == DateTime.now().year;
    final relatif = h == null ? null : labelRelatifHari(h);
    final dekat = relatif == 'Hari ini' || relatif == 'Besok';

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              h == null
                  ? 'Tanggal belum diatur'
                  : DateFormat(
                      tahunIni ? 'EEEE, d MMMM' : 'EEEE, d MMMM y',
                      'id_ID',
                    ).format(h),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: lewat ? _Ui.inkSoft : _Ui.ink,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (relatif != null)
            Text(
              relatif,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: dekat ? FontWeight.w700 : FontWeight.w500,
                color: dekat && !lewat ? _Ui.orangeDeep : _Ui.muted,
              ),
            ),
        ],
      ),
    );
  }
}

/// Satu pesanan di daftar: pemesan & status, paket & tarian, jam &
/// harga, pembayaran, lalu tombol keputusan bila masih menunggu.
class _BarisPesanan extends StatelessWidget {
  const _BarisPesanan({
    required this.item,
    required this.baru,
    required this.memproses,
    required this.onDetail,
    required this.onLihatBukti,
    required this.onSetujui,
    required this.onTolak,
    this.tampilkanTanggal = false,
  });

  final Map<String, dynamic> item;
  final bool baru;
  final bool memproses;
  final VoidCallback onDetail;
  final VoidCallback onLihatBukti;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  /// Tampilkan tanggal acara di baris jam (daftar yang tidak
  /// dikelompokkan per tanggal acara, mis. Pesanan Terbaru).
  final bool tampilkanTanggal;

  @override
  Widget build(BuildContext context) {
    final keputusan = item.keputusan;
    final tujuan = item.catatanTerurai.tujuanAcara;
    final adaBukti = item.buktiUrl != null;
    final hari = item.hariAcara;
    final waktuAcara = !tampilkanTanggal
        ? item.jamTampil
        : hari == null
        ? 'Tanggal acara belum diatur'
        : 'Acara ${DateFormat('EEE, d MMM', 'id_ID').format(hari)} · '
              '${item.jamTampil}';

    return InkWell(
      onTap: onDetail,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status (paling atas, paling jelas) + harga
            Row(
              children: [
                _Status(keputusan: keputusan),
                const Spacer(),
                Text(
                  _rupiah((item['harga'] as num?) ?? 0),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Pemesan
            Row(
              children: [
                if (baru) ...[const _TitikBaru(), const SizedBox(width: 8)],
                Expanded(
                  child: Text(
                    item['nama_pemesan']?.toString() ?? 'Pemesan',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),

            // Paket & tarian
            Text(
              _ringkas(item),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                color: _Ui.inkSoft,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),

            // Jam (+ tujuan)
            Text.rich(
              TextSpan(
                text: waktuAcara,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _Ui.ink,
                ),
                children: [
                  if (tujuan != null)
                    TextSpan(
                      text: '  ·  $tujuan',
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        color: _Ui.inkSoft,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 6),

            // Pembayaran
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.statusPembayaran,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.muted),
                  ),
                ),
                if (adaBukti) ...[
                  const SizedBox(width: 10),
                  _AksiTeks(
                    label: 'Lihat bukti',
                    redup: true,
                    onTap: onLihatBukti,
                  ),
                ],
                const SizedBox(width: 14),
                _TautanDetail(onTap: onDetail),
              ],
            ),

            // Keputusan
            if (keputusan == KeputusanSanggar.menunggu) ...[
              const SizedBox(height: 16),
              _TombolKeputusan(
                memproses: memproses,
                onSetujui: onSetujui,
                onTolak: onTolak,
              ),
            ] else if (keputusan == KeputusanSanggar.ditolak &&
                item.alasanTolak != null) ...[
              const SizedBox(height: 10),
              Text(
                'Alasan: ${item.alasanTolak}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: _Ui.inkSoft,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tombol Tolak / Setujui: lebar penuh, mudah dijangkau ibu jari.
class _TombolKeputusan extends StatelessWidget {
  const _TombolKeputusan({
    required this.memproses,
    required this.onSetujui,
    required this.onTolak,
  });

  final bool memproses;
  final VoidCallback onSetujui;
  final VoidCallback onTolak;

  @override
  Widget build(BuildContext context) {
    const gayaLabel = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

    // Setujui lebih lebar dan berisi jingga; Tolak bergaris merah.
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: OutlinedButton(
            onPressed: memproses ? null : onTolak,
            style: OutlinedButton.styleFrom(
              foregroundColor: _Ui.danger,
              minimumSize: const Size(0, 50),
              side: BorderSide(
                color: _Ui.danger.withValues(alpha: 0.45),
                width: 1.3,
              ),
              textStyle: gayaLabel,
            ),
            child: const Text('Tolak'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: TombolGradien(
            onPressed: onSetujui,
            memuat: memproses,
            height: 50,
            child: const Text(
              'Setujui Pesanan',
              style: TextStyle(fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }
}

/// Status keputusan: pil berona dengan titik dan label tebal.
/// [ringkas] (baris dashboard) memakai label pendek dan pil lebih kecil.
class _Status extends StatelessWidget {
  const _Status({required this.keputusan, this.ringkas = false});

  final KeputusanSanggar keputusan;
  final bool ringkas;

  @override
  Widget build(BuildContext context) {
    final (warna, latar) = _warnaKeputusan(keputusan);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.symmetric(
        horizontal: ringkas ? 9 : 11,
        vertical: ringkas ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            ringkas ? keputusan.labelPendek : keputusan.label,
            style: TextStyle(
              fontSize: ringkas ? 12 : 13,
              fontWeight: FontWeight.w800,
              color: warna,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Penanda pesanan yang masuk selama layar terbuka.
class _TitikBaru extends StatelessWidget {
  const _TitikBaru();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Baru',
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: _Ui.orange,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Kepala lembar detail: status, tanggal, jam.
class _KepalaDetail extends StatelessWidget {
  const _KepalaDetail({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final hari = item.hariAcara;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Status(keputusan: item.keputusan),
        const SizedBox(height: 10),
        Text(
          hari == null
              ? 'Tanggal belum diatur'
              : DateFormat('EEEE, d MMMM y', 'id_ID').format(hari),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _Ui.ink,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          [
            item.jamTampil,
            if (hari != null) labelRelatifHari(hari),
          ].join(' · '),
          style: const TextStyle(fontSize: 13.5, color: _Ui.inkSoft),
        ),
      ],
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
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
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
                      'Periksa pembayaran, lalu setujui atau tolak.',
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
  const _AksiTeks({
    required this.label,
    required this.onTap,
    this.redup = false,
  });

  final String label;
  final VoidCallback onTap;

  /// Aksi sekunder: abu-abu bergaris bawah, bukan jingga.
  final bool redup;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: redup ? FontWeight.w600 : FontWeight.w700,
            color: redup ? _Ui.inkSoft : _Ui.orange,
            decoration: redup ? TextDecoration.underline : null,
            decorationColor: _Ui.line,
          ),
        ),
      ),
    );
  }
}

/// Isyarat "Detail ›" di tiap pesanan: seluruh baris bisa diketuk
/// untuk melihat lokasi, catatan, dan kontak pemesan.
class _TautanDetail extends StatelessWidget {
  const _TautanDetail({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(4, 2, 0, 2),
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
                  _KepalaDetail(item: item),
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
                  if (catatan.tujuanAcara case final tujuan?)
                    _BarisDetail('Tujuan Acara', tujuan),
                  _BarisDetail(
                    'Paket',
                    'Paket ${item['jumlah_tarian'] ?? '-'} Tarian',
                  ),
                  if (tarian.isNotEmpty) _BarisDetail('Tarian', tarian),
                  _BarisDetail('Lokasi', lokasi.isEmpty ? '—' : lokasi),
                  if (catatan.patokanLokasi case final patokan?)
                    _BarisDetail('Patokan', patokan),
                  if (catatan.penanggungJawabLokasi case final pj?)
                    _BarisDetail('Kontak Lokasi', pj),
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
                child: _TombolKeputusan(
                  memproses: false,
                  onSetujui: onSetujui,
                  onTolak: onTolak,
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

/// Status sinkronisasi real-time di bilah atas: titik + teks.
class _IndikatorSinkron extends StatelessWidget {
  const _IndikatorSinkron({required this.aktif});

  final bool aktif;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: aktif
          ? 'Pesanan baru muncul otomatis'
          : 'Menghubungkan pembaruan otomatis',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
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
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _Ui.inkSoft,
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
// KOMPONEN KURSUS
// ============================================================

class _BarisKursus extends StatelessWidget {
  const _BarisKursus({required this.kursus, required this.onTap});

  final KursusSanggar kursus;
  final VoidCallback onTap;

  static const _ikon = ColoredBox(
    color: _Ui.orangeTint,
    child: Center(
      child: Icon(Icons.school_outlined, size: 22, color: _Ui.orangeDeep),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final k = kursus;
    final foto = k.fotoUrl;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Opacity(
              opacity: k.isAktif ? 1 : 0.45,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox.square(
                  dimension: 46,
                  child: foto == null
                      ? _ikon
                      : Image.network(
                          foto,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _ikon,
                        ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    k.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: k.isAktif ? _Ui.ink : _Ui.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      k.jadwal ?? 'Jadwal belum diatur',
                      if (k.pelatih != null) k.pelatih!,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _Ui.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _rupiah(k.harga),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: k.isAktif ? _Ui.orangeDeep : _Ui.muted,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  k.isAktif ? '${k.durasiBulan} bulan' : 'Disembunyikan',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _Ui.muted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AjakanKursus extends StatelessWidget {
  const _AjakanKursus({required this.onTambah});

  final VoidCallback onTambah;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Buka kelas tari & latihan rutin',
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: _Ui.ink,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Atur nama kelas, pelatih, hari latihan, dan harga. Kelas yang '
          'tampil bisa langsung didaftari pelanggan lewat WhatsApp.',
          style: TextStyle(fontSize: 12.5, color: _Ui.inkSoft, height: 1.45),
        ),
        const SizedBox(height: 16),
        TombolGradien(
          onPressed: onTambah,
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 20),
              SizedBox(width: 8),
              Text('Tambah Kelas'),
            ],
          ),
        ),
      ],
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

/// Ringkasan dashboard: tiga angka status + baris chat, satu permukaan.
class _Ringkasan extends StatelessWidget {
  const _Ringkasan({
    required this.jumlah,
    required this.chatBelumDibaca,
    required this.onStatus,
    required this.onChat,
  });

  final int Function(KeputusanSanggar) jumlah;
  final int chatBelumDibaca;
  final ValueChanged<KeputusanSanggar> onStatus;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    const status = [
      KeputusanSanggar.menunggu,
      KeputusanSanggar.disetujui,
      KeputusanSanggar.selesai,
    ];
    final adaChat = chatBelumDibaca > 0;

    return _Kartu(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                for (final (i, k) in status.indexed) ...[
                  if (i > 0)
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      indent: 16,
                      endIndent: 16,
                      color: _Ui.line,
                    ),
                  Expanded(
                    child: InkWell(
                      onTap: () => onStatus(k),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 18, 12, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${jumlah(k)}',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                                color:
                                    k == KeputusanSanggar.menunggu &&
                                        jumlah(k) > 0
                                    ? _Ui.orangeDeep
                                    : _Ui.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              k.labelPendek,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: _Ui.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: _Ui.line),
          InkWell(
            onTap: onChat,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Chat Pelanggan',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: _Ui.ink,
                      ),
                    ),
                  ),
                  Text(
                    adaChat
                        ? '$chatBelumDibaca belum dibaca'
                        : 'Tidak ada pesan baru',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: adaChat ? FontWeight.w700 : FontWeight.w400,
                      color: adaChat ? _Ui.orangeDeep : _Ui.muted,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: _Ui.muted,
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

/// Tab teks bergaris bawah (bukan pil). [rata] membagi lebar sama rata.
class _TabTeks<T> extends StatelessWidget {
  const _TabTeks({
    required this.pilihan,
    required this.label,
    required this.jumlah,
    required this.terpilih,
    required this.onPilih,
    this.rata = false,
  });

  final List<T> pilihan;
  final String Function(T) label;
  final int Function(T) jumlah;
  final T terpilih;
  final ValueChanged<T> onPilih;
  final bool rata;

  @override
  Widget build(BuildContext context) {
    Widget tab(T s) => InkWell(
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
              label(s),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: s == terpilih ? FontWeight.w800 : FontWeight.w600,
                color: s == terpilih ? _Ui.ink : _Ui.inkSoft,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(width: 7),
            _LencanaJumlah(jumlah(s), aktif: s == terpilih),
          ],
        ),
      ),
    );

    return Container(
      height: 50,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _Ui.line)),
      ),
      child: rata
          ? Row(children: [for (final s in pilihan) Expanded(child: tab(s))])
          : ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [for (final s in pilihan) tab(s)],
            ),
    );
  }
}

/// Angka penghitung di tab/saringan: jingga bila [aktif].
class _LencanaJumlah extends StatelessWidget {
  const _LencanaJumlah(this.jumlah, {required this.aktif});

  final int jumlah;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      constraints: const BoxConstraints(minWidth: 22),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: aktif ? _Ui.orange : _Ui.line,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        jumlah > 99 ? '99+' : '$jumlah',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          height: 1,
          color: aktif ? Colors.white : _Ui.inkSoft,
        ),
      ),
    );
  }
}

/// Saringan status: pil bergaris; yang terpilih berona jingga. Angka
/// "Menunggu" tetap jingga selama masih ada yang perlu diputuskan.
class _PilihanStatus extends StatelessWidget {
  const _PilihanStatus({
    required this.pilihan,
    required this.jumlah,
    required this.terpilih,
    required this.onPilih,
  });

  final List<SaringanPesanan> pilihan;
  final int Function(SaringanPesanan) jumlah;
  final SaringanPesanan terpilih;
  final ValueChanged<SaringanPesanan> onPilih;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          for (final s in pilihan)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () => onPilih(s),
                borderRadius: BorderRadius.circular(30),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s == terpilih ? _Ui.orangeTint : Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: s == terpilih ? _Ui.orange : _Ui.line,
                      width: s == terpilih ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: s == terpilih
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: s == terpilih ? _Ui.orangeDeep : _Ui.ink,
                        ),
                      ),
                      const SizedBox(width: 7),
                      _LencanaJumlah(
                        jumlah(s),
                        aktif:
                            s == terpilih ||
                            (s == SaringanPesanan.menunggu && jumlah(s) > 0),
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
}

/// Kepala kelompok hari pesan di Pesanan Terbaru.
class _KepalaKelompok extends StatelessWidget {
  const _KepalaKelompok({required this.judul, this.keterangan});

  final String judul;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              judul,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _Ui.ink,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (keterangan != null)
            Text(
              keterangan!,
              style: const TextStyle(fontSize: 12.5, color: _Ui.muted),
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
