import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../auth/auth_guard.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/paket_sanggar.dart';
import '../services/paket_service.dart';
import '../services/alamat_service.dart';
import '../services/keranjang_service.dart';
import '../services/kontak_profil.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/fly_to_cart.dart';
import '../widgets/pilih_jam_dialog.dart';
import '../widgets/pilihan_tujuan_acara.dart';
import '../widgets/rute_ringan.dart';
import '../l10n/localized_text.dart';
import '../utils/jadwal_tarian.dart';
import '../utils/localized_data.dart';
import 'checkout_screen.dart';
import 'location_picker_screen.dart';
import '../widgets/tombol_gradien.dart';
import '../widgets/tombol_lihat_semua.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// PILIH PAKET SCREEN (PesanPaketScreen / BookingScreen)
// ============================================================
//
// Pelanggan memilih paket (1/2/3 tarian) milik sanggar, lalu
// memilih tarian dari daftar tarian unggulan sesuai jumlah
// paket. Harga sudah ditentukan sanggar & terkunci begitu
// paket dipilih -- TIDAK ADA NEGOSIASI di dalam aplikasi.
// ============================================================

/// Aliases for PesanPaketScreen / BookingScreen compatibility
typedef PesanPaketScreen = PilihPaketScreen;
typedef BookingScreen = PilihPaketScreen;

class PilihPaketScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;

  // Diisi kalau pelanggan masuk lewat "tap langsung" salah satu
  // kartu tarian unggulan (bukan lewat tombol "Pesan Paket
  // Tarian" biasa). Begitu masuk, paket 1 Tarian & tarian ini
  // langsung otomatis terpilih -- sesuai permintaan: "pelanggan
  // pencet tarian unggulan, dia mesen tarian itu, harga udah
  // ngunci".
  final String? preselectedTarianId;

  // Jika true, setelah data acara lengkap disimpan ke keranjang
  // lalu pengguna langsung diarahkan ke halaman keranjang.
  final bool langsungPesan;

  const PilihPaketScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
    this.preselectedTarianId,
    this.langsungPesan = false,
  });

  @override
  State<PilihPaketScreen> createState() => _PilihPaketScreenState();
}

class _PilihPaketScreenState extends State<PilihPaketScreen> {
  static const Color _orange = Color(0xFFF57C00);
  static const Color _background = Color(0xFFFFFAF4);

  final _paketService = PaketService();
  final _keranjangService = KeranjangService();
  final supabase = Supabase.instance.client;

  final formKey = GlobalKey<FormState>();
  final namaController = TextEditingController();
  final nomorController = TextEditingController();
  final _namaFocus = FocusNode();
  final _nomorFocus = FocusNode();
  final catatanController = TextEditingController();
  final lokasiAcaraController = TextEditingController();

  double? lokasiLatitude;
  double? lokasiLongitude;

  bool isLoading = true;
  bool isSubmitting = false;
  String? errorMessage;

  List<PaketSanggar> paketList = [];
  List<Map<String, dynamic>> tarianUnggulan = [];

  PaketSanggar? selectedPaket;
  final Set<String> selectedTarianIds = {};

  /// Semua paket tampil; false = hanya [batasDaftarRingkas] pertama.
  bool isExpanded = false;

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

  DateTime? tanggalAcara;
  List<TimeOfDay?> waktuTarian = [];

  /// Tarian tampil bersamaan di panggung terpisah: jam boleh sama.
  bool _tampilBersamaan = false;

  /// Indeks jam tarian (selain tarian 1) yang dipilih sendiri oleh
  /// pelanggan; tidak ditimpa isi otomatis.
  final Set<int> _jamManual = {};

  // Tujuan acara (widgets/pilihan_tujuan_acara.dart): label Indonesia
  // disimpan ke catatan item sebagai "Tujuan acara: ...", jadi ikut
  // terbawa ke pesanan saat checkout.
  static const _tujuanLainnya = tujuanAcaraLainnya;

  String? _tujuanDipilih;
  final _tujuanLainController = TextEditingController();
  final _tujuanLainFocus = FocusNode();
  final _kunciTujuan = GlobalKey();
  // Titik awal & tujuan animasi terbang ke keranjang.
  final _tombolKeranjangKey = GlobalKey();
  final _ikonKeranjangKey = GlobalKey();

