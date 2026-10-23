import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/localized_text.dart';

// ============================================================
// CHAT SERVICE
// ============================================================
//
// Chat real-time pelanggan <-> pengelola sanggar / pemusik di atas
// tabel chat_percakapan & chat_pesan (migrasi 20260929000300_chat_sanggar,
// 20261023000300_chat_pemusik). Satu percakapan milik satu penyedia:
// sanggar_id, pemusik_id, atau komunitas_id. Semua akses dijaga RLS;
// layanan ini hanya membungkus query, RPC, dan langganan Realtime.
// ============================================================

enum PeranChat {
  pelanggan('pelanggan'),

  /// Pihak penyedia: pengelola sanggar ATAU pengelola pemusik (nilai
  /// 'sanggar' di database dipakai keduanya).
  sanggar('sanggar');

  const PeranChat(this.nilai);

  final String nilai;
}

class MulaiChat {
  const MulaiChat({required this.percakapanId, required this.adaPengelola});

  final String percakapanId;

  /// false bila sanggar belum punya akun pengelola yang bisa membalas.
  final bool adaPengelola;
}

class ChatService {
  static SupabaseClient get _db => Supabase.instance.client;

  static const ukuranHalaman = 40;

  static void _log(String pesan) => debugPrint('[Chat] $pesan');

  // ------------------------------------------------------------
  // Percakapan
  // ------------------------------------------------------------

  static Future<MulaiChat> mulaiChatSanggar(String sanggarId) async {
    _log('mulai_chat_sanggar $sanggarId');
    final rows = await _db.rpc(
      'mulai_chat_sanggar',
      params: {'p_sanggar': sanggarId},
    );
    if (rows is! List || rows.isEmpty || rows.first is! Map) {
      throw StateError(
        tr('Percakapan tidak dapat dibuka.', 'The chat could not be opened.'),
      );
    }
    final row = Map<String, dynamic>.from(rows.first as Map);
    // Percakapan baru langsung tampil di kotak masuk tanpa menunggu
    // Realtime (yang bisa tertunda saat koneksi baru tersambung).
    kotakMasukBerubah.value++;
    return MulaiChat(
      percakapanId: row['percakapan_id'].toString(),
      adaPengelola: row['ada_pengelola'] == true,
    );
  }

  /// Percakapan pelanggan dengan pemusik ([komunitas] false) atau
  /// komunitas_pemusik ([komunitas] true), RPC mulai_chat_pemusik.
  static Future<MulaiChat> mulaiChatPemusik(
    String id, {
    bool komunitas = false,
  }) async {
    _log('mulai_chat_pemusik $id komunitas=$komunitas');
    final rows = await _db.rpc(
      'mulai_chat_pemusik',
      params: {'p_id': id, 'p_komunitas': komunitas},
    );
    if (rows is! List || rows.isEmpty || rows.first is! Map) {
      throw StateError(
        tr('Percakapan tidak dapat dibuka.', 'The chat could not be opened.'),
      );
    }
    final row = Map<String, dynamic>.from(rows.first as Map);
    kotakMasukBerubah.value++;
    return MulaiChat(
      percakapanId: row['percakapan_id'].toString(),
      adaPengelola: row['ada_pengelola'] == true,
    );
  }

  /// Naik setiap kali pelanggan membuka/menautkan percakapan; kotak
  /// masuk pelanggan memuat ulang saat nilainya berubah.
  static final kotakMasukBerubah = ValueNotifier<int>(0);

  /// Kotak masuk pelanggan: percakapan dengan data penyedianya
  /// (sanggar, pemusik, atau komunitas).
  ///
  /// Termasuk percakapan yang baru dibuka lewat tombol chat dan belum
  /// berisi pesan, supaya langsung tampil di kotak masuk.
  static Future<List<Map<String, dynamic>>> percakapanPelanggan() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return [];

    Future<List<Map<String, dynamic>>> muat(String kolom) async {
      final data = await _db
          .from('chat_percakapan')
          .select(kolom)
          .eq('user_id', uid)
          .order('updated_at', ascending: false);
      return List<Map<String, dynamic>>.from(data);
    }

