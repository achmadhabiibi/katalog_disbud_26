import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/kelola_produk_pemusik_screen.dart';
import '../auth/login_screen.dart';
import '../chat/chat_inbox_screen.dart';
import '../screens/detail_pemusik_screen.dart';
import '../screens/edit_pemusik_screen.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/pesanan_pemusik_service.dart';
import '../services/pesanan_sanggar_service.dart'
    show KeputusanSanggar, PesananSanggarX;
import '../theme/app_theme.dart';
import '../utils/etalase_pemusik.dart';
import '../utils/harga.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/rute_ringan.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';
import 'pesanan_pemusik_screen.dart';

// ============================================================
// DASHBOARD PENGELOLA PEMUSIK (Admin Pemusik)
// ============================================================
//
// Untuk akun pemusik (user_roles.role = 'pemusik', migrasi
// 20261016000500). Semua data dimuat lewat id pemusik kelolaan
// (user_roles.pemusik_id, AuthService.pemusikKelolaan), bukan id akun:
// tabel pemusik & pemusik_karya tidak menyimpan user_id. RLS membatasi
// perubahan ke pemusik itu.
//
// Susunannya sama dengan Dashboard Sanggar: hero, kelengkapan profil,
// ringkasan, etalase karya & jasa, lalu menu kelola (profil, karya &
// jasa, pesanan & booking, halaman publik). Etalase memakai daftar yang
// sama dengan halaman publik (etalasePemusik): bila belum ada karya
// tersimpan, jasa otomatis dari alat musik ikut tampil dan dihitung.
// ============================================================

class DashboardPemusikScreen extends StatefulWidget {
  const DashboardPemusikScreen({super.key, this.pemusikId});

  /// Pemusik kelolaan yang sudah diketahui pemanggil (mis. menu "Kelola
  /// Pemusik" di Profil): langsung dimuat tanpa mencari peran lebih dulu.
  /// null = cari lewat AuthService.pemusikKelolaan. Perubahan data tetap
  /// dibatasi RLS ke pemusik kelolaan akun ini.
  final String? pemusikId;

  @override
  State<DashboardPemusikScreen> createState() => _DashboardPemusikScreenState();
}

class _DashboardPemusikScreenState extends State<DashboardPemusikScreen> {
  final _supabase = Supabase.instance.client;
  final _auth = AuthService();

  bool loading = true;
  bool aksesDitolak = false;
  String? galat;
  Map<String, dynamic>? pemusik;

  /// Baris pemusik_karya tersimpan, urut seperti di halaman publik.
  List<Map<String, dynamic>> karya = [];

  List<Map<String, dynamic>> pesanan = [];
  String? galatPesanan;

  /// Pesan pelanggan yang belum dibaca; diperbarui real-time.
  int chatBelumDibaca = 0;
  RealtimeChannel? _chatChannel;

  @override
  void initState() {
    super.initState();
    _muat(awal: true);
  }

  @override
  void dispose() {
    ChatService.berhenti(_chatChannel);
    super.dispose();
  }