  /// Tujuan yang disimpan, atau null bila belum lengkap.
  String? get _tujuanAcara =>
      tujuanAcaraTersimpan(_tujuanDipilih, _tujuanLainController.text);

  // Data dimuat SEKARANG (tanpa menambah latensi), tetapi formulir baru
  // dibangun setelah transisi masuk selesai: animasi buka halaman tidak
  // terganggu rebuild formulir penuh di tengah jalan.
  final Completer<void> _transisiSelesai = Completer<void>();
  bool _transisiDipantau = false;

  @override
  void initState() {
    super.initState();

    _isiKontakDariProfil();
    _loadProfileLocation();
    _loadData();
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

  /// Isi nama & WhatsApp dari Profil, hanya kolom yang masih kosong
  /// (tidak menimpa yang sudah diketik pelanggan). Dipanggil saat
  /// layar dibuka dan setelah tamu login di tengah pemesanan.
  void _isiKontakDariProfil() {
    if (namaController.text.trim().isEmpty) {
      namaController.text = KontakProfil.nama ?? '';
    }
    if (nomorController.text.trim().isEmpty) {
      nomorController.text = KontakProfil.nomor ?? '';
    }
  }

  @override
  void dispose() {
    namaController.dispose();
    nomorController.dispose();
    _namaFocus.dispose();
    _nomorFocus.dispose();
    catatanController.dispose();
    lokasiAcaraController.dispose();
    _tujuanLainController.dispose();
    _tujuanLainFocus.dispose();
    super.dispose();
  }

  /// Teks lokasi hasil isian otomatis; selama isian masih sama dengan
  /// ini, pelanggan belum memilih lokasi sendiri.
  String _lokasiOtomatis = '';

  // Isian awal lokasi acara: alamat utama Daftar Alamat, atau (sambil
  // menunggu / bila belum ada) lokasi default Profil.
  void _loadProfileLocation() {
    final metadata = supabase.auth.currentUser?.userMetadata;
    final lokasi = metadata?['lokasi_default'];

    if (lokasi is Map) {
      lokasiAcaraController.text = lokasi['alamat']?.toString() ?? '';
      lokasiLatitude = double.tryParse(lokasi['latitude']?.toString() ?? '');
      lokasiLongitude = double.tryParse(lokasi['longitude']?.toString() ?? '');
    }
    _lokasiOtomatis = lokasiAcaraController.text.trim();
    _loadAlamatUtama();
  }

  Future<void> _loadAlamatUtama() async {
    final utama = await AlamatService.utamaAman();
    await _transisiSelesai.future;
    if (!mounted || utama == null) return;
    // Jangan menimpa lokasi yang sudah dipilih pelanggan.
    if (lokasiAcaraController.text.trim() != _lokasiOtomatis) return;
    setState(() {
      lokasiAcaraController.text = utama.alamat;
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
          initialAddress: lokasiAcaraController.text.trim().isEmpty
              ? null
              : lokasiAcaraController.text.trim(),
          initialLatitude: lokasiLatitude,
          initialLongitude: lokasiLongitude,
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      lokasiAcaraController.text = result.address;
      lokasiLatitude = result.latitude;
      lokasiLongitude = result.longitude;
    });
  }

  Future<void> _loadData() async {
    // Dari initState status sudah "memuat"; setState hanya perlu saat
    // dimuat ulang dari tombol Coba Lagi.
    if (!isLoading || errorMessage != null) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      // Paket & tarian diambil paralel, bukan berurutan.
      // Future.wait meneruskan error asli (pesan error tetap sama).
      final hasil = await Future.wait<Object>([
        _paketService.getPaketBySanggar(widget.sanggarId),
        _paketService.getTarianUnggulan(widget.sanggarId),
      ]);
      List<PaketSanggar> paket = hasil[0] as List<PaketSanggar>;
      List<Map<String, dynamic>> tarian =
          hasil[1] as List<Map<String, dynamic>>;

      // Fallback dinamis: Jika sanggar belum memiliki paket di database,
      // sediakan tier standar (1 Tarian @ 1jt, 2 Tarian @ 1.5jt, 3 Tarian @ 20jt)
      if (paket.isEmpty) {
        paket = PaketService.getDefaultPaketList(widget.sanggarId);
      }

      // Fallback tarian: Jika sanggar belum menambahkan tarian unggulan,
      // berikan pilihan tarian standar agar pemesanan tidak terhambat.
      if (tarian.isEmpty) {
        final prefix = widget.sanggarId
            .replaceAll('-', '')
            .padRight(12, '0')
            .substring(0, 12);
        tarian = [
          {
            'id': '00000001-0000-4000-9000-$prefix',
            'nama_karya': 'Tari Tradisional Kreasi',
            'nama_tari': 'Tari Tradisional Kreasi',
            'deskripsi': 'Pementasan tarian khas daerah',
          },
          {
            'id': '00000002-0000-4000-9000-$prefix',
            'nama_karya': 'Tari Penyambutan / Resepsi',
            'nama_tari': 'Tari Penyambutan / Resepsi',
            'deskripsi': 'Tarian selamat datang untuk acara resmi',
          },
          {
            'id': '00000003-0000-4000-9000-$prefix',
            'nama_karya': 'Tari Nusantara Kontemporer',
            'nama_tari': 'Tari Nusantara Kontemporer',
            'deskripsi': 'Kolaborasi seni gerak pertunjukan memukau',
          },
        ];
      }

      await _transisiSelesai.future;
      if (!mounted) return;

      // Data + pilihan otomatis diterapkan dalam satu rebuild.
      setState(() {
        paketList = paket;
        tarianUnggulan = tarian;
        isLoading = false;

        // AUTO-PILIH KALAU DATANG DARI TAP LANGSUNG TARIAN
        if (widget.preselectedTarianId != null) {
          _terapkanPreselect();
        } else if (paketList.isNotEmpty && selectedPaket == null) {
          _pilihPaket(paketList.first);
        }
      });
    } catch (e) {
      await _transisiSelesai.future;
      if (!mounted) return;

      setState(() {
        errorMessage =
            '${t(context, 'Gagal memuat paket', 'Failed to load packages')}: ${pesanGalatUmum(e)}';
        isLoading = false;
      });
    }
  }

  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  String formatRupiah(num value) => _rupiah.format(value);

