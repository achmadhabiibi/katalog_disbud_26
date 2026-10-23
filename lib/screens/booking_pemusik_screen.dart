import 'dart:async';

import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/alamat_user.dart';
import '../services/alamat_service.dart';
import '../services/keranjang_service.dart';
import '../services/kontak_profil.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/fly_to_cart.dart';
import '../widgets/pilih_jam_dialog.dart';
import '../widgets/pilihan_tujuan_acara.dart';
import 'checkout_screen.dart';
import 'daftar_alamat_screen.dart';
import 'location_picker_screen.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/tombol_lihat_semua.dart';
import '../widgets/rute_ringan.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class BookingPemusikScreen extends StatefulWidget {
  final String providerId;

  final bool komunitas;

  final String nama;

  // Produk dari etalase pemusik.
  final String? produkNama;

  final String? produkInstrumen;
  final String? produkId;
  final double? produkHarga;

  /// Semua karya / jasa pemusik ini (baris pemusik_karya). Bila ada,
  /// tampil sebagai pilihan "Pilih Paket / Jasa Musik" (satu pilihan);
  /// produk di atas menjadi pilihan awal.
  final List<Map<String, dynamic>> pilihanProduk;

  // true (Beli Langsung): setelah tersimpan langsung ke Checkout
  // untuk pesanan ini saja.
  //
  // false (+ Keranjang): item terbang ke ikon keranjang dan muncul
  // toast; user bisa lanjut belanja atau "Lihat Keranjang".
  final bool langsungPesan;

  const BookingPemusikScreen({
    super.key,
    required this.providerId,
    required this.nama,
    this.komunitas = false,
    this.produkNama,
    this.produkInstrumen,
    this.produkId,
    this.produkHarga,
    this.pilihanProduk = const [],
    this.langsungPesan = false,
  });

  @override
  State<BookingPemusikScreen> createState() => _BookingPemusikScreenState();
}

/// Satu karya / jasa yang bisa dipesan. [harga] 0 = dikonfirmasi pemusik.
typedef _ProdukMusik = ({
  String? id,
  String nama,
  String? instrumen,
  double harga,
});

class _BookingPemusikScreenState extends State<BookingPemusikScreen> {
  final formKey = GlobalKey<FormState>();

  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  /// Pilihan dari [BookingPemusikScreen.pilihanProduk] (yang punya id).
  late final List<_ProdukMusik> _daftarProduk = [
    for (final p in widget.pilihanProduk)
      if (p['id']?.toString().trim() case final id? when id.isNotEmpty)
        (
          id: id,
          nama: p['judul_karya']?.toString().trim().isNotEmpty == true
              ? p['judul_karya'].toString().trim()
              : tr('Jasa Musik', 'Music Service'),
          instrumen: _teksInstrumen(p['instrumen']),
          harga:
              (p['harga'] as num?)?.toDouble() ??
              double.tryParse(p['harga']?.toString() ?? '') ??
              0,
        ),
  ];

  /// Produk yang sedang dipilih; awalnya produk dari halaman pemusik.
  late _ProdukMusik? _produk = _produkAwal();

  /// Semua pilihan paket tampil; false = hanya [batasDaftarRingkas]
  /// pertama. Langsung terbuka bila produk dari halaman pemusik berada
  /// di luar kartu yang tampil, supaya pilihannya terlihat.
  late bool isExpanded =
      _produk != null && _daftarProduk.indexOf(_produk!) >= batasDaftarRingkas;

  final _judulPaketKey = GlobalKey();

