import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/gambar_jaringan.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../chat/chat_room_screen.dart';
import '../chat/chat_ui.dart' show ChatAvatar;
import '../l10n/localized_text.dart';
import '../models/alamat_user.dart';
import '../models/catatan_pesanan.dart';
import '../models/keranjang_item.dart';
import '../services/layanan_notifikasi.dart';
import '../services/alamat_service.dart';
import '../services/booking_events.dart';
import '../services/chat_service.dart';
import '../services/keranjang_service.dart';
import '../services/whatsapp_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/kembali_ke_atas.dart';
import '../widgets/rute_ringan.dart';
import 'daftar_alamat_screen.dart';
import 'pesanan_berhasil_screen.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// CHECKOUT
// ============================================================
//
// Susunan mengikuti pola checkout marketplace:
//
//   1. Lokasi acara   (dari Pesan Paket / booking; "Ubah" = semua paket)
//   2. Pesanan        (dikelompokkan per sanggar/pemusik)
//   3. Metode bayar   (kartu pilihan bergaya radio)
//   4. Rincian harga  (tepat di atas bilah bawah)
//
// Bilah bawah menempel: total tagihan + tombol "Pesan Sekarang".
// ============================================================

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, this.itemIds});

  /// Item keranjang yang dicentang; null = seluruh keranjang.
  final Set<String>? itemIds;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _service = KeranjangService();

  bool isLoading = true;
  bool isCreatingOrder = false;
  List<KeranjangItem> items = [];

  /// CatatanPesanan.transferBank atau CatatanPesanan.bayarDiTempat.
  String _metodePembayaran = CatatanPesanan.bayarDiTempat;

  // Lokasi acara. Sumber, berurutan:
  //   1. [_alamatDipilih]: dipilih dari Daftar Alamat lewat "Ubah" di
  //      sini, berlaku untuk semua paket di pesanan ini.
  //   2. Lokasi tiap paket yang diisi saat memesan (Pesan Paket /
  //      booking pemusik).
  //   3. Cadangan, hanya untuk paket yang belum punya lokasi: alamat
  //      utama di Daftar Alamat, lalu lokasi default Profil.
  AlamatUser? _alamatDipilih;
  AlamatUser? _alamatUtama;
  String? _lokasiProfil;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  // Keranjang & alamat dimuat SEKARANG, tetapi hasilnya baru di-setState
  // setelah transisi masuk selesai (keduanya digabung Flutter dalam satu
  // frame); animasi buka checkout tidak terganggu rebuild di tengahnya.
  final Completer<void> _transisiSelesai = Completer<void>();
  bool _transisiDipantau = false;

  @override
  void initState() {
    super.initState();
    _loadProfileLocation();
    _segarkanAlamat();
    AlamatService.berubah.addListener(_alamatBerubah);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_transisiDipantau) {
      _transisiDipantau = true;
      tungguTransisiMasuk(context).then((_) {
        if (!_transisiSelesai.isCompleted) _transisiSelesai.complete();
      });
    }
  }

  @override
  void dispose() {
    AlamatService.berubah.removeListener(_alamatBerubah);
    super.dispose();
  }

  void _loadProfileLocation() {
    final metadata = Supabase.instance.client.auth.currentUser?.userMetadata;
    final lokasi = metadata?['lokasi_default'];

    if (lokasi is Map) {
      final alamat = lokasi['alamat']?.toString().trim() ?? '';
      _lokasiProfil = alamat.isEmpty ? null : alamat;
    }
  }

  /// Muat ulang alamat utama dan perbarui alamat yang sedang dipilih.
  /// Dipanggil saat layar dibuka dan setiap kali Daftar Alamat
  /// mengubah sesuatu (tambah, ubah, hapus, ganti alamat utama), jadi
  /// kartu Lokasi Acara selalu sesuai tanpa muat ulang halaman.
  // Perubahan alamat saat checkout tertutup layar lain (Daftar Alamat,
  // Form Alamat, peta) ditunda: tidak ada query + setState checkout di
  // latar selama pelanggan memilih. Disegarkan sekali saat kembali.
  bool _alamatPerluDisegarkan = false;

  void _alamatBerubah() {
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) {
      _segarkanAlamat();
    } else {
      _alamatPerluDisegarkan = true;
    }
  }

  Future<void> _segarkanAlamat() async {
    final utama = await AlamatService.utamaAman();

    AlamatUser? dipilih = _alamatDipilih;
    if (dipilih?.id case final id?) {
      try {
        final semua = await AlamatService.muat();
        // Diubah -> pakai versi terbaru; dihapus -> kembali ke otomatis.
        dipilih = semua.where((a) => a.id == id).firstOrNull;
      } catch (e) {
        debugPrint('[Checkout] alamat terpilih tidak disegarkan: $e');
      }
    }

    await _transisiSelesai.future;
    if (!mounted) return;
    setState(() {
      _alamatUtama = utama;
      _alamatDipilih = dipilih;
    });
  }

  /// Alamat berbeda dari paket-paket di pesanan ini, urut keranjang.
  List<String> get _lokasiPaket =>
      {for (final item in items) ?item.lokasiTerisi}.toList();

  bool get _adaPaketTanpaLokasi =>
      items.any((item) => item.lokasiTerisi == null);

  String? get _lokasiCadangan => _alamatUtama?.alamat ?? _lokasiProfil;

  /// Alamat yang akan dipakai pesanan ini, untuk ditampilkan.
  List<String> get _alamatAcara {
    if (_alamatDipilih case final dipilih?) return [dipilih.alamat];
    final paket = _lokasiPaket;
    final cadangan = _lokasiCadangan;
    return [
      ...paket,
      if (_adaPaketTanpaLokasi && cadangan != null && !paket.contains(cadangan))
        cadangan,
    ];
  }

  /// Alamat tersimpan di balik kartu Lokasi Acara (untuk label,
  /// penanggung jawab, dan patokan): yang dipilih lewat "Ubah", atau
  /// alamat utama bila seluruh pesanan memakai alamat utama (diisi
  /// otomatis di Pesan Paket, atau cadangan untuk paket tanpa lokasi).
  AlamatUser? get _alamatTersimpan {
    if (_alamatDipilih case final dipilih?) return dipilih;
    final alamat = _alamatAcara;
    final utama = _alamatUtama;
    if (utama != null && alamat.length == 1 && alamat.first == utama.alamat) {
      return utama;
    }
    return null;
  }

  /// "Nama · nomor" pemesan yang diisi saat memesan, untuk kartu Lokasi
  /// Acara bila tidak memakai alamat tersimpan; null bila kosong.
  String? get _kontakPemesan {
    for (final item in items) {
      final nama = item.namaPemesan?.trim() ?? '';
      final nomor = item.nomorTelepon?.trim() ?? '';
      if (nama.isEmpty && nomor.isEmpty) continue;
      return [nama, nomor].where((s) => s.isNotEmpty).join(' · ');
    }
    return null;
  }

  /// Setiap paket punya lokasi (sendiri, dipilih, atau cadangan).
  bool get _lokasiLengkap =>
      _alamatDipilih != null ||
      !_adaPaketTanpaLokasi ||
      _lokasiCadangan != null;

  /// Baris catatan untuk tim sanggar/pemusik: patokan dan penanggung
  /// jawab di lokasi (diurai kembali oleh CatatanPesanan).
  static String? _catatanLokasi(AlamatUser? a) {
    if (a == null) return null;
    return [
      if (a.patokan case final patokan?) 'Patokan lokasi: $patokan',
      'Penanggung jawab lokasi: ${a.namaPenanggungJawab} (${a.nomorHp})',
    ].join('\n');
  }

  /// Satu-satunya setState checkout dalam alur "Ubah": setelah pelanggan
  /// memilih (kembali dari Daftar Alamat). Memilih/menggeser peta dan
  /// mengisi formulir alamat tidak menyentuh state layar ini.
  Future<void> _pilihAlamat() async {
    final hasil = await Navigator.push<AlamatUser>(
      context,
      ruteRingan(
        (_) =>
            DaftarAlamatScreen(pilih: true, terpilihId: _alamatTersimpan?.id),
      ),
    );
    if (!mounted) return;
    if (hasil != null) setState(() => _alamatDipilih = hasil);
    if (_alamatPerluDisegarkan) {
      _alamatPerluDisegarkan = false;
      _segarkanAlamat();
    }
  }

  Future<void> _load() async {
    // Dari initState status sudah "memuat".
    if (!isLoading) setState(() => isLoading = true);
    try {
      final data = await _service.getKeranjang();
      final pilihan = widget.itemIds;
      await _transisiSelesai.future;
      if (!mounted) return;
      setState(() {
        items = pilihan == null
            ? data
            : data.where((item) => pilihan.contains(item.id)).toList();
        isLoading = false;
      });
    } catch (e) {
      await _transisiSelesai.future;
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal memuat keranjang', 'Failed to load cart')}: ${pesanGalatUmum(e)}',
          ),
        ),
      );
    }
  }

  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  String formatRupiah(num value) => _rupiah.format(value);

  String _formatTanggal(DateTime tanggal) {
    try {
      return DateFormat(
        'EEE, d MMM y',
        Localizations.localeOf(context).toString(),
      ).format(tanggal);
    } catch (_) {
      return '${tanggal.day}/${tanggal.month}/${tanggal.year}';
    }
  }

  /// "09:00:00" -> "09:00 WIB".
  String? _formatJam(String? waktu) {
    final w = waktu?.trim() ?? '';
    if (w.isEmpty) return null;
    return '${w.length >= 5 ? w.substring(0, 5) : w} WIB';
  }

  List<KeranjangItem> get _itemBerharga =>
      items.where((item) => item.harga > 0).toList();
  int get _jumlahHargaMenunggu => items.length - _itemBerharga.length;
  double get totalHarga => items.fold(0, (sum, item) => sum + item.harga);

  /// Item dikelompokkan per penyedia (sanggar/pemusik/komunitas),
  /// urutan mengikuti keranjang.
  Map<String, List<KeranjangItem>> get _perPenyedia {
    final grup = <String, List<KeranjangItem>>{};
    for (final item in items) {
      final kunci =
          item.sanggarId ??
          item.pemusikId ??
          item.komunitasId ??
          item.namaSanggar;
      grup.putIfAbsent(kunci, () => []).add(item);
    }
    return grup;
  }

  Future<void> _konfirmasiBayarNanti() async {
    if (items.isEmpty || isCreatingOrder) return;

    // Ada paket tanpa lokasi (dan Profil pun kosong): langsung arahkan
    // ke peta, bukan error.
    if (!_lokasiLengkap) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Pilih lokasi acara terlebih dahulu.',
              'Choose the event location first.',
            ),
          ),
        ),
      );
      await _pilihAlamat();
      return;
    }

    setState(() => isCreatingOrder = true);

    try {
      // checkout() membuat pesanan dari item yang ditampilkan (yang
      // dicentang di keranjang), lalu menghapusnya dari keranjang.
      // Pembayaran tidak dilakukan di aplikasi pada tahap ini.
      final result = await _service.checkout(
        lokasiAcara: _alamatDipilih?.alamat,
        catatanLokasi: _catatanLokasi(_alamatDipilih),
        lokasiCadangan: _lokasiCadangan,
        catatanLokasiCadangan: _catatanLokasi(_alamatUtama),
        metodePembayaran: _metodePembayaran,
        itemIds: widget.itemIds,
      );

      BookingEvents.notifyBookingChanged();

      // Pesanan sudah tersimpan: notifikasi lokal, tanpa menunggu dan
      // tanpa bisa menggagalkan alur ini (lihat LayananNotifikasi).
      unawaited(LayananNotifikasi.pesananBerhasilDibuat());

      if (!mounted) return;

      // Layar sukses di atas beranda. Bayar di Tempat: instruksi bayar
      // tunai. Transfer Bank: chat penyedia untuk nomor rekening, lalu
      // unggah bukti di Daftar Transaksi (Riwayat Pesanan).
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => PesananBerhasilScreen(
            pesananGroupId: result['id']?.toString(),
            kodePesanan: result['order_code']?.toString(),
            totalTagihan: (result['total_harga'] as num?) ?? 0,
            bayarDiTempat: _metodePembayaran == CatatanPesanan.bayarDiTempat,
            adaHargaMenyusul: items.any((item) => item.harga <= 0),
            sanggarDipesan: {for (final item in items) ?item.sanggarId},
            pemusikDipesan: {for (final item in items) ?item.pemusikId},
          ),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => isCreatingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal membuat pesanan', 'Failed to create order')}: ${pesanGalatUmum(e)}',
          ),
        ),
      );
    }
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
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.ink,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Text(
          t(context, 'Pembayaran', 'Checkout'),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: AppColors.line),
        ),
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.orange),
            )
          : items.isEmpty
          ? _buildKosong()
          : Column(
              children: [
                Expanded(
                  child: KembaliKeAtas(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                      children: [
                        _buildLokasi(),
                        const SizedBox(height: 26),
                        _JudulBagian(
                          judul: t(context, 'Pesanan Kamu', 'Your Order'),
                          keterangan: t(
                            context,
                            '${items.length} paket',
                            '${items.length} ${items.length == 1 ? 'package' : 'packages'}',
                          ),
                        ),
                        for (final grup in _perPenyedia.values) ...[
                          _buildGrupPenyedia(grup),
                          const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 14),
                        _JudulBagian(
                          judul: t(
                            context,
                            'Metode Pembayaran',
                            'Payment Method',
                          ),
                        ),
                        _buildPembayaran(),
                        const SizedBox(height: 26),
                        _JudulBagian(
                          judul: t(
                            context,
                            'Rincian Pembayaran',
                            'Payment Details',
                          ),
                        ),
                        _buildRincian(),
                      ],
                    ),
                  ),
                ),
                _buildBilahBawah(),
              ],
            ),
    );
  }

  Widget _buildKosong() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: AppColors.orangeTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 32,
                color: AppColors.orangeDeep,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              t(context, 'Keranjang masih kosong', 'Your cart is empty'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              t(
                context,
                'Tambahkan pesanan terlebih dahulu sebelum checkout.',
                'Add an order before checking out.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.inkSoft, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // 1. Lokasi acara
  // ------------------------------------------------------------

  Widget _buildLokasi() {
    final alamat = _alamatAcara;
    final kosong = alamat.isEmpty;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF0F0F0)),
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
              const Icon(
                Icons.location_on_outlined,
                size: 18,
                color: TombolGradien.warnaAwal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t(context, 'Lokasi Acara', 'Event Location'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _Lokasi.teks,
                  ),
                ),
              ),
              TextButton(
                onPressed: _pilihAlamat,
                style: TextButton.styleFrom(
                  foregroundColor: TombolGradien.warnaAwal,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(
                  kosong
                      ? t(context, 'Pilih', 'Choose')
                      : t(context, 'Ubah', 'Change'),
                ),
              ),
            ],
          ),
          Padding(
            // Sejajar dengan judul (lebar ikon pin + jarak).
            padding: const EdgeInsets.only(left: 26, right: 10),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: kosong
                  ? Text(
                      t(
                        context,
                        'Belum ada lokasi acara.',
                        'No event location yet.',
                      ),
                      key: const ValueKey('kosong'),
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: _Lokasi.redup,
                      ),
                    )
                  : Column(
                      key: ValueKey(
                        '${_alamatTersimpan?.id}|${alamat.join('\n')}',
                      ),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_alamatTersimpan case final d?) ...[
                          Text(
                            '${d.label} · ${d.namaPenanggungJawab} · ${d.nomorHp}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _Lokasi.teks,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ] else if (_kontakPemesan case final kontak?) ...[
                          // Lokasi diketik/dipilih di peta saat memesan
                          // (mis. booking pemusik): nama & nomor pemesan.
                          Text(
                            kontak,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _Lokasi.teks,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        for (final (i, a) in alamat.indexed) ...[
                          if (i > 0) const SizedBox(height: 8),
                          Text(
                            a,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: _Lokasi.teks,
                            ),
                          ),
                        ],
                        if (_alamatTersimpan?.patokan case final patokan?) ...[
                          const SizedBox(height: 4),
                          Text(
                            patokan,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: _Lokasi.redup,
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // 2. Pesanan per penyedia
  // ------------------------------------------------------------

  Widget _buildGrupPenyedia(List<KeranjangItem> grup) {
    final pertama = grup.first;
    final nama = _english && (pertama.namaSanggarEn?.trim().isNotEmpty ?? false)
        ? pertama.namaSanggarEn!
        : pertama.namaSanggar;
    final jenis = pertama.sanggarId != null
        ? t(context, 'Sanggar Tari', 'Dance Studio')
        : pertama.pemusikId != null
        ? t(context, 'Pemusik', 'Musician')
        : t(context, 'Komunitas', 'Community');

    return _Kartu(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                ChatAvatar(
                  nama: nama,
                  fotoUrl: pertama.fotoSanggarUrl,
                  ukuran: 34,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        jenis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: AppColors.line),
          for (var i = 0; i < grup.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: AppColors.line,
              ),
            _buildItem(grup[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildItem(KeranjangItem item) {
    final musik = item.pemusikId != null || item.komunitasId != null;
    final judul = musik
        ? (item.namaProduk?.trim().isNotEmpty ?? false)
              ? item.namaProduk!
              : t(context, 'Pemesanan musik', 'Music booking')
        : t(
            context,
            'Paket {n} Tarian',
            'Dance Package · {n} dances',
          ).replaceAll('{n}', item.jumlahTarian.toString());
    final tarian = item.tarian
        .map(
          (tr) => _english && (tr.namaTarianEn?.trim().isNotEmpty ?? false)
              ? tr.namaTarianEn!
              : tr.namaTarian,
        )
        .where((nama) => nama.trim().isNotEmpty)
        .join(', ');
    final foto = (item.fotoProdukUrl?.trim().isNotEmpty ?? false)
        ? item.fotoProdukUrl
        : item.fotoSanggarUrl;

    // Catatan item membawa tujuan acara dan, untuk paket multi-tarian,
    // jam tiap tarian ("Jam Tarian 1: 19:00"); selebihnya satu jam acara.
    final catatan = CatatanPesanan.urai(item.catatan);
    final jamTarian = catatan.jamTarian
        .map((j) => j.split('·').last.trim())
        .where((j) => j.isNotEmpty)
        .toList();
    final jam = jamTarian.isNotEmpty
        ? '${jamTarian.join(' · ')} WIB'
        : _formatJam(item.waktuAcara);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: (foto?.trim().isNotEmpty ?? false)
                      ? GambarJaringan(
                          foto!,
                          saatGagal: _GambarPengganti(musik: musik),
                        )
                      : _GambarPengganti(musik: musik),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.harga > 0
                          ? formatRupiah(item.harga)
                          : t(
                              context,
                              'Harga menunggu konfirmasi',
                              'Price pending confirmation',
                            ),
                      style: TextStyle(
                        fontSize: item.harga > 0 ? 15 : 12.5,
                        fontWeight: FontWeight.w800,
                        color: item.harga > 0
                            ? AppColors.ink
                            : AppColors.orangeDeep,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Column(
              children: [
                if (catatan.tujuanAcara case final tujuan?)
                  _BarisRincian(
                    label: t(context, 'Tujuan', 'Purpose'),
                    nilai: tujuan,
                  ),
                if (!musik && tarian.isNotEmpty)
                  _BarisRincian(
                    label: t(context, 'Tarian', 'Dances'),
                    nilai: tarian,
                  ),
                if (musik && (item.instrumenProduk?.trim().isNotEmpty ?? false))
                  _BarisRincian(
                    label: t(
                      context,
                      'Jenis Musik / Alat',
                      'Music / Instruments',
                    ),
                    nilai: item.instrumenProduk!,
                  ),
                _BarisRincian(
                  label: t(context, 'Tanggal Acara', 'Event Date'),
                  nilai: _formatTanggal(item.tanggalAcara),
                ),
                if (jam != null)
                  _BarisRincian(
                    label: t(context, 'Jam Acara', 'Event Time'),
                    nilai: jam,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // 3. Metode pembayaran
  // ------------------------------------------------------------

  // Dua pilihan langsung: Transfer Bank (status menunggu_pembayaran,
  // bukti diunggah dari Riwayat Pesanan) atau Bayar di Tempat (langsung
  // menunggu_konfirmasi). Lihat KeranjangService.checkout.
  Widget _buildPembayaran() {
    final transfer = _metodePembayaran == CatatanPesanan.transferBank;
    final bisaDitanya = _penyediaBisaDitanya.isNotEmpty;

    return Column(
      children: [
        _OpsiBayar(
          terpilih: transfer,
          ikon: Icons.account_balance_outlined,
          judul: t(context, 'Transfer Bank', 'Bank Transfer'),
          keterangan: t(
            context,
            'Transfer ke rekening penyedia, lalu unggah bukti transfer di Riwayat Pesanan.',
            'Transfer to the provider\'s account, then upload the receipt in Order History.',
          ),
          onTap: () =>
              setState(() => _metodePembayaran = CatatanPesanan.transferBank),
          // Nomor rekening belum tersimpan di aplikasi: ditanyakan lewat
          // chat dalam aplikasi.
          aksi: transfer && bisaDitanya
              ? TextButton.icon(
                  onPressed: _tanyaRekening,
                  icon: const Icon(Icons.forum_outlined, size: 16),
                  label: Text(
                    t(
                      context,
                      'Tanya nomor rekening via chat',
                      'Ask for bank details via chat',
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.orangeDeep,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 10),
        _OpsiBayar(
          terpilih: _metodePembayaran == CatatanPesanan.bayarDiTempat,
          ikon: Icons.payments_outlined,
          judul: t(context, 'Bayar di Tempat', 'Pay on Site'),
          keterangan: t(
            context,
            'Pembayaran dilakukan langsung di lokasi acara sesuai kesepakatan dengan penyedia.',
            'Pay directly at the event location as agreed with the provider.',
          ),
          onTap: () =>
              setState(() => _metodePembayaran = CatatanPesanan.bayarDiTempat),
        ),
      ],
    );
  }

  static const _drafTanyaRekening =
      'Halo Kak, saya berminat pesan paket dari sanggar ini. '
      'Boleh info nomor rekening untuk pembayarannya?';

  static const _drafTanyaRekeningMusik =
      'Halo Kak, saya berminat memesan penampilan musik dari Kakak. '
      'Boleh info nomor rekening untuk pembayarannya?';

  bool _membukaChat = false;

  /// Satu item per penyedia yang bisa ditanya nomor rekeningnya: sanggar,
  /// pemusik, atau komunitas — semuanya lewat chat dalam aplikasi.
  List<KeranjangItem> get _penyediaBisaDitanya {
    final hasil = <String, KeranjangItem>{};
    for (final item in items) {
      final kunci = item.sanggarId ?? item.pemusikId ?? item.komunitasId;
      if (kunci == null) continue;
      hasil.putIfAbsent(kunci, () => item);
    }
    return hasil.values.toList();
  }

  /// Tanya nomor rekening dengan pesan yang sudah terisi (belum
  /// terkirim): chat dalam aplikasi untuk semua jenis penyedia.
  Future<void> _tanyaRekening() async {
    if (_membukaChat) return;

    final penyedia = _penyediaBisaDitanya;
    if (penyedia.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Kontak penyedia belum tersedia.',
              'The provider\'s contact is not available yet.',
            ),
          ),
        ),
      );
      return;
    }

    final tujuan = penyedia.length == 1
        ? penyedia.first
        : await _pilihSanggarChat(penyedia);
    if (tujuan == null || !mounted) return;

    _membukaChat = true;
    try {
      final MulaiChat mulai;
      final String? lawanId;
      final JenisLawanChat jenisLawan;
      final String draf;

      if (tujuan.sanggarId != null) {
        // ── Sanggar: in-app chat ──
        mulai = await ChatService.mulaiChatSanggar(tujuan.sanggarId!);
        lawanId = tujuan.sanggarId;
        jenisLawan = JenisLawanChat.sanggar;
        draf = _drafTanyaRekening;
      } else {
        // ── Pemusik / Komunitas: in-app chat ──
        final isKomunitas = tujuan.komunitasId != null;
        final idChat = (isKomunitas ? tujuan.komunitasId : tujuan.pemusikId)!;
        mulai = await ChatService.mulaiChatPemusik(
          idChat,
          komunitas: isKomunitas,
        );
        lawanId = isKomunitas ? null : idChat;
        jenisLawan = JenisLawanChat.pemusik;
        draf = _drafTanyaRekeningMusik;
      }

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            percakapanId: mulai.percakapanId,
            peran: PeranChat.pelanggan,
            judul: tujuan.namaSanggar,
            fotoUrl: tujuan.fotoSanggarUrl,
            adaPengelola: mulai.adaPengelola,
            lawanId: lawanId,
            jenisLawan: jenisLawan,
            draf: draf,
          ),
        ),
      );
    } on PostgrestException catch (e) {
      debugPrint('[Chat] Tanya pembayaran gagal: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${tr('Chat belum dapat dibuka', 'Chat could not be opened')}: ${e.message}',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('[Chat] Tanya pembayaran gagal: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Chat belum dapat dibuka. Coba lagi.',
                'Chat could not be opened. Please try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      _membukaChat = false;
    }
  }

  /// Pesanan berisi beberapa penyedia: pilih yang ingin ditanya.
  Future<KeranjangItem?> _pilihSanggarChat(List<KeranjangItem> sanggar) {
    return showModalBottomSheet<KeranjangItem>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Text(
                  t(
                    context,
                    'Tanya pembayaran ke siapa?',
                    'Who do you want to ask?',
                  ),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              for (final s in sanggar)
                ListTile(
                  leading: ChatAvatar(
                    nama: s.namaSanggar,
                    fotoUrl: s.fotoSanggarUrl,
                    ukuran: 38,
                  ),
                  title: Text(
                    s.namaSanggar,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  subtitle: Text(
                    s.sanggarId != null
                        ? t(
                            context,
                            'Sanggar Tari · Chat',
                            'Dance Studio · Chat',
                          )
                        : t(
                            context,
                            'Pemusik · Chat',
                            'Musician · Chat',
                          ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.muted,
                  ),
                  onTap: () => Navigator.pop(sheetContext, s),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // 4. Rincian pembayaran
  // ------------------------------------------------------------

  Widget _buildRincian() {
    final berharga = _itemBerharga.length;
    final menunggu = _jumlahHargaMenunggu;

    return _Kartu(
      child: Column(
        children: [
          // Selalu tampil (pola checkout marketplace): Subtotal, Biaya
          // Layanan, Total Tagihan.
          _BarisHarga(
            label: berharga > 0
                ? t(
                    context,
                    'Subtotal ($berharga paket)',
                    'Subtotal ($berharga ${berharga == 1 ? 'package' : 'packages'})',
                  )
                : t(context, 'Subtotal', 'Subtotal'),
            nilai: berharga > 0
                ? formatRupiah(totalHarga)
                : t(context, 'Menyusul', 'To follow'),
            aksen: berharga == 0,
          ),
          if (menunggu > 0 && berharga > 0) ...[
            const SizedBox(height: 12),
            _BarisHarga(
              label: t(
                context,
                'Harga dari penyedia ($menunggu paket)',
                'Priced by vendor ($menunggu ${menunggu == 1 ? 'package' : 'packages'})',
              ),
              nilai: t(context, 'Menyusul', 'To follow'),
              aksen: true,
            ),
          ],
          const SizedBox(height: 12),
          _BarisHarga(
            label: t(context, 'Biaya Layanan', 'Service Fee'),
            nilai: t(context, 'Gratis', 'Free'),
            aksen: true,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: _GarisPutus(),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  t(context, 'Total Tagihan', 'Total Bill'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                berharga == 0
                    ? t(context, 'Menunggu konfirmasi', 'Awaiting confirmation')
                    : formatRupiah(totalHarga),
                style: TextStyle(
                  fontSize: berharga == 0 ? 14 : 17,
                  fontWeight: FontWeight.w900,
                  color: berharga == 0 ? AppColors.orangeDeep : AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            t(
              context,
              'Dengan menekan Pesan Sekarang, pesanan akan dibuat dan masuk ke Riwayat Pesanan.',
              'By tapping Order Now, the order will be created and added to Order History.',
            ),
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.45,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // Bilah bawah
  // ------------------------------------------------------------

  Widget _buildBilahBawah() {
    final semuaMenunggu = _itemBerharga.isEmpty;
    final sebagianMenunggu = !semuaMenunggu && _jumlahHargaMenunggu > 0;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F16130F),
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t(context, 'Total Tagihan', 'Total Bill'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        semuaMenunggu
                            ? t(
                                context,
                                'Menunggu konfirmasi',
                                'Awaiting confirmation',
                              )
                            : formatRupiah(totalHarga),
                        style: TextStyle(
                          fontSize: semuaMenunggu ? 15 : 20,
                          fontWeight: FontWeight.w900,
                          color: AppColors.orangeDeep,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    if (sebagianMenunggu)
                      Text(
                        t(context, '+ harga menyusul', '+ prices to follow'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              _TombolOrder(
                memuat: isCreatingOrder,
                onTap: _konfirmasiBayarNanti,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

class _Kartu extends StatelessWidget {
  const _Kartu({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _JudulBagian extends StatelessWidget {
  const _JudulBagian({required this.judul, this.keterangan});

  final String judul;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              judul,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (keterangan != null)
            Text(
              keterangan!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
        ],
      ),
    );
  }
}

/// Baris label–nilai di rincian paket (tarian, tanggal, jam).
class _BarisRincian extends StatelessWidget {
  const _BarisRincian({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Lebar label seragam (muat "Jenis Musik / Alat", "Tanggal
          // Acara") supaya semua nilai mulai di garis yang sama.
          SizedBox(
            width: 100,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  // Lebih gelap dari muted: tetap terbaca di latar kanvas.
                  color: AppColors.inkSoft,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              nilai,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GambarPengganti extends StatelessWidget {
  const _GambarPengganti({required this.musik});

  final bool musik;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.orangeTint,
      alignment: Alignment.center,
      child: Icon(
        musik ? Icons.music_note_rounded : Icons.theater_comedy_rounded,
        color: AppColors.orangeDeep,
        size: 26,
      ),
    );
  }
}

class _OpsiBayar extends StatelessWidget {
  const _OpsiBayar({
    required this.terpilih,
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.aksi,
  });

  final bool terpilih;
  final IconData ikon;
  final String judul;
  final String keterangan;
  final VoidCallback onTap;

  /// Tombol tambahan di bawah keterangan (mis. tanya rekening).
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: terpilih,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: terpilih ? AppColors.orangeTint : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: terpilih ? AppColors.orange : AppColors.line,
              width: terpilih ? 1.6 : 1,
            ),
            boxShadow: terpilih ? null : AppShadow.card,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: terpilih ? Colors.white : AppColors.cream,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(ikon, size: 20, color: AppColors.orangeDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      keterangan,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    if (aksi case final aksi?) ...[
                      const SizedBox(height: 6),
                      aksi,
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _TitikRadio(terpilih: terpilih),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitikRadio extends StatelessWidget {
  const _TitikRadio({required this.terpilih});

  final bool terpilih;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(
          color: terpilih ? AppColors.orange : AppColors.greyLight,
          width: terpilih ? 6.5 : 1.6,
        ),
      ),
    );
  }
}

class _BarisHarga extends StatelessWidget {
  const _BarisHarga({
    required this.label,
    required this.nilai,
    this.aksen = false,
  });

  final String label;
  final String nilai;
  final bool aksen;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          nilai,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: aksen ? AppColors.orangeDeep : AppColors.ink,
          ),
        ),
      ],
    );
  }
}

class _GarisPutus extends StatelessWidget {
  const _GarisPutus();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const panjang = 5.0;
        const jarak = 4.0;
        final jumlah = (constraints.maxWidth / (panjang + jarak)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            jumlah,
            (_) => const SizedBox(
              width: panjang,
              height: 1,
              child: ColoredBox(color: AppColors.greyLight),
            ),
          ),
        );
      },
    );
  }
}

class _TombolOrder extends StatelessWidget {
  const _TombolOrder({required this.memuat, required this.onTap});

  final bool memuat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 156),
      child: TombolGradien(
        onPressed: onTap,
        memuat: memuat,
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Text(
          tr('Pesan Sekarang', 'Order Now'),
          style: const TextStyle(fontSize: 15.5, letterSpacing: 0.2),
        ),
      ),
    );
  }
}

/// Warna kartu Lokasi Acara.
abstract final class _Lokasi {
  static const teks = Color(0xFF1F2937);
  static const redup = Color(0xFF6B7280);
}
