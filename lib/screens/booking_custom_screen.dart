import 'dart:async';

import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/layanan_notifikasi.dart';
import '../services/booking_events.dart';
import '../widgets/pilih_jam_dialog.dart';
import '../l10n/localized_text.dart';

class BookingCustomScreen extends StatefulWidget {
  final String sanggarId;
  final String namaSanggar;
  final double? tarifPerMenit;

  const BookingCustomScreen({
    super.key,
    required this.sanggarId,
    required this.namaSanggar,
    this.tarifPerMenit,
  });

  @override
  State<BookingCustomScreen> createState() => _BookingCustomScreenState();
}

class _BookingCustomScreenState extends State<BookingCustomScreen> {
  static const Color _orange = Color(0xFFF57C00);
  static const Color _background = Color(0xFFFFFAF4);

  final SupabaseClient supabase = Supabase.instance.client;
  final formKey = GlobalKey<FormState>();

  final namaController = TextEditingController();
  final nomorController = TextEditingController();
  final tempatController = TextEditingController();
  final catatanController = TextEditingController();
  final hargaUsulanController = TextEditingController();

  DateTime? selectedTanggal;
  TimeOfDay? selectedJamMulai;
  TimeOfDay? selectedJamSelesai;

  bool isNegotiable = true;
  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();

    final user = supabase.auth.currentUser;
    final metadata = user?.userMetadata;

    final nama = metadata?['nama']?.toString();
    if (nama != null && nama.trim().isNotEmpty) {
      namaController.text = nama.trim();
    }

    nomorController.text =
        metadata?['nomor_telepon']?.toString() ??
        metadata?['phone']?.toString() ??
        user?.phone ??
        '';

