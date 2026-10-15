import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import '../models/keranjang_item.dart';
import '../screens/location_picker_screen.dart';
import '../services/keranjang_service.dart';
import 'pilih_jam_dialog.dart';
import 'rute_ringan.dart';
import 'tombol_gradien.dart';

// ============================================================
// UBAH ITEM KERANJANG
// ============================================================
//
// Bottom sheet untuk mengubah detail acara item keranjang
// (tanggal, jam, lokasi, catatan), terisi data item saat ini.
// Penyedia, paket & harga tidak ikut diubah.
//
// Mengembalikan true bila perubahan tersimpan ke Supabase.
// ============================================================

Future<bool> tampilkanUbahItemKeranjang(
  BuildContext context,
  KeranjangItem item,
) async {
  final tersimpan = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _UbahItemSheet(item: item),
  );
  return tersimpan == true;
}

class _UbahItemSheet extends StatefulWidget {
  const _UbahItemSheet({required this.item});

  final KeranjangItem item;

  @override
  State<_UbahItemSheet> createState() => _UbahItemSheetState();
}

class _UbahItemSheetState extends State<_UbahItemSheet> {
  static const Color _orange = Color(0xFFE0530A);
  static const Color _ink = Color(0xFF1F2937);
  static const Color _muted = Color(0xFF6B7280);
  static const Color _garis = Color(0xFFE5E7EB);

  final _formKey = GlobalKey<FormState>();
  final _service = KeranjangService();