  void _pilihPaket(PaketSanggar paket) {
    setState(() {
      selectedPaket = paket;
      selectedTarianIds.clear();
      waktuTarian = List.filled(paket.jumlahTarian, null);
      _jamManual.clear();
    });
  }

  // ============================================================
  // TERAPKAN PRESELECT (dari tap langsung kartu tarian unggulan)
  // ============================================================

  void _terapkanPreselect() {
    final tarianId = widget.preselectedTarianId;
    if (tarianId == null) return;

    final adaTarianNya = tarianUnggulan.any(
      (t) => t['id'].toString() == tarianId,
    );

    if (!adaTarianNya) return;

    // Cari paket 1 Tarian -- ini yang cocok untuk pemesanan
    // 1 tarian spesifik.
    PaketSanggar? paketSatu;
    for (final p in paketList) {
      if (p.jumlahTarian == 1) {
        paketSatu = p;
        break;
      }
    }

    if (paketSatu == null) return;

    // Dipanggil di dalam setState _loadData (satu rebuild bersama data).
    selectedPaket = paketSatu;
    // Paket terpilih di luar kartu yang tampil: daftar langsung terbuka.
    if (paketList.indexOf(paketSatu) >= batasDaftarRingkas) isExpanded = true;
    selectedTarianIds
      ..clear()
      ..add(tarianId);
    waktuTarian = List.filled(paketSatu.jumlahTarian, null);
    _jamManual.clear();
  }

