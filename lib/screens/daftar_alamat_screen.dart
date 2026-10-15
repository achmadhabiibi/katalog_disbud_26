import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../l10n/localized_text.dart';
import '../models/alamat_user.dart';
import '../services/alamat_service.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/rute_ringan.dart';
import 'form_alamat_screen.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// DAFTAR ALAMAT ACARA
// ============================================================
//
// Dua cara buka:
//   * Profil > Alamat & Lokasi: kelola (tambah, ubah, hapus, jadikan
//     utama). Ketuk kartu = ubah.
//   * Checkout > Ubah ([pilih] = true): ketuk kartu = pilih, layar
//     ditutup dan AlamatUser dikembalikan ke Checkout. Alamat baru
//     yang ditambahkan dari sini langsung terpilih.
// ============================================================

class DaftarAlamatScreen extends StatefulWidget {
  const DaftarAlamatScreen({super.key, this.pilih = false, this.terpilihId});

  final bool pilih;

  /// Alamat yang sedang dipakai Checkout (ditandai).
  final String? terpilihId;

  @override
  State<DaftarAlamatScreen> createState() => _DaftarAlamatScreenState();
}

class _DaftarAlamatScreenState extends State<DaftarAlamatScreen> {
  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF6B7280);
  static const _garis = Color(0xFFE5E7EB);
  static const _latar = Color(0xFFF7F7F8);
  static const _oranye = TombolGradien.warnaAwal;
  static const _hijau = Color(0xFF16A34A);
  static const _merah = Color(0xFFDC2626);

  final _cari = TextEditingController();
  String _teksCariTerakhir = '';

  List<AlamatUser> _alamat = [];
  bool _memuat = true;
  Object? _galat;

  @override
  void initState() {
    super.initState();
    // Saring ulang hanya bila teks berubah (bukan saat kursor bergeser).
    _cari.addListener(() {
      if (_cari.text == _teksCariTerakhir) return;
      _teksCariTerakhir = _cari.text;
      setState(() {});
    });
    _muat();
  }

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    final memuat = _alamat.isEmpty;
    if (_memuat != memuat || _galat != null) {
      setState(() {
        _memuat = memuat;
        _galat = null;
      });
    }
    try {
      final data = await AlamatService.muat();
      // Daftar dibangun setelah transisi masuk selesai, bukan di tengahnya.
      if (!mounted) return;
      await tungguTransisiMasuk(context);
      if (!mounted) return;
      setState(() {
        _alamat = data;
        _memuat = false;
      });
    } catch (e) {
      debugPrint('[Alamat] muat gagal: $e');
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = e;
      });
    }
  }

  Future<void> _bukaForm([AlamatUser? awal]) async {
    final hasil = await Navigator.push<AlamatUser>(
      context,
      ruteRingan((_) => FormAlamatScreen(awal: awal)),
    );
    if (!mounted || hasil == null) return;

    // Dari Checkout, alamat yang baru ditambahkan langsung dipakai.
    if (widget.pilih && awal == null) {
      Navigator.pop(context, hasil);
      return;
    }
    _info(
      awal == null
          ? t(context, 'Alamat ditambahkan', 'Address added')
          : t(context, 'Alamat diperbarui', 'Address updated'),
    );
    await _muat();
  }

  Future<void> _jadikanUtama(AlamatUser a) async {
    try {
      await AlamatService.jadikanUtama(a.id!);
      if (!mounted) return;
      _info(t(context, 'Dijadikan alamat utama', 'Set as main address'));
      await _muat();
    } catch (e) {
      if (!mounted) return;
      _info(
        '${t(context, 'Gagal mengubah alamat utama', 'Could not change main address')}: ${pesanGalatUmum(e)}',
      );
    }
  }

  Future<void> _hapus(AlamatUser a) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t(ctx, 'Hapus alamat ini?', 'Delete this address?')),
        content: Text(a.alamat, maxLines: 3, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t(ctx, 'Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: _merah),
            child: Text(t(ctx, 'Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ya != true) return;

    try {
      await AlamatService.hapus(a.id!);
      if (!mounted) return;
      _info(t(context, 'Alamat dihapus', 'Address deleted'));
      await _muat();
    } catch (e) {
      if (!mounted) return;
      _info(
        '${t(context, 'Alamat gagal dihapus', 'Address could not be deleted')}: ${pesanGalatUmum(e)}',
      );
    }
  }

  void _info(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(pesan)));
  }

  @override
  Widget build(BuildContext context) {
    final tampil = [
      for (final a in _alamat)
        if (a.cocok(_cari.text)) a,
    ];

    return Scaffold(
      backgroundColor: _latar,
      appBar: AppBar(
        backgroundColor: _latar,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: _ink,
        title: Text(
          widget.pilih
              ? t(context, 'Pilih Alamat Acara', 'Choose Event Address')
              : t(context, 'Daftar Alamat', 'Saved Addresses'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          if (_alamat.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: _kolomCari(),
            ),
          Expanded(child: _isi(tampil)),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _garis)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: TombolGradien.ikon(
              onPressed: () => _bukaForm(),
              height: 50,
              width: double.infinity,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(
                t(context, 'Tambah Alamat Baru', 'Add New Address'),
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _kolomCari() {
    return TextField(
      controller: _cari,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: t(
          context,
          'Cari alamat, label, atau penanggung jawab',
          'Search address, label, or contact',
        ),
        hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xFF9CA3AF)),
        prefixIcon: const Icon(Icons.search_rounded, size: 20, color: _muted),
        suffixIcon: _cari.text.isEmpty
            ? null
            : IconButton(
                tooltip: t(context, 'Hapus pencarian', 'Clear search'),
                icon: const Icon(Icons.close_rounded, size: 18, color: _muted),
                onPressed: _cari.clear,
              ),
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _garis),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _garis),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _oranye, width: 1.3),
        ),
      ),
    );
  }

  /// Pesan galat yang bisa dipahami pelanggan; detail teknis cukup
  /// di log.
  String _pesanGalat(Object galat) {
    final tabelBelumAda =
        galat is PostgrestException &&
        (galat.code == 'PGRST205' ||
            galat.code == '42P01' ||
            galat.message.contains('alamat_user'));
    if (tabelBelumAda) {
      return t(
        context,
        'Fitur daftar alamat sedang disiapkan. Coba lagi beberapa saat lagi.',
        'Saved addresses are being set up. Please try again shortly.',
      );
    }
    return t(
      context,
      'Periksa koneksi internetmu, lalu coba lagi.',
      'Check your internet connection, then try again.',
    );
  }

  Widget _isi(List<AlamatUser> tampil) {
    if (_memuat) {
      return const Center(child: CircularProgressIndicator(color: _oranye));
    }
    if (_galat case final galat?) {
      return _Pesan(
        ikon: Icons.cloud_off_rounded,
        judul: t(
          context,
          'Gagal memuat daftar alamat',
          'Could not load your addresses',
        ),
        pesan: _pesanGalat(galat),
        aksi: t(context, 'Coba Lagi', 'Try Again'),
        onAksi: _muat,
      );
    }
    if (_alamat.isEmpty) {
      return _Pesan(
        ilustrasi: const _IlustrasiKosong(),
        judul: t(context, 'Belum ada alamat acara', 'No event addresses yet'),
        pesan: t(
          context,
          'Simpan gedung, rumah, atau lapangan tempat acaramu. Nanti saat '
              'memesan, kamu tinggal pilih tanpa mengetik ulang.',
          'Save the venues for your events. When ordering, just pick one '
              'instead of typing it again.',
        ),
      );
    }
    if (tampil.isEmpty) {
      return _Pesan(
        ikon: Icons.search_off_rounded,
        judul: t(context, 'Alamat tidak ditemukan', 'No matching address'),
        pesan: t(context, 'Coba kata kunci lain.', 'Try another keyword.'),
      );
    }

    return RefreshIndicator(
      color: _oranye,
      onRefresh: _muat,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: tampil.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _kartu(tampil[i]),
      ),
    );
  }

  Widget _kartu(AlamatUser a) {
    final terpilih = widget.pilih && a.id == widget.terpilihId;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => widget.pilih ? Navigator.pop(context, a) : _bukaForm(a),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: terpilih ? _oranye : const Color(0xFFF0F0F0),
              width: terpilih ? 1.4 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Tag(teks: _namaLabel(a.label)),
                  if (a.isUtama) ...[
                    const SizedBox(width: 6),
                    _Tag(teks: t(context, 'Utama', 'Main'), aksen: true),
                  ],
                  const Spacer(),
                  if (terpilih)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 20,
                        color: _oranye,
                      ),
                    ),
                  _menu(a),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(
                      a.namaPenanggungJawab,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      a.nomorHp,
                      style: const TextStyle(fontSize: 13, color: _muted),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      a.alamat,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: _ink,
                      ),
                    ),
                    if (a.patokan case final patokan?) ...[
                      const SizedBox(height: 4),
                      Text(
                        patokan,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: _muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _TitikPeta(terverifikasi: a.adaTitik),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(AlamatUser a) {
    return PopupMenuButton<String>(
      tooltip: t(context, 'Pilihan', 'Options'),
      icon: const Icon(Icons.more_vert_rounded, size: 20, color: _muted),
      onSelected: (aksi) => switch (aksi) {
        'ubah' => _bukaForm(a),
        'utama' => _jadikanUtama(a),
        'hapus' => _hapus(a),
        _ => null,
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'ubah',
          child: Text(t(ctx, 'Ubah Alamat', 'Edit Address')),
        ),
        if (!a.isUtama)
          PopupMenuItem(
            value: 'utama',
            child: Text(t(ctx, 'Jadikan Alamat Utama', 'Set as Main Address')),
          ),
        PopupMenuItem(
          value: 'hapus',
          child: Text(
            t(ctx, 'Hapus', 'Delete'),
            style: const TextStyle(color: _merah),
          ),
        ),
      ],
    );
  }

  String _namaLabel(String label) => switch (label) {
    'Gedung' => t(context, 'Gedung Acara', 'Event Venue'),
    'Rumah' => t(context, 'Rumah', 'Home'),
    'Kantor' => t(context, 'Kantor', 'Office'),
    'Sanggar' => t(context, 'Sanggar', 'Studio'),
    'Lainnya' => t(context, 'Lainnya', 'Other'),
    _ => label,
  };
}

