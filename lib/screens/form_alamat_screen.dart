import 'package:flutter/material.dart';
import '../widgets/rute_ringan.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/alamat_user.dart';
import '../services/alamat_service.dart';
import '../widgets/tombol_gradien.dart';
import 'location_picker_screen.dart';
import '../utils/pesan_galat.dart';

// ============================================================
// DETAIL ALAMAT ACARA (TAMBAH / UBAH)
// ============================================================
//
// Pratinjau peta + "Ubah Titik Peta" di atas; alamat lengkap terisi
// dari pemilih peta (tidak diketik). Di bawahnya patokan untuk tim
// sanggar/pemusik, label alamat, dan kontak penanggung jawab acara
// di lokasi. Mengembalikan AlamatUser yang tersimpan.
// ============================================================

class FormAlamatScreen extends StatefulWidget {
  const FormAlamatScreen({super.key, this.awal});

  /// null = alamat baru.
  final AlamatUser? awal;

  @override
  State<FormAlamatScreen> createState() => _FormAlamatScreenState();
}

class _FormAlamatScreenState extends State<FormAlamatScreen> {
  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF6B7280);
  static const _garis = Color(0xFFE5E7EB);
  static const _latar = Color(0xFFF7F7F8);
  static const _oranye = TombolGradien.warnaAwal;

  final _formKey = GlobalKey<FormState>();
  final _patokan = TextEditingController();
  final _labelLain = TextEditingController();
  final _nama = TextEditingController();
  final _hp = TextEditingController();

  String _alamat = '';
  double? _lat;
  double? _lng;
  String _label = AlamatUser.labelBaku.first;
  bool _menyimpan = false;
  bool _berubah = false;
  bool _sudahKirim = false;

  // Pratinjau peta dipasang sesudah transisi masuk tuntas (tile tidak
  // dimuat di tengah animasi geser), lalu disimpan per koordinat agar
  // setState formulir (label, simpan, validasi) tidak membangun ulang
  // FlutterMap.
  bool _petaDipasang = false;
  bool _menungguTransisi = false;
  String? _kunciPeta;
  Widget? _petaPratinjau;

  @override
  void initState() {
    super.initState();
    final a = widget.awal;
    if (a != null) {
      _alamat = a.alamat;
      _lat = a.latitude;
      _lng = a.longitude;
      _patokan.text = a.patokan ?? '';
      _nama.text = a.namaPenanggungJawab;
      _hp.text = a.nomorHp;
      if (AlamatUser.labelBaku.contains(a.label)) {
        _label = a.label;
      } else {
        _label = AlamatUser.labelLainnya;
        _labelLain.text = a.label == AlamatUser.labelLainnya ? '' : a.label;
      }
    } else {
      // Penanggung jawab biasanya pemesan sendiri: isi dari Profil.
      final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
      _nama.text =
          meta?['nama']?.toString() ?? meta?['full_name']?.toString() ?? '';
      _hp.text =
          meta?['nomor_telepon']?.toString() ??
          meta?['phone']?.toString() ??
          '';
    }
    for (final c in [_patokan, _labelLain, _nama, _hp]) {
      c.addListener(_tandaiBerubah);
    }
  }

  @override
  void dispose() {
    for (final c in [_patokan, _labelLain, _nama, _hp]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_menungguTransisi) return;
    _menungguTransisi = true;
    tungguTransisiMasuk(context).then((_) {
      if (mounted) setState(() => _petaDipasang = true);
    });
  }

  void _tandaiBerubah() => _berubah = true;

  Future<void> _pilihTitik() async {
    final hasil = await Navigator.push<PickedLocation>(
      context,
      ruteRingan(
        (_) => LocationPickerScreen(
          initialAddress: _alamat.isEmpty ? null : _alamat,
          initialLatitude: _lat,
          initialLongitude: _lng,
        ),
      ),
    );
    if (!mounted || hasil == null) return;
    setState(() {
      _alamat = hasil.address.trim();
      _lat = hasil.latitude;
      _lng = hasil.longitude;
      _berubah = true;
    });
  }

  Future<void> _simpan() async {
    FocusScope.of(context).unfocus();
    setState(() => _sudahKirim = true);
    final formValid = _formKey.currentState!.validate();
    if (_alamat.isEmpty) {
      _info(
        t(
          context,
          'Pilih titik lokasi di peta dulu.',
          'Pick the location on the map first.',
        ),
      );
      return;
    }
    if (!formValid) return;

    final label = _label == AlamatUser.labelLainnya
        ? (_labelLain.text.trim().isEmpty
              ? AlamatUser.labelLainnya
              : _labelLain.text.trim())
        : _label;

    setState(() => _menyimpan = true);
    try {
      final tersimpan = await AlamatService.simpan(
        AlamatUser(
          id: widget.awal?.id,
          label: label,
          namaPenanggungJawab: _nama.text.trim(),
          nomorHp: _hp.text.trim(),
          alamat: _alamat,
          patokan: _patokan.text.trim().isEmpty ? null : _patokan.text.trim(),
          latitude: _lat,
          longitude: _lng,
          isUtama: widget.awal?.isUtama ?? false,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, tersimpan);
    } catch (e) {
      debugPrint('[Alamat] simpan gagal: $e');
      if (!mounted) return;
      setState(() => _menyimpan = false);
      _info(
        '${t(context, 'Alamat gagal disimpan', 'Address could not be saved')}: ${pesanGalatUmum(e)}',
      );
    }
  }

  void _info(String pesan) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(pesan)));
  }

  Future<bool> _bolehKeluar() async {
    if (!_berubah || _menyimpan) return true;
    final keluar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t(ctx, 'Buang perubahan?', 'Discard changes?')),
        content: Text(
          t(
            ctx,
            'Alamat yang belum disimpan akan hilang.',
            'Unsaved address details will be lost.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t(ctx, 'Lanjut Mengisi', 'Keep Editing')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
            ),
            child: Text(t(ctx, 'Buang', 'Discard')),
          ),
        ],
      ),
    );
    return keluar == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_berubah || _menyimpan,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _bolehKeluar() && context.mounted) {
          _berubah = false;
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: _latar,
        appBar: AppBar(
          backgroundColor: _latar,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: _ink,
          title: Text(
            t(context, 'Detail Alamat Acara', 'Event Address Details'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        body: Form(
          key: _formKey,
          autovalidateMode: _sudahKirim
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _kartuPeta(),
              const SizedBox(height: 20),
              _Label(t(context, 'Alamat Lengkap', 'Full Address')),
              _alamatTerkunci(),
              const SizedBox(height: 18),
              _Label(
                t(
                  context,
                  'Patokan & Catatan Acara (Opsional)',
                  'Landmarks & Event Notes (Optional)',
                ),
              ),
              TextFormField(
                controller: _patokan,
                minLines: 2,
                maxLines: 4,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: _dekorasi(
                  t(
                    context,
                    'Contoh: Masuk dari gerbang utama, panggung di lantai 2 aula.',
                    'E.g. Enter from the main gate, stage is on the 2nd floor hall.',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _Label(t(context, 'Label Alamat', 'Address Label')),
              _pilihanLabel(),
              const SizedBox(height: 20),
              _Label(
                t(
                  context,
                  'Nama Penanggung Jawab Acara',
                  'Event Contact Person',
                ),
              ),
              TextFormField(
                controller: _nama,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: _dekorasi(
                  t(
                    context,
                    'Nama yang bisa dihubungi di lokasi',
                    'Who to contact on site',
                  ),
                ),
                validator: (v) => (v ?? '').trim().isEmpty
                    ? t(
                        context,
                        'Nama penanggung jawab wajib diisi',
                        'Contact name is required',
                      )
                    : null,
              ),
              const SizedBox(height: 18),
              _Label(t(context, 'Nomor HP Koordinasi', 'Coordination Phone')),
              TextFormField(
                controller: _hp,
                maxLength: 20,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
                ],
                decoration: _dekorasi('08xx xxxx xxxx'),
                validator: (v) {
                  final angka = (v ?? '').replaceAll(RegExp(r'\D'), '');
                  if (angka.isEmpty) {
                    return t(
                      context,
                      'Nomor HP wajib diisi',
                      'Phone number is required',
                    );
                  }
                  if (angka.length < 9 || angka.length > 15) {
                    return t(
                      context,
                      'Nomor HP belum valid',
                      'Phone number is not valid',
                    );
                  }
                  return null;
                },
              ),
            ],
          ),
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
              child: TombolGradien(
                onPressed: _simpan,
                memuat: _menyimpan,
                height: 50,
                width: double.infinity,
                child: Text(
                  t(context, 'Simpan Alamat', 'Save Address'),
                  style: const TextStyle(fontSize: 15),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // Peta
  // ------------------------------------------------------------

  // Instans yang sama selama koordinat tidak berubah: Flutter melewati
  // rebuild FlutterMap/TileLayer/MarkerLayer pada setState formulir.
  // RepaintBoundary: tile yang memudar masuk tidak ikut melukis ulang
  // formulir di sekitarnya.
  Widget _pratinjauPeta(double lat, double lng) {
    final kunci = '$lat,$lng';
    final tersimpan = _petaPratinjau;
    if (tersimpan != null && kunci == _kunciPeta) return tersimpan;

    final titik = LatLng(lat, lng);
    _kunciPeta = kunci;
    return _petaPratinjau = IgnorePointer(
      child: RepaintBoundary(
        child: FlutterMap(
          key: ValueKey(kunci),
          options: MapOptions(
            initialCenter: titik,
            initialZoom: 16,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.none,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.disbud.katalog_disbud',
              maxZoom: 19,
              // Peta statis: tidak perlu memuat tile di luar layar.
              panBuffer: 0,
              keepBuffer: 1,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: titik,
                  width: 40,
                  height: 40,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on,
                    size: 40,
                    color: _oranye,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _kartuPeta() {
    final adaTitik = _lat != null && _lng != null;

    return Container(
      height: 180,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _garis),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (adaTitik)
            _petaDipasang
                ? _pratinjauPeta(_lat!, _lng!)
                : const ColoredBox(color: Color(0xFFF2EFE9))
          else
            Container(
              color: const Color(0xFFF3F4F6),
              alignment: Alignment.center,
              padding: const EdgeInsets.only(bottom: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.map_outlined,
                    size: 32,
                    color: Color(0xFF9CA3AF),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t(
                      context,
                      'Belum ada titik lokasi',
                      'No location pinned yet',
                    ),
                    style: const TextStyle(fontSize: 13, color: _muted),
                  ),
                ],
              ),
            ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Material(
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: _garis),
              ),
              shadowColor: Colors.black26,
              child: InkWell(
                onTap: _menyimpan ? null : _pilihTitik,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.push_pin_outlined,
                        size: 16,
                        color: _oranye,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        adaTitik
                            ? t(context, 'Ubah Titik Peta', 'Change Map Pin')
                            : t(context, 'Pilih Titik Peta', 'Pick Map Pin'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Alamat lengkap hanya dari peta: diketuk membuka pemilih peta.
  Widget _alamatTerkunci() {
    final kosong = _alamat.isEmpty;
    final galat = _sudahKirim && kosong;

    return InkWell(
      onTap: _menyimpan ? null : _pilihTitik,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: galat ? const Color(0xFFDC2626) : _garis),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                kosong
                    ? t(
                        context,
                        'Terisi otomatis dari titik peta',
                        'Filled automatically from the map pin',
                      )
                    : _alamat,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: kosong ? const Color(0xFF9CA3AF) : _ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: Color(0xFF9CA3AF),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // Label
  // ------------------------------------------------------------

  Widget _pilihanLabel() {
    final semua = [...AlamatUser.labelBaku, AlamatUser.labelLainnya];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final label in semua)
              ChoiceChip(
                label: Text(_namaLabel(label)),
                selected: _label == label,
                showCheckmark: false,
                onSelected: (_) => setState(() {
                  _label = label;
                  _berubah = true;
                }),
                backgroundColor: Colors.white,
                selectedColor: const Color(0xFFFFF1E8),
                side: BorderSide(color: _label == label ? _oranye : _garis),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _label == label ? TombolGradien.warnaAkhir : _muted,
                ),
              ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _label == AlamatUser.labelLainnya
              ? Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextFormField(
                    controller: _labelLain,
                    maxLength: 30,
                    textCapitalization: TextCapitalization.words,
                    decoration: _dekorasi(
                      t(
                        context,
                        'Contoh: Lapangan, Balai Warga',
                        'E.g. Field, Community Hall',
                      ),
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  String _namaLabel(String label) => switch (label) {
    'Gedung' => t(context, 'Gedung', 'Venue'),
    'Rumah' => t(context, 'Rumah', 'Home'),
    'Kantor' => t(context, 'Kantor', 'Office'),
    'Sanggar' => t(context, 'Sanggar', 'Studio'),
    _ => t(context, 'Lainnya', 'Other'),
  };

  InputDecoration _dekorasi(String hint) {
    OutlineInputBorder garis(Color warna, [double lebar = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: warna, width: lebar),
        );

    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xFF9CA3AF)),
      filled: true,
      fillColor: Colors.white,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: garis(_garis),
      enabledBorder: garis(_garis),
      focusedBorder: garis(_oranye, 1.3),
      errorBorder: garis(const Color(0xFFDC2626)),
      focusedErrorBorder: garis(const Color(0xFFDC2626), 1.3),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        teks,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFF374151),
        ),
      ),
    );
  }
}
