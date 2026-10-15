import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import '../models/catatan_pesanan.dart';
import '../models/keranjang_item.dart';
import '../models/paket_sanggar.dart';
import '../screens/location_picker_screen.dart';
import '../services/keranjang_service.dart';
import '../services/paket_service.dart';
import '../utils/jadwal_tarian.dart';
import 'pilih_jam_dialog.dart';
import 'rute_ringan.dart';
import 'tombol_gradien.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// UBAH ITEM KERANJANG
// ============================================================
//
// Bottom sheet untuk mengubah item keranjang, terisi data item saat
// ini: detail acara (tanggal, jam, lokasi, catatan) dan -- untuk item
// sanggar -- paket serta tarian. Harga mengikuti paket yang dipilih;
// selama paket tidak diganti, harga terkunci tetap seperti semula.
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
    useSafeArea: true,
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

  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final _barisJamTarian = RegExp(
    r'^jam tarian\s*(\d+)\s*:\s*(\d{1,2})[:.](\d{2})',
    caseSensitive: false,
  );

  final _formKey = GlobalKey<FormState>();
  final _service = KeranjangService();
  final _paketService = PaketService();

  late DateTime _tanggal;

  /// Satu jam per tarian (paket > 1 tarian); selain itu satu jam acara.
  late List<TimeOfDay?> _jam;
  late final TextEditingController _lokasiController;
  late final TextEditingController _catatanController;
  bool _menyimpan = false;

  // ── Paket & tarian (hanya item sanggar) ──
  bool get _itemSanggar => widget.item.sanggarId != null;
  bool _memuatPaket = false;
  String? _galatPaket;
  List<PaketSanggar> _paketList = [];
  List<Map<String, dynamic>> _tarianList = [];

  /// null bila paket item sudah tidak aktif: paket & harga tidak diubah.
  PaketSanggar? _paket;

  /// id sanggar_karya terpilih, urut sesuai pilihan.
  late List<String> _tarianDipilih;

  int get _batasTarian => _paket?.jumlahTarian ?? widget.item.jumlahTarian;

  bool get _paketBerubah => _paket != null && _paket!.id != widget.item.paketId;

  double get _harga => _paketBerubah ? _paket!.harga : widget.item.harga;

  // ── Jadwal multi-tarian (lihat utils/jadwal_tarian.dart) ──
  late bool _tampilBersamaan;

  /// Indeks jam tarian (selain tarian 1) yang boleh diisi otomatis dari
  /// jam tarian 1: yang masih kosong atau tadi diisi otomatis. Jam yang
  /// sudah tersimpan atau dipilih sendiri tidak ditimpa.
  final Set<int> _jamOtomatis = {};

  bool get _jadwalBentrok =>
      _jam.length > 1 && !_tampilBersamaan && !jadwalTarianBerjarak(_jam);

  void _isiOtomatisJam() {
    final pertama = _jam.first;
    if (pertama == null) return;
    for (final i in _jamOtomatis) {
      if (i < _jam.length) {
        _jam[i] = jamIsiOtomatis(pertama, i, bersamaan: _tampilBersamaan);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _tanggal = item.tanggalAcara;
    _jam = _jamAwal(item);
    _lokasiController = TextEditingController(text: item.lokasiTerisi ?? '');
    // Baris sistem (jam tarian, tujuan acara) tidak ikut diedit; hanya
    // catatan pelanggan. Baris sistem disusun ulang saat menyimpan.
    _catatanController = TextEditingController(
      text: tanpaTampilBersamaan(
        CatatanPesanan.urai(item.catatan).catatan ?? '',
      ),
    );
    _tampilBersamaan = adaTampilBersamaan(item.catatan);
    for (var i = 1; i < _jam.length; i++) {
      if (_jam[i] == null) _jamOtomatis.add(i);
    }
    _tarianDipilih = item.tarian.map((t) => t.sanggarKaryaId).toList();
    if (_itemSanggar) _muatPaket();
  }

  @override
  void dispose() {
    _lokasiController.dispose();
    _catatanController.dispose();
    super.dispose();
  }

  /// Jam per tarian dari baris "Jam Tarian N: HH:mm" di catatan; jam
  /// pertama jatuh ke waktu_acara bila barisnya tidak ada.
  List<TimeOfDay?> _jamAwal(KeranjangItem item) {
    final jumlah = item.jumlahTarian > 1 ? item.jumlahTarian : 1;
    final jam = List<TimeOfDay?>.filled(jumlah, null);
    for (final baris in (item.catatan ?? '').split('\n')) {
      final cocok = _barisJamTarian.firstMatch(baris.trim());
      if (cocok == null) continue;
      final indeks = int.parse(cocok[1]!) - 1;
      if (indeks < 0 || indeks >= jumlah) continue;
      jam[indeks] = TimeOfDay(
        hour: int.parse(cocok[2]!),
        minute: int.parse(cocok[3]!),
      );
    }
    jam[0] ??= _parseJam(item.waktuAcara);
    return jam;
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

  Future<void> _muatPaket() async {
    setState(() {
      _memuatPaket = true;
      _galatPaket = null;
    });
    try {
      final sanggarId = widget.item.sanggarId!;
      final hasil = await Future.wait<Object>([
        _paketService.getPaketBySanggar(sanggarId),
        _paketService.getTarianUnggulan(sanggarId),
      ]);
      if (!mounted) return;
      final paket = hasil[0] as List<PaketSanggar>;
      setState(() {
        _paketList = paket;
        _tarianList = hasil[1] as List<Map<String, dynamic>>;
        _paket = paket.where((p) => p.id == widget.item.paketId).firstOrNull;
        _memuatPaket = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galatPaket =
            '${tr('Gagal memuat paket', 'Failed to load packages')}: ${pesanGalatUmum(e)}';
        _memuatPaket = false;
      });
    }
  }

  void _pilihPaket(PaketSanggar paket) {
    setState(() {
      _paket = paket;
      // Tarian yang sudah dipilih dipertahankan sebanyak muatan paket.
      if (_tarianDipilih.length > paket.jumlahTarian) {
        _tarianDipilih = _tarianDipilih.sublist(0, paket.jumlahTarian);
      }
      final jumlah = paket.jumlahTarian > 1 ? paket.jumlahTarian : 1;
      // Jam tarian yang baru muncul (paket lebih besar) diisi otomatis.
      for (var i = _jam.length; i < jumlah; i++) {
        _jamOtomatis.add(i);
      }
      _jam = List.generate(jumlah, (i) => i < _jam.length ? _jam[i] : null);
      _isiOtomatisJam();
    });
  }

  void _alihkanTarian(String id) {
    setState(() {
      if (_tarianDipilih.remove(id)) return;
      if (_tarianDipilih.length >= _batasTarian) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${tr('Paket ini hanya untuk', 'This package allows only')} $_batasTarian ${tr('tarian. Hapus salah satu pilihan dulu untuk mengganti.', 'dances. Remove one selection before choosing another.')}',
            ),
          ),
        );
        return;
      }
      _tarianDipilih.add(id);
    });
  }

  String _namaTarian(Map<String, dynamic> tarian) {
    final en = tarian['nama_karya_en']?.toString().trim() ?? '';
    if (kodeBahasaAktif == 'en' && en.isNotEmpty) return en;
    return (tarian['nama_karya'] ??
            tarian['nama_tari'] ??
            tarian['nama'] ??
            tr('Tarian', 'Dance'))
        .toString();
  }

  String get _teksTanggal {
    try {
      return DateFormat('EEEE, d MMMM y', lokalTanggal).format(_tanggal);
    } catch (_) {
      return '${_tanggal.day}/${_tanggal.month}/${_tanggal.year}';
    }
  }

  static String _jam24(TimeOfDay jam) =>
      '${jam.hour.toString().padLeft(2, '0')}:'
      '${jam.minute.toString().padLeft(2, '0')}';

  String? _teksJam(TimeOfDay? jam) {
    if (jam == null) return null;
    final teks = _jam24(jam);
    return kodeBahasaAktif == 'en' ? teks : teks.replaceAll(':', '.');
  }

  String _labelJam(int indeks) => _jam.length > 1
      ? tr('Jam Tarian ${indeks + 1} (WIB)', 'Dance ${indeks + 1} Time (WIB)')
      : tr('Jam Acara (WIB)', 'Event Time (WIB)');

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

  Future<void> _pilihJam(int indeks) async {
    final time = await pilihJam24(
      context,
      initialTime: _jam[indeks] ?? const TimeOfDay(hour: 19, minute: 0),
      helpText: _labelJam(indeks),
    );
    if (time == null || !mounted) return;
    setState(() {
      _jam[indeks] = time;
      if (indeks == 0) {
        _isiOtomatisJam();
      } else {
        _jamOtomatis.remove(indeks);
      }
    });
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

  /// Baris sistem (jam tiap tarian, tujuan acara, dst.) di atas,
  /// catatan pelanggan di bawah -- format yang sama dengan Pilih Paket,
  /// supaya CatatanPesanan tetap bisa memisahkannya.
  String? _susunCatatan() {
    final lama = CatatanPesanan.urai(widget.item.catatan);
    final barisSistem = [
      if (_jam.length > 1)
        for (var i = 0; i < _jam.length; i++)
          if (_jam[i] != null) 'Jam Tarian ${i + 1}: ${_jam24(_jam[i]!)}',
      if (_jam.length > 1 && _tampilBersamaan) barisTampilBersamaan,
      if (lama.tujuanAcara != null) 'Tujuan acara: ${lama.tujuanAcara}',
      if (lama.patokanLokasi != null) 'Patokan lokasi: ${lama.patokanLokasi}',
      if (lama.penanggungJawabLokasi != null)
        'Penanggung jawab lokasi: ${lama.penanggungJawabLokasi}',
      if (lama.metodePembayaran != null)
        'Metode pembayaran: ${lama.metodePembayaran}',
    ];
    final pelanggan = _catatanController.text.trim();
    final hasil = [
      if (barisSistem.isNotEmpty) barisSistem.join('\n'),
      if (pelanggan.isNotEmpty) pelanggan,
    ].join('\n\n');
    return hasil.isEmpty ? null : hasil;
  }

  void _beriTahu(String pesan) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;

    final hariIni = DateUtils.dateOnly(DateTime.now());
    if (_tanggal.isBefore(hariIni)) {
      _beriTahu(
        tr(
          'Tanggal acara sudah lewat, pilih tanggal baru',
          'The event date has passed, pick a new date',
        ),
      );
      return;
    }

    if (_itemSanggar) {
      if (_memuatPaket || _galatPaket != null) {
        _beriTahu(
          tr(
            'Paket belum termuat, coba lagi sebentar',
            'Packages are not loaded yet, try again shortly',
          ),
        );
        return;
      }
      // Sama seperti Pilih Paket: jumlah tarian harus pas dengan paket
      // (kecuali sanggar memang belum punya daftar tarian).
      if (_tarianList.isNotEmpty && _tarianDipilih.length != _batasTarian) {
        _beriTahu(
          '${tr('Pilih', 'Choose')} $_batasTarian ${tr('tarian sesuai paket', 'dances according to the package')}',
        );
        return;
      }
      if (_jam.any((j) => j == null)) {
        _beriTahu(
          tr(
            'Pilih jam acara untuk semua tarian dulu ya',
            'Please choose the event time for all dances first.',
          ),
        );
        return;
      }
      if (_jadwalBentrok) {
        _beriTahu(pesanJedaTarian);
        return;
      }
    }

    setState(() => _menyimpan = true);
    final jamPertama = _jam.first;

    try {
      await _service.ubahItemKeranjang(
        id: widget.item.id,
        tanggalAcara: _tanggal,
        waktuAcara: jamPertama == null ? null : '${_jam24(jamPertama)}:00',
        lokasiAcara: _lokasiController.text.trim(),
        catatan: _susunCatatan(),
        paket: _paketBerubah ? _paket : null,
        tarianLama: widget.item.tarian.map((t) => t.sanggarKaryaId).toList(),
        tarianBaru: _itemSanggar && _tarianList.isNotEmpty
            ? _tarianDipilih
            : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      _beriTahu(
        '${tr('Gagal menyimpan perubahan:', 'Failed to save changes:')} ${pesanGalatUmum(e)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Naik di atas keyboard saat mengetik lokasi / catatan.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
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
                        tr('Ubah Pesanan', 'Edit Order'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      if (_itemSanggar) ...[
                        const SizedBox(height: 16),
                        _buildPaketTarian(),
                      ],
                      const SizedBox(height: 16),
                      _Judul(tr('Detail Acara', 'Event Details')),
                      const SizedBox(height: 8),
                      _BarisPilihan(
                        ikon: Icons.calendar_today_outlined,
                        label: tr('Tanggal Acara', 'Event Date'),
                        nilai: _teksTanggal,
                        onTap: _pilihTanggal,
                      ),
                      for (var i = 0; i < _jam.length; i++) ...[
                        const SizedBox(height: 10),
                        _BarisPilihan(
                          ikon: Icons.schedule_rounded,
                          label: _labelJam(i),
                          nilai:
                              _teksJam(_jam[i]) ?? tr('Belum diisi', 'Not set'),
                          kosong: _jam[i] == null,
                          onTap: () => _pilihJam(i),
                        ),
                      ],
                      if (_jam.length > 1) ...[
                        if (_jadwalBentrok)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, left: 4),
                            child: Text(
                              pesanJedaTarian,
                              style: TextStyle(
                                fontSize: 12,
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
                            style: const TextStyle(fontSize: 13, color: _ink),
                          ),
                          activeColor: _orange,
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _lokasiController,
                        maxLines: 2,
                        minLines: 1,
                        decoration:
                            _dekorasi(
                              tr('Lokasi Acara', 'Event Location'),
                            ).copyWith(
                              suffixIcon: IconButton(
                                tooltip: tr('Pilih di peta', 'Pick on map'),
                                onPressed: _pilihLokasi,
                                icon: const Icon(
                                  Icons.map_outlined,
                                  color: _orange,
                                ),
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
                    ],
                  ),
                ),
              ),
            ),
            _buildBilahSimpan(),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // PILIH TARIAN / PAKET
  // ============================================================

  Widget _buildPaketTarian() {
    if (_memuatPaket) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2, color: _orange),
          ),
        ),
      );
    }

    if (_galatPaket != null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              _galatPaket!,
              style: const TextStyle(fontSize: 12.5, color: _muted),
            ),
          ),
          TextButton(
            onPressed: _muatPaket,
            style: TextButton.styleFrom(foregroundColor: _orange),
            child: Text(tr('Coba Lagi', 'Retry')),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Judul(tr('Pilih Tarian/Paket', 'Select Dance/Package')),
        if (_paketList.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            tr('Paket', 'Package'),
            style: const TextStyle(fontSize: 12.5, color: _muted),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final paket in _paketList)
                _Pilihan(
                  label: '${paket.labelPaket} · ${_rupiah.format(paket.harga)}',
                  dipilih: _paket?.id == paket.id,
                  onTap: () => _pilihPaket(paket),
                ),
            ],
          ),
        ],
        if (_paket == null && widget.item.paketId != null) ...[
          const SizedBox(height: 6),
          Text(
            tr(
              'Paket sebelumnya sudah tidak tersedia; harga lama tetap berlaku sampai kamu memilih paket lain.',
              'The previous package is no longer offered; the old price applies until you pick another package.',
            ),
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
        ],
        if (_tarianList.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            '${tr('Tarian', 'Dances')} (${_tarianDipilih.length}/$_batasTarian ${tr('dipilih', 'selected')})',
            style: const TextStyle(fontSize: 12.5, color: _muted),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tarian in _tarianList)
                _Pilihan(
                  label: _namaTarian(tarian),
                  dipilih: _tarianDipilih.contains(tarian['id'].toString()),
                  centang: true,
                  onTap: () => _alihkanTarian(tarian['id'].toString()),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // Total harga mengikuti paket terpilih, menempel di atas tombol simpan.
  Widget _buildBilahSimpan() {
    final hargaLama = widget.item.harga;
    final berubah = _harga != hargaLama;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _garis)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Total Harga', 'Total Price'),
                  style: const TextStyle(fontSize: 12, color: _muted),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _harga > 0
                        ? _rupiah.format(_harga)
                        : tr('Harga dikonfirmasi', 'Price on request'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _orange,
                    ),
                  ),
                ),
                if (berubah && hargaLama > 0)
                  Text(
                    _rupiah.format(hargaLama),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: _muted,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          TombolGradien(
            onPressed: _simpan,
            memuat: _menyimpan,
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text(tr('Simpan Perubahan', 'Save Changes')),
          ),
        ],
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

class _Judul extends StatelessWidget {
  const _Judul(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Text(
      teks,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: _UbahItemSheetState._ink,
      ),
    );
  }
}

/// Pil pilihan paket/tarian: oranye tipis saat terpilih.
class _Pilihan extends StatelessWidget {
  const _Pilihan({
    required this.label,
    required this.dipilih,
    required this.onTap,
    this.centang = false,
  });

  final String label;
  final bool dipilih;
  final VoidCallback onTap;

  /// true: pilihan ganda (tarian), tampil ikon centang saat terpilih.
  final bool centang;

  @override
  Widget build(BuildContext context) {
    const orange = _UbahItemSheetState._orange;
    return Material(
      color: dipilih ? orange.withValues(alpha: 0.08) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: dipilih ? orange : _UbahItemSheetState._garis),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (centang && dipilih) ...[
                const Icon(Icons.check_rounded, size: 16, color: orange),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: dipilih ? FontWeight.w600 : FontWeight.w500,
                    color: dipilih ? orange : _UbahItemSheetState._ink,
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