class _Tag extends StatelessWidget {
  const _Tag({required this.teks, this.aksen = false});

  final String teks;
  final bool aksen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: aksen ? const Color(0xFFFFF1E8) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        teks,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: aksen ? TombolGradien.warnaAkhir : const Color(0xFF4B5563),
        ),
      ),
    );
  }
}

class _TitikPeta extends StatelessWidget {
  const _TitikPeta({required this.terverifikasi});

  final bool terverifikasi;

  @override
  Widget build(BuildContext context) {
    final warna = terverifikasi
        ? _DaftarAlamatScreenState._hijau
        : const Color(0xFF9CA3AF);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          terverifikasi
              ? Icons.where_to_vote_rounded
              : Icons.location_off_outlined,
          size: 15,
          color: warna,
        ),
        const SizedBox(width: 5),
        Text(
          terverifikasi
              ? t(context, 'Titik peta terverifikasi', 'Map pin verified')
              : t(context, 'Belum ada titik peta', 'No map pin yet'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: warna,
          ),
        ),
      ],
    );
  }
}

class _Pesan extends StatelessWidget {
  const _Pesan({
    this.ikon,
    this.ilustrasi,
    required this.judul,
    required this.pesan,
    this.aksi,
    this.onAksi,
  }) : assert(ikon != null || ilustrasi != null);

