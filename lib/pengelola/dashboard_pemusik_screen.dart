import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/kelola_produk_pemusik_screen.dart';
import '../auth/login_screen.dart';
import '../screens/detail_pemusik_screen.dart';
import '../screens/edit_pemusik_screen.dart';
import '../services/auth_service.dart';
import '../widgets/dashboard_ui.dart' show KerangkaDashboard;
import '../widgets/gambar_jaringan.dart';
import '../widgets/rute_ringan.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// DASHBOARD PENGELOLA PEMUSIK (Admin Pemusik)
// ============================================================
//
// Untuk akun pemusik (user_roles.role = 'pemusik', migrasi
// 20261016000500). Pemusik yang dikelola selalu diambil dari server
// (AuthService.pemusikKelolaan), dan RLS membatasi perubahan ke
// pemusik itu. Dari sini pengelola membuka form profil lengkap
// (EditPemusikScreen) serta CRUD karya & jasa (KelolaProdukPemusikScreen)
// yang sama dengan yang dipakai Admin Pusat.
// ============================================================

class DashboardPemusikScreen extends StatefulWidget {
  const DashboardPemusikScreen({super.key, this.pemusikId});

  /// Pemusik yang baru saja didaftarkan (id balikan RPC
  /// daftar_pengelola_pemusik): langsung dimuat tanpa mencari peran
  /// lebih dulu. null = cari lewat AuthService.pemusikKelolaan. Perubahan
  /// data tetap dibatasi RLS ke pemusik kelolaan akun ini.
  final String? pemusikId;

  @override
  State<DashboardPemusikScreen> createState() => _DashboardPemusikScreenState();
}

class _DashboardPemusikScreenState extends State<DashboardPemusikScreen> {
  static const orange = Color(0xFFE87519);
  static const orangeTint = Color(0xFFFFF3E8);
  static const ink = Color(0xFF1F1A16);
  static const inkSoft = Color(0xFF6B625B);
  static const canvas = Color(0xFFFAF8F6);
  static const line = Color(0xFFEFE9E3);

  /// Kolom yang dihitung untuk "Kelengkapan profil".
  static const _kolomProfil = [
    'nama_panggung',
    'kontak_wa',
    'email',
    'alamat_lengkap',
    'organisasi',
    'link_instagram',
    'genre_musik',
    'alat_musik',
    'layanan',
    'deskripsi_biografi',
    'prestasi_penghargaan',
    'pengalaman_berkesenian',
  ];

  final _supabase = Supabase.instance.client;
  final _auth = AuthService();

  bool loading = true;
  bool aksesDitolak = false;
  String? galat;
  Map<String, dynamic>? pemusik;
  int jumlahKarya = 0;

