import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/rute_ringan.dart';
import '../auth/auth_guard.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/layanan_notifikasi.dart';
import '../services/booking_events.dart';
import '../widgets/pilih_jam_dialog.dart';
import 'upload_bukti_booking_screen.dart';
import 'location_picker_screen.dart';
import '../l10n/localized_text.dart';

class BookingSanggarScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;
  final Map<String, dynamic> jadwal;

  const BookingSanggarScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
    required this.jadwal,
  });

  @override
  State<BookingSanggarScreen> createState() => _BookingSanggarScreenState();
}

class _BookingSanggarScreenState extends State<BookingSanggarScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  final formKey = GlobalKey<FormState>();

  final namaController = TextEditingController();
  final nomorController = TextEditingController();
  final tempatController = TextEditingController();
  final catatanController = TextEditingController();

  bool isSubmitting = false;

  bool isCheckingSchedule = true;
  bool scheduleStillAvailable = true;

  // Jam & tarif dari jadwal asli.
  TimeOfDay? jadwalJamMulai;
  TimeOfDay? jadwalJamSelesai;

  // Jam mulai & jam selesai yang dipilih pelanggan (default =
  // sama dengan jadwal asli, boleh disesuaikan kalau tarif
  // per menit tersedia, selama masih di dalam rentang jadwal).
  TimeOfDay? selectedJamMulai;
  TimeOfDay? selectedJamSelesai;

  double? tarifPerMenit;

  // Lokasi acara: default dari Profil, bisa diganti lewat peta.
  double? lokasiLatitude;
  double? lokasiLongitude;

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    final user = supabase.auth.currentUser;

    final metadata = user?.userMetadata;

    final nama = metadata?['nama']?.toString();

    if (nama != null && nama.trim().isNotEmpty) {
      namaController.text = nama;
    }

    _loadProfileLocation();

    jadwalJamMulai = _parseTime(widget.jadwal['jam_mulai']);
    jadwalJamSelesai = _parseTime(widget.jadwal['jam_selesai']);
    selectedJamMulai = jadwalJamMulai;
    selectedJamSelesai = jadwalJamSelesai;
    tarifPerMenit = _hitungTarifPerMenit();

    // Supaya Ringkasan Pemesanan ikut ter-update saat pelanggan
    // mengetik tempat booking.
    tempatController.addListener(_onFormFieldChanged);

    _checkSchedule();
  }

  void _onFormFieldChanged() {
    if (mounted) setState(() {});
  }

  void _loadProfileLocation() {
    final metadata = supabase.auth.currentUser?.userMetadata;
    final lokasi = metadata?['lokasi_default'];

    if (lokasi is Map) {
      tempatController.text = lokasi['alamat']?.toString() ?? '';
      lokasiLatitude = double.tryParse(lokasi['latitude']?.toString() ?? '');
      lokasiLongitude = double.tryParse(lokasi['longitude']?.toString() ?? '');
      return;
    }

    // Fallback untuk profil lama yang mungkin masih menyimpan alamat
    // langsung di metadata.
    tempatController.text =
        metadata?['alamat']?.toString() ??
        metadata?['alamat_lengkap']?.toString() ??
        '';
  }

  Future<void> _pickEventLocation() async {
    final result = await Navigator.push<PickedLocation>(
      context,
      ruteRingan(
        (_) => LocationPickerScreen(
          initialAddress: tempatController.text.trim().isEmpty
              ? null
              : tempatController.text.trim(),
          initialLatitude: lokasiLatitude,
          initialLongitude: lokasiLongitude,
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      tempatController.text = result.address;
      lokasiLatitude = result.latitude;
      lokasiLongitude = result.longitude;
    });
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    tempatController.removeListener(_onFormFieldChanged);

    namaController.dispose();
    nomorController.dispose();
    tempatController.dispose();
    catatanController.dispose();

    super.dispose();
  }

  // ============================================================
  // CHECK SCHEDULE
  // ============================================================

  Future<void> _checkSchedule() async {
    final jadwalId = widget.jadwal['id'];

    if (jadwalId == null) {
      if (!mounted) return;

      setState(() {
        isCheckingSchedule = false;
        scheduleStillAvailable = false;
      });

      return;
    }

    try {
      final schedule = await supabase
          .from('jadwal_sanggar')
          .select('id, status')
          .eq('id', jadwalId)
          .maybeSingle();

      if (schedule == null) {
        throw Exception(tr('Jadwal tidak ditemukan.', 'Schedule not found.'));
      }

      final scheduleStatus = schedule['status']?.toString().toLowerCase();

      // ----------------------------------------------------------
      // CEK BOOKING
      // ----------------------------------------------------------

      final bookings = await supabase
          .from('booking_sanggar')
          .select('id, status')
          .eq('jadwal_id', jadwalId);

      bool hasActiveBooking = false;

      for (final booking in bookings) {
        final status = booking['status']?.toString().toLowerCase();

        if (status != 'rejected' &&
            status != 'cancelled' &&
            status != 'canceled' &&
            status != 'completed') {
          hasActiveBooking = true;
          break;
        }
      }

      final available =
          scheduleStatus != 'booked' &&
          scheduleStatus != 'unavailable' &&
          !hasActiveBooking;

      if (!mounted) return;

      setState(() {
        isCheckingSchedule = false;
        scheduleStillAvailable = available;
      });
    } catch (e) {
      debugPrint('Gagal mengecek jadwal: $e');

      if (!mounted) return;

      setState(() {
        isCheckingSchedule = false;
        scheduleStillAvailable = false;
      });
    }
  }

  // ============================================================
  // FORMAT RUPIAH
  // ============================================================

  String formatRupiah(dynamic value) {
    final number = double.tryParse(value?.toString() ?? '') ?? 0;

    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(number);
  }

  // ============================================================
  // FORMAT TANGGAL
  // ============================================================

  String formatTanggal(dynamic value) {
    if (value == null) {
      return '-';
    }

    try {
      final date = DateTime.parse(value.toString());

      return DateFormat('EEEE, dd MMMM yyyy', lokalTanggal).format(date);
    } catch (_) {
      return value.toString();
    }
  }

  // ============================================================
  // FORMAT JAM
  // ============================================================

  String formatJam(dynamic value) {
    if (value == null) {
      return '-';
    }

    final jam = value.toString();

    if (jam.length >= 5) {
      return jam.substring(0, 5);
    }

    return jam;
  }

  String _formatTimeOfDay(TimeOfDay? time) {
    if (time == null) return '-';

    return formatJamWib(time);
  }

  // ============================================================
  // PARSE HELPERS
  // ============================================================

  TimeOfDay? _parseTime(dynamic value) {
    if (value == null) return null;

    final text = value.toString();

    final parts = text.split(':');

    if (parts.length < 2) return null;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) return null;

    return TimeOfDay(hour: hour, minute: minute);
  }

  double? _parseDoubleOrNull(dynamic value) {
    if (value == null) return null;

    return double.tryParse(value.toString());
  }

  // ============================================================
  // HITUNG TARIF PER MENIT
  //
  // Kalau admin sudah mengisi harga_per_menit di jadwal, pakai
  // itu. Kalau belum diisi, dihitung otomatis dari harga paket
  // dibagi durasi jadwal asli -- supaya jam booking tetap bisa
  // disesuaikan pelanggan tanpa admin harus mengisi manual.
  // ============================================================

  double? _hitungTarifPerMenit() {
    final tarifManual = _parseDoubleOrNull(widget.jadwal['harga_per_menit']);

    if (tarifManual != null && tarifManual > 0) {
      return tarifManual;
    }

    final hargaPaket = _parseDoubleOrNull(widget.jadwal['harga']);

    if (hargaPaket == null ||
        hargaPaket <= 0 ||
        jadwalJamMulai == null ||
        jadwalJamSelesai == null) {
      return null;
    }

    final durasiJadwalMenit =
        _timeToMinutes(jadwalJamSelesai!) - _timeToMinutes(jadwalJamMulai!);

    if (durasiJadwalMenit <= 0) return null;

    return hargaPaket / durasiJadwalMenit;
  }

  String _timeToString(TimeOfDay time) {
    String two(int n) => n.toString().padLeft(2, '0');

    return '${two(time.hour)}:${two(time.minute)}:00';
  }

  int _timeToMinutes(TimeOfDay time) => time.hour * 60 + time.minute;

  String _formatDurasi(int minutes) {
    if (minutes <= 0) return '-';

    final jam = minutes ~/ 60;
    final menit = minutes % 60;

    if (jam > 0 && menit > 0) {
      return tr('$jam jam $menit menit', '$jam hr $menit min');
    }
    if (jam > 0) return tr('$jam jam', '$jam hr');

    return tr('$menit menit', '$menit min');
  }

  // ============================================================
  // KALKULASI DURASI & HARGA
  // ============================================================

  bool get bisaSesuaikanJadwal =>
      tarifPerMenit != null &&
      tarifPerMenit! > 0 &&
      jadwalJamMulai != null &&
      jadwalJamSelesai != null;

  int get durasiMenit {
    if (selectedJamMulai == null || selectedJamSelesai == null) return 0;

    final start = _timeToMinutes(selectedJamMulai!);
    final end = _timeToMinutes(selectedJamSelesai!);

    final diff = end - start;

    return diff > 0 ? diff : 0;
  }

  bool get isJadwalDisesuaikan {
    if (jadwalJamMulai == null ||
        jadwalJamSelesai == null ||
        selectedJamMulai == null ||
        selectedJamSelesai == null) {
      return false;
    }

    return _timeToMinutes(selectedJamMulai!) !=
            _timeToMinutes(jadwalJamMulai!) ||
        _timeToMinutes(selectedJamSelesai!) !=
            _timeToMinutes(jadwalJamSelesai!);
  }

  double get totalHargaEstimasi {
    final hargaPaket =
        double.tryParse(widget.jadwal['harga']?.toString() ?? '') ?? 0;

    if (isJadwalDisesuaikan && tarifPerMenit != null) {
      return durasiMenit * tarifPerMenit!;
    }

    return hargaPaket;
  }

  // ============================================================
  // PILIH JAM MULAI
  // ============================================================

  Future<void> _pickJamMulai() async {
    if (!bisaSesuaikanJadwal) return;

    final picked = await pilihJam24(
      context,
      initialTime: selectedJamMulai ?? jadwalJamMulai!,
      helpText: tr('Jam Mulai (WIB)', 'Start Time (WIB)'),
    );

    if (picked == null || !mounted) return;

    final pickedMinutes = _timeToMinutes(picked);
    final batasAwalMinutes = _timeToMinutes(jadwalJamMulai!);
    final batasAkhirMinutes = _timeToMinutes(jadwalJamSelesai!);
    final selesaiMinutes = selectedJamSelesai != null
        ? _timeToMinutes(selectedJamSelesai!)
        : batasAkhirMinutes;

    if (pickedMinutes < batasAwalMinutes ||
        pickedMinutes >= batasAkhirMinutes) {
      _showError(
        tr(
          'Jam mulai harus di antara ${_formatTimeOfDay(jadwalJamMulai)} '
              'dan ${_formatTimeOfDay(jadwalJamSelesai)}.',
          'Start time must be between ${_formatTimeOfDay(jadwalJamMulai)} and ${_formatTimeOfDay(jadwalJamSelesai)}.',
        ),
      );
      return;
    }

    if (pickedMinutes >= selesaiMinutes) {
      _showError(
        tr(
          'Jam mulai harus lebih kecil dari jam selesai '
              '(${_formatTimeOfDay(selectedJamSelesai)}).',
          'Start time must be earlier than the end time (${_formatTimeOfDay(selectedJamSelesai)}).',
        ),
      );
      return;
    }

    setState(() {
      selectedJamMulai = picked;
    });
  }

  // ============================================================
  // PILIH JAM SELESAI
  // ============================================================

  Future<void> _pickJamSelesai() async {
    if (!bisaSesuaikanJadwal) return;

    final picked = await pilihJam24(
      context,
      initialTime: selectedJamSelesai ?? jadwalJamSelesai!,
      helpText: tr('Jam Selesai (WIB)', 'End Time (WIB)'),
    );

    if (picked == null || !mounted) return;

    final pickedMinutes = _timeToMinutes(picked);
    final mulaiMinutes = selectedJamMulai != null
        ? _timeToMinutes(selectedJamMulai!)
        : _timeToMinutes(jadwalJamMulai!);
    final maksimalMinutes = _timeToMinutes(jadwalJamSelesai!);

    if (pickedMinutes <= mulaiMinutes) {
      _showError(
        tr(
          'Jam selesai harus lebih besar dari jam mulai '
              '(${_formatTimeOfDay(selectedJamMulai)}).',
          'End time must be later than the start time (${_formatTimeOfDay(selectedJamMulai)}).',
        ),
      );
      return;
    }

    if (pickedMinutes > maksimalMinutes) {
      _showError(
        tr(
          'Jam selesai tidak boleh melebihi jadwal asli '
              '(${_formatTimeOfDay(jadwalJamSelesai)}).',
          'End time cannot exceed the original schedule (${_formatTimeOfDay(jadwalJamSelesai)}).',
        ),
      );
      return;
    }

    setState(() {
      selectedJamSelesai = picked;
    });
  }

  // ============================================================
  // SUBMIT BOOKING
  // ============================================================

  Future<void> submitBooking() async {
    if (!formKey.currentState!.validate()) {
      return;
    }

    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk dulu untuk mengirim booking.',
        'Sign in first to send a booking.',
      ),
    )) {
      return;
    }
    if (!mounted) return;

    final user = supabase.auth.currentUser!;

    final jadwalId = widget.jadwal['id'];

    if (jadwalId == null) {
      _showError(tr('ID jadwal tidak ditemukan.', 'Schedule ID not found.'));
      return;
    }

    // ----------------------------------------------------------
    // PARSE ID JADWAL
    // ----------------------------------------------------------

    final int? parsedJadwalId = jadwalId is int
        ? jadwalId
        : int.tryParse(jadwalId.toString());

    if (parsedJadwalId == null) {
      _showError(tr('ID jadwal tidak valid.', 'Invalid schedule ID.'));
      return;
    }

    // ----------------------------------------------------------
    // VALIDASI SANGGAR UUID
    // ----------------------------------------------------------

    final sanggarId = widget.sanggarId.trim();

    if (sanggarId.isEmpty) {
      _showError(tr('ID sanggar tidak ditemukan.', 'Studio ID not found.'));
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    try {
      final jamMulaiBooking = selectedJamMulai ?? jadwalJamMulai;
      final jamSelesaiBooking = selectedJamSelesai ?? jadwalJamSelesai;

      debugPrint('======================================');
      debugPrint('SUBMIT BOOKING');
      debugPrint('user_id       : ${user.id}');
      debugPrint('sanggar_id    : $sanggarId');
      debugPrint('jadwal_id     : $parsedJadwalId');
      debugPrint('tempat        : ${tempatController.text.trim()}');
      debugPrint('jam_mulai     : $jamMulaiBooking');
      debugPrint('jam_selesai   : $jamSelesaiBooking');
      debugPrint('======================================');

      // ========================================================
      // PANGGIL RPC
      // ========================================================
      //
      // Harga sudah final (sesuai paket jadwal / tarif per menit)
      // -- tidak ada opsi negosiasi, jadi is_negotiable selalu
      // false dan harga_usulan selalu null.
      // ========================================================

      final result = await supabase.rpc(
        'submit_booking_sanggar',
        params: {
          'p_user_id': user.id,
          'p_sanggar_id': sanggarId,
          'p_jadwal_id': parsedJadwalId,
          'p_nama_pemesan': namaController.text.trim(),
          'p_nomor_telepon': nomorController.text.trim(),
          'p_catatan': catatanController.text.trim(),
          'p_tempat_booking': tempatController.text.trim(),
          'p_jam_mulai_booking': jamMulaiBooking != null
              ? _timeToString(jamMulaiBooking)
              : null,
          'p_jam_selesai_booking': jamSelesaiBooking != null
              ? _timeToString(jamSelesaiBooking)
              : null,
          'p_is_negotiable': false,
          'p_harga_usulan': null,
        },
      );

      debugPrint('Booking berhasil: $result');

      // --------------------------------------------------------
      // BERI TAHU LAYAR LAIN (PROFILE, PESANAN SAYA, DLL)
      // --------------------------------------------------------
      BookingEvents.notifyBookingChanged();

      // Booking sudah tersimpan: notifikasi lokal, tanpa menunggu dan
      // tanpa bisa menggagalkan alur ini (lihat LayananNotifikasi).
      unawaited(LayananNotifikasi.pesananBerhasilDibuat());

      if (!mounted) return;

      // ========================================================
      // SUCCESS
      // ========================================================

      final gotoUpload = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.orange),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(tr('Pemesanan Berhasil', 'Booking Successful')),
                ),
              ],
            ),
            content: Text(
              tr(
                'Permintaan pemesanan sudah berhasil '
                    'dikirim. Jadwal tersebut sekarang '
                    'tidak dapat dipesan oleh pengguna lain '
                    'sampai pemesanan dibatalkan atau '
                    'diselesaikan.\n\n'
                    'Lanjutkan dengan mengunggah bukti transfer '
                    'supaya admin bisa segera mengonfirmasi.',
                'Your booking request has been sent. This schedule can no longer be booked by other users until the booking is cancelled or completed.\n\nContinue by uploading your transfer receipt so the admin can confirm it quickly.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(tr('Nanti Saja', 'Later')),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                child: Text(
                  tr('Upload Bukti Transfer', 'Upload Transfer Receipt'),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      );

      if (!mounted) return;

      // --------------------------------------------------------
      // KE LAYAR UPLOAD BUKTI (KALAU DIPILIH)
      // --------------------------------------------------------

      if (gotoUpload == true) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => UploadBuktiBookingScreen(bookingId: result['id']),
          ),
        );

        if (!mounted) return;
      }

      // --------------------------------------------------------
      // KEMBALI KE HALAMAN JADWAL
      // --------------------------------------------------------

      Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      debugPrint('RPC Postgrest Error:');
      debugPrint('message: ${e.message}');
      debugPrint('code   : ${e.code}');
      debugPrint('details: ${e.details}');
      debugPrint('hint   : ${e.hint}');

      if (!mounted) return;

      _showError(
        e.message.isNotEmpty
            ? e.message
            : tr('Gagal membuat pemesanan.', 'Failed to create booking.'),
      );
    } catch (e) {
      debugPrint('Booking error: $e');

      if (!mounted) return;

      _showError(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  // ============================================================
  // ERROR
  // ============================================================

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final paket =
        widget.jadwal['nama_paket']?.toString() ??
        tr('Sewa Sanggar', 'Studio Rental');

    final deskripsi = widget.jadwal['deskripsi']?.toString() ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),

      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
        title: Text(
          tr('Ajukan Pemesanan', 'Submit Booking'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      body: isCheckingSchedule
          ? const Center(child: CircularProgressIndicator(color: Colors.orange))
          : !scheduleStillAvailable
          ? _buildUnavailable()
          : Form(
              key: formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBookingSummary(paket: paket, deskripsi: deskripsi),

                    const SizedBox(height: 24),

                    Text(
                      tr('Data Pemesan', 'Booker Details'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ==================================================
                    // NAMA
                    // ==================================================
                    TextFormField(
                      controller: namaController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: tr('Nama Pemesan', 'Booker Name'),
                        hintText: tr(
                          'Masukkan nama lengkap',
                          'Enter full name',
                        ),
                        prefixIcon: const Icon(Icons.person_outline),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return tr('Nama wajib diisi', 'Name is required');
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 14),

                    // ==================================================
                    // NOMOR TELEPON
                    // ==================================================
                    TextFormField(
                      controller: nomorController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: tr('Nomor Telepon', 'Phone Number'),
                        hintText: tr(
                          'Contoh: 081234567890',
                          'Example: 081234567890',
                        ),
                        prefixIcon: const Icon(Icons.phone_outlined),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return tr(
                            'Nomor telepon wajib diisi',
                            'Phone number is required',
                          );
                        }

                        if (value.trim().length < 8) {
                          return tr(
                            'Nomor telepon tidak valid',
                            'Invalid phone number',
                          );
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 14),

                    // ==================================================
                    // ALAMAT / LOKASI ACARA
                    // ==================================================
                    TextFormField(
                      controller: tempatController,
                      readOnly: true,
                      maxLines: 3,
                      onTap: _pickEventLocation,
                      decoration: InputDecoration(
                        labelText: tr('Alamat Acara', 'Event Address'),
                        hintText: tr(
                          'Pilih alamat acara di peta',
                          'Select the event address on the map',
                        ),
                        suffixText: tr('Pilih', 'Select'),
                        suffixStyle: const TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.w700,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Colors.orange),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return tr(
                            'Alamat acara wajib dipilih',
                            'Event address is required',
                          );
                        }

                        return null;
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        'Alamat default dari Profil digunakan otomatis. Ketuk kolom untuk memilih atau mengganti lokasi acara di peta.',
                        'The default address from your Profile is used automatically. Tap the field to select or change the event location on the map.',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: Colors.black54,
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ==================================================
                    // CATATAN
                    // ==================================================
                    TextFormField(
                      controller: catatanController,
                      minLines: 4,
                      maxLines: 6,
                      decoration: InputDecoration(
                        labelText: tr('Catatan', 'Notes'),
                        hintText: tr(
                          'Contoh: digunakan untuk latihan tari...',
                          'Example: used for dance rehearsal...',
                        ),
                        alignLabelWithHint: true,
                        prefixIcon: const Padding(
                          padding: EdgeInsets.only(bottom: 60),
                          child: Icon(Icons.notes_outlined),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    // ==================================================
                    // DURASI & HARGA
                    // ==================================================
                    Text(
                      tr('Durasi & Harga', 'Duration & Price'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 14),

                    _buildDurasiHarga(),

                    const SizedBox(height: 24),

                    // ==================================================
                    // INFO PEMBAYARAN
                    // ==================================================
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF5E8),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.info_outline, color: Colors.orange),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr(
                                'Harga di atas sudah final, ditentukan oleh sanggar '
                                    'dan tidak bisa dinego lewat aplikasi. Pembayaran '
                                    'belum dilakukan melalui aplikasi -- setelah '
                                    'pemesanan dikonfirmasi, silakan hubungi sanggar '
                                    'langsung untuk proses pembayaran.',
                                'The price above is final, set by the studio, and cannot be negotiated in the app. Payment is not made through the app -- once the booking is confirmed, please contact the studio directly to arrange payment.',
                              ),
                              style: const TextStyle(fontSize: 13, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // ==================================================
                    // BUTTON
                    // ==================================================
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: isSubmitting ? null : submitBooking,
                        icon: isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          isSubmitting
                              ? tr('Mengirim...', 'Sending...')
                              : tr('Ajukan Pemesanan', 'Submit Booking'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // ============================================================
  // DURASI & HARGA (WIDGET)
  // ============================================================

  Widget _buildDurasiHarga() {
    return Container(
      padding: const EdgeInsets.all(16),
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
              Expanded(
                child: bisaSesuaikanJadwal
                    ? InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _pickJamMulai,
                        child: _infoBlock(
                          tr('Jam Mulai', 'Start Time'),
                          _formatTimeOfDay(selectedJamMulai),
                          editable: true,
                        ),
                      )
                    : _infoBlock(
                        tr('Jam Mulai', 'Start Time'),
                        _formatTimeOfDay(jadwalJamMulai),
                      ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: bisaSesuaikanJadwal
                    ? InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _pickJamSelesai,
                        child: _infoBlock(
                          tr('Jam Selesai', 'End Time'),
                          _formatTimeOfDay(selectedJamSelesai),
                          editable: true,
                        ),
                      )
                    : _infoBlock(
                        tr('Jam Selesai', 'End Time'),
                        _formatTimeOfDay(jadwalJamSelesai),
                      ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Row(
            children: [
              Expanded(
                child: _infoBlock(
                  tr('Durasi', 'Duration'),
                  _formatDurasi(durasiMenit),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: _infoBlock(
                  tr('Tarif / Menit', 'Rate / Minute'),
                  tarifPerMenit != null
                      ? formatRupiah(tarifPerMenit)
                      : tr('Tidak tersedia', 'Not available'),
                ),
              ),
            ],
          ),

          if (bisaSesuaikanJadwal) ...[
            const SizedBox(height: 10),

            Text(
              isJadwalDisesuaikan
                  ? tr(
                      'Jam booking sudah disesuaikan dari jadwal asli '
                          '(${_formatTimeOfDay(jadwalJamMulai)} - '
                          '${_formatTimeOfDay(jadwalJamSelesai)}). Harga '
                          'dihitung dari durasi × tarif per menit.',
                      'Booking hours have been adjusted from the original schedule (${_formatTimeOfDay(jadwalJamMulai)} - ${_formatTimeOfDay(jadwalJamSelesai)}). The price is calculated from duration × rate per minute.',
                    )
                  : tr(
                      'Ketuk "Jam Mulai" atau "Jam Selesai" untuk '
                          'menyesuaikan durasi sesuai kebutuhan acara Anda.',
                      'Tap "Start Time" or "End Time" to adjust the duration to your event needs.',
                    ),
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
                height: 1.4,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),

            Text(
              tr(
                'Jadwal ini belum memiliki tarif per menit, sehingga jam '
                    'booking mengikuti jadwal penuh dengan harga paket.',
                'This schedule has no per-minute rate yet, so the booking follows the full schedule at the package price.',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
                height: 1.4,
              ),
            ),
          ],

          const Divider(height: 28),

          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Total Estimasi', 'Estimated Total'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                formatRupiah(totalHargaEstimasi),
                style: const TextStyle(
                  fontSize: 18,
                  color: Colors.deepOrange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoBlock(String label, String value, {bool editable = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFAF4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: editable ? Colors.orange : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Colors.black54),
          ),

          const SizedBox(height: 4),

          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              if (editable)
                const Icon(
                  Icons.edit_calendar_outlined,
                  size: 16,
                  color: Colors.orange,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // NEGOSIASI (WIDGET)
  // ============================================================

  // ============================================================
  // UNAVAILABLE
  // ============================================================

  Widget _buildUnavailable() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_clock_rounded,
                size: 40,
                color: Colors.red,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              tr('Jadwal Tidak Tersedia', 'Schedule Unavailable'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            Text(
              tr(
                'Jadwal ini sudah dipesan atau '
                    'sudah tidak dapat digunakan. '
                    'Silakan kembali dan pilih '
                    'jadwal lainnya.',
                'This schedule has already been booked or can no longer be used. Please go back and choose another schedule.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, height: 1.5),
            ),

            const SizedBox(height: 25),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(tr('Kembali ke Jadwal', 'Back to Schedule')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // BOOKING SUMMARY
  // ============================================================

  Widget _buildBookingSummary({
    required String paket,
    required String deskripsi,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Ringkasan Pemesanan', 'Booking Summary'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 16),

          _summaryRow(
            Icons.theater_comedy_outlined,
            tr('Sanggar', 'Studio'),
            widget.namaSanggar,
          ),

          _summaryRow(
            Icons.calendar_month_outlined,
            tr('Tanggal', 'Date'),
            formatTanggal(widget.jadwal['tanggal']),
          ),

          _summaryRow(
            Icons.access_time,
            tr('Jam', 'Time'),
            '${_formatTimeOfDay(selectedJamMulai)} - '
            '${_formatTimeOfDay(selectedJamSelesai)}'
            '${isJadwalDisesuaikan ? ' (disesuaikan)' : ''}',
          ),

          _summaryRow(
            Icons.inventory_2_outlined,
            tr('Paket', 'Package'),
            paket,
          ),

          if (deskripsi.trim().isNotEmpty)
            _summaryRow(
              Icons.info_outline,
              tr('Keterangan', 'Description'),
              deskripsi,
            ),

          if (tempatController.text.trim().isNotEmpty)
            _summaryRow(
              Icons.place_outlined,
              tr('Tempat', 'Venue'),
              tempatController.text.trim(),
            ),

          const Divider(height: 28),

          Row(
            children: [
              const Expanded(
                child: Text(
                  'Total',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                formatRupiah(totalHargaEstimasi),
                style: const TextStyle(
                  fontSize: 18,
                  color: Colors.deepOrange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SUMMARY ROW
  // ============================================================

  Widget _summaryRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.orange),

          const SizedBox(width: 10),

          SizedBox(
            width: 80,
            child: Text(label, style: const TextStyle(color: Colors.black54)),
          ),

          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
