import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_guard.dart';
import '../services/auth_service.dart' show perubahanAkun;
import '../services/chat_service.dart';
import '../theme/app_theme.dart';
import 'chat_room_screen.dart';
import 'chat_ui.dart';
import '../l10n/localized_text.dart';

// ============================================================
// KOTAK MASUK CHAT
// ============================================================
//
// Pelanggan: tab "Chat" di navigasi bawah dan ikon chat di header
// beranda (daftar sanggar / pemusik / komunitas yang pernah dihubungi,
// termasuk yang baru dibuka lewat tombol chat dan belum berisi pesan).
// Pengelola: dibuka dari dashboard pengelola dengan [sanggarId] atau
// [pemusikId] (daftar pelanggan yang sudah mengirim pesan).
// Daftar diperbarui otomatis lewat Supabase Realtime.
// ============================================================

class ChatInboxScreen extends StatefulWidget {
  const ChatInboxScreen({
    super.key,
    this.sanggarId,
    this.pemusikId,
    this.onJelajahi,
  });

  /// Diisi untuk mode pengelola sanggar.
  final String? sanggarId;

  /// Diisi untuk mode pengelola pemusik.
  final String? pemusikId;

  /// Tab pelanggan: aksi "Jelajahi Sanggar" pada keadaan kosong.
  final VoidCallback? onJelajahi;

  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen> {
  bool _memuat = true;
  String? _error;
  List<Map<String, dynamic>> _percakapan = [];

  RealtimeChannel? _channel;
  Timer? _debounce;
  StreamSubscription<AuthState>? _authSub;
  String? _userAktif;

  bool get _modePengelola =>
      widget.sanggarId != null || widget.pemusikId != null;
  PeranChat get _peran =>
      _modePengelola ? PeranChat.sanggar : PeranChat.pelanggan;

  /// Kolom & nilai penyaring percakapan pengelola.
  (String, String)? get _penyedia => widget.sanggarId != null
      ? ('sanggar_id', widget.sanggarId!)
      : widget.pemusikId != null
      ? ('pemusik_id', widget.pemusikId!)
      : null;

  @override
  void initState() {
    super.initState();
    _siapkan();

    // Tab pelanggan tetap hidup di IndexedStack: ikuti login/logout.
    if (!_modePengelola) {
      // Muat ulang hanya saat akun berganti, bukan tiap tokenRefreshed.
      _authSub = perubahanAkun().listen(
        (_) {
          if (mounted) _siapkan();
        },
        // Galat sesi (mis. refresh token saat offline) cukup dicatat.
        onError: (Object e) => debugPrint('[ChatInbox] auth error: $e'),
      );
      ChatService.kotakMasukBerubah.addListener(_muatNanti);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _authSub?.cancel();
    ChatService.kotakMasukBerubah.removeListener(_muatNanti);
    ChatService.berhenti(_channel);
    super.dispose();
  }

  void _muatNanti() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _muat);
  }

  Future<void> _siapkan() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (!_modePengelola && uid == _userAktif && _channel != null) return;
    _userAktif = uid;

    await ChatService.berhenti(_channel);
    _channel = null;

    if (!_modePengelola && uid == null) {
      if (mounted) setState(() => _percakapan = []);
      return;
    }

