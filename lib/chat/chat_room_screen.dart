import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/detail_pemusik_screen.dart';
import '../screens/detail_sanggar_screen.dart';
import '../services/chat_service.dart';
import '../theme/app_theme.dart';
import '../widgets/gambar_jaringan.dart';
import '../widgets/kilau_memuat.dart';
import '../widgets/rute_ringan.dart';
import 'chat_ui.dart';
import '../l10n/localized_text.dart';

// ============================================================
// RUANG CHAT
// ============================================================
//
// Dipakai kedua pihak: pelanggan (peran pelanggan) dan pengelola
// sanggar (peran sanggar).
//
//   - Pesan sendiri di kanan (jingga), lawan bicara di kiri (putih).
//   - Kirim optimistis: pesan langsung tampil lalu dikonfirmasi server;
//     gagal -> ketuk untuk kirim ulang.
//   - Foto: tombol + membuka laci lampiran (galeri / kamera); foto
//     ditampung di composer dulu, lalu dikirim bersama keterangan.
//   - Real-time: pesan baru, status dibaca, dan "sedang mengetik".
//   - Header & sapaan tengah membuka profil lawan bicara (sanggar /
//     pemusik) bila [ChatRoomScreen.lawanId] diisi.
// ============================================================

/// Jenis profil lawan bicara yang bisa dibuka dari ruang chat.
enum JenisLawanChat { sanggar, pemusik }

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.percakapanId,
    required this.peran,
    required this.judul,
    this.fotoUrl,
    this.adaPengelola = true,
    this.draf,
    this.lawanId,
    this.jenisLawan = JenisLawanChat.sanggar,
  });

  final String percakapanId;
  final PeranChat peran;

  /// Nama lawan bicara: nama sanggar (pelanggan) atau nama pelanggan.
  final String judul;
  final String? fotoUrl;

  /// Id sanggar/pemusik lawan bicara. Null (mis. pengelola yang
  /// membalas pelanggan) = header tidak membuka profil.
  final String? lawanId;
  final JenisLawanChat jenisLawan;

  /// Untuk pelanggan: false bila sanggar belum punya akun pengelola.
  final bool adaPengelola;

  /// Teks awal di kolom pesan (mis. menyebut kode pesanan), belum dikirim.
  final String? draf;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

enum _Status { terkirim, mengirim, gagal }

/// Foto yang dikirim dari perangkat ini, agar tidak diunduh ulang.
final Map<String, Uint8List> _fotoLokal = {};

class _Pesan {
  _Pesan({
    required this.id,
    required this.isi,
    required this.peran,
    required this.waktu,
    this.dibaca = false,
    this.status = _Status.terkirim,
    this.gambarPath,
    this.gambarLebar,
    this.gambarTinggi,
    this.bytesLokal,
  });

  factory _Pesan.dariRow(Map<String, dynamic> row) {
    final path = row['gambar_path']?.toString();
    return _Pesan(
      id: row['id'].toString(),
      isi: row['isi']?.toString() ?? '',
      peran: row['peran']?.toString() ?? '',
      waktu: waktuChat(row['created_at']) ?? DateTime.now(),
      dibaca: row['dibaca_at'] != null,
      gambarPath: path,
      gambarLebar: (row['gambar_lebar'] as num?)?.toInt(),
      gambarTinggi: (row['gambar_tinggi'] as num?)?.toInt(),
      bytesLokal: path == null ? null : _fotoLokal[path],
    );
  }

  final String id;
  final String isi;
  final String peran;
  final DateTime waktu;
  bool dibaca;
  _Status status;

  /// Diisi setelah foto terunggah (kirim ulang tidak mengunggah lagi).
  String? gambarPath;
  final int? gambarLebar;
  final int? gambarTinggi;
  final Uint8List? bytesLokal;

  bool get adaFoto => gambarPath != null || bytesLokal != null;
}

class _Lampiran {
  const _Lampiran(this.bytes, this.lebar, this.tinggi);

  final Uint8List bytes;

  /// null bila ukuran tidak terbaca; gelembung memakai rasio 1:1.
  final int? lebar;
  final int? tinggi;
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  static const _maksFoto = 5;
  static const _pembuka = [
    'Apakah tanggal acara saya masih tersedia?',
    'Berapa biaya untuk paket 3 tarian?',
    'Apakah bisa tampil di luar Jakarta?',
  ];

  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// Terbaru di indeks 0 (ListView dibalik).
  final List<_Pesan> _pesan = [];
  final List<_Lampiran> _lampiran = [];

  bool _memuat = true;
  bool _memuatLama = false;
  bool _habis = false;
  String? _error;

  RealtimeChannel? _channel;
  Timer? _tandaiTimer;
  int _lokalBerikut = 0;

  // Status kecil yang sering berubah (lawan mengetik, tombol ke pesan
  // terbaru) memakai ValueNotifier: hanya widget yang mendengarkannya
  // dibangun ulang, bukan seluruh layar beserta daftar pesannya.
  final _lawanMengetik = ValueNotifier<bool>(false);
  Timer? _mengetikTimer;
  DateTime _terakhirKirimMengetik = DateTime(2000);

  /// Tombol "ke pesan terbaru": tampil, dan jumlah pesan baru tak terlihat.
  final _tombolTurun = ValueNotifier<({bool tampil, int baru})>((
    tampil: false,
    baru: 0,
  ));

  String get _peranSaya => widget.peran.nilai;

  bool get _adaProfil => widget.lawanId?.isNotEmpty == true;
  bool _membukaProfil = false;