  @override
  void initState() {
    super.initState();
    _muat(awal: true);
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

      final (row, karya) = await (
        _supabase.from('pemusik').select('*').eq('id', id).single(),
        // Jumlah saja (head/count), bukan seluruh baris karya.
        _supabase.from('pemusik_karya').count().eq('pemusik_id', id),
      ).wait;

      if (!mounted) return;
      await tungguTransisiMasuk(context);
      if (!mounted) return;
      setState(() {
        pemusik = Map<String, dynamic>.from(row);
        jumlahKarya = karya;
        aksesDitolak = false;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        galat = pesanGalatUmum(e);
        loading = false;
      });
    }
  }

  String get _id => pemusik!['id'].toString();

  String get _nama {
    final nama = pemusik?['nama_musisi']?.toString().trim() ?? '';
    return nama.isEmpty ? tr('Pemusik', 'Musician') : nama;
  }

  Future<void> _bukaProfil() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            EditPemusikScreen(pemusik: pemusik, modePengelola: true),
      ),
    );
    await _muat();
  }

  Future<void> _bukaKarya() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            KelolaProdukPemusikScreen(pemusikId: _id, namaPemusik: _nama),
      ),
    );
    await _muat();
  }

  Future<void> _bukaHalamanPublik() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DetailPemusikScreen(pemusik: pemusik!)),
    );
  }

  Future<void> _keluar() async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Keluar dari dashboard?', 'Sign out of the dashboard?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: inkSoft),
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

  bool _terisi(dynamic nilai) {
    if (nilai == null) return false;
    if (nilai is List) return nilai.isNotEmpty;
    return nilai.toString().trim().isNotEmpty;
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: ink,
        title: Text(
          tr('Dashboard Pemusik', 'Musician Dashboard'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: tr('Muat ulang', 'Reload'),
            onPressed: loading ? null : _muat,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: tr('Keluar', 'Sign Out'),
            onPressed: _keluar,
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 4),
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
              color: orange,
              onRefresh: _muat,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
                children: [
                  _kartuProfil(),
                  const SizedBox(height: 14),
                  _kelengkapan(),
                  const SizedBox(height: 20),
                  _menu(
                    Icons.edit_note_rounded,
                    tr('Profil Lengkap', 'Full Profile'),
                    tr(
                      'Kontak, media sosial, genre, alat musik, layanan, '
                          'prestasi, pengalaman, dan biografi.',
                      'Contact, social media, genres, instruments, services, achievements, experience and biography.',
                    ),
                    _bukaProfil,
                  ),
                  _menu(
                    Icons.library_music_outlined,
                    tr('Karya & Jasa Musik', 'Music Works & Services'),
                    tr(
                      '$jumlahKarya item di etalase · tambah, ubah, hapus, '
                          'dan unggah foto sampul.',
                      '$jumlahKarya items in the showcase · add, edit, delete and upload cover photos.',
                    ),
                    _bukaKarya,
                  ),
                  _menu(
                    Icons.visibility_outlined,
                    tr('Lihat Halaman Publik', 'View Public Page'),
                    tr(
                      'Tampilan profil Anda di katalog pelanggan.',
                      'How your profile appears in the customer catalog.',
                    ),
                    _bukaHalamanPublik,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _kartuProfil() {
    final p = pemusik!;
    final foto = p['foto_url']?.toString().trim() ?? '';
    final panggung = p['nama_panggung']?.toString().trim() ?? '';
    final organisasi = p['organisasi']?.toString().trim() ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 72,
              height: 72,
              child: foto.isNotEmpty
                  ? GambarJaringan(foto, saatGagal: _fotoKosong())
                  : _fotoKosong(),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _nama,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (panggung.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '“$panggung”',
                    style: const TextStyle(
                      color: inkSoft,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                if (organisasi.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    organisasi,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: inkSoft, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fotoKosong() => Container(
    color: orangeTint,
    child: const Icon(Icons.music_note_rounded, color: orange, size: 30),
  );

  Widget _kelengkapan() {
    final p = pemusik!;
    final terisi = _kolomProfil.where((k) => _terisi(p[k])).length;
    final rasio = terisi / _kolomProfil.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Kelengkapan profil', 'Profile completeness'),
                  style: const TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${(rasio * 100).round()}%',
                style: const TextStyle(
                  color: orange,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: rasio,
              minHeight: 8,
              color: orange,
              backgroundColor: orangeTint,
            ),
          ),
          if (terisi < _kolomProfil.length) ...[
            const SizedBox(height: 8),
            Text(
              tr(
                '$terisi dari ${_kolomProfil.length} bagian terisi. Profil '
                    'yang lengkap lebih mudah ditemukan pelanggan.',
                '$terisi of ${_kolomProfil.length} sections filled. A complete profile is easier for customers to find.',
              ),
              style: const TextStyle(color: inkSoft, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _menu(
    IconData ikon,
    String judul,
    String keterangan,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: line),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: orangeTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(ikon, color: orange),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        judul,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        keterangan,
                        style: const TextStyle(
                          color: inkSoft,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: inkSoft),
              ],
            ),
          ),
        ),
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
            Icon(ikon, size: 48, color: orange),
            const SizedBox(height: 14),
            Text(
              judul,
              style: const TextStyle(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isi,
              textAlign: TextAlign.center,
              style: const TextStyle(color: inkSoft, height: 1.5),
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
                foregroundColor: orange,
                side: const BorderSide(color: orange),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