    // Topik unik per layar: tab Chat dan kotak masuk yang dibuka dari
    // header beranda bisa hidup bersamaan.
    _channel = ChatService.dengarPercakapan(
      pemakai: 'inbox-${identityHashCode(this)}',
      kolom: _penyedia?.$1 ?? 'user_id',
      nilai: _penyedia?.$2 ?? uid!,
      onBerubah: _muatNanti,
    );
    await _muat();
  }

  Future<void> _muat() async {
    if (!mounted) return;
    setState(() {
      _memuat = _percakapan.isEmpty;
      _error = null;
    });
    try {
      final data = widget.sanggarId != null
          ? await ChatService.percakapanSanggar(widget.sanggarId!)
          : widget.pemusikId != null
          ? await ChatService.percakapanPemusik(widget.pemusikId!)
          : await ChatService.percakapanPelanggan();
      if (!mounted) return;
      setState(() {
        _percakapan = data;
        _memuat = false;
      });
    } catch (e) {
      debugPrint('[Chat] Gagal memuat kotak masuk: $e');
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _error = tr(
          'Percakapan belum dapat dimuat.',
          'Conversations could not be loaded.',
        );
      });
    }
  }

  Future<void> _buka(Map<String, dynamic> c) async {
    final lawan = _lawan(c);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          percakapanId: c['id'].toString(),
          peran: _peran,
          judul: _nama(c),
          fotoUrl: _modePengelola ? null : lawan.foto,
          // Pengelola membalas pelanggan: tidak ada profil untuk dibuka.
          lawanId: _modePengelola ? null : lawan.id,
          jenisLawan: lawan.jenis,
          // Komunitas belum punya akun pengelola.
          adaPengelola: c['komunitas_id'] == null,
        ),
      ),
    );
    if (mounted) _muat();
  }

  /// Penyedia lawan bicara pelanggan: sanggar, pemusik, atau komunitas.
  /// [id] null = tidak ada profil yang dibuka dari header (komunitas).
  ({String nama, String? foto, String? id, JenisLawanChat jenis}) _lawan(
    Map<String, dynamic> c,
  ) {
    if (c['pemusik'] case final Map<String, dynamic> p) {
      return (
        nama: p['nama_musisi']?.toString() ?? tr('Pemusik', 'Musician'),
        foto: p['foto_url']?.toString(),
        id: c['pemusik_id']?.toString(),
        jenis: JenisLawanChat.pemusik,
      );
    }
    if (c['komunitas_pemusik'] case final Map<String, dynamic> k) {
      return (
        nama: k['nama_komunitas']?.toString() ?? tr('Komunitas', 'Community'),
        foto: k['foto_url']?.toString(),
        id: null,
        jenis: JenisLawanChat.pemusik,
      );
    }
    final s = c['sanggar'] as Map<String, dynamic>?;
    return (
      nama: s?['nama_sanggar']?.toString() ?? tr('Sanggar', 'Studio'),
      foto: s?['foto_url']?.toString(),
      id: c['sanggar_id']?.toString(),
      jenis: JenisLawanChat.sanggar,
    );
  }

  String _nama(Map<String, dynamic> c) => _modePengelola
      ? (c['nama_pelanggan']?.toString().trim().isNotEmpty == true
            ? c['nama_pelanggan'].toString()
            : tr('Pelanggan', 'Customer'))
      : _lawan(c).nama;

  int _belumDibaca(Map<String, dynamic> c) =>
      ((_modePengelola
                      ? c['belum_dibaca_sanggar']
                      : c['belum_dibaca_pelanggan'])
                  as num? ??
              0)
          .toInt();

  @override
  Widget build(BuildContext context) {
    final tamu = !_modePengelola && !sudahLogin;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _modePengelola ? tr('Chat Pelanggan', 'Customer Chats') : 'Chat',
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: tamu
            ? const _Tamu(key: ValueKey('tamu'))
            : _memuat
            ? const _Kerangka(key: ValueKey('memuat'))
            : _error != null
            ? _Pesan(
                key: const ValueKey('error'),
                judul: _error!,
                isi: tr(
                  'Periksa koneksi lalu coba lagi.',
                  'Check your connection, then try again.',
                ),
                aksi: tr('Coba Lagi', 'Try Again'),
                onAksi: _muat,
              )
            : _percakapan.isEmpty
            ? _Pesan(
                key: const ValueKey('kosong'),
                judul: tr('Belum ada percakapan', 'No conversations yet'),
                isi: _modePengelola
                    ? tr(
                        'Pesan dari pelanggan akan muncul di sini.',
                        'Messages from customers will appear here.',
                      )
                    : tr(
                        'Mulai chat dari halaman sanggar atau pemusik mana '
                            'pun untuk menanyakan jadwal dan paket.',
                        'Start a chat from any studio or musician page to ask about schedules and packages.',
                      ),
                aksi: widget.onJelajahi == null
                    ? null
                    : tr('Jelajahi Sanggar', 'Explore Studios'),
                onAksi: widget.onJelajahi,
              )
            : RefreshIndicator(
                key: const ValueKey('daftar'),
                onRefresh: _muat,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: _percakapan.length,
                  separatorBuilder: (_, _) =>
                      const Divider(indent: 88, endIndent: 20),
                  itemBuilder: (context, i) => _Baris(
                    percakapan: _percakapan[i],
                    nama: _nama(_percakapan[i]),
                    fotoUrl: _modePengelola
                        ? null
                        : _lawan(_percakapan[i]).foto,
                    belumDibaca: _belumDibaca(_percakapan[i]),
                    peranSaya: _peran.nilai,
                    onTap: () => _buka(_percakapan[i]),
                  ),
                ),
              ),
      ),
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