  void _bukaTutupPaket() {
    final tutup = isExpanded;
    setState(() => isExpanded = !isExpanded);
    if (!tutup) return;
    // Kembali ke awal bagian paket setelah daftar memendek.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final konteks = _judulPaketKey.currentContext;
      if (konteks == null || !konteks.mounted) return;
      Scrollable.ensureVisible(
        konteks,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  _ProdukMusik? _produkAwal() {
    final cocok = _daftarProduk
        .where((p) => p.id != null && p.id == widget.produkId)
        .firstOrNull;
    if (cocok != null) return cocok;
    final nama = widget.produkNama?.trim() ?? '';
    if (nama.isEmpty) return _daftarProduk.firstOrNull;
    return (
      id: widget.produkId,
      nama: nama,
      instrumen: _teksInstrumen(widget.produkInstrumen),
      harga: widget.produkHarga ?? 0,
    );
  }

  /// Kolom instrumen bisa berupa array atau teks.
  static String? _teksInstrumen(dynamic nilai) {
    final teks = nilai is List
        ? nilai
              .map((e) => e?.toString().trim() ?? '')
              .where((e) => e.isNotEmpty)
              .join(', ')
        : nilai?.toString().trim() ?? '';
    return teks.isEmpty ? null : teks;
  }

  /// Teks otomatis di Catatan untuk [p] (tetap dipakai pengelola untuk
  /// membaca produk yang dipesan).
  static String _catatanProduk(_ProdukMusik p) {
    final instrumen = p.instrumen == null ? '' : ' (${p.instrumen})';
    return 'Pesan produk: ${p.nama}$instrumen';
  }

  void _pilihProduk(_ProdukMusik p) {
    final lama = _produk;
    setState(() {
      // Catatan yang masih berisi teks otomatis ikut berganti; catatan
      // yang sudah diketik pelanggan tidak disentuh.
      final catatan = catatanController.text.trim();
      if (catatan.isEmpty ||
          (lama != null && catatan == _catatanProduk(lama))) {
        catatanController.text = _catatanProduk(p);
      }
      _produk = p;
    });
  }

  // Titik awal & tujuan animasi terbang ke keranjang.
  final _tombolKeranjangKey = GlobalKey();
  final _ikonKeranjangKey = GlobalKey();

  final service = KeranjangService();

  final supabase = Supabase.instance.client;

  final namaController = TextEditingController();

  final nomorController = TextEditingController();

  final lokasiController = TextEditingController();

  final catatanController = TextEditingController();

  // Tujuan acara (opsional): disimpan sebagai baris "Tujuan acara: ..."
  // di catatan, sama dengan Pesan Paket sanggar, jadi tampil di
  // Checkout & pesanan.
  String? _tujuanDipilih;
  final _tujuanLainController = TextEditingController();
  final _tujuanLainFocus = FocusNode();

  DateTime? tanggalAcara;

  TimeOfDay? waktuAcara;

  bool submitting = false;

  double? lokasiLatitude;
  double? lokasiLongitude;

  @override
  void initState() {
    super.initState();

    // ==========================================================
    // PRODUK OTOMATIS MASUK CATATAN
    // ==========================================================

    _loadProfileData();

    if (_produk case final p?) catatanController.text = _catatanProduk(p);
  }

  void _loadProfileData() {
    final user = supabase.auth.currentUser;
    final metadata = user?.userMetadata;

    final nama =
        (metadata?['nama'] ?? metadata?['name'] ?? metadata?['full_name'])
            ?.toString()
            .trim();

    if (nama != null && nama.isNotEmpty) {
      namaController.text = nama;
    }

    final nomor =
        (metadata?['nomor_whatsapp'] ??
                metadata?['nomor_telepon'] ??
                metadata?['phone'] ??
                user?.phone ??
                '')
            .toString()
            .trim();

    if (nomor.isNotEmpty) {
      nomorController.text = nomor;
    }

    final lokasi = metadata?['lokasi_default'];
    if (lokasi is Map) {
      lokasiController.text = (lokasi['alamat'] ?? '').toString().trim();
      lokasiLatitude = double.tryParse((lokasi['latitude'] ?? '').toString());
      lokasiLongitude = double.tryParse((lokasi['longitude'] ?? '').toString());
    } else {
      final alamat = (metadata?['alamat'] ?? metadata?['alamat_lengkap'] ?? '')
          .toString()
          .trim();
      if (alamat.isNotEmpty) {
        lokasiController.text = alamat;
      }
    }

    _lokasiOtomatis = lokasiController.text.trim();
    _loadAlamatUtama();
  }

  /// Teks lokasi hasil isian otomatis; selama isian masih sama dengan
  /// ini, pelanggan belum memilih lokasi sendiri.
  String _lokasiOtomatis = '';

  /// Alamat tersimpan yang sedang dipakai (alamat utama, atau pilihan
  /// lewat "Ubah"); null bila lokasi dari Profil lama atau dari peta.
  AlamatUser? _alamatTersimpan;

  // Alamat utama Daftar Alamat menggantikan lokasi default Profil.
  // Diterapkan setelah transisi masuk selesai: tidak ada rebuild
  // formulir di tengah animasi buka halaman.
  Future<void> _loadAlamatUtama() async {
    final utama = await AlamatService.utamaAman();
    if (!mounted || utama == null) return;
    await tungguTransisiMasuk(context);
    if (!mounted) return;
    // Jangan menimpa lokasi yang sudah dipilih / diketik pelanggan.
    if (lokasiController.text.trim() != _lokasiOtomatis) return;
    setState(() {
      _alamatTersimpan = utama;
      lokasiController.text = utama.alamat;
      lokasiLatitude = utama.latitude;
      lokasiLongitude = utama.longitude;
      _lokasiOtomatis = utama.alamat;
    });
  }

  Future<void> _pickEventLocation() async {
    final result = await Navigator.push<PickedLocation>(
      context,
      ruteRingan(
        (_) => LocationPickerScreen(
          initialAddress: lokasiController.text.trim().isEmpty
              ? null
              : lokasiController.text.trim(),
          initialLatitude: lokasiLatitude,
          initialLongitude: lokasiLongitude,
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      // Titik dari peta: bukan lagi alamat tersimpan.
      _alamatTersimpan = null;
      lokasiController.text = result.address;
      lokasiLatitude = result.latitude;
      lokasiLongitude = result.longitude;
    });
  }

  @override
  void dispose() {
    namaController.dispose();
    nomorController.dispose();
    lokasiController.dispose();
    catatanController.dispose();
    _tujuanLainController.dispose();
    _tujuanLainFocus.dispose();

    super.dispose();
  }

  /// Baris sistem (tujuan acara) di atas, catatan pelanggan di bawah;
  /// CatatanPesanan memisahkannya kembali. null bila keduanya kosong.
  String? _catatanLengkap() {
    final tujuan = tujuanAcaraTersimpan(
      _tujuanDipilih,
      _tujuanLainController.text,
    );
    final catatan = catatanController.text.trim();
    final bagian = [
      if (tujuan != null) 'Tujuan acara: $tujuan',
      if (catatan.isNotEmpty) catatan,
    ];
    return bagian.isEmpty ? null : bagian.join('\n\n');
  }

  // ============================================================
  // PILIH TANGGAL
  // ============================================================

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 3)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (date != null && mounted) {
      setState(() {
        tanggalAcara = date;
      });
    }
  }

  // ============================================================
  // PILIH JAM
  // ============================================================

  Future<void> _pickTime() async {
    final time = await pilihJam24(
      context,
      initialTime: waktuAcara ?? const TimeOfDay(hour: 19, minute: 0),
      helpText: tr('Jam Acara (WIB)', 'Event Time (WIB)'),
    );

    if (time != null && mounted) {
      setState(() {
        waktuAcara = time;
      });
    }
  }

  // ============================================================
  // SUBMIT BOOKING
  // ============================================================

  Future<void> _submit() async {
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk memesan layanan musik.',
        'Sign in first to order music services.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    if (!formKey.currentState!.validate()) {
      return;
    }

    if (tanggalAcara == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Pilih tanggal acara dulu', 'Select the event date first'),
          ),
        ),
      );

      return;
    }

    // Jangan kirim insert dengan id penyedia kosong: pesan yang ramah
    // menggantikan error mentah dari database.
    final providerId = widget.providerId.trim();
    if (providerId.isEmpty || providerId.toLowerCase() == 'null') {
      _tampilkanIdTidakValid();
      return;
    }

    setState(() {
      submitting = true;
    });

    try {
      // ========================================================
      // FORMAT JAM
      // ========================================================

      final time = waktuAcara == null
          ? null
          : '${waktuAcara!.hour.toString().padLeft(2, '0')}:'
                '${waktuAcara!.minute.toString().padLeft(2, '0')}:00';

      // ========================================================
      // MASUK KERANJANG
      // ========================================================

      final keranjangId = await service.tambahKeKeranjang(
        pemusikKaryaId: _produk?.id,

        pemusikId: widget.komunitas ? null : providerId,

        komunitasId: widget.komunitas ? providerId : null,

        jumlahTarian: 0,

        harga: _produk?.harga ?? 0,

        namaPemesan: namaController.text.trim(),

        nomorTelepon: nomorController.text.trim(),

        tanggalAcara: tanggalAcara!,

        waktuAcara: time,

        lokasiAcara: lokasiController.text.trim(),

        catatan: _catatanLengkap(),

        tarianDipilih: const [],
      );

      // Lengkapi Profil yang masih kosong, di latar belakang.
      unawaited(
        KontakProfil.lengkapiBilaKosong(
          nama: namaController.text,
          nomor: nomorController.text,
        ),
      );

      if (!mounted) {
        return;
      }

      // ========================================================
      // BELI LANGSUNG
      //
      // Seperti Tokopedia: langsung ke Checkout untuk pesanan ini saja
      // (bukan seluruh isi keranjang), sama dengan PilihPaketScreen.
      // ========================================================

      if (widget.langsungPesan) {
        unawaited(KeranjangService.segarkanJumlahKeranjang());
        Navigator.pushReplacement(
          context,
          ruteRingan((_) => CheckoutScreen(itemIds: {keranjangId})),
        );

        return;
      }

      // ========================================================
      // + KERANJANG
      //
      // Item terbang ke ikon keranjang (badge naik & memantul),
      // lalu toast dengan aksi "Lihat Keranjang". Pelanggan tetap
      // di halaman ini untuk lanjut belanja.
      // ========================================================

      await FlyToCart.terbang(
        context,
        dari: _tombolKeranjangKey,
        ke: _ikonKeranjangKey,
      );
      if (!mounted) return;
      tampilkanToastKeranjang(context);
    } catch (error) {
      if (!mounted) {
        return;
      }

      // 23503 = foreign key violation: id penyedia tidak ada di tabel
      // pemusik / komunitas_pemusik.
      if (error is PostgrestException && error.code == '23503') {
        _tampilkanIdTidakValid();
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal menambah pesanan: ${pesanGalatUmum(error)}',
              'Failed to add order: ${pesanGalatUmum(error)}',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          submitting = false;
        });
      }
    }
  }

  void _tampilkanIdTidakValid() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.komunitas
              ? tr(
                  'Gagal menambahkan ke keranjang: ID Komunitas tidak valid',
                  'Failed to add to cart: invalid Community ID',
                )
              : tr(
                  'Gagal menambahkan ke keranjang: ID Pemusik tidak valid',
                  'Failed to add to cart: invalid Musician ID',
                ),
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final produk = _produk;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),

      appBar: AppBar(
        // Ada pilihan paket: judul tetap nama pemusik (paket bisa diganti).
        title: Text(
          produk != null && _daftarProduk.isEmpty
              ? tr('Pesan ${produk.nama}', 'Order ${produk.nama}')
              : tr('Pesan ${widget.nama}', 'Order ${widget.nama}'),
        ),
        backgroundColor: const Color(0xFFFFFAF4),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          CartIconButton(key: _ikonKeranjangKey),
          const SizedBox(width: 4),
        ],
      ),

      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
          children: [
            // ==================================================
            // PILIH PAKET / JASA MUSIK (semua karya pemusik), atau
            // satu produk terpilih bila daftarnya tidak tersedia
            // ==================================================
            if (_daftarProduk.isNotEmpty) ...[
              Text(
                tr('Pilih Paket / Jasa Musik', 'Choose a Package / Service'),
                key: _judulPaketKey,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              for (final p in daftarRingkas(_daftarProduk, terbuka: isExpanded))
                _tileProduk(p),
              TombolLihatSemua(
                terbuka: isExpanded,
                jumlah: _daftarProduk.length,
                onTap: _bukaTutupPaket,
              ),
              const SizedBox(height: 14),
            ] else if (produk != null)
              Container(
                margin: const EdgeInsets.only(bottom: 18),
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFFD6B0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Produk yang dipilih', 'Selected product'),
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      produk.nama,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (produk.instrumen case final instrumen?)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          tr('Instrumen: $instrumen', 'Instrument: $instrumen'),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

            // ==================================================
            // JUDUL
            // ==================================================
            Text(
              tr('Detail acara', 'Event details'),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 16),

            // ==================================================
            // NAMA
            // ==================================================
            _field(namaController, tr('Nama pemesan', 'Booker name')),

            // ==================================================
            // WHATSAPP
            // ==================================================
            _field(
              nomorController,
              tr('Nomor WhatsApp', 'WhatsApp number'),
              keyboard: TextInputType.phone,
            ),

            // ==================================================
            // LOKASI
            // ==================================================
            _locationCard(),

            // ==================================================
            // TANGGAL + JAM
            // ==================================================
            Row(
              children: [
                Expanded(child: _dateButton()),

                const SizedBox(width: 10),

                Expanded(child: _timeButton()),
              ],
            ),

            const SizedBox(height: 18),

            // ==================================================
            // TUJUAN ACARA (sama dengan Pesan Paket sanggar)
            // ==================================================
            PilihanTujuanAcara(
              terpilih: _tujuanDipilih,
              onPilih: (id) => setState(() => _tujuanDipilih = id),
              lainController: _tujuanLainController,
              lainFocus: _tujuanLainFocus,
              keterangan: tr(
                'Membantu pemusik menyiapkan lagu & formasi yang sesuai.',
                'Helps the musician prepare the right songs & line-up.',
              ),
              opsional: true,
            ),

            const SizedBox(height: 18),

            // ==================================================
            // CATATAN
            // ==================================================
            _field(
              catatanController,
              tr('Catatan tambahan', 'Additional notes'),
              required: false,
              maxLines: 3,
            ),

            const SizedBox(height: 8),

            // ==================================================
            // INFO HARGA
            // ==================================================
            // Harga ikut paket yang dipilih.
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (produk != null) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr('Harga paket', 'Package price'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            produk.harga > 0
                                ? _rupiah.format(produk.harga)
                                : tr('Dikonfirmasi pemusik', 'Set by musician'),
                            key: ValueKey(produk.id ?? produk.nama),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFB94B0A),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        size: 18,
                        color: Color(0xFFFF7A00),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          produk != null && produk.harga > 0
                              ? tr(
                                  'Ketersediaan jadwal akan dikonfirmasi oleh '
                                      'pemusik.',
                                  'Schedule availability will be confirmed by '
                                      'the musician.',
                                )
                              : tr(
                                  'Harga dan ketersediaan akan '
                                      'dikonfirmasi oleh penyedia jasa.',
                                  'Price and availability will be confirmed by the service provider.',
                                ),
                          style: const TextStyle(fontSize: 11, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ==================================================
            // TOMBOL
            // ==================================================
            SizedBox(
              key: _tombolKeranjangKey,
              width: double.infinity,
              // Beli Langsung: teks tebal saja di tengah, tanpa ikon.
              child: widget.langsungPesan
                  ? TombolGradien(
                      onPressed: _submit,
                      memuat: submitting,
                      height: 52,
                      child: Text(
                        tr('Beli Langsung', 'Buy Now'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  : TombolGradien.ikon(
                      onPressed: _submit,
                      memuat: submitting,
                      height: 52,
                      icon: const Icon(Icons.shopping_cart_outlined),
                      label: Text(
                        tr('Tambahkan ke Keranjang', 'Add to Cart'),
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // FIELD
  // ============================================================

  /// Satu pilihan paket / jasa: radio, nama + instrumen, harga.
  Widget _tileProduk(_ProdukMusik p) {
    const jingga = Color(0xFFFF7A00);
    final dipilih = _produk?.id == p.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: dipilih,
        inMutuallyExclusiveGroup: true,
        button: true,
        child: InkWell(
          onTap: () => _pilihProduk(p),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: dipilih ? jingga.withValues(alpha: 0.08) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: dipilih ? jingga : Colors.grey.shade300,
                width: dipilih ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  dipilih ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: dipilih ? jingga : Colors.grey,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.nama,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (p.instrumen case final instrumen?)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            instrumen,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  p.harga > 0
                      ? _rupiah.format(p.harga)
                      : tr('Harga menyusul', 'Price TBA'),
                  style: TextStyle(
                    fontSize: p.harga > 0 ? 14 : 12,
                    fontWeight: FontWeight.w800,
                    color: dipilih ? const Color(0xFFB94B0A) : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// "Ubah": pilih dari Daftar Alamat (alamat tersimpan, termasuk
  /// menambah alamat baru di sana).
  Future<void> _pilihAlamatTersimpan() async {
    final hasil = await Navigator.push<AlamatUser>(
      context,
      ruteRingan(
        (_) =>
            DaftarAlamatScreen(pilih: true, terpilihId: _alamatTersimpan?.id),
      ),
    );
    if (!mounted || hasil == null) return;
    setState(() {
      _alamatTersimpan = hasil;
      lokasiController.text = hasil.alamat;
      lokasiLatitude = hasil.latitude;
      lokasiLongitude = hasil.longitude;
    });
  }

  /// Lokasi Acara: alamat tersimpan (default: alamat utama) dengan
  /// tombol "Ubah", plus pintasan memilih titik lain di peta.
  Widget _locationCard() {
    const jingga = Color(0xFFFF7A00);
    final lokasi = lokasiController.text.trim();
    final tersimpan = _alamatTersimpan;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 18, color: jingga),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('Lokasi Acara', 'Event Location'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: _pilihAlamatTersimpan,
                style: TextButton.styleFrom(
                  foregroundColor: jingga,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(
                  lokasi.isEmpty ? tr('Pilih', 'Choose') : tr('Ubah', 'Change'),
                ),
              ),
            ],
          ),
          Padding(
            // Sejajar dengan judul (lebar ikon pin + jarak).
            padding: const EdgeInsets.only(left: 26, right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tersimpan != null) ...[
                  Text(
                    '${tersimpan.label} · ${tersimpan.namaPenanggungJawab} · '
                    '${tersimpan.nomorHp}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  lokasi.isEmpty
                      ? tr('Belum ada lokasi acara.', 'No event location yet.')
                      : lokasi,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: lokasi.isEmpty ? Colors.grey : Colors.black87,
                  ),
                ),
                if (tersimpan?.patokan case final patokan?) ...[
                  const SizedBox(height: 4),
                  Text(
                    patokan,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Acara di tempat yang tidak disimpan: pilih titik di peta.
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: TextButton.icon(
              onPressed: _pickEventLocation,
              icon: const Icon(Icons.map_outlined, size: 16),
              label: Text(
                tr('Pilih lokasi lain di peta', 'Pick another spot on the map'),
              ),
              style: TextButton.styleFrom(
                foregroundColor: Colors.grey.shade700,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = true,
    TextInputType? keyboard,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        maxLines: maxLines,
        validator: required
            ? (value) {
                if (value == null || value.trim().isEmpty) {
                  return tr('$label wajib diisi', '$label is required');
                }

                return null;
              }
            : null,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFFF7A00), width: 1.5),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // BUTTON TANGGAL
  // ============================================================

  Widget _dateButton() {
    return OutlinedButton.icon(
      onPressed: _pickDate,
      icon: const Icon(Icons.calendar_month_outlined),
      label: Text(
        tanggalAcara == null
            ? tr('Tanggal acara', 'Event date')
            : DateFormat('d MMM y', lokalTanggal).format(tanggalAcara!),
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 15),
        foregroundColor: const Color(0xFFFF7A00),
        side: BorderSide(color: Colors.grey.shade300),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ============================================================
  // BUTTON JAM
  // ============================================================

  Widget _timeButton() {
    return OutlinedButton.icon(
      onPressed: _pickTime,
      icon: const Icon(Icons.schedule_outlined),
      label: Text(
        waktuAcara == null
            ? tr('Jam acara', 'Event time')
            : formatJamWib(waktuAcara!),
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 15),
        foregroundColor: const Color(0xFFFF7A00),
        side: BorderSide(color: Colors.grey.shade300),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