  /// [awal]: dipanggil dari initState. Query (termasuk RPC
  /// pemusik_kelolaan_saya bila perlu) langsung berjalan, tetapi hasilnya
  /// baru diterapkan setelah transisi masuk dari layar login tuntas;
  /// selama itu tampil kerangka statis.
  Future<void> _muat({bool awal = false}) async {
    if (!mounted) return;
    void mulai() {
      loading = pemusik == null;
      galat = null;
    }

    if (awal) {
      mulai();
    } else {
      setState(mulai);
    }

    try {
      final id =
          widget.pemusikId ??
          (await _auth.pemusikKelolaan())?['id']?.toString();
      if (id == null) {
        if (!mounted) return;
        await tungguTransisiMasuk(context);
        if (!mounted) return;
        setState(() {
          aksesDitolak = true;
          loading = false;
        });
        return;
      }

      final (row, daftarKarya, hasilPesanan) = await (
        _supabase.from('pemusik').select('*').eq('id', id).single(),
        _supabase
            .from('pemusik_karya')
            .select()
            .eq('pemusik_id', id)
            .order('urutan', ascending: true),
        _muatPesanan(id),
      ).wait;

      if (!mounted) return;
      await tungguTransisiMasuk(context);
      if (!mounted) return;
      setState(() {
        pemusik = Map<String, dynamic>.from(row);
        karya = List<Map<String, dynamic>>.from(daftarKarya);
        pesanan = hasilPesanan.$1;
        galatPesanan = hasilPesanan.$2;
        aksesDitolak = false;
        loading = false;
      });
      await _hitungChat(id);
      _chatChannel ??= ChatService.dengarPercakapan(
        pemakai: 'dashboard-pemusik',
        kolom: 'pemusik_id',
        nilai: id,
        onBerubah: () => _hitungChat(id),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        galat = pesanGalatUmum(e);
        loading = false;
      });
    }
  }

  /// Pesan pelanggan yang belum dibaca (migrasi chat pemusik belum
  /// dijalankan = tetap 0).
  Future<void> _hitungChat(String id) async {
    try {
      final jumlah = await ChatService.belumDibacaPemusik(id);
      if (mounted) setState(() => chatBelumDibaca = jumlah);
    } catch (e) {
      debugPrint('[DashboardPemusik] chat: $e');
    }
  }

  /// Pesanan dimuat terpisah: bila gagal (mis. migrasi RLS pesanan
  /// pemusik belum dijalankan), profil & etalase tetap bisa dikelola.
  Future<(List<Map<String, dynamic>>, String?)> _muatPesanan(String id) async {
    try {
      return (await PesananPemusikService.muat(id), null);
    } catch (e) {
      debugPrint('[DashboardPemusik] pesanan: $e');
      return (const <Map<String, dynamic>>[], pesanGalatUmum(e));
    }
  }

  String get _id => pemusik!['id'].toString();

  String get _nama {
    final nama = pemusik?['nama_musisi']?.toString().trim() ?? '';
    return nama.isEmpty ? tr('Pemusik', 'Musician') : nama;
  }

  /// Daftar yang tampil di halaman publik (karya, atau jasa otomatis).
  List<Map<String, dynamic>> get _etalase => etalasePemusik(karya, pemusik!);

  int _jumlah(KeputusanSanggar k) =>
      pesanan.where((i) => i.keputusan == k).length;

  Future<void> _buka(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _muat();
  }

  void _bukaProfil() =>
      _buka(EditPemusikScreen(pemusik: pemusik, modePengelola: true));

  void _bukaKarya() =>
      _buka(KelolaProdukPemusikScreen(pemusikId: _id, namaPemusik: _nama));

  void _bukaPesanan([KeputusanSanggar? saringan]) => _buka(
    PesananPemusikScreen(
      pemusikId: _id,
      namaPemusik: _nama,
      saringanAwal: saringan,
    ),
  );

  void _bukaHalamanPublik() => _buka(DetailPemusikScreen(pemusik: pemusik!));

  Future<void> _keluar() async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Keluar dari dashboard?', 'Sign out of the dashboard?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
            child: Text(tr('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Keluar', 'Sign Out')),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;

    await _auth.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        actions: [
          TextButton(onPressed: _keluar, child: Text(tr('Keluar', 'Sign Out'))),
          const SizedBox(width: 8),
        ],
      ),
      body: loading
          ? const KerangkaDashboard()
          : aksesDitolak
          ? _pesan(
              Icons.lock_outline_rounded,
              tr('Akses ditolak', 'Access denied'),
              tr(
                'Dashboard ini khusus pengelola pemusik. Akun ini belum '
                    'ditautkan ke data pemusik mana pun; hubungi Admin Dinas.',
                'This dashboard is for musician managers only. This account is not linked to any musician yet; contact the Culture Office admin.',
              ),
            )
          : galat != null
          ? _pesan(
              Icons.cloud_off_rounded,
              tr('Gagal memuat data', 'Failed to load data'),
              galat!,
            )
          : RefreshIndicator(
              color: AppColors.orange,
              onRefresh: _muat,
              child: _isi(),
            ),
    );
  }

  Widget _isi() {
    final p = pemusik!;
    final panggung = p['nama_panggung']?.toString().trim() ?? '';
    final wilayah = p['wilayah']?.toString().trim() ?? '';
    final etalase = _etalase;
    final otomatis = karya.isEmpty;
    final kelengkapan = KelengkapanPemusik.dari(p, jumlahKarya: karya.length);

    return LayoutBuilder(
      builder: (context, box) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: paddingDashboard(box.maxWidth, atas: 4, bawah: 40),
        children: [
          HeroDashboard(
            label: tr('Dashboard Pemusik', 'Musician Dashboard'),
            judul: _nama,
            subjudul: [
              if (panggung.isNotEmpty) '“$panggung”',
              if (wilayah.isNotEmpty) wilayah,
            ].join(' · '),
            lencana: ChipHero(tr('Mitra Disbud', 'Disbud Partner')),
          ),

          // ── Pesan & chat masuk ──
          JudulBagianDashboard(
            tr('Pesan & Chat Masuk', 'Messages & Chats'),
            keterangan: tr(
              'Balas cepat agar pelanggan jadi memesan',
              'Reply quickly so customers go ahead and book',
            ),
          ),
          _kartuChat(),

          // ── Kelengkapan profil (hilang setelah 100%) ──
          if (kelengkapan.persen < 100) ...[
            JudulBagianDashboard(
              tr('Kelengkapan Profil', 'Profile Completeness'),
              keterangan: tr(
                'Profil lengkap lebih mudah ditemukan pelanggan',
                'A complete profile is easier for customers to find',
              ),
            ),
            _kelengkapan(kelengkapan),
          ],

          // ── Ringkasan ──
          JudulBagianDashboard(tr('Ringkasan', 'Summary')),
          GridKpi(
            kartu: [
              KartuKpi(
                ikon: Icons.library_music_rounded,
                gradien: GradienDashboard.emas,
                label: tr('Karya & Jasa', 'Works & Services'),
                nilai: '${etalase.length}',
                keterangan: otomatis
                    ? tr('Jasa otomatis dari alat musik', 'Automatic services')
                    : tr('Tampil di halaman publik', 'Shown on public page'),
                onTap: _bukaKarya,
              ),
              KartuKpi(
                ikon: Icons.receipt_long_rounded,
                gradien: GradienDashboard.jingga,
                label: tr('Pesanan Masuk', 'Orders Received'),
                nilai: galatPesanan == null ? '${pesanan.length}' : '–',
                keterangan: tr('Semua pesanan', 'All orders'),
                onTap: _bukaPesanan,
              ),
              KartuKpi(
                ikon: Icons.hourglass_top_rounded,
                gradien: GradienDashboard.terakota,
                label: tr('Menunggu', 'Pending'),
                nilai: galatPesanan == null
                    ? '${_jumlah(KeputusanSanggar.menunggu)}'
                    : '–',
                keterangan: tr('Belum diputuskan', 'Awaiting decision'),
                onTap: () => _bukaPesanan(KeputusanSanggar.menunggu),
              ),
              KartuKpi(
                ikon: Icons.check_circle_rounded,
                gradien: GradienDashboard.sage,
                label: tr('Selesai', 'Completed'),
                nilai: galatPesanan == null
                    ? '${_jumlah(KeputusanSanggar.selesai)}'
                    : '–',
                keterangan: tr('Pentas selesai', 'Performances done'),
                onTap: () => _bukaPesanan(KeputusanSanggar.selesai),
              ),
            ],
          ),

          // ── Etalase karya & jasa ──
          JudulBagianDashboard(
            tr('Karya & Jasa Musik', 'Music Works & Services'),
            keterangan: otomatis
                ? tr(
                    'Belum ada karya tersimpan · tampil otomatis',
                    'No saved works yet · shown automatically',
                  )
                : tr(
                    '${etalase.length} item di halaman publik',
                    '${etalase.length} items on the public page',
                  ),
            aksi: tr('Kelola semua', 'Manage all'),
            onAksi: _bukaKarya,
          ),
          KartuDashboard(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              children: [
                for (var i = 0; i < etalase.length && i < 4; i++) ...[
                  if (i > 0) const Divider(height: 1, color: AppColors.line),
                  _BarisKarya(item: etalase[i], onTap: _bukaKarya),
                ],
                if (etalase.length > 4) ...[
                  const Divider(height: 1, color: AppColors.line),
                  InkWell(
                    onTap: _bukaKarya,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: Text(
                          tr(
                            '+${etalase.length - 4} lainnya',
                            '+${etalase.length - 4} more',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.orangeDeep,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Kelola ──
          JudulBagianDashboard(tr('Kelola Pemusik', 'Manage Musician')),
          KartuDashboard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _MenuRow(
                  ikon: Icons.person_outline_rounded,
                  judul: tr('Profil Lengkap', 'Full Profile'),
                  keterangan: tr(
                    'Nama, wilayah, kontak, genre, alat musik, layanan, '
                        'dan biografi',
                    'Name, region, contact, genres, instruments, services '
                        'and biography',
                  ),
                  onTap: _bukaProfil,
                ),
                _MenuRow(
                  ikon: Icons.library_music_outlined,
                  judul: tr('Karya & Jasa Musik', 'Music Works & Services'),
                  keterangan: otomatis
                      ? tr(
                          '${etalase.length} jasa otomatis · simpan untuk '
                              'mengatur harga & foto',
                          '${etalase.length} automatic services · save them '
                              'to set prices & photos',
                        )
                      : tr(
                          '${karya.length} item · tambah, ubah, hapus, dan '
                              'unggah foto sampul',
                          '${karya.length} items · add, edit, delete and '
                              'upload cover photos',
                        ),
                  onTap: _bukaKarya,
                ),
                _MenuRow(
                  ikon: Icons.event_note_outlined,
                  judul: tr('Pesanan & Booking', 'Orders & Bookings'),
                  keterangan: galatPesanan != null
                      ? tr('Pesanan belum bisa dimuat', 'Orders unavailable')
                      : pesanan.isEmpty
                      ? tr('Belum ada pesanan masuk', 'No orders yet')
                      : tr(
                          '${pesanan.length} pesanan · '
                              '${_jumlah(KeputusanSanggar.menunggu)} menunggu',
                          '${pesanan.length} orders · '
                              '${_jumlah(KeputusanSanggar.menunggu)} pending',
                        ),
                  onTap: _bukaPesanan,
                ),
                _MenuRow(
                  ikon: Icons.visibility_outlined,
                  judul: tr('Lihat Halaman Publik', 'View Public Page'),
                  keterangan: tr(
                    'Tampilan profil Anda di katalog pelanggan',
                    'How your profile appears in the customer catalog',
                  ),
                  terakhir: true,
                  onTap: _bukaHalamanPublik,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _bukaChat() => _buka(ChatInboxScreen(pemusikId: _id));

  /// Jumlah pesan belum dibaca + tombol ke kotak masuk chat pemusik.
  Widget _kartuChat() {
    final ada = chatBelumDibaca > 0;
    return KartuDashboard(
      onTap: _bukaChat,
      warnaGaris: ada ? AppColors.orange.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IkonGradien(
                Icons.chat_bubble_rounded,
                gradien: ada ? GradienDashboard.jingga : GradienDashboard.sage,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ada
                          ? tr(
                              '$chatBelumDibaca pesan belum dibaca',
                              '$chatBelumDibaca unread messages',
                            )
                          : tr('Tidak ada pesan baru', 'No new messages'),
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ada
                          ? tr(
                              'Pelanggan menunggu balasan Anda',
                              'Customers are waiting for your reply',
                            )
                          : tr(
                              'Pertanyaan pelanggan muncul di sini',
                              'Customer questions appear here',
                            ),
                      style: const TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (ada)
                Container(
                  constraints: const BoxConstraints(minWidth: 26),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.orange,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    chatBelumDibaca > 99 ? '99+' : '$chatBelumDibaca',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _bukaChat,
            icon: const Icon(Icons.forum_outlined, size: 18),
            label: Text(tr('Buka Chat', 'Open Chats')),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.orange,
              minimumSize: const Size(0, 44),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kelengkapan(KelengkapanPemusik k) {
    final belum = k.belumTerisi;
    return KartuDashboard(
      onTap: _bukaProfil,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(
                    '${k.terisi} dari ${k.total} bagian terisi',
                    '${k.terisi} of ${k.total} sections filled',
                  ),
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${k.persen}%',
                style: const TextStyle(
                  color: AppColors.orange,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: k.rasio,
              minHeight: 8,
              color: AppColors.orange,
              backgroundColor: AppColors.orangeTint,
            ),
          ),
          if (belum.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              tr('Belum diisi:', 'Not filled yet:'),
              style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final label in belum)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.orangeTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.orangeDeep,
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

  Widget _pesan(IconData ikon, String judul, String isi) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, size: 48, color: AppColors.orange),
            const SizedBox(height: 14),
            Text(
              judul,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isi,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.inkSoft, height: 1.5),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: aksesDitolak ? _keluar : _muat,
              icon: Icon(
                aksesDitolak ? Icons.logout_rounded : Icons.refresh_rounded,
              ),
              label: Text(
                aksesDitolak
                    ? tr('Keluar', 'Sign Out')
                    : tr('Coba lagi', 'Retry'),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.orange,
                side: const BorderSide(color: AppColors.orange),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

/// Satu karya / jasa di etalase dashboard: kategori, judul, harga.
class _BarisKarya extends StatelessWidget {
  const _BarisKarya({required this.item, required this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final jenis = item['jenis_karya']?.toString().trim().toLowerCase() ?? '';
    final kategori = jenis == 'musik' || jenis == 'karya'
        ? tr('Karya Musik', 'Music Work')
        : tr('Jasa Musik', 'Music Service');
    final harga = hargaValid(item['harga']);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      kategori,
                      if (jasaOtomatis(item)) tr('Otomatis', 'Automatic'),
                    ].join(' · ').toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.orange,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item['judul_karya']?.toString() ?? '-',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              harga == null
                  ? tr('Harga bawaan', 'Default price')
                  : IndonesianCurrencyFormatter.format(harga),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: harga == null ? AppColors.muted : AppColors.orangeDeep,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Baris menu "Kelola", sama dengan Dashboard Sanggar (plus ikon).
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.terakhir = false,
  });

  final IconData ikon;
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
              : const Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Icon(ikon, size: 22, color: AppColors.orange),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    keterangan,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