    hargaUsulanController.addListener(_refresh);
  }

  @override
  void dispose() {
    hargaUsulanController.removeListener(_refresh);
    namaController.dispose();
    nomorController.dispose();
    tempatController.dispose();
    catatanController.dispose();
    hargaUsulanController.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  // ============================================================
  // FORMAT & PERHITUNGAN
  // ============================================================

  String formatRupiah(dynamic value) {
    final number = _toDouble(value) ?? 0;
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(number);
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();

    var text = value.toString().trim();
    if (text.isEmpty) return null;

    text = text.replaceAll(RegExp(r'[^0-9,.-]'), '');

    if (text.contains('.') && text.contains(',')) {
      text = text.replaceAll('.', '').replaceAll(',', '.');
    } else if (text.contains(',')) {
      text = text.replaceAll(',', '.');
    } else {
      final dots = '.'.allMatches(text).length;
      if (dots > 1) {
        text = text.replaceAll('.', '');
      }
    }

    return double.tryParse(text);
  }

  String _formatTanggal(DateTime? date) {
    if (date == null) return tr('Pilih tanggal acara', 'Select event date');
    return DateFormat('EEEE, dd MMMM yyyy', lokalTanggal).format(date);
  }

  String _formatTimeOfDay(TimeOfDay? time) {
    if (time == null) return tr('Pilih jam', 'Select time');
    return formatJamWib(time);
  }

  String _timeToString(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
  }

  int _timeToMinutes(TimeOfDay time) => time.hour * 60 + time.minute;

  int get durasiMenit {
    if (selectedJamMulai == null || selectedJamSelesai == null) return 0;
    final result =
        _timeToMinutes(selectedJamSelesai!) - _timeToMinutes(selectedJamMulai!);
    return result > 0 ? result : 0;
  }

  String get durasiText {
    if (durasiMenit <= 0) return '-';
    final jam = durasiMenit ~/ 60;
    final menit = durasiMenit % 60;
    if (jam > 0 && menit > 0) {
      return tr('$jam jam $menit menit', '$jam hr $menit min');
    }
    if (jam > 0) return tr('$jam jam', '$jam hr');
    return tr('$menit menit', '$menit min');
  }

  double? get hargaEstimasi {
    final tarif = widget.tarifPerMenit;
    if (tarif == null || tarif <= 0 || durasiMenit <= 0) return null;
    return tarif * durasiMenit;
  }

  double? get hargaUsulan => _toDouble(hargaUsulanController.text);

  // ============================================================
  // DATE & TIME PICKER
  // ============================================================

  Future<void> _pickTanggal() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final picked = await showDatePicker(
      context: context,
      initialDate: selectedTanggal ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      locale: const Locale('id', 'ID'),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(
              context,
            ).colorScheme.copyWith(primary: _orange),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() => selectedTanggal = picked);
    }
  }

  Future<void> _pickJamMulai() async {
    final picked = await pilihJam24(
      context,
      initialTime: selectedJamMulai ?? const TimeOfDay(hour: 9, minute: 0),
      helpText: tr('Jam Mulai (WIB)', 'Start Time (WIB)'),
    );

    if (picked == null || !mounted) return;

    setState(() {
      selectedJamMulai = picked;
      if (selectedJamSelesai != null &&
          _timeToMinutes(selectedJamSelesai!) <= _timeToMinutes(picked)) {
        selectedJamSelesai = null;
      }
    });
  }

  Future<void> _pickJamSelesai() async {
    if (selectedJamMulai == null) {
      _showError(
        tr(
          'Pilih jam mulai terlebih dahulu.',
          'Please select a start time first.',
        ),
      );
      return;
    }

    final defaultMinutes = _timeToMinutes(selectedJamMulai!) + 60;
    final fallback = TimeOfDay(
      hour: defaultMinutes >= 24 * 60 ? 23 : defaultMinutes ~/ 60,
      minute: defaultMinutes >= 24 * 60 ? 59 : defaultMinutes % 60,
    );

    final picked = await pilihJam24(
      context,
      initialTime: selectedJamSelesai ?? fallback,
      helpText: tr('Jam Selesai (WIB)', 'End Time (WIB)'),
    );

    if (picked == null) return;

    if (_timeToMinutes(picked) <= _timeToMinutes(selectedJamMulai!)) {
      _showError(
        tr(
          'Jam selesai harus lebih besar dari jam mulai.',
          'End time must be later than the start time.',
        ),
      );
      return;
    }

    if (mounted) setState(() => selectedJamSelesai = picked);
  }

  // ============================================================
  // SUBMIT
  // ============================================================

  Future<void> submitPermintaan() async {
    FocusScope.of(context).unfocus();

    if (!formKey.currentState!.validate()) return;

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

    if (widget.sanggarId.trim().isEmpty) {
      _showError(tr('ID sanggar tidak ditemukan.', 'Studio ID not found.'));
      return;
    }

    if (selectedTanggal == null) {
      _showError(tr('Tanggal acara wajib dipilih.', 'Event date is required.'));
      return;
    }

    if (selectedJamMulai == null || selectedJamSelesai == null) {
      _showError(
        tr(
          'Jam mulai dan jam selesai wajib dipilih.',
          'Start and end times are required.',
        ),
      );
      return;
    }

    if (durasiMenit <= 0) {
      _showError(
        tr('Durasi booking tidak valid.', 'Invalid booking duration.'),
      );
      return;
    }

    if (isNegotiable && (hargaUsulan == null || hargaUsulan! <= 0)) {
      _showError(
        tr(
          'Masukkan harga usulan yang valid untuk negosiasi.',
          'Enter a valid proposed price for negotiation.',
        ),
      );
      return;
    }

    setState(() => isSubmitting = true);

    try {
      final params = <String, dynamic>{
        'p_user_id': user.id,
        'p_sanggar_id': widget.sanggarId.trim(),
        'p_nama_pemesan': namaController.text.trim(),
        'p_nomor_telepon': nomorController.text.trim(),
        'p_tempat_booking': tempatController.text.trim(),
        'p_tanggal': DateFormat('yyyy-MM-dd').format(selectedTanggal!),
        'p_jam_mulai_booking': _timeToString(selectedJamMulai!),
        'p_jam_selesai_booking': _timeToString(selectedJamSelesai!),
        'p_durasi_menit': durasiMenit,
        'p_tarif_per_menit': widget.tarifPerMenit,
        'p_is_negotiable': isNegotiable,
        'p_harga_usulan': isNegotiable ? hargaUsulan : null,
        'p_catatan': catatanController.text.trim(),
      };

      debugPrint('SUBMIT CUSTOM BOOKING: $params');

      await supabase.rpc('submit_booking_permintaan_tanggal', params: params);

      BookingEvents.notifyBookingChanged();

      // Permintaan sudah tersimpan: notifikasi lokal, tanpa menunggu dan
      // tanpa bisa menggagalkan alur ini (lihat LayananNotifikasi).
      unawaited(LayananNotifikasi.pesananBerhasilDibuat());

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.orange),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(tr('Permintaan Terkirim', 'Request Sent')),
                ),
              ],
            ),
            content: Text(
              tr(
                'Permintaan booking custom Anda sudah dikirim. Admin akan '
                    'memeriksa ketersediaan tanggal dan waktu, kemudian '
                    'mengonfirmasi harga melalui aplikasi atau WhatsApp.',
                'Your custom booking request has been sent. The admin will check date and time availability, then confirm the price via the app or WhatsApp.',
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                style: FilledButton.styleFrom(backgroundColor: _orange),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );

      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      debugPrint('CUSTOM BOOKING POSTGREST ERROR:');
      debugPrint('message=${e.message}');
      debugPrint('code=${e.code}');
      debugPrint('details=${e.details}');
      debugPrint('hint=${e.hint}');

      if (mounted) {
        _showError(
          e.message.isNotEmpty
              ? e.message
              : tr('Gagal mengirim permintaan.', 'Failed to send request.'),
        );
      }
    } catch (e) {
      debugPrint('CUSTOM BOOKING ERROR: $e');
      if (mounted) {
        _showError(e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ============================================================
  // UI HELPERS
  // ============================================================

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _orange),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _orange, width: 1.5),
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _pickerCard({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? _orange : Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(icon, color: _orange),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.black87 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _infoTile(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: _orange),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11)),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final hasTarif = widget.tarifPerMenit != null && widget.tarifPerMenit! > 0;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: _background,
        elevation: 0,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Ajukan Pemesanan', 'Submit Booking'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              tr(
                'Tentukan sendiri tanggal dan waktu acara',
                'Choose your own event date and time',
              ),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
      body: Form(
        key: formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF8A00), Color(0xFFF57C00)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 25,
                      backgroundColor: Colors.white24,
                      child: Icon(
                        Icons.event_available_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Booking Custom', 'Custom Booking'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.namaSanggar,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              _sectionTitle(
                tr('Data Pemesan', 'Booker Details'),
                tr(
                  'Lengkapi minimal data yang dibutuhkan untuk pemesanan.',
                  'Fill in the minimum details required for booking.',
                ),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: namaController,
                textInputAction: TextInputAction.next,
                decoration: _inputDecoration(
                  label: tr('Nama Pemesan', 'Booker Name'),
                  hint: tr('Masukkan nama lengkap', 'Enter full name'),
                  icon: Icons.person_outline_rounded,
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? tr('Nama pemesan wajib diisi', 'Booker name is required')
                    : null,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: nomorController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: _inputDecoration(
                  label: tr(
                    'Nomor Telepon / WhatsApp',
                    'Phone / WhatsApp Number',
                  ),
                  hint: tr('Contoh: 081234567890', 'Example: 081234567890'),
                  icon: Icons.phone_outlined,
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) {
                    return tr(
                      'Nomor telepon wajib diisi',
                      'Phone number is required',
                    );
                  }
                  if (text.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
                    return tr(
                      'Nomor telepon tidak valid',
                      'Invalid phone number',
                    );
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: tempatController,
                textInputAction: TextInputAction.next,
                decoration: _inputDecoration(
                  label: tr('Tempat Acara / Booking', 'Event / Booking Venue'),
                  hint: tr(
                    'Contoh: Gedung Serbaguna Melati',
                    'Example: Melati Multipurpose Hall',
                  ),
                  icon: Icons.location_on_outlined,
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? tr('Tempat acara wajib diisi', 'Event venue is required')
                    : null,
              ),
              const SizedBox(height: 24),

              _sectionTitle(
                tr('Tanggal & Waktu', 'Date & Time'),
                tr(
                  'Pilih kapan acara atau kegiatan Anda akan dilaksanakan.',
                  'Choose when your event or activity will take place.',
                ),
              ),
              const SizedBox(height: 14),

              _pickerCard(
                label: tr('Tanggal Acara', 'Event Date'),
                value: _formatTanggal(selectedTanggal),
                icon: Icons.calendar_month_outlined,
                onTap: _pickTanggal,
                selected: selectedTanggal != null,
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _pickerCard(
                      label: tr('Jam Mulai', 'Start Time'),
                      value: _formatTimeOfDay(selectedJamMulai),
                      icon: Icons.login_rounded,
                      onTap: _pickJamMulai,
                      selected: selectedJamMulai != null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _pickerCard(
                      label: tr('Jam Selesai', 'End Time'),
                      value: _formatTimeOfDay(selectedJamSelesai),
                      icon: Icons.logout_rounded,
                      onTap: _pickJamSelesai,
                      selected: selectedJamSelesai != null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              _infoTile(
                tr('Durasi Otomatis', 'Auto Duration'),
                durasiText,
                Icons.timer_outlined,
              ),
              const SizedBox(height: 24),

              _sectionTitle(
                tr('Harga & Negosiasi', 'Price & Negotiation'),
                hasTarif
                    ? tr(
                        'Estimasi dihitung berdasarkan durasi × tarif per menit.',
                        'The estimate is calculated from duration × rate per minute.',
                      )
                    : tr(
                        'Harga akhir akan ditinjau dan dikonfirmasi oleh admin.',
                        'The final price will be reviewed and confirmed by the admin.',
                      ),
              ),
              const SizedBox(height: 14),

              if (hasTarif) ...[
                Row(
                  children: [
                    Expanded(
                      child: _infoTile(
                        tr('Tarif / Menit', 'Rate / Minute'),
                        formatRupiah(widget.tarifPerMenit),
                        Icons.price_change_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _infoTile(
                        tr('Estimasi Harga', 'Estimated Price'),
                        hargaEstimasi == null
                            ? '-'
                            : formatRupiah(hargaEstimasi),
                        Icons.payments_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: SwitchListTile.adaptive(
                  value: isNegotiable,
                  title: Text(
                    tr('Ajukan Negosiasi Harga', 'Propose a Price Negotiation'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    hasTarif
                        ? tr(
                            'Masukkan harga yang Anda usulkan untuk dinegosiasikan.',
                            'Enter the price you want to negotiate.',
                          )
                        : tr(
                            'Masukkan perkiraan anggaran yang Anda ajukan ke admin.',
                            'Enter the estimated budget you propose to the admin.',
                          ),
                  ),
                  activeThumbColor: _orange,
                  onChanged: (value) => setState(() => isNegotiable = value),
                ),
              ),

              if (isNegotiable) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: hargaUsulanController,
                  keyboardType: TextInputType.number,
                  decoration: _inputDecoration(
                    label: tr(
                      'Harga Usulan / Anggaran',
                      'Proposed Price / Budget',
                    ),
                    hint: tr('Contoh: 300000', 'Example: 300000'),
                    icon: Icons.handshake_outlined,
                  ).copyWith(prefixText: 'Rp '),
                  validator: (value) {
                    if (!isNegotiable) return null;
                    final parsed = _toDouble(value);
                    if (parsed == null || parsed <= 0) {
                      return tr(
                        'Masukkan harga usulan yang valid',
                        'Enter a valid proposed price',
                      );
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 24),

              _sectionTitle(
                tr('Catatan Tambahan', 'Additional Notes'),
                tr(
                  'Opsional, untuk informasi khusus kepada admin.',
                  'Optional, for special information for the admin.',
                ),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: catatanController,
                minLines: 3,
                maxLines: 5,
                textInputAction: TextInputAction.newline,
                decoration: _inputDecoration(
                  label: tr('Catatan', 'Notes'),
                  hint: tr(
                    'Contoh: Jenis kegiatan, kebutuhan khusus, dan lain-lain.',
                    'Example: type of activity, special needs, etc.',
                  ),
                  icon: Icons.notes_outlined,
                ).copyWith(alignLabelWithHint: true),
              ),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded, color: _orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr(
                          'Permintaan custom tidak otomatis berarti booking diterima. '
                              'Admin akan memeriksa ketersediaan tanggal, waktu, dan '
                              'harga sebelum memberikan konfirmasi.',
                          'A custom request does not automatically mean the booking is accepted. The admin will check the date, time and price before confirming.',
                        ),
                        style: const TextStyle(fontSize: 12, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: isSubmitting ? null : submitPermintaan,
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
                        ? tr('Mengirim Permintaan...', 'Sending Request...')
                        : tr('Ajukan Pemesanan', 'Submit Booking'),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _orange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 17),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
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
}
