import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/localized_text.dart';
import '../models/media_ulasan.dart';
import 'gambar_jaringan.dart';
import 'harga_teks.dart';
import 'rute_ringan.dart';
import 'tombol_gradien.dart';

// ============================================================
// GALERI FOTO LAYAR PENUH (detail sanggar & pemusik)
// ============================================================
//
// Latar hitam pekat, gaya galeri produk marketplace:
//   * atas  : tombol kembali + tab Produk / Ulasan (tab hanya tampil
//             bila ada foto ulasan; tanpa itu judul biasa);
//   * tengah: foto dicubit 1x-4x atau diketuk ganda (1x <-> 2.5x,
//             beranimasi ke titik ketukan). Selama diperbesar geser
//             halaman dimatikan, jadi jari menggeser foto, bukan
//             pindah ke foto berikutnya;
//   * bawah : pil "1/9", strip gambar mini, bilah info item
//             (judul, harga/paket, tombol aksi).
// ============================================================

const _oranye = Color(0xFFE87519);
const _latarBilah = Color(0xFF161616);

/// Isi bilah info di bawah galeri.
class InfoGaleri {
  const InfoGaleri({
    required this.judul,
    this.harga,
    this.labelAksi,
    this.onAksi,
  });

  final String judul;

  /// Harga / rentang harga paket, mis. "Rp150.000 - Rp1.500.000".
  final String? harga;

  final String? labelAksi;

  /// Dipanggil setelah galeri ditutup.
  final VoidCallback? onAksi;
}

/// URL foto (tanpa video) dari daftar ulasan [RingkasanUlasan.ulasan].
List<String> fotoDariUlasan(Iterable<Map<String, dynamic>> ulasan) => [
  for (final u in ulasan)
    for (final m in MediaUlasan.dariUlasan(u))
      if (!m.isVideo) m.url,
];

/// URL dirapikan: tanpa spasi, kosong, dan duplikat.
List<String> _rapikan(Iterable<String> urls) =>
    urls.map((u) => u.trim()).where((u) => u.isNotEmpty).toSet().toList();

/// Buka galeri layar penuh di [foto] ke-[indeksAwal]. Tab Ulasan
/// muncul bila [fotoUlasan] tidak kosong. [kategoriPerFoto] memetakan
/// URL foto ke judul kategori dinamis (mis. "Foto Grup", "Penampilan").
Future<void> bukaGaleriLayarPenuh(
  BuildContext context, {
  required List<String> foto,
  int indeksAwal = 0,
  String? judul,
  Map<String, String>? kategoriPerFoto,
  List<String> fotoUlasan = const [],
  InfoGaleri? info,
}) {
  final produk = _rapikan(foto);
  if (produk.isEmpty) return Future.value();

  // Indeks dihitung ulang dari URL: perapian bisa menggeser posisi.
  final dipilih = indeksAwal >= 0 && indeksAwal < foto.length
      ? foto[indeksAwal].trim()
      : '';
  final awal = produk.indexOf(dipilih);

  return Navigator.of(context, rootNavigator: true).push(
    ruteRingan(
      (_) => GaleriLayarPenuh(
        foto: produk,
        indeksAwal: awal < 0 ? 0 : awal,
        judul: judul,
        kategoriPerFoto: kategoriPerFoto,
        fotoUlasan: _rapikan(fotoUlasan),
        info: info,
      ),
      fullscreenDialog: true,
    ),
  );
}

class GaleriLayarPenuh extends StatefulWidget {
  const GaleriLayarPenuh({
    super.key,
    required this.foto,
    this.indeksAwal = 0,
    this.judul,
    this.kategoriPerFoto,
    this.fotoUlasan = const [],
    this.info,
  });

  final List<String> foto;
  final int indeksAwal;
  final String? judul;
  final Map<String, String>? kategoriPerFoto;
  final List<String> fotoUlasan;
  final InfoGaleri? info;

  @override
  State<GaleriLayarPenuh> createState() => _GaleriLayarPenuhState();
}

class _GaleriLayarPenuhState extends State<GaleriLayarPenuh> {
  static const _ukuranMini = 56.0;
  static const _jarakMini = 8.0;
  static const _tepiStrip = 16.0;

  late final _halaman = PageController(initialPage: widget.indeksAwal);
  final _gulirMini = ScrollController();