    try {
      return await muat(
        '*, sanggar(id, nama_sanggar, foto_url), '
        'pemusik(id, nama_musisi, foto_url), komunitas_pemusik(*)',
      );
    } on PostgrestException catch (e) {
      // Migrasi chat pemusik belum dijalankan: chat sanggar tetap jalan.
      _log('Kotak masuk tanpa pemusik: ${e.message}');
      return muat('*, sanggar(id, nama_sanggar, foto_url)');
    }
  }

  /// Kotak masuk pengelola untuk satu sanggar.
  static Future<List<Map<String, dynamic>>> percakapanSanggar(
    String sanggarId,
  ) => _percakapanPenyedia('sanggar_id', sanggarId);

  /// Kotak masuk pengelola untuk satu pemusik.
  static Future<List<Map<String, dynamic>>> percakapanPemusik(
    String pemusikId,
  ) => _percakapanPenyedia('pemusik_id', pemusikId);

  static Future<List<Map<String, dynamic>>> _percakapanPenyedia(
    String kolom,
    String id,
  ) async {
    final data = await _db
        .from('chat_percakapan')
        .select()
        .eq(kolom, id)
        .not('pesan_terakhir', 'is', null)
        .order('updated_at', ascending: false);
    return List<Map<String, dynamic>>.from(data);
  }

  /// Total pesan pelanggan yang belum dibaca pengelola sanggar.
  static Future<int> belumDibacaSanggar(String sanggarId) =>
      _belumDibacaPenyedia('sanggar_id', sanggarId);

  /// Total pesan pelanggan yang belum dibaca pengelola pemusik.
  static Future<int> belumDibacaPemusik(String pemusikId) =>
      _belumDibacaPenyedia('pemusik_id', pemusikId);

  static Future<int> _belumDibacaPenyedia(String kolom, String id) async {
    final rows = await _db
        .from('chat_percakapan')
        .select('belum_dibaca_sanggar')
        .eq(kolom, id);
    return rows.fold<int>(
      0,
      (total, r) => total + ((r['belum_dibaca_sanggar'] as num?) ?? 0).toInt(),
    );
  }

  // ------------------------------------------------------------
  // Pesan
  // ------------------------------------------------------------

  /// Pesan terbaru lebih dulu. [sebelum] untuk memuat halaman lama.
  static Future<List<Map<String, dynamic>>> muatPesan(
    String percakapanId, {
    DateTime? sebelum,
  }) async {
    var query = _db
        .from('chat_pesan')
        .select()
        .eq('percakapan_id', percakapanId);
    if (sebelum != null) {
      query = query.lt('created_at', sebelum.toUtc().toIso8601String());
    }
    final data = await query
        .order('created_at', ascending: false)
        .limit(ukuranHalaman);
    return List<Map<String, dynamic>>.from(data);
  }

  static Future<Map<String, dynamic>> kirimPesan({
    required String percakapanId,
    required PeranChat peran,
    String isi = '',
    String? gambarPath,
    int? gambarLebar,
    int? gambarTinggi,
  }) async {
    final saved = await _db
        .from('chat_pesan')
        .insert({
          'percakapan_id': percakapanId,
          'pengirim_id': _db.auth.currentUser!.id,
          'peran': peran.nilai,
          'isi': isi,
          'gambar_path': ?gambarPath,
          'gambar_lebar': ?gambarLebar,
          'gambar_tinggi': ?gambarTinggi,
        })
        .select()
        .single();
    return Map<String, dynamic>.from(saved);
  }

  // ------------------------------------------------------------
  // Foto (bucket privat chat_lampiran, migrasi 20260929000400)
  // ------------------------------------------------------------

  static const _bucketFoto = 'chat_lampiran';
  static final Map<String, ({String url, DateTime kedaluwarsa})> _urlFoto = {};
  static int _urutanUnggah = 0;

  /// Batas ukuran berkas bucket chat_lampiran (file_size_limit).
  static const maksBytesFoto = 8 * 1024 * 1024;

  /// MIME foto dari tanda tangan berkasnya; hanya jenis yang diterima
  /// bucket chat_lampiran (jpeg/png/webp), selain itu null.
  static String? jenisFoto(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (b.length >= 8 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47) {
      return 'image/png';
    }
    if (b.length >= 12 &&
        String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }

  /// Unggah foto ke folder percakapan; mengembalikan path storage.
  /// MIME & ekstensi mengikuti isi berkas (foto PNG/WebP dari web atau
  /// galeri tidak lagi diberi label JPEG).
  static Future<String> unggahFoto(String percakapanId, Uint8List bytes) async {
    final mime = jenisFoto(bytes) ?? 'image/jpeg';
    final ekstensi = switch (mime) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => 'jpg',
    };
    final path =
        '$percakapanId/${DateTime.now().millisecondsSinceEpoch}'
        '-${_urutanUnggah++}.$ekstensi';
    await _db.storage
        .from(_bucketFoto)
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    _log('Foto diunggah: $path ($mime)');
    return path;
  }

  /// Lupakan signed URL tersimpan, supaya "coba lagi" meminta yang baru.
  static void lupakanUrlFoto(String path) => _urlFoto.remove(path);

  /// Signed URL foto (disimpan ±50 menit agar tidak diminta berulang).
  static Future<String> urlFoto(String path) async {
    final cache = _urlFoto[path];
    if (cache != null && cache.kedaluwarsa.isAfter(DateTime.now())) {
      return cache.url;
    }
    final url = await _db.storage.from(_bucketFoto).createSignedUrl(path, 3600);
    _urlFoto[path] = (
      url: url,
      kedaluwarsa: DateTime.now().add(const Duration(minutes: 50)),
    );
    return url;
  }

  static Future<void> tandaiDibaca(String percakapanId) async {
    try {
      await _db.rpc(
        'tandai_chat_dibaca',
        params: {'p_percakapan': percakapanId},
      );
    } catch (e) {
      _log('tandai_chat_dibaca gagal: $e');
    }
  }

  // ------------------------------------------------------------
  // Realtime
  // ------------------------------------------------------------

  /// Pesan baru, perubahan status baca, dan sinyal "sedang mengetik"
  /// (broadcast, tidak disimpan) di satu percakapan.
  static RealtimeChannel dengarPesan(
    String percakapanId, {
    required void Function(Map<String, dynamic> pesan) onBaru,
    required void Function(Map<String, dynamic> pesan) onBerubah,
    required void Function(String peran) onMengetik,
  }) {
    final filter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'percakapan_id',
      value: percakapanId,
    );
    return _db
        .channel('chat-pesan-$percakapanId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'chat_pesan',
          filter: filter,
          callback: (p) => onBaru(Map<String, dynamic>.from(p.newRecord)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'chat_pesan',
          filter: filter,
          callback: (p) => onBerubah(Map<String, dynamic>.from(p.newRecord)),
        )
        .onBroadcast(
          event: 'mengetik',
          callback: (data) {
            final isi = data['payload'] is Map ? data['payload'] as Map : data;
            final peran = isi['peran']?.toString();
            if (peran != null) onMengetik(peran);
          },
        )
        .subscribe();
  }

  static Future<void> kirimMengetik(
    RealtimeChannel? channel,
    PeranChat peran,
  ) async {
    if (channel == null) return;
    try {
      await channel.sendBroadcastMessage(
        event: 'mengetik',
        payload: {'peran': peran.nilai},
      );
    } catch (_) {
      // Sinyal mengetik bersifat opsional; abaikan kegagalan.
    }
  }

  /// Perubahan daftar percakapan (pesan baru, penghitung belum dibaca).
  /// [pemakai] membedakan langganan dari layar berbeda (badge, kotak
  /// masuk, dashboard): topik yang sama dua kali bisa saling memutus.
  static RealtimeChannel dengarPercakapan({
    required String pemakai,
    required String kolom,
    required String nilai,
    required VoidCallback onBerubah,
  }) {
    return _db
        .channel('chat-percakapan-$pemakai-$kolom-$nilai')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_percakapan',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: kolom,
            value: nilai,
          ),
          callback: (_) => onBerubah(),
        )
        .subscribe();
  }

  static Future<void> berhenti(RealtimeChannel? channel) async {
    if (channel != null) await _db.removeChannel(channel);
  }

  // ------------------------------------------------------------
  // Jumlah belum dibaca pelanggan (badge navigasi)
  // ------------------------------------------------------------

  static final belumDibaca = ValueNotifier<int>(0);
  static RealtimeChannel? _badgeChannel;
  static String? _badgeUser;

  /// Mulai/berhenti memantau sesuai sesi login saat ini.
  static Future<void> pantauBelumDibaca() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == _badgeUser) return;

    await berhenti(_badgeChannel);
    _badgeChannel = null;
    _badgeUser = uid;
    belumDibaca.value = 0;
    if (uid == null) return;

    await _hitungBelumDibaca();
    _badgeChannel = dengarPercakapan(
      pemakai: 'badge',
      kolom: 'user_id',
      nilai: uid,
      onBerubah: _hitungBelumDibaca,
    );
  }

  static Future<void> _hitungBelumDibaca() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final rows = await _db
          .from('chat_percakapan')
          .select('belum_dibaca_pelanggan')
          .eq('user_id', uid);
      belumDibaca.value = rows.fold<int>(
        0,
        (total, r) =>
            total + ((r['belum_dibaca_pelanggan'] as num?) ?? 0).toInt(),
      );
    } catch (e) {
      _log('Hitung belum dibaca gagal: $e');
    }
  }
}