  void _toggleTarian(String id) {
    final maxTarian = selectedPaket?.jumlahTarian ?? 0;

    setState(() {
      if (selectedTarianIds.contains(id)) {
        selectedTarianIds.remove(id);
      } else {
        if (selectedTarianIds.length >= maxTarian) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${t(context, 'Paket ini hanya untuk', 'This package allows only')} $maxTarian ${t(context, 'tarian. Hapus salah satu pilihan dulu untuk mengganti.', 'dances. Remove one selection before choosing another.')}',
              ),
            ),
          );
          return;
        }
        selectedTarianIds.add(id);
      }
    });
  }

  Future<void> _pilihTanggal() async {
    final now = DateTime.now();

    final result = await showDatePicker(
      context: context,
      initialDate: tanggalAcara ?? now.add(const Duration(days: 3)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );

    if (result != null && mounted) {
      setState(() => tanggalAcara = result);
    }
  }

  Future<void> _pilihWaktu(int index) async {
    final result = await pilihJam24(
      context,
      initialTime: waktuTarian.isNotEmpty && waktuTarian[index] != null
          ? waktuTarian[index]!
          : const TimeOfDay(hour: 19, minute: 0),
    );

    if (result != null && mounted) {
      setState(() {
        if (waktuTarian.length > index) {
          waktuTarian[index] = result;
          if (index == 0) {
            _isiOtomatisJam();
          } else {
            _jamManual.add(index);
          }
        }
      });
    }
  }

  /// Jam tarian 2, 3, ... mengikuti jam tarian 1 (+20 menit per tarian,
  /// atau sama bila tampil bersamaan), kecuali yang dipilih sendiri.
  void _isiOtomatisJam() {
    final pertama = waktuTarian.isEmpty ? null : waktuTarian[0];
    if (pertama == null) return;
    for (var i = 1; i < waktuTarian.length; i++) {
      if (_jamManual.contains(i)) continue;
      waktuTarian[i] = jamIsiOtomatis(pertama, i, bersamaan: _tampilBersamaan);
    }
  }

  /// Jadwal multi-tarian melanggar jeda 15 menit (tanpa mode bersamaan).
  bool get _jadwalBentrok =>
      waktuTarian.length > 1 &&
      !_tampilBersamaan &&
      !jadwalTarianBerjarak(waktuTarian);

  Future<void> _tambahKeKeranjang() async {
    if (!await pastikanLogin(
      context,
      alasan: t(
        context,
        'Masuk dulu untuk menyimpan pesanan ke keranjang.',
        'Sign in first to save your order to the cart.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    // Tamu yang baru login: kontak dari Profil mengisi kolom kosong.
    setState(_isiKontakDariProfil);
    if (!formKey.currentState!.validate()) {
      // Kolom yang salah langsung disorot dan digulir ke layar.
      if (namaController.text.trim().isEmpty) {
        _namaFocus.requestFocus();
      } else if (!KontakProfil.nomorValid(nomorController.text)) {
        _nomorFocus.requestFocus();
      }
      return;
    }

    if (selectedPaket == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(context, 'Pilih paket dulu ya', 'Please choose a package first.'),
          ),
        ),
      );
      return;
    }

    if (selectedTarianIds.length != selectedPaket!.jumlahTarian) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Pilih', 'Choose')} ${selectedPaket!.jumlahTarian} ${t(context, 'tarian sesuai paket', 'dances according to the package')}',
          ),
        ),
      );
      return;
    }

    if (tanggalAcara == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Pilih tanggal acara dulu ya',
              'Please choose the event date first.',
            ),
          ),
        ),
      );
      return;
    }

    if (waktuTarian.any((w) => w == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Pilih jam acara untuk semua tarian dulu ya',
              'Please choose the event time for all dances first.',
            ),
          ),
        ),
      );
      return;
    }

    if (_jadwalBentrok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(pesanJedaTarian)));
      return;
    }

    if (_tujuanAcara == null) {
      final lainnya = _tujuanDipilih == _tujuanLainnya;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lainnya
                ? t(
                    context,
                    'Tuliskan tujuan acaramu dulu ya',
                    'Please describe the purpose of your event.',
                  )
                : t(
                    context,
                    'Pilih tujuan acara dulu ya',
                    'Please choose the purpose of the event first.',
                  ),
          ),
        ),
      );
      final konteks = _kunciTujuan.currentContext;
      if (konteks != null && konteks.mounted) {
        await Scrollable.ensureVisible(
          konteks,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          alignment: 0.1,
        );
      }
      if (lainnya) _tujuanLainFocus.requestFocus();
      return;
    }

    if (lokasiAcaraController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Pilih lokasi acara dulu ya',
              'Please choose the event location first.',
            ),
          ),
        ),
      );
      return;
    }

    setState(() => isSubmitting = true);

    try {
      final tarianDipilih = tarianUnggulan
          .where((t) => selectedTarianIds.contains(t['id'].toString()))
          .map(
            (t) => {
              'id': t['id'].toString(),
              'nama':
                  (t['nama_karya'] ?? t['nama_tari'] ?? t['nama'] ?? 'Tarian')
                      .toString(),
            },
          )
          .toList();

      final waktuString = waktuTarian.isNotEmpty && waktuTarian[0] != null
          ? '${waktuTarian[0]!.hour.toString().padLeft(2, '0')}:'
                '${waktuTarian[0]!.minute.toString().padLeft(2, '0')}:00'
          : null;

      // Baris sistem (jam tiap tarian, tujuan acara) di atas, catatan
      // pelanggan di bawah; CatatanPesanan memisahkannya kembali.
      final barisSistem = <String>[];
      if (waktuTarian.length > 1) {
        for (int i = 0; i < waktuTarian.length; i++) {
          final time = waktuTarian[i];
          if (time != null) {
            barisSistem.add(
              'Jam Tarian ${i + 1}: ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
            );
          }
        }
      }
      if (waktuTarian.length > 1 && _tampilBersamaan) {
        barisSistem.add(barisTampilBersamaan);
      }
      barisSistem.add('Tujuan acara: ${_tujuanAcara!}');

      final catatanPelanggan = catatanController.text.trim();
      final finalCatatan = [
        barisSistem.join('\n'),
        if (catatanPelanggan.isNotEmpty) catatanPelanggan,
      ].join('\n\n');

      // Simpan catatan pemesanan ke tabel bookings (Supabase)
      try {
        final uid = supabase.auth.currentUser?.id;
        final tanggalString =
            '${tanggalAcara!.year.toString().padLeft(4, '0')}-'
            '${tanggalAcara!.month.toString().padLeft(2, '0')}-'
            '${tanggalAcara!.day.toString().padLeft(2, '0')}';

        final bookingPayload = {
          'user_id': ?uid,
          'sanggar_id': widget.sanggarId,
          'package_id': selectedPaket!.id,
          'package_name': selectedPaket!.labelPaket,
          'customer_name': namaController.text.trim(),
          'nama_pemesan': namaController.text.trim(),
          'whatsapp_number': nomorController.text.trim(),
          'nomor_telepon': nomorController.text.trim(),
          'event_date': tanggalString,
          'tanggal_acara': tanggalString,
          'event_time': waktuString,
          'waktu_acara': waktuString,
          'location': lokasiAcaraController.text.trim(),
          'lokasi_acara': lokasiAcaraController.text.trim(),
          'notes': finalCatatan,
          'catatan': finalCatatan,
          'total_price': selectedPaket!.harga,
          'total_harga': selectedPaket!.harga,
          'status': 'pending',
          'created_at': DateTime.now().toIso8601String(),
        };

        // 1. Submit ke tabel bookings
        try {
          await supabase.from('bookings').insert(bookingPayload);
        } catch (e) {
          debugPrint('[PesanPaket] Catatan simpan bookings (non-blocking): $e');
        }

        // 2. Submit ke tabel booking_sanggar bila tersedia
        try {
          await supabase.from('booking_sanggar').insert({
            'user_id': ?uid,
            'sanggar_id': widget.sanggarId,
            'nama_pemesan': namaController.text.trim(),
            'nomor_telepon': nomorController.text.trim(),
            'catatan': finalCatatan,
            'total_harga': selectedPaket!.harga,
            'tempat_booking': lokasiAcaraController.text.trim(),
            'jam_mulai_booking': waktuString,
            'status': 'pending',
            'created_at': DateTime.now().toIso8601String(),
          });
        } catch (e) {
          debugPrint(
            '[PesanPaket] Catatan simpan booking_sanggar (non-blocking): $e',
          );
        }
      } catch (e) {
        debugPrint('[PesanPaket] Rekam booking: $e');
      }

      final keranjangId = await _keranjangService.tambahKeKeranjang(
        sanggarId: widget.sanggarId,
        paketId: selectedPaket!.id,
        jumlahTarian: selectedPaket!.jumlahTarian,
        harga: selectedPaket!.harga,
        namaPemesan: namaController.text.trim(),
        nomorTelepon: nomorController.text.trim(),
        tanggalAcara: tanggalAcara!,
        waktuAcara: waktuString,
        lokasiAcara: lokasiAcaraController.text.trim(),
        catatan: finalCatatan,
        tarianDipilih: tarianDipilih
            .map((t) => {'id': t['id']!, 'nama': t['nama']!})
            .toList(),
      );

      // Nama/nomor yang diketik di sini melengkapi Profil yang masih
      // kosong, di latar belakang (tidak menimpa, tidak menghambat).
      unawaited(
        KontakProfil.lengkapiBilaKosong(
          nama: namaController.text,
          nomor: nomorController.text,
        ),
      );

      if (!mounted) return;

      if (widget.langsungPesan) {
        // Checkout hanya pesanan ini, bukan seluruh isi keranjang.
        unawaited(KeranjangService.segarkanJumlahKeranjang());
        Navigator.pushReplacement(
          context,
          ruteRingan((_) => CheckoutScreen(itemIds: {keranjangId})),
        );
      } else {
        // Item terbang ke ikon keranjang (badge naik & memantul), toast
        // muncul, lalu kembali ke halaman sanggar setelah pantulannya
        // terlihat.
        final fotoTarian = tarianUnggulan
            .where((t) => selectedTarianIds.contains(t['id'].toString()))
            .map((t) => t['foto_url']?.toString())
            .firstWhere((u) => (u ?? '').trim().isNotEmpty, orElse: () => null);
        await FlyToCart.terbang(
          context,
          dari: _tombolKeranjangKey,
          ke: _ikonKeranjangKey,
          gambar: FlyToCart.gambarBulat(fotoTarian),
        );
        if (!mounted) return;
        tampilkanToastKeranjang(context);
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (!mounted) return;
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${t(context, 'Gagal menambah keranjang', 'Failed to add to cart')}: ${pesanGalatUmum(e)}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        foregroundColor: Colors.black87,
        title: Text(
          '${t(context, 'Pesan Paket', 'Book Package')} - ${widget.namaSanggar}',
        ),
        actions: [
          CartIconButton(key: _ikonKeranjangKey),
          const SizedBox(width: 4),
        ],
      ),
      body: isLoading
          ? const Center(
              child: RepaintBoundary(
                child: CircularProgressIndicator(color: _orange),
              ),
            )
          : errorMessage != null
          ? _buildError()
          : (paketList.isEmpty ? _buildFallbackDanForm() : _buildForm()),
    );
  }

  Widget _buildFallbackDanForm() {
    paketList = PaketService.getDefaultPaketList(widget.sanggarId);
    if (selectedPaket == null && paketList.isNotEmpty) {
      selectedPaket = paketList.first;
      waktuTarian = List.filled(selectedPaket!.jumlahTarian, null);
    }
    return _buildForm();
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadData,
              child: Text(t(context, 'Coba Lagi', 'Try Again')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t(context, 'Pilih Paket', 'Choose a Package'),
            key: _judulPaketKey,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            t(
              context,
              'Harga sudah ditentukan sanggar, tidak bisa dinego di aplikasi.',
              'Prices are set by the studio and cannot be negotiated in the app.',
            ),
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 10),

          ...daftarRingkas(paketList, terbuka: isExpanded).map(_buildPaketCard),
          TombolLihatSemua(
            terbuka: isExpanded,
            jumlah: paketList.length,
            onTap: _bukaTutupPaket,
            warna: _orange,
          ),

          if (selectedPaket != null) ...[
            const SizedBox(height: 20),
            Text(
              '${t(context, 'Pilih', 'Choose')} ${selectedPaket!.jumlahTarian} ${t(context, 'Tarian Unggulan', 'Featured Dances')}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '${t(context, 'Terpilih', 'Selected')} ${selectedTarianIds.length}/${selectedPaket!.jumlahTarian}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            if (tarianUnggulan.isEmpty)
              Text(
                t(
                  context,
                  'Sanggar ini belum menambahkan tarian unggulan.',
                  'This studio has not added any featured dances yet.',
                ),
              )
            else
              ...tarianUnggulan.map(_buildTarianTile),
          ],

          const SizedBox(height: 20),
          Text(
            t(context, 'Detail Acara', 'Event Details'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),

          TextFormField(
            controller: namaController,
            focusNode: _namaFocus,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: 100,
            onFieldSubmitted: (_) => _nomorFocus.requestFocus(),
            decoration: _dekorasiKontak(
              label: t(context, 'Nama Pemesan', 'Customer Name'),
              hint: t(context, 'Nama lengkap', 'Full name'),
            ),
            validator: (v) => (v ?? '').trim().isEmpty
                ? t(context, 'Nama pemesan wajib diisi', 'Name is required')
                : null,
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: nomorController,
            focusNode: _nomorFocus,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            maxLength: 20,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')),
            ],
            decoration: _dekorasiKontak(
              label: t(context, 'Nomor WhatsApp', 'WhatsApp Number'),
              hint: '08xx xxxx xxxx',
              // Hanya bila Profil belum punya nomor: beri tahu bahwa
              // nomor ini sekaligus disimpan, tanpa harus ke Profil.
              helper: KontakProfil.nomor == null
                  ? t(
                      context,
                      'Dipakai sanggar untuk konfirmasi. Sekaligus tersimpan ke Profil.',
                      'Used by the studio to confirm. Also saved to your Profile.',
                    )
                  : t(
                      context,
                      'Dipakai sanggar untuk konfirmasi pesanan.',
                      'Used by the studio to confirm your order.',
                    ),
            ),
            validator: (v) {
              final nomor = (v ?? '').trim();
              if (nomor.isEmpty) {
                return t(
                  context,
                  'Nomor WhatsApp wajib diisi',
                  'WhatsApp number is required',
                );
              }
              if (!KontakProfil.nomorValid(nomor)) {
                return t(
                  context,
                  'Nomor WhatsApp belum valid (9–15 angka)',
                  'Enter a valid WhatsApp number (9–15 digits)',
                );
              }
              return null;
            },
          ),
          const SizedBox(height: 12),

          InkWell(
            onTap: _pilihTanggal,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: t(context, 'Tanggal Acara', 'Event Date'),
                border: const OutlineInputBorder(),
              ),
              child: Text(
                tanggalAcara == null
                    ? t(context, 'Pilih tanggal', 'Choose date')
                    : DateFormat(
                        'EEEE, d MMMM y',
                        Localizations.localeOf(context).languageCode == 'en'
                            ? 'en_US'
                            : 'id_ID',
                      ).format(tanggalAcara!),
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (selectedPaket == null)
            InkWell(
              onTap: () => _pilihWaktu(0),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: t(context, 'Jam Acara', 'Event Time'),
                  border: const OutlineInputBorder(),
                ),
                child: Text(
                  waktuTarian.isEmpty || waktuTarian[0] == null
                      ? t(context, 'Pilih jam', 'Choose time')
                      : formatJamWib(waktuTarian[0]!),
                ),
              ),
            )
          else
            ...List.generate(selectedPaket!.jumlahTarian, (index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: () => _pilihWaktu(index),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText:
                          '${t(context, 'Jam Tarian', 'Dance Time')} ${index + 1}',
                      border: const OutlineInputBorder(),
                    ),
                    child: Text(
                      waktuTarian.length > index && waktuTarian[index] != null
                          ? formatJamWib(waktuTarian[index]!)
                          : t(context, 'Pilih jam', 'Choose time'),
                    ),
                  ),
                ),
              );
            }),

          if ((selectedPaket?.jumlahTarian ?? 0) > 1) _buildOpsiBersamaan(),

          const SizedBox(height: 12),
          _buildTujuanAcara(),
          const SizedBox(height: 24),

          _buildLocationCard(),

          const SizedBox(height: 12),

          TextFormField(
            controller: catatanController,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: t(context, 'Catatan (opsional)', 'Notes (optional)'),
              border: const OutlineInputBorder(),
            ),
          ),

          const SizedBox(height: 24),

          if (selectedPaket != null) _buildRingkasan(),

          const SizedBox(height: 16),

          SizedBox(
            key: _tombolKeranjangKey,
            width: double.infinity,
            child: TombolGradien(
              onPressed: _tambahKeKeranjang,
              memuat: isSubmitting,
              height: 50,
              child: Text(
                widget.langsungPesan
                    ? t(context, 'Beli Langsung', 'Buy Now')
                    : t(context, '+ Keranjang', '+ Cart'),
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// Kotak centang tampil bersamaan + pesan jeda 15 menit langsung di
  /// bawah jam tarian (bukan hanya saat menekan tombol pesan).
  Widget _buildOpsiBersamaan() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_jadwalBentrok)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(
              pesanJedaTarian,
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        CheckboxListTile(
          value: _tampilBersamaan,
          onChanged: (nilai) => setState(() {
            _tampilBersamaan = nilai ?? false;
            _isiOtomatisJam();
          }),
          title: Text(
            labelTampilBersamaan,
            style: const TextStyle(fontSize: 13.5),
          ),
          activeColor: _orange,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          dense: true,
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }

  Widget _buildTujuanAcara() {
    return PilihanTujuanAcara(
      key: _kunciTujuan,
      terpilih: _tujuanDipilih,
      onPilih: (id) => setState(() => _tujuanDipilih = id),
      lainController: _tujuanLainController,
      lainFocus: _tujuanLainFocus,
      keterangan: t(
        context,
        'Membantu sanggar menyiapkan pertunjukan yang sesuai.',
        'Helps the studio prepare the right performance.',
      ),
    );
  }

  Widget _buildLocationCard() {
    final alamat = lokasiAcaraController.text.trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Lokasi Acara', 'Event Location'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            alamat.isEmpty
                ? t(context, 'Belum dipilih', 'Not selected')
                : alamat,
            style: TextStyle(
              fontSize: 13,
              color: alamat.isEmpty ? Colors.grey : Colors.black87,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _pickEventLocation,
              style: OutlinedButton.styleFrom(
                foregroundColor: _orange,
                side: const BorderSide(color: _orange),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                alamat.isEmpty
                    ? t(
                        context,
                        'Pilih Lokasi di Peta',
                        'Choose Location on Map',
                      )
                    : t(
                        context,
                        'Ubah Lokasi di Peta',
                        'Change Location on Map',
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _dekorasiKontak({
    required String label,
    required String hint,
    String? helper,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      helperMaxLines: 2,
      counterText: '',
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      filled: true,
      fillColor: Colors.white,
    );
  }

  Widget _buildPaketCard(PaketSanggar paket) {
    final isSelected = selectedPaket?.id == paket.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _pilihPaket(paket),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected ? _orange.withValues(alpha: 0.08) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? _orange : Colors.grey.shade300,
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: isSelected ? _orange : Colors.grey,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t(context, 'Paket', 'Package')} ${paket.jumlahTarian} ${t(context, 'Tarian', 'Dances')}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (paket.keterangan != null &&
                        paket.keterangan!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          (Localizations.localeOf(context).languageCode ==
                                      'en' &&
                                  (paket.keteranganEn ?? '').trim().isNotEmpty)
                              ? paket.keteranganEn!
                              : (paket.keterangan ?? ''),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                formatRupiah(paket.harga),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _orange,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTarianTile(Map<String, dynamic> dance) {
    final id = dance['id'].toString();
    final nama = localizedDataValue(
      context,
      dance,
      idKeys: const ['nama_karya', 'nama_tari', 'nama'],
      enKeys: const ['nama_karya_en', 'nama_tari_en', 'nama_en'],
      fallback: t(context, 'Tarian', 'Dance'),
    );
    final isChecked = selectedTarianIds.contains(id);

    return CheckboxListTile(
      value: isChecked,
      onChanged: (_) => _toggleTarian(id),
      title: Text(nama),
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: _orange,
      contentPadding: EdgeInsets.zero,
    );
  }

  Widget _buildRingkasan() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'Ringkasan Harga', 'Price Summary'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(selectedPaket!.labelPaket),
              Text(
                formatRupiah(selectedPaket!.harga),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _orange,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            t(
              context,
              'Harga tetap, sudah termasuk pilihan tarian di atas.',
              'Fixed price, including the dance selection above.',
            ),
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