  late DateTime _tanggal;
  TimeOfDay? _jam;
  late final TextEditingController _lokasiController;
  late final TextEditingController _catatanController;
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _tanggal = item.tanggalAcara;
    _jam = _parseJam(item.waktuAcara);
    _lokasiController = TextEditingController(text: item.lokasiTerisi ?? '');
    _catatanController = TextEditingController(text: item.catatan ?? '');
  }

  @override
  void dispose() {
    _lokasiController.dispose();
    _catatanController.dispose();
    super.dispose();
  }

  /// "19:00:00" / "19:00" -> TimeOfDay; null bila kosong/tidak valid.
  static TimeOfDay? _parseJam(String? waktu) {
    final bagian = (waktu ?? '').trim().split(':');
    if (bagian.length < 2) return null;
    final jam = int.tryParse(bagian[0]);
    final menit = int.tryParse(bagian[1]);
    if (jam == null || menit == null) return null;
    return TimeOfDay(hour: jam, minute: menit);
  }

  String get _teksTanggal {
    try {
      return DateFormat('EEEE, d MMMM y', lokalTanggal).format(_tanggal);
    } catch (_) {
      return '${_tanggal.day}/${_tanggal.month}/${_tanggal.year}';
    }
  }

  String? get _teksJam {
    final jam = _jam;
    if (jam == null) return null;
    final teks =
        '${jam.hour.toString().padLeft(2, '0')}:'
        '${jam.minute.toString().padLeft(2, '0')}';
    return kodeBahasaAktif == 'en' ? teks : teks.replaceAll(':', '.');
  }

  Future<void> _pilihTanggal() async {
    final hariIni = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      // Tanggal lama yang sudah lewat tidak bisa jadi tanggal awal.
      initialDate: _tanggal.isBefore(hariIni) ? hariIni : _tanggal,
      firstDate: hariIni,
      lastDate: hariIni.add(const Duration(days: 365)),
    );
    if (date != null && mounted) setState(() => _tanggal = date);
  }

  Future<void> _pilihJam() async {
    final time = await pilihJam24(
      context,
      initialTime: _jam ?? const TimeOfDay(hour: 19, minute: 0),
      helpText: tr('Jam Acara (WIB)', 'Event Time (WIB)'),
    );
    if (time != null && mounted) setState(() => _jam = time);
  }

  Future<void> _pilihLokasi() async {
    final lokasi = _lokasiController.text.trim();
    final result = await Navigator.push<PickedLocation>(
      context,
      ruteRingan(
        (_) => LocationPickerScreen(
          initialAddress: lokasi.isEmpty ? null : lokasi,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _lokasiController.text = result.address);
    }
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;

    final hariIni = DateUtils.dateOnly(DateTime.now());
    if (_tanggal.isBefore(hariIni)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Tanggal acara sudah lewat, pilih tanggal baru',
              'The event date has passed, pick a new date',
            ),
          ),
        ),
      );
      return;
    }

    setState(() => _menyimpan = true);
    final jam = _jam;
    final catatan = _catatanController.text.trim();

    try {
      await _service.ubahItemKeranjang(
        id: widget.item.id,
        tanggalAcara: _tanggal,
        waktuAcara: jam == null
            ? null
            : '${jam.hour.toString().padLeft(2, '0')}:'
                  '${jam.minute.toString().padLeft(2, '0')}:00',
        lokasiAcara: _lokasiController.text.trim(),
        catatan: catatan.isEmpty ? null : catatan,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${tr('Gagal menyimpan perubahan:', 'Failed to save changes:')} $e',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Naik di atas keyboard saat mengetik lokasi / catatan.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _garis,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr('Ubah Detail Acara', 'Edit Event Details'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 16),
                _BarisPilihan(
                  ikon: Icons.calendar_today_outlined,
                  label: tr('Tanggal Acara', 'Event Date'),
                  nilai: _teksTanggal,
                  onTap: _pilihTanggal,
                ),
                const SizedBox(height: 10),
                _BarisPilihan(
                  ikon: Icons.schedule_rounded,
                  label: tr('Jam Acara (WIB)', 'Event Time (WIB)'),
                  nilai: _teksJam ?? tr('Belum diisi', 'Not set'),
                  kosong: _teksJam == null,
                  onTap: _pilihJam,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _lokasiController,
                  maxLines: 2,
                  minLines: 1,
                  decoration: _dekorasi(tr('Lokasi Acara', 'Event Location'))
                      .copyWith(
                        suffixIcon: IconButton(
                          tooltip: tr('Pilih di peta', 'Pick on map'),
                          onPressed: _pilihLokasi,
                          icon: const Icon(Icons.map_outlined, color: _orange),
                        ),
                      ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? tr(
                          'Lokasi acara wajib diisi',
                          'Event location is required',
                        )
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _catatanController,
                  maxLines: 3,
                  minLines: 2,
                  decoration: _dekorasi(
                    tr('Catatan (opsional)', 'Notes (optional)'),
                  ),
                ),
                const SizedBox(height: 20),
                TombolGradien(
                  onPressed: _simpan,
                  memuat: _menyimpan,
                  height: 48,
                  child: Text(tr('Simpan Perubahan', 'Save Changes')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _dekorasi(String label) {
    OutlineInputBorder garis(Color warna) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: warna),
    );
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _muted, fontSize: 13.5),
      floatingLabelStyle: const TextStyle(color: _orange),
      border: garis(_garis),
      enabledBorder: garis(_garis),
      focusedBorder: garis(_orange),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }
}

/// Baris ketuk untuk tanggal/jam: ikon, label kecil, nilai.
class _BarisPilihan extends StatelessWidget {
  const _BarisPilihan({
    required this.ikon,
    required this.label,
    required this.nilai,
    required this.onTap,
    this.kosong = false,
  });

  final IconData ikon;
  final String label;
  final String nilai;
  final VoidCallback onTap;
  final bool kosong;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _UbahItemSheetState._garis),
        ),
        child: Row(
          children: [
            Icon(ikon, size: 18, color: _UbahItemSheetState._orange),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: _UbahItemSheetState._muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    nilai,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: kosong
                          ? _UbahItemSheetState._muted
                          : _UbahItemSheetState._ink,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: _UbahItemSheetState._muted,
            ),
          ],
        ),
      ),
    );
  }
}