class _Baris extends StatelessWidget {
  const _Baris({
    required this.percakapan,
    required this.nama,
    required this.fotoUrl,
    required this.belumDibaca,
    required this.peranSaya,
    required this.onTap,
  });

  final Map<String, dynamic> percakapan;
  final String nama;
  final String? fotoUrl;
  final int belumDibaca;
  final String peranSaya;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final waktu = waktuChat(percakapan['updated_at']);
    final pratinjau = pratinjauChat(percakapan, peranSaya);
    final baru = belumDibaca > 0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        child: Row(
          children: [
            ChatAvatar(nama: nama, fotoUrl: fotoUrl, ukuran: 54),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: baru
                                ? FontWeight.w800
                                : FontWeight.w700,
                            color: AppColors.ink,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (waktu != null)
                        Text(
                          waktuDaftarChat(waktu),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: baru
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: baru
                                ? AppColors.orangeDeep
                                : AppColors.muted,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Expanded(
                        child: pratinjau == null
                            ? const _MulaiPercakapan()
                            : Text(
                                pratinjau,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: baru
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: baru
                                      ? AppColors.ink
                                      : AppColors.inkSoft,
                                ),
                              ),
                      ),
                      if (baru) ...[
                        const SizedBox(width: 10),
                        Container(
                          constraints: const BoxConstraints(minWidth: 22),
                          height: 22,
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.orangeDeep,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Text(
                            belumDibaca > 99 ? '99+' : '$belumDibaca',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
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

/// Pengganti pratinjau untuk percakapan yang belum berisi pesan.
class _MulaiPercakapan extends StatelessWidget {
  const _MulaiPercakapan();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.edit_outlined, size: 14, color: AppColors.orangeDeep),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            tr(
              'Mulai percakapan dengan sanggar',
              'Start a conversation with a studio',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.orangeDeep,
            ),
          ),
        ),
      ],
    );
  }
}

class _Tamu extends StatelessWidget {
  const _Tamu({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 32),
      children: [
        Text(
          tr('Chat dengan sanggar', 'Chat with studios'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr(
            'Masuk untuk menanyakan jadwal, paket, dan kebutuhan acaramu '
                'langsung kepada pengelola sanggar.',
            'Sign in to ask the studio managers directly about schedules, packages and your event needs.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.inkSoft,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 28),
        ElevatedButton(
          onPressed: () => bukaLogin(context),
          child: Text(tr('Masuk', 'Sign In')),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => bukaLogin(context, daftar: true),
          child: Text(tr('Daftar Akun Baru', 'Create New Account')),
        ),
      ],
    );
  }
}

class _Pesan extends StatelessWidget {
  const _Pesan({
    super.key,
    required this.judul,
    required this.isi,
    this.aksi,
    this.onAksi,
  });

  final String judul;
  final String isi;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(40, 80, 40, 32),
      children: [
        Text(
          judul,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isi,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.inkSoft,
            height: 1.5,
          ),
        ),
        if (aksi != null && onAksi != null) ...[
          const SizedBox(height: 24),
          Center(
            child: OutlinedButton(onPressed: onAksi, child: Text(aksi!)),
          ),
        ],
      ],
    );
  }
}

class _Kerangka extends StatefulWidget {
  const _Kerangka({super.key});

  @override
  State<_Kerangka> createState() => _KerangkaState();
}

class _KerangkaState extends State<_Kerangka>
    with SingleTickerProviderStateMixin {
  late final AnimationController _denyut = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _denyut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget blok(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: AppColors.creamDeep,
        borderRadius: BorderRadius.circular(6),
      ),
    );

    return FadeTransition(
      opacity: Tween(begin: 0.55, end: 1.0).animate(_denyut),
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: 6,
        itemBuilder: (_, _) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  color: AppColors.creamDeep,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  blok(140, 13),
                  const SizedBox(height: 9),
                  blok(200, 11),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