  final IconData? ikon;
  final Widget? ilustrasi;
  final String judul;
  final String pesan;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    // Bisa digulir: pesan tetap terbaca di layar pendek / saat
    // keyboard pencarian terbuka.
    return LayoutBuilder(
      builder: (context, batas) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: batas.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ilustrasi ??
                      Icon(ikon, size: 44, color: const Color(0xFFD1D5DB)),
                  const SizedBox(height: 18),
                  Text(
                    judul,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Text(
                      pesan,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ),
                  if (aksi != null) ...[
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: onAksi,
                      style: TextButton.styleFrom(
                        foregroundColor: TombolGradien.warnaAwal,
                        textStyle: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      child: Text(aksi!),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ilustrasi daftar alamat kosong: pin jingga di atas "peta" lembut
/// (lingkaran berlapis + garis jalan tipis), tanpa aset gambar.
class _IlustrasiKosong extends StatelessWidget {
  const _IlustrasiKosong();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 148,
      height: 120,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: const BoxDecoration(
              color: Color(0xFFFFF4EC),
              shape: BoxShape.circle,
            ),
          ),
          const Positioned.fill(child: CustomPaint(painter: _JalanTipis())),
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFFFE2CF)),
              boxShadow: [
                BoxShadow(
                  color: TombolGradien.warnaAwal.withValues(alpha: 0.12),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Icon(
              Icons.location_on_rounded,
              size: 38,
              color: TombolGradien.warnaAwal,
            ),
          ),
          // Bayangan kecil di bawah pin.
          Positioned(
            top: 79,
            child: Container(
              width: 16,
              height: 4,
              decoration: BoxDecoration(
                color: TombolGradien.warnaAkhir.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          // Bintik "tempat lain" di sekitar.
          for (final (dx, dy, r) in const [
            (-58.0, -30.0, 4.0),
            (60.0, 18.0, 5.0),
            (-46.0, 38.0, 3.0),
          ])
            Transform.translate(
              offset: Offset(dx, dy),
              child: Container(
                width: r * 2,
                height: r * 2,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFC9A6),
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _JalanTipis extends CustomPainter {
  const _JalanTipis();

  @override
  void paint(Canvas canvas, Size size) {
    final garis = Paint()
      ..color = const Color(0xFFFFD9C2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    final jalan = Path()
      ..moveTo(size.width * 0.08, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.52,
        size.width * 0.94,
        size.height * 0.62,
      )
      ..moveTo(size.width * 0.3, size.height * 0.06)
      ..quadraticBezierTo(
        size.width * 0.36,
        size.height * 0.5,
        size.width * 0.24,
        size.height * 0.95,
      );
    canvas.drawPath(jalan, garis);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
