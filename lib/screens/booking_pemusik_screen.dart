import 'dart:async';

import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/alamat_service.dart';
import '../services/keranjang_service.dart';
import '../services/kontak_profil.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/fly_to_cart.dart';
import '../widgets/pilih_jam_dialog.dart';
import '../widgets/pilihan_tujuan_acara.dart';
import 'checkout_screen.dart';
import 'location_picker_screen.dart';
import '../widgets/tombol_gradien.dart';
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
    this.langsungPesan = false,
  });

  @override
  State<BookingPemusikScreen> createState() => _BookingPemusikScreenState();
}

class _BookingPemusikScreenState extends State<BookingPemusikScreen> {
  final formKey = GlobalKey<FormState>();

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

    if (widget.produkNama != null && widget.produkNama!.trim().isNotEmpty) {
      final instrumen =
          widget.produkInstrumen != null &&
              widget.produkInstrumen!.trim().isNotEmpty
          ? ' (${widget.produkInstrumen})'
          : '';

      catatanController.text =
          'Pesan produk: '
          '${widget.produkNama}'
          '$instrumen';
    }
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
        pemusikKaryaId: widget.produkId,

        pemusikId: widget.komunitas ? null : providerId,

        komunitasId: widget.komunitas ? providerId : null,

        jumlahTarian: 0,

        harga: widget.produkHarga ?? 0,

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
    final adaProduk =
        widget.produkNama != null && widget.produkNama!.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),

      appBar: AppBar(
        title: Text(
          adaProduk
              ? tr('Pesan ${widget.produkNama}', 'Order ${widget.produkNama}')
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
            // PRODUK YANG DIPILIH
            // ==================================================
            if (adaProduk)
              Container(
                margin: const EdgeInsets.only(bottom: 18),
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFFD6B0)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF0E1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.music_note_rounded,
                        color: Color(0xFFFF7A00),
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Produk yang dipilih', 'Selected product'),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                            ),
                          ),

                          const SizedBox(height: 3),

                          Text(
                            widget.produkNama!,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          if (widget.produkInstrumen != null &&
                              widget.produkInstrumen!.trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                tr(
                                  'Instrumen: '
                                      '${widget.produkInstrumen}',
                                  'Instrument: ${widget.produkInstrumen}',
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ),
                        ],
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
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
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
                      tr(
                        'Harga dan ketersediaan akan '
                            'dikonfirmasi oleh penyedia jasa.',
                        'Price and availability will be confirmed by the service provider.',
                      ),
                      style: const TextStyle(fontSize: 11, height: 1.4),
                    ),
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
              child: TombolGradien.ikon(
                onPressed: _submit,
                memuat: submitting,
                height: 52,
                icon: Icon(
                  widget.langsungPesan
                      ? Icons.shopping_bag_outlined
                      : Icons.shopping_cart_outlined,
                ),
                label: Text(
                  widget.langsungPesan
                      ? tr('Beli Langsung', 'Buy Now')
                      : tr('Tambahkan ke Keranjang', 'Add to Cart'),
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

  Widget _locationCard() {
    final lokasi = lokasiController.text.trim();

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
            tr('Lokasi acara', 'Event location'),
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 7),
          Text(
            lokasi.isEmpty
                ? tr(
                    'Belum ada lokasi. Pilih lokasi acara di peta.',
                    'No location yet. Select the event location on the map.',
                  )
                : lokasi,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: lokasi.isEmpty ? Colors.grey : Colors.black87,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _pickEventLocation,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFFF7A00),
                side: const BorderSide(color: Color(0xFFFF7A00)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                lokasi.isEmpty
                    ? tr('Pilih Lokasi di Peta', 'Select Location on Map')
                    : tr('Ubah Lokasi di Peta', 'Change Location on Map'),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Lokasi default dari Profil otomatis dipakai. Untuk acara di tempat lain, ubah lokasi di sini.',
              'The default location from your Profile is used automatically. For events elsewhere, change the location here.',
            ),
            style: const TextStyle(
              fontSize: 10,
              color: Colors.grey,
              height: 1.35,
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