  /// 0 = Produk, 1 = Ulasan.
  int _tab = 0;
  late int _indeks = widget.indeksAwal;
  bool _diperbesar = false;

  List<String> get _foto => _tab == 0 ? widget.foto : widget.fotoUlasan;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _tampilkanMiniAktif(animasi: false),
    );
  }

  @override
  void dispose() {
    _halaman.dispose();
    _gulirMini.dispose();
    super.dispose();
  }

  void _gantiTab(int tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _indeks = 0;
      _diperbesar = false;
    });
    _halaman.jumpToPage(0);
    if (_gulirMini.hasClients) _gulirMini.jumpTo(0);
  }

  void _pindahHalaman(int indeks) {
    setState(() {
      _indeks = indeks;
      _diperbesar = false;
    });
    _tampilkanMiniAktif();
  }

  void _saatZoom(bool diperbesar) {
    if (diperbesar != _diperbesar) setState(() => _diperbesar = diperbesar);
  }

  /// Gulir strip agar gambar mini aktif berada di tengah.
  void _tampilkanMiniAktif({bool animasi = true}) {
    if (!_gulirMini.hasClients) return;
    final posisi = _gulirMini.position;
    final tengah =
        _tepiStrip +
        _indeks * (_ukuranMini + _jarakMini) +
        _ukuranMini / 2 -
        posisi.viewportDimension / 2;
    final tujuan = tengah.clamp(0.0, posisi.maxScrollExtent);
    if (animasi) {
      _gulirMini.animateTo(
        tujuan,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    } else {
      _gulirMini.jumpTo(tujuan);
    }
  }

  @override
  Widget build(BuildContext context) {
    final foto = _foto;
    final info = widget.info;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              _bilahAtas(),
              Expanded(
                child: Stack(
                  children: [
                    PageView.builder(
                      controller: _halaman,
                      physics: _diperbesar
                          ? const NeverScrollableScrollPhysics()
                          : null,
                      itemCount: foto.length,
                      onPageChanged: _pindahHalaman,
                      itemBuilder: (_, i) => _FotoZoom(
                        // Kunci per tab: ganti tab = state zoom baru.
                        key: ValueKey('$_tab:${foto[i]}'),
                        url: foto[i],
                        saatZoom: _saatZoom,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 12,
                      child: Center(child: _pilPenghitung(foto.length)),
                    ),
                  ],
                ),
              ),
              if (foto.length > 1) _stripMini(foto),
              if (info != null) _bilahInfo(info),
            ],
          ),
        ),
      ),
    );
  }

  String _judulAktif() {
    if (_tab == 1) {
      return tr('Foto Ulasan', 'Review Photos');
    }
    final foto = _foto;
    if (_indeks >= 0 && _indeks < foto.length) {
      final url = foto[_indeks];
      final kat = widget.kategoriPerFoto?[url]?.trim();
      if (kat != null && kat.isNotEmpty) {
        return kat;
      }
    }
    return widget.judul ?? '';
  }

  Widget _bilahAtas() {
    final judul = _judulAktif();

    return SizedBox(
      height: 52,
      child: Row(
        children: [
          IconButton(
            tooltip: tr('Kembali', 'Back'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          Expanded(
            child: widget.fotoUlasan.isEmpty
                ? Text(
                    judul,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _tabJudul(
                        judul.isNotEmpty ? judul : tr('Produk', 'Product'),
                        0,
                      ),
                      const SizedBox(width: 20),
                      _tabJudul(
                        tr(
                          'Ulasan (${widget.fotoUlasan.length})',
                          'Reviews (${widget.fotoUlasan.length})',
                        ),
                        1,
                      ),
                    ],
                  ),
          ),
          // Penyeimbang tombol kembali agar judul tepat di tengah.
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _tabJudul(String label, int tab) {
    final aktif = _tab == tab;

    return InkWell(
      onTap: () => _gantiTab(tab),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: aktif ? Colors.white : Colors.white60,
                fontSize: 15,
                fontWeight: aktif ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 2,
              width: aktif ? 22 : 0,
              decoration: BoxDecoration(
                color: _oranye,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pilPenghitung(int jumlah) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        '${_indeks + 1}/$jumlah',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _stripMini(List<String> foto) {
    final sudut = BorderRadius.circular(6);

    return SizedBox(
      height: _ukuranMini + 16,
      child: ListView.separated(
        controller: _gulirMini,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: _tepiStrip,
          vertical: 8,
        ),
        itemCount: foto.length,
        separatorBuilder: (_, _) => const SizedBox(width: _jarakMini),
        itemBuilder: (_, i) {
          final aktif = i == _indeks;
          return GestureDetector(
            onTap: () => _halaman.jumpToPage(i),
            child: Container(
              width: _ukuranMini,
              height: _ukuranMini,
              foregroundDecoration: BoxDecoration(
                borderRadius: sudut,
                border: Border.all(
                  color: aktif ? _oranye : Colors.transparent,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: sudut,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: aktif ? 1 : 0.5,
                  child: GambarJaringan(
                    foto[i],
                    latar: _latarBilah,
                    lebarTampil: _ukuranMini,
                    tinggiTampil: _ukuranMini,
                    rasioDecodeMaks: GambarJaringan.rasioFotoKamera,
                    saatGagal: const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white38,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _bilahInfo(InfoGaleri info) {
    final harga = info.harga?.trim() ?? '';
    final onAksi = info.onAksi;

    return Container(
      color: _latarBilah,
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  info.judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (harga.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  HargaTeks(harga, ukuran: 15, maxLines: 1, warna: _oranye),
                ],
              ],
            ),
          ),
          if (onAksi != null) ...[
            const SizedBox(width: 12),
            TombolGradien(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: () {
                Navigator.of(context).pop();
                onAksi();
              },
              child: Text(
                info.labelAksi ?? tr('Pesan', 'Order'),
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// SATU FOTO: CUBIT & KETUK GANDA
// ============================================================

class _FotoZoom extends StatefulWidget {
  const _FotoZoom({super.key, required this.url, required this.saatZoom});

  final String url;

  /// true saat foto diperbesar (> 1x), false saat kembali 1x.
  final ValueChanged<bool> saatZoom;

  @override
  State<_FotoZoom> createState() => _FotoZoomState();
}

class _FotoZoomState extends State<_FotoZoom>
    with SingleTickerProviderStateMixin {
  static const _skalaKetukGanda = 2.5;

  final _transformasi = TransformationController();
  late final _animasi = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  )..addListener(_ikutiAnimasi);
  Animation<Matrix4>? _tween;
  Offset _titikKetuk = Offset.zero;
  bool _diperbesar = false;

  @override
  void initState() {
    super.initState();
    _transformasi.addListener(_cekSkala);
  }

  @override
  void dispose() {
    _animasi.dispose();
    _transformasi.dispose();
    super.dispose();
  }

  void _cekSkala() {
    final diperbesar = _transformasi.value.getMaxScaleOnAxis() > 1.01;
    if (diperbesar == _diperbesar) return;
    _diperbesar = diperbesar;
    widget.saatZoom(diperbesar);
  }

  void _ikutiAnimasi() {
    final tween = _tween;
    if (tween != null) _transformasi.value = tween.value;
  }

  /// Diperbesar -> kembali 1x; 1x -> 2.5x berpusat di titik ketukan
  /// (titik itu tetap di bawah jari selama animasi).
  void _ketukGanda() {
    const s = _skalaKetukGanda;
    final p = _titikKetuk;
    final tujuan = _diperbesar
        ? Matrix4.identity()
        : (Matrix4.diagonal3Values(s, s, 1)
            ..setTranslationRaw(-p.dx * (s - 1), -p.dy * (s - 1), 0));

    _tween = Matrix4Tween(
      begin: _transformasi.value.clone(),
      end: tujuan,
    ).animate(CurvedAnimation(parent: _animasi, curve: Curves.easeOutCubic));
    _animasi.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _titikKetuk = d.localPosition,
      onDoubleTap: _ketukGanda,
      child: InteractiveViewer(
        transformationController: _transformasi,
        minScale: 1,
        maxScale: 4,
        // Jari menyentuh saat animasi ketuk ganda: gestur langsung
        // mengambil alih dari posisi saat itu.
        onInteractionStart: (_) => _animasi.stop(),
        child: Center(
          // Decode 2x lebar layar: tetap tajam saat diperbesar, tanpa
          // men-decode resolusi asli.
          child: GambarJaringan(
            widget.url,
            fit: BoxFit.contain,
            latar: Colors.black,
            skalaDecode: 2,
            kilau: false,
            saatGagal: const Icon(
              Icons.broken_image_outlined,
              color: Colors.white54,
              size: 55,
            ),
          ),
        ),
      ),
    );
  }
}