  @override
  void initState() {
    super.initState();
    if (widget.draf != null) _controller.text = widget.draf!;
    _controller.addListener(_onKetik);
    _scroll.addListener(_onGulir);
    _muat();
    _channel = ChatService.dengarPesan(
      widget.percakapanId,
      onBaru: _onPesanBaru,
      onBerubah: _onPesanBerubah,
      onMengetik: _onLawanMengetik,
    );
  }

  @override
  void dispose() {
    _tandaiTimer?.cancel();
    _mengetikTimer?.cancel();
    ChatService.berhenti(_channel);
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    _lawanMengetik.dispose();
    _tombolTurun.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // Data
  // ------------------------------------------------------------

  Future<void> _muat() async {
    if (!mounted) return;
    setState(() {
      _memuat = true;
      _error = null;
    });
    try {
      final rows = await ChatService.muatPesan(widget.percakapanId);
      if (!mounted) return;
      setState(() {
        _pesan
          ..clear()
          ..addAll(rows.map(_Pesan.dariRow));
        _habis = rows.length < ChatService.ukuranHalaman;
        _memuat = false;
      });
      ChatService.tandaiDibaca(widget.percakapanId);
    } catch (e) {
      debugPrint('[Chat] Gagal memuat pesan: $e');
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _error = tr(
          'Percakapan belum dapat dimuat.',
          'Conversation could not be loaded.',
        );
      });
    }
  }

  void _onGulir() {
    if (!_scroll.hasClients) return;
    final posisi = _scroll.position;

    // Hanya tombol "terbaru" yang ikut berubah saat menggulir.
    final turun = posisi.pixels > 320;
    final tombol = _tombolTurun.value;
    if (turun != tombol.tampil || (!turun && tombol.baru > 0)) {
      _tombolTurun.value = (tampil: turun, baru: turun ? tombol.baru : 0);
    }

    if (!_memuatLama &&
        !_habis &&
        _pesan.isNotEmpty &&
        posisi.pixels >= posisi.maxScrollExtent - 240) {
      _muatLama();
    }
  }

  Future<void> _muatLama() async {
    final terlama = _pesan.lastWhere(
      (p) => p.status == _Status.terkirim,
      orElse: () => _pesan.last,
    );
    setState(() => _memuatLama = true);
    try {
      final rows = await ChatService.muatPesan(
        widget.percakapanId,
        sebelum: terlama.waktu,
      );
      if (!mounted) return;
      setState(() {
        for (final row in rows) {
          final pesan = _Pesan.dariRow(row);
          if (!_pesan.any((p) => p.id == pesan.id)) _pesan.add(pesan);
        }
        _habis = rows.length < ChatService.ukuranHalaman;
        _memuatLama = false;
      });
    } catch (e) {
      debugPrint('[Chat] Gagal memuat pesan lama: $e');
      if (mounted) setState(() => _memuatLama = false);
    }
  }

  void _urutkan() => _pesan.sort((a, b) => b.waktu.compareTo(a.waktu));

  void _onPesanBaru(Map<String, dynamic> row) {
    if (!mounted) return;
    final pesan = _Pesan.dariRow(row);
    if (_pesan.any((p) => p.id == pesan.id)) return;

    final dariLawan = pesan.peran != _peranSaya;
    setState(() {
      // Pesan sendiri dari perangkat ini sudah tampil sebagai pesan
      // lokal; ganti yang masih "mengirim" dengan versi server.
      if (!dariLawan) {
        final lokal = _pesan.indexWhere(
          (p) =>
              p.status == _Status.mengirim &&
              p.isi == pesan.isi &&
              p.gambarPath == pesan.gambarPath,
        );
        if (lokal != -1) _pesan.removeAt(lokal);
      } else {
        _lawanMengetik.value = false;
        final tombol = _tombolTurun.value;
        if (tombol.tampil) {
          _tombolTurun.value = (tampil: true, baru: tombol.baru + 1);
        }
      }
      _pesan.add(pesan);
      _urutkan();
    });

    if (dariLawan) {
      _tandaiTimer?.cancel();
      _tandaiTimer = Timer(
        const Duration(milliseconds: 600),
        () => ChatService.tandaiDibaca(widget.percakapanId),
      );
    }
  }

  void _onPesanBerubah(Map<String, dynamic> row) {
    if (!mounted) return;
    final id = row['id']?.toString();
    final i = _pesan.indexWhere((p) => p.id == id);
    if (i == -1) return;
    setState(() => _pesan[i].dibaca = row['dibaca_at'] != null);
  }

  void _onLawanMengetik(String peran) {
    if (!mounted || peran == _peranSaya) return;
    _lawanMengetik.value = true;
    _mengetikTimer?.cancel();
    _mengetikTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted) _lawanMengetik.value = false;
    });
  }

  // Tanpa setState: tombol Kirim mendengarkan controller sendiri
  // (lihat _buildComposer), jadi mengetik tidak membangun ulang layar.
  void _onKetik() {
    if (_controller.text.trim().isEmpty) return;
    final sekarang = DateTime.now();
    if (sekarang.difference(_terakhirKirimMengetik).inMilliseconds < 2500) {
      return;
    }
    _terakhirKirimMengetik = sekarang;
    ChatService.kirimMengetik(_channel, widget.peran);
  }

  // ------------------------------------------------------------
  // Kirim
  // ------------------------------------------------------------

  Future<void> _kirim() async {
    final teks = _controller.text.trim();
    final lampiran = List.of(_lampiran);
    if (teks.isEmpty && lampiran.isEmpty) return;

    final dasar = DateTime.now();
    final antrean = <_Pesan>[
      if (lampiran.isEmpty)
        _pesanLokal(teks, dasar)
      else
        for (var i = 0; i < lampiran.length; i++)
          _pesanLokal(
            // Keterangan menempel pada foto terakhir.
            i == lampiran.length - 1 ? teks : '',
            dasar.add(Duration(microseconds: i)),
            foto: lampiran[i],
          ),
    ];

    setState(() {
      _controller.clear();
      _lampiran.clear();
      _pesan.insertAll(0, antrean.reversed);
    });
    _keTerbaru();

    for (final pesan in antrean) {
      await _proses(pesan);
    }
  }

  _Pesan _pesanLokal(String isi, DateTime waktu, {_Lampiran? foto}) {
    return _Pesan(
      id: 'lokal-${_lokalBerikut++}',
      isi: isi,
      peran: _peranSaya,
      waktu: waktu,
      status: _Status.mengirim,
      bytesLokal: foto?.bytes,
      gambarLebar: foto?.lebar,
      gambarTinggi: foto?.tinggi,
    );
  }

  Future<void> _proses(_Pesan lokal) async {
    try {
      var path = lokal.gambarPath;
      if (lokal.bytesLokal != null && path == null) {
        path = await ChatService.unggahFoto(
          widget.percakapanId,
          lokal.bytesLokal!,
        );
        _fotoLokal[path] = lokal.bytesLokal!;
        lokal.gambarPath = path;
      }

      final row = await ChatService.kirimPesan(
        percakapanId: widget.percakapanId,
        peran: widget.peran,
        isi: lokal.isi,
        gambarPath: path,
        gambarLebar: lokal.gambarLebar,
        gambarTinggi: lokal.gambarTinggi,
      );
      if (!mounted) return;
      final server = _Pesan.dariRow(row);
      setState(() {
        _pesan.remove(lokal);
        if (!_pesan.any((p) => p.id == server.id)) _pesan.add(server);
        _urutkan();
      });
    } catch (e) {
      debugPrint('[Chat] Gagal mengirim: $e');
      if (mounted) setState(() => lokal.status = _Status.gagal);
    }
  }

  Future<void> _kirimUlang(_Pesan pesan) async {
    setState(() => pesan.status = _Status.mengirim);
    await _proses(pesan);
  }

  void _keTerbaru() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  // ------------------------------------------------------------
  // Lampiran
  // ------------------------------------------------------------

  Future<void> _bukaLampiran() async {
    _focus.unfocus();
    final sisa = _maksFoto - _lampiran.length;
    if (sisa <= 0) {
      _info(
        tr(
          'Maksimal $_maksFoto foto sekali kirim.',
          'Maximum $_maksFoto photos per message.',
        ),
      );
      return;
    }

    final sumber = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _LaciLampiran(sisa: sisa),
    );
    if (sumber == null || !mounted) return;

    try {
      final picker = ImagePicker();
      final List<XFile> berkas;
      if (sumber == ImageSource.camera) {
        final foto = await picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 80,
          maxWidth: 1600,
          maxHeight: 1600,
        );
        berkas = [?foto];
      } else {
        berkas = await picker.pickMultiImage(
          imageQuality: 80,
          maxWidth: 1600,
          maxHeight: 1600,
          limit: sisa,
        );
      }

      // Tiap berkas ditangani sendiri: satu foto yang tidak didukung
      // tidak menggagalkan foto lain yang dipilih bersamanya.
      final baru = <_Lampiran>[];
      var ditolak = 0;
      var terlaluBesar = 0;
      for (final f in berkas.take(sisa)) {
        try {
          // readAsBytes (bukan path berkas): sama di web & mobile.
          final bytes = await f.readAsBytes();
          if (bytes.isEmpty || ChatService.jenisFoto(bytes) == null) {
            ditolak++;
            continue;
          }
          if (bytes.length > ChatService.maksBytesFoto) {
            terlaluBesar++;
            continue;
          }
          final ukuran = await _ukuranGambar(bytes);
          baru.add(_Lampiran(bytes, ukuran?.$1, ukuran?.$2));
        } catch (e) {
          debugPrint('[Chat] Gagal membaca foto ${f.name}: $e');
          ditolak++;
        }
      }
      if (!mounted) return;
      if (terlaluBesar > 0) {
        _info(
          tr(
            'Foto terlalu besar (maks. 8 MB).',
            'Photo is too large (max 8 MB).',
          ),
        );
      } else if (ditolak > 0) {
        _info(
          tr(
            'Foto tidak dapat dibuka. Gunakan format JPG, PNG, atau WebP.',
            'Photo could not be opened. Use JPG, PNG, or WebP.',
          ),
        );
      }
      if (baru.isEmpty) return;
      setState(() => _lampiran.addAll(baru));
      _focus.requestFocus();
    } catch (e) {
      debugPrint('[Chat] Gagal membuka foto: $e');
      _info(tr('Foto tidak dapat dibuka.', 'Photo could not be opened.'));
    }
  }

  /// Lebar & tinggi foto; null bila tidak terbaca (foto tetap dikirim).
  ///
  /// Mobile: dari header berkasnya saja. decodeImageFromList men-decode
  /// seluruh piksel (foto 1600 px = ~10 MB per foto) hanya untuk membaca
  /// ukuran, yang memicu jank saat melampirkan 5 foto.
  /// Web: ImageDescriptor.width/height tidak didukung (melempar
  /// UnsupportedError -- penyebab "Foto tidak dapat dibuka" di web),
  /// jadi ukuran dibaca dari frame hasil decode.
  static Future<(int, int)?> _ukuranGambar(Uint8List bytes) async {
    if (!kIsWeb) {
      try {
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        final deskripsi = await ui.ImageDescriptor.encoded(buffer);
        final ukuran = (deskripsi.width, deskripsi.height);
        deskripsi.dispose();
        buffer.dispose();
        return ukuran;
      } catch (_) {
        // Jatuh ke decode penuh di bawah.
      }
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final ukuran = (frame.image.width, frame.image.height);
      frame.image.dispose();
      codec.dispose();
      return ukuran;
    } catch (e) {
      debugPrint('[Chat] Ukuran foto tidak terbaca: $e');
      return null;
    }
  }

  void _info(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  // ------------------------------------------------------------
  // Profil lawan bicara
  // ------------------------------------------------------------

  /// Sanggar: DetailSanggarScreen memuat sendiri dari id. Pemusik:
  /// DetailPemusikScreen butuh baris lengkap, jadi diambil dulu.
  Future<void> _bukaProfil() async {
    final id = widget.lawanId;
    if (id == null || id.isEmpty || _membukaProfil) return;
    _focus.unfocus();
    // Cegah ketukan ganda membuka profil dua kali.
    _membukaProfil = true;

    try {
      switch (widget.jenisLawan) {
        case JenisLawanChat.sanggar:
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => DetailSanggarScreen(sanggarId: id),
            ),
          );
        case JenisLawanChat.pemusik:
          final row = await Supabase.instance.client
              .from('pemusik')
              .select()
              .eq('id', id)
              .maybeSingle();
          if (!mounted) return;
          if (row == null) {
            _info(
              tr(
                'Profil pemusik tidak ditemukan.',
                'Musician profile not found.',
              ),
            );
            return;
          }
          await Navigator.push(
            context,
            ruteRingan<void>((_) => DetailPemusikScreen(data: row)),
          );
      }
    } catch (e) {
      debugPrint('[Chat] Gagal membuka profil: $e');
      _info(
        tr(
          'Profil belum dapat dibuka. Coba lagi.',
          'Profile could not be opened. Please try again.',
        ),
      );
    } finally {
      _membukaProfil = false;
    }
  }

  // ------------------------------------------------------------
  // Aksi pesan
  // ------------------------------------------------------------

  Future<void> _aksiPesan(_Pesan pesan) async {
    final aksi = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _LaciAksi(
        pilihan: [
          if (pesan.adaFoto)
            (
              'foto',
              Icons.open_in_full_rounded,
              tr('Lihat foto', 'View photo'),
            ),
          if (pesan.isi.trim().isNotEmpty)
            (
              'salin',
              Icons.copy_rounded,
              pesan.adaFoto
                  ? tr('Salin keterangan', 'Copy caption')
                  : tr('Salin teks', 'Copy text'),
            ),
          if (pesan.status == _Status.gagal) ...[
            ('ulang', Icons.refresh_rounded, tr('Kirim ulang', 'Resend')),
            (
              'hapus',
              Icons.delete_outline_rounded,
              tr('Hapus pesan', 'Delete message'),
            ),
          ],
        ],
      ),
    );
    if (!mounted || aksi == null) return;

    switch (aksi) {
      case 'foto':
        _lihatFoto(pesan);
      case 'salin':
        await Clipboard.setData(ClipboardData(text: pesan.isi));
        _info(tr('Teks disalin', 'Text copied'));
      case 'ulang':
        _kirimUlang(pesan);
      case 'hapus':
        setState(() => _pesan.remove(pesan));
    }
  }

  void _lihatFoto(_Pesan pesan) {
    Navigator.push(
      context,
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, _, _) => _PenampilFoto(
          pesan: pesan,
          judul: pesan.peran == _peranSaya ? tr('Kamu', 'You') : widget.judul,
        ),
        transitionsBuilder: (_, animasi, _, child) =>
            FadeTransition(opacity: animasi, child: child),
      ),
    );
  }

  // ------------------------------------------------------------
  // UI
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final subjudul = widget.peran == PeranChat.sanggar
        ? tr('Pelanggan', 'Customer')
        : !widget.adaPengelola
        ? tr('Belum aktif di chat', 'Not yet active on chat')
        : widget.jenisLawan == JenisLawanChat.pemusik
        ? tr('Pemusik', 'Musician')
        : tr('Pengelola sanggar', 'Studio manager');

    final judul = Row(
      children: [
        ChatAvatar(nama: widget.judul, fotoUrl: widget.fotoUrl, ukuran: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      widget.judul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  // Penanda halus bahwa header bisa diketuk.
                  if (_adaProfil)
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: AppColors.muted,
                    ),
                ],
              ),
              const SizedBox(height: 1),
              ValueListenableBuilder<bool>(
                valueListenable: _lawanMengetik,
                builder: (context, mengetik, _) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    mengetik ? tr('sedang mengetik…', 'typing…') : subjudul,
                    key: ValueKey(mengetik),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: mengetik ? FontWeight.w600 : FontWeight.w500,
                      color: mengetik ? AppColors.orangeDeep : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        titleSpacing: 0,
        backgroundColor: Colors.white,
        title: _adaProfil
            ? Semantics(
                button: true,
                label: tr(
                  'Lihat profil ${widget.judul}',
                  'View ${widget.judul}\'s profile',
                ),
                child: InkWell(
                  onTap: _bukaProfil,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: judul,
                  ),
                ),
              )
            : judul,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: Column(
        children: [
          if (widget.peran == PeranChat.pelanggan && !widget.adaPengelola)
            Container(
              width: double.infinity,
              color: AppColors.orangeTint,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Text(
                tr(
                  '${widget.judul} belum aktif di chat. Pesanmu tetap tersimpan '
                      'dan akan dibaca saat pengelola masuk.',
                  '${widget.judul} is not active on chat yet. Your message is saved and will be read when the manager signs in.',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.orangeDeep,
                  height: 1.45,
                ),
              ),
            ),
          Expanded(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFBF8F4), Color(0xFFF5EEE5)],
                ),
              ),
              child: Stack(
                children: [
                  // Pola titik (~600 lingkaran) di layer sendiri dengan
                  // tinggi tetap setinggi layar: tidak dilukis ulang saat
                  // daftar digulir atau saat keyboard naik-turun mengubah
                  // tinggi area ini (Stack memotong kelebihannya).
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: MediaQuery.sizeOf(context).height,
                    child: const RepaintBoundary(
                      child: CustomPaint(painter: _PolaHalus()),
                    ),
                  ),
                  Positioned.fill(child: RepaintBoundary(child: _buildIsi())),
                  Positioned(
                    right: 16,
                    bottom: 14,
                    child: ValueListenableBuilder<({bool tampil, int baru})>(
                      valueListenable: _tombolTurun,
                      builder: (context, tombol, _) => _TombolTerbaru(
                        tampil: tombol.tampil,
                        baru: tombol.baru,
                        onTap: _keTerbaru,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildIsi() {
    if (_memuat) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              style: const TextStyle(fontSize: 14, color: AppColors.inkSoft),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: _muat,
              child: Text(tr('Coba Lagi', 'Try Again')),
            ),
          ],
        ),
      );
    }

    if (_pesan.isEmpty) {
      // Belum ada pesan: sapaan, kecuali lawan sedang mengetik.
      return ValueListenableBuilder<bool>(
        valueListenable: _lawanMengetik,
        builder: (context, mengetik, _) =>
            mengetik ? _buildDaftar() : _buildKosong(),
      );
    }
    return _buildDaftar();
  }

  /// Indeks 0 selalu slot "sedang mengetik" (kosong bila tidak), jadi
  /// status mengetik hanya membangun ulang slot itu, bukan seluruh daftar.
  /// Tiap pesan ber-key id-nya: pesan baru disisipkan di indeks 0 (daftar
  /// dibalik), dan tanpa key semua gelembung yang tampil ikut dibangun
  /// ulang karena bergeser satu indeks.
  Widget _buildDaftar() {
    return GestureDetector(
      onTap: () => _focus.unfocus(),
      child: ListView.builder(
        controller: _scroll,
        reverse: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        // Gelembung tidak meminta keep-alive; tanpa pembungkus
        // AutomaticKeepAlive per item. Batas repaint tetap per item.
        addAutomaticKeepAlives: false,
        itemCount: _pesan.length + 1 + (_memuatLama ? 1 : 0),
        findChildIndexCallback: (key) {
          if (key is! ValueKey<String>) return null;
          final j = _pesan.indexWhere((p) => p.id == key.value);
          return j == -1 ? null : j + 1;
        },
        itemBuilder: (context, i) {
          if (i == 0) {
            return ValueListenableBuilder<bool>(
              valueListenable: _lawanMengetik,
              builder: (context, mengetik, _) => mengetik
                  ? _SedangMengetik(nama: widget.judul, fotoUrl: widget.fotoUrl)
                  : const SizedBox.shrink(),
            );
          }
          final j = i - 1;
          if (j == _pesan.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          return _buildItem(j);
        },
      ),
    );
  }

  Widget _buildItem(int i) {
    final p = _pesan[i];
    final lebihLama = i + 1 < _pesan.length ? _pesan[i + 1] : null;
    final lebihBaru = i > 0 ? _pesan[i - 1] : null;

    final hariBaru = lebihLama == null || !hariSama(lebihLama.waktu, p.waktu);
    final awalGrup =
        hariBaru ||
        lebihLama.peran != p.peran ||
        p.waktu.difference(lebihLama.waktu).inMinutes >= 5;
    final akhirGrup =
        lebihBaru == null ||
        lebihBaru.peran != p.peran ||
        !hariSama(lebihBaru.waktu, p.waktu) ||
        lebihBaru.waktu.difference(p.waktu).inMinutes >= 5;

    return Column(
      key: ValueKey(p.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hariBaru) _PemisahHari(label: labelHariChat(p.waktu)),
        Padding(
          padding: EdgeInsets.only(top: awalGrup && !hariBaru ? 14 : 3),
          child: _Gelembung(
            pesan: p,
            milikSaya: p.peran == _peranSaya,
            akhirGrup: akhirGrup,
            namaLawan: widget.judul,
            fotoLawan: widget.fotoUrl,
            onKirimUlang: () => _kirimUlang(p),
            onTahan: () => _aksiPesan(p),
            onBukaFoto: () => _lihatFoto(p),
          ),
        ),
      ],
    );
  }

  Widget _buildKosong() {
    final identitas = Column(
      children: [
        ChatAvatar(nama: widget.judul, fotoUrl: widget.fotoUrl, ukuran: 76),
        const SizedBox(height: 18),
        Text(
          widget.judul,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
      children: [
        if (_adaProfil) ...[
          Center(
            child: InkWell(
              onTap: _bukaProfil,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: identitas,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: OutlinedButton(
              onPressed: _bukaProfil,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.orangeDeep,
                side: const BorderSide(color: AppColors.line),
                backgroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                // Tanpa ikon: sedikit lebih lebar supaya teks tetap lega.
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(tr('Lihat Profil', 'View Profile')),
            ),
          ),
        ] else
          identitas,
        const SizedBox(height: 8),
        Text(
          tr(
            'Tanyakan jadwal, paket, atau kebutuhan acaramu. '
                'Kamu juga bisa mengirim foto lokasi atau referensi.',
            'Ask about schedules, packages or your event needs. You can also send photos of the venue or references.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.inkSoft,
            height: 1.5,
          ),
        ),
        if (widget.peran == PeranChat.pelanggan) ...[
          const SizedBox(height: 28),
          for (final teks in _pembuka)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: () {
                    _controller.text = teks;
                    _controller.selection = TextSelection.collapsed(
                      offset: teks.length,
                    );
                    _focus.requestFocus();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(
                      teks,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildComposer() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: _lampiran.isEmpty
                  ? const SizedBox(width: double.infinity)
                  : SizedBox(
                      height: 88,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                        itemCount: _lampiran.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, i) => _ThumbLampiran(
                          bytes: _lampiran[i].bytes,
                          onHapus: () => setState(() => _lampiran.removeAt(i)),
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _TombolBulat(
                    tooltip: tr('Lampirkan foto', 'Attach photo'),
                    icon: Icons.add_rounded,
                    latar: AppColors.orangeTint,
                    warnaIkon: AppColors.orangeDeep,
                    onTap: _bukaLampiran,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 46),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 2000,
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        style: const TextStyle(fontSize: 15, height: 1.4),
                        decoration: InputDecoration(
                          hintText: _lampiran.isEmpty
                              ? tr('Tulis pesan', 'Write a message')
                              : tr('Tambahkan keterangan', 'Add a caption'),
                          filled: false,
                          counterText: '',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 13,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Hanya tombol ini yang dibangun ulang tiap ketikan.
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller,
                    builder: (context, nilai, _) {
                      final bisaKirim =
                          nilai.text.trim().isNotEmpty || _lampiran.isNotEmpty;
                      return _TombolBulat(
                        tooltip: tr('Kirim', 'Send'),
                        icon: Icons.arrow_upward_rounded,
                        latar: bisaKirim ? AppColors.orange : AppColors.line,
                        warnaIkon: bisaKirim ? Colors.white : AppColors.muted,
                        onTap: bisaKirim ? _kirim : null,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// GELEMBUNG PESAN
// ============================================================

class _Gelembung extends StatelessWidget {
  const _Gelembung({
    required this.pesan,
    required this.milikSaya,
    required this.akhirGrup,
    required this.namaLawan,
    required this.fotoLawan,
    required this.onKirimUlang,
    required this.onTahan,
    required this.onBukaFoto,
  });

  final _Pesan pesan;
  final bool milikSaya;
  final bool akhirGrup;
  final String namaLawan;
  final String? fotoLawan;
  final VoidCallback onKirimUlang;
  final VoidCallback onTahan;
  final VoidCallback onBukaFoto;

  static const _gradasiSaya = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFC0500C), Color(0xFFAE4507)],
  );

  @override
  Widget build(BuildContext context) {
    const besar = Radius.circular(20);
    const ekor = Radius.circular(6);
    final radius = BorderRadius.only(
      topLeft: besar,
      topRight: besar,
      bottomLeft: !milikSaya && akhirGrup ? ekor : besar,
      bottomRight: milikSaya && akhirGrup ? ekor : besar,
    );
    final gagal = pesan.status == _Status.gagal;
    final lebarMaks = MediaQuery.sizeOf(context).width * 0.72;

    final dekorasi = BoxDecoration(
      gradient: milikSaya ? _gradasiSaya : null,
      color: milikSaya ? null : Colors.white,
      borderRadius: radius,
      border: milikSaya ? null : Border.all(color: AppColors.line),
      boxShadow: [
        BoxShadow(
          color: milikSaya ? const Color(0x22AE4507) : const Color(0x0816130F),
          blurRadius: milikSaya ? 12 : 8,
          offset: const Offset(0, 3),
        ),
      ],
    );

    final isi = pesan.adaFoto
        ? _isiFoto(context, radius, lebarMaks)
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: lebarMaks),
            child: IntrinsicWidth(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 12, 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pesan.isi,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.42,
                        color: milikSaya ? Colors.white : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _Meta(
                          pesan: pesan,
                          terang: milikSaya,
                          milikSaya: milikSaya,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );

    final gelembung = AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: pesan.status == _Status.mengirim && !pesan.adaFoto ? 0.75 : 1,
      child: GestureDetector(
        onTap: gagal ? onKirimUlang : (pesan.adaFoto ? onBukaFoto : null),
        onLongPress: onTahan,
        child: DecoratedBox(decoration: dekorasi, child: isi),
      ),
    );

    return Row(
      mainAxisAlignment: milikSaya
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!milikSaya) ...[
          SizedBox(
            width: 30,
            child: akhirGrup
                ? ChatAvatar(nama: namaLawan, fotoUrl: fotoLawan, ukuran: 30)
                : null,
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Column(
            crossAxisAlignment: milikSaya
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              gelembung,
              if (gagal)
                Padding(
                  padding: const EdgeInsets.only(top: 5, right: 4),
                  child: GestureDetector(
                    onTap: onKirimUlang,
                    child: Text(
                      tr(
                        'Gagal terkirim · Ketuk untuk kirim ulang',
                        'Failed to send · Tap to resend',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (milikSaya) const SizedBox(width: 4),
      ],
    );
  }

  Widget _isiFoto(BuildContext context, BorderRadius radius, double lebarMaks) {
    final lebar = lebarMaks.clamp(0.0, 260.0);
    final rasio = (pesan.gambarLebar != null && pesan.gambarTinggi != null)
        ? (pesan.gambarLebar! / pesan.gambarTinggi!).clamp(0.66, 1.6)
        : 1.0;
    final tinggi = lebar / rasio;
    final keterangan = pesan.isi.trim();
    final dalam = BorderRadius.circular(16);

    return Padding(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        width: lebar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: dalam,
              child: SizedBox(
                height: tinggi,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(
                      tag: 'chat-foto-${pesan.id}',
                      child: _GambarPesan(pesan: pesan),
                    ),
                    if (pesan.status == _Status.mengirim)
                      const ColoredBox(
                        color: Color(0x5516130F),
                        child: Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    if (keterangan.isEmpty)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x8816130F),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: _Meta(
                            pesan: pesan,
                            terang: true,
                            milikSaya: milikSaya,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (keterangan.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 8, 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      keterangan,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.42,
                        color: milikSaya ? Colors.white : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _Meta(
                          pesan: pesan,
                          terang: milikSaya,
                          milikSaya: milikSaya,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Jam kirim + tanda terkirim/dibaca (untuk pesan sendiri).
class _Meta extends StatelessWidget {
  const _Meta({
    required this.pesan,
    required this.terang,
    required this.milikSaya,
  });

  final _Pesan pesan;

  /// Teks terang: di atas gelembung jingga atau di atas foto.
  final bool terang;

  /// Tanda terkirim/dibaca hanya untuk pesan sendiri.
  final bool milikSaya;

  @override
  Widget build(BuildContext context) {
    final warna = terang ? const Color(0xCCFFFFFF) : AppColors.muted;

    final (IconData ikon, Color warnaIkon) = switch (pesan.status) {
      _Status.mengirim => (Icons.schedule_rounded, warna),
      _Status.gagal => (Icons.error_outline_rounded, Colors.white),
      _Status.terkirim when pesan.dibaca => (
        Icons.done_all_rounded,
        const Color(0xFFFFD9A8),
      ),
      _Status.terkirim => (Icons.done_rounded, warna),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          DateFormat('HH:mm').format(pesan.waktu),
          style: TextStyle(fontSize: 10.5, color: warna, letterSpacing: 0.2),
        ),
        if (milikSaya) ...[
          const SizedBox(width: 4),
          Icon(ikon, size: 14, color: warnaIkon),
        ],
      ],
    );
  }
}

/// Foto dari memori (baru dikirim) atau dari storage lewat signed URL.
class _GambarPesan extends StatefulWidget {
  const _GambarPesan({required this.pesan, this.layarPenuh = false});

  final _Pesan pesan;

  /// true di penampil layar penuh (bisa di-zoom): decode resolusi asli.
  /// false di gelembung chat: decode seukuran gelembung saja.
  final bool layarPenuh;

  @override
  State<_GambarPesan> createState() => _GambarPesanState();
}

class _GambarPesanState extends State<_GambarPesan> {
  Future<String>? _url;

  @override
  void initState() {
    super.initState();
    _siapkan();
  }

  void _siapkan() {
    final pesan = widget.pesan;
    if (pesan.bytesLokal == null && pesan.gambarPath != null) {
      _url = ChatService.urlFoto(pesan.gambarPath!);
    }
  }

  // Bila elemen ini dipakai ulang untuk pesan lain, siapkan URL foto
  // pesan tersebut; tanpa ini foto pesan sebelumnya yang tampil.
  @override
  void didUpdateWidget(covariant _GambarPesan oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lama = oldWidget.pesan;
    final baru = widget.pesan;
    if (lama.gambarPath != baru.gambarPath ||
        lama.bytesLokal != baru.bytesLokal) {
      _url = null;
      _siapkan();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.layarPenuh) return _gambar(null);

    // Foto chat bisa resolusi kamera penuh; di gelembung cukup di-decode
    // selebar gelembung agar hemat RAM saat menggulir riwayat chat.
    return LayoutBuilder(
      builder: (context, c) => _gambar(
        c.hasBoundedWidth
            ? (c.maxWidth * MediaQuery.devicePixelRatioOf(context)).ceil()
            : null,
      ),
    );
  }

  /// Gagal memuat (jaringan, CORS di web, signed URL kedaluwarsa):
  /// lupakan URL & cache lama, lalu minta signed URL baru.
  void _cobaLagi() {
    final path = widget.pesan.gambarPath;
    if (path == null) return;
    ChatService.lupakanUrlFoto(path);
    unawaited(CachedNetworkImage.evictFromCache('', cacheKey: path));
    setState(_siapkan);
  }

  Widget _gambar(int? lebarDecode) {
    const latar = ColoredBox(color: AppColors.creamDeep);
    final bytes = widget.pesan.bytesLokal;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: lebarDecode,
        errorBuilder: (_, _, _) => const _FotoGagal(),
      );
    }
    if (_url == null) return latar;

    const memuat = KilauMemuat(warna: AppColors.creamDeep);
    return FutureBuilder<String>(
      future: _url,
      builder: (context, snap) {
        if (snap.hasError) return _FotoGagal(onCobaLagi: _cobaLagi);
        if (!snap.hasData) return memuat;
        // Signed URL berganti tiap kali dibuat; cache disk memakai path
        // storage (tetap) sebagai kunci, jadi foto yang sama tidak
        // diunduh ulang saat chat dibuka lagi atau digulir kembali.
        return CachedNetworkImage(
          imageUrl: snap.data!,
          cacheKey: widget.pesan.gambarPath,
          fit: BoxFit.cover,
          memCacheWidth: lebarDecode,
          fadeInDuration: const Duration(milliseconds: 250),
          fadeOutDuration: Duration.zero,
          placeholder: (_, _) => memuat,
          errorWidget: (_, _, error) {
            debugPrint('[Chat] Foto gagal dimuat: $error');
            return _FotoGagal(onCobaLagi: _cobaLagi);
          },
        );
      },
    );
  }
}

/// Pengganti foto yang gagal tampil. Dengan [onCobaLagi], ketukan
/// memuat ulang foto (dan tidak membuka penampil layar penuh).
class _FotoGagal extends StatelessWidget {
  const _FotoGagal({this.onCobaLagi});

  final VoidCallback? onCobaLagi;

  @override
  Widget build(BuildContext context) {
    final bisaUlang = onCobaLagi != null;
    final isi = ColoredBox(
      color: AppColors.creamDeep,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                bisaUlang ? Icons.refresh_rounded : Icons.broken_image_outlined,
                size: 24,
                color: AppColors.inkSoft,
              ),
              const SizedBox(height: 6),
              Text(
                bisaUlang
                    ? tr('Ketuk untuk memuat ulang', 'Tap to reload')
                    : tr('Foto tidak dapat ditampilkan', 'Photo unavailable'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
      ),
    );
    if (!bisaUlang) return isi;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onCobaLagi,
      child: isi,
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

/// Pola titik yang sangat halus sebagai latar ruang chat.
class _PolaHalus extends CustomPainter {
  const _PolaHalus();

  @override
  void paint(Canvas canvas, Size size) {
    final cat = Paint()..color = const Color(0x0DB94B0A);
    const jarak = 22.0;
    for (var y = jarak / 2; y < size.height; y += jarak) {
      final geser = ((y / jarak).floor().isOdd) ? jarak / 2 : 0.0;
      for (var x = jarak / 2 + geser; x < size.width; x += jarak) {
        canvas.drawCircle(Offset(x, y), 1, cat);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PemisahHari extends StatelessWidget {
  const _PemisahHari({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppColors.line),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

class _SedangMengetik extends StatefulWidget {
  const _SedangMengetik({required this.nama, this.fotoUrl});

  final String nama;
  final String? fotoUrl;

  @override
  State<_SedangMengetik> createState() => _SedangMengetikState();
}

class _SedangMengetikState extends State<_SedangMengetik>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ChatAvatar(nama: widget.nama, fotoUrl: widget.fotoUrl, ukuran: 30),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomRight: Radius.circular(20),
                bottomLeft: Radius.circular(6),
              ),
              border: Border.all(color: AppColors.line),
            ),
            child: AnimatedBuilder(
              animation: _anim,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  final fase = (_anim.value * 3 - i).clamp(0.0, 1.0);
                  final naik = fase < 0.5 ? fase * 2 : (1 - fase) * 2;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.lerp(
                        AppColors.greyLight,
                        AppColors.orange,
                        naik,
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TombolTerbaru extends StatelessWidget {
  const _TombolTerbaru({
    required this.tampil,
    required this.baru,
    required this.onTap,
  });

  final bool tampil;
  final int baru;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !tampil,
      child: AnimatedScale(
        scale: tampil ? 1 : 0.6,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutBack,
        child: AnimatedOpacity(
          opacity: tampil ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Badge(
            isLabelVisible: baru > 0,
            backgroundColor: AppColors.orangeDeep,
            label: Text('$baru'),
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(
                side: BorderSide(color: AppColors.line),
              ),
              elevation: 3,
              shadowColor: const Color(0x3316130F),
              child: IconButton(
                tooltip: tr('Ke pesan terbaru', 'Go to latest message'),
                onPressed: onTap,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TombolBulat extends StatelessWidget {
  const _TombolBulat({
    required this.tooltip,
    required this.icon,
    required this.latar,
    required this.warnaIkon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color latar;
  final Color warnaIkon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 46,
      height: 46,
      decoration: BoxDecoration(color: latar, shape: BoxShape.circle),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: warnaIkon, size: 24),
      ),
    );
  }
}

class _ThumbLampiran extends StatelessWidget {
  const _ThumbLampiran({required this.bytes, required this.onHapus});

  final Uint8List bytes;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: GambarMemori(bytes, lebarTampil: 72, tinggiTampil: 72),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: Material(
              color: AppColors.ink,
              shape: const CircleBorder(
                side: BorderSide(color: Colors.white, width: 2),
              ),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onHapus,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Laci lampiran: pilih sumber foto.
class _LaciLampiran extends StatelessWidget {
  const _LaciLampiran({required this.sisa});

  final int sisa;

  @override
  Widget build(BuildContext context) {
    return _Laci(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Kirim foto', 'Send photos'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              'Bisa memilih hingga $sisa foto sekaligus.',
              'You can select up to $sisa photos at once.',
            ),
            style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              _OpsiLampiran(
                icon: Icons.photo_library_outlined,
                label: tr('Galeri', 'Gallery'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              const SizedBox(width: 28),
              _OpsiLampiran(
                icon: Icons.photo_camera_outlined,
                label: tr('Kamera', 'Camera'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OpsiLampiran extends StatelessWidget {
  const _OpsiLampiran({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.orangeTint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, color: AppColors.orangeDeep, size: 28),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Laci aksi saat pesan ditekan lama.
class _LaciAksi extends StatelessWidget {
  const _LaciAksi({required this.pilihan});

  final List<(String, IconData, String)> pilihan;

  @override
  Widget build(BuildContext context) {
    return _Laci(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (kunci, ikon, label) in pilihan)
            ListTile(
              leading: Icon(
                ikon,
                color: kunci == 'hapus' ? AppColors.danger : AppColors.ink,
              ),
              title: Text(
                label,
                style: TextStyle(
                  color: kunci == 'hapus' ? AppColors.danger : AppColors.ink,
                ),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              onTap: () => Navigator.pop(context, kunci),
            ),
        ],
      ),
    );
  }
}

class _Laci extends StatelessWidget {
  const _Laci({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(24, 4, 24, 20),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.greyLight,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            const SizedBox(height: 16),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

/// Penampil foto layar penuh (bisa di-zoom).
class _PenampilFoto extends StatelessWidget {
  const _PenampilFoto({required this.pesan, required this.judul});

  final _Pesan pesan;
  final String judul;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: tr('Tutup', 'Close'),
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              judul,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              DateFormat('d MMMM y, HH:mm', lokalTanggal).format(pesan.waktu),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: Hero(
                  tag: 'chat-foto-${pesan.id}',
                  child: _GambarPesan(pesan: pesan, layarPenuh: true),
                ),
              ),
            ),
          ),
          if (pesan.isi.trim().isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Text(
                  pesan.isi.trim(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    height: 1.45,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
