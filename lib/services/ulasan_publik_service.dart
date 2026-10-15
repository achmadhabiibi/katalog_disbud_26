import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'bukti_transfer.dart';
import 'keranjang_service.dart';
import 'kontak_profil.dart';
import '../l10n/localized_text.dart';
import '../models/media_ulasan.dart';

// ============================================================
// ULASAN PUBLIK SANGGAR / PEMUSIK / KOMUNITAS
// ============================================================
//
// Ulasan dibaca secara publik per penyedia (sanggar_id / pemusik_id /
// komunitas_id), TIDAK pernah difilter dengan auth.uid() atau user_id:
// setiap pengunjung -- tamu maupun akun mana pun -- dapat langsung melihat
// semua daftar ulasan dan rata-rata rating yang sama secara transparan
// mirip Tokopedia.
//
// Data profil pembeli (user_name & avatar_url) di-join dari tabel profiles
// atau dibaca dari kolom ulasan, dengan fallback batch fetch dan nama default.
//
// Tersedia fungsi langganan Realtime untuk pembaruan instan antar sesi/akun.
//
// URL media ulasan dirapikan sebelum tampil (lihat [_siapkanMedia]):
// path Storage tanpa domain diubah lewat getPublicUrl bucket
// ulasan-media, dan foto ulasan lama yang tersimpan di bucket privat
// bukti_transfer diganti signed URL.
// ============================================================

class RingkasanUlasan {
  const RingkasanUlasan({
    required this.ulasan,
    required this.rataRata,
    required this.jumlahRating,
    this.distribusi = const {5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
  });

  static const kosong = RingkasanUlasan(
    ulasan: [],
    rataRata: 0,
    jumlahRating: 0,
    distribusi: {5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
  );

  /// Terbaru lebih dulu.
  final List<Map<String, dynamic>> ulasan;

  /// Rata-rata semua rating 1..5; 0 bila belum ada.
  final double rataRata;
  final int jumlahRating;

  /// Distribusi per bintang (1..5) untuk breakdown visual Tokopedia.
  final Map<int, int> distribusi;

  bool get adaRating => jumlahRating > 0;

  double persentaseBintang(int bintang) {
    if (jumlahRating <= 0) return 0.0;
    return (distribusi[bintang] ?? 0) / jumlahRating;
  }
}

class UlasanPublikService {
  UlasanPublikService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<RingkasanUlasan> sanggar(String sanggarId) => _muat([
    ('ulasan_pesanan', 'sanggar_id.eq.$sanggarId'),
    ('ulasan_booking', 'sanggar_id.eq.$sanggarId'),
  ]);

  /// Untuk halaman detail pemusik & komunitas: id dicocokkan ke pemusik_id
  /// maupun komunitas_id.
  static Future<RingkasanUlasan> pemusikAtauKomunitas(String id) =>
      _muat([('ulasan_pesanan', 'pemusik_id.eq.$id,komunitas_id.eq.$id')]);

  static Future<RingkasanUlasan> _muat(
    List<(String tabel, String filter)> sumber,
  ) async {
    final semua = <Map<String, dynamic>>[];

    // 1. Ambil ulasan dari tabel-tabel sumber tanpa filter user_id (public read)
    for (final (tabel, filter) in sumber) {
      try {
        List<dynamic> rows;
        try {
          // Coba join relasi profiles
          rows = await _db
              .from(tabel)
              .select('*, profiles:user_id(user_name, avatar_url)')
              .or(filter)
              .order('created_at', ascending: false);
        } catch (_) {
          // Fallback bila relasi FK profiles belum dibuat di Supabase
          rows = await _db
              .from(tabel)
              .select()
              .or(filter)
              .order('created_at', ascending: false);
        }

        for (final raw in rows) {
          if (raw is! Map) continue;
          final map = Map<String, dynamic>.from(raw);
          if (map['profiles'] is Map) {
            final p = map['profiles'] as Map;
            map['user_name'] ??= p['user_name'] ?? p['nama'];
            map['avatar_url'] ??= p['avatar_url'];
          }
          semua.add(map);
        }
      } catch (e) {
        debugPrint('[UlasanPublik] $tabel tidak dimuat: $e');
      }
    }

    // 2. Batch resolve nama/avatar dari tabel profiles bila belum ada di baris ulasan
    final userIdsPerluProfil = semua
        .where(
          (u) =>
              (u['user_name'] == null ||
                  u['user_name'].toString().trim().isEmpty) &&
              u['user_id'] != null,
        )
        .map((u) => u['user_id'].toString())
        .toSet()
        .toList();

    if (userIdsPerluProfil.isNotEmpty) {
      try {
        final profilesRes = await _db
            .from('profiles')
            .select('id, user_name, avatar_url')
            .inFilter('id', userIdsPerluProfil);
        final profileMap = {for (final p in profilesRes) p['id'].toString(): p};
        for (final u in semua) {
          final id = u['user_id']?.toString();
          if (id != null && profileMap.containsKey(id)) {
            final p = profileMap[id]!;
            u['user_name'] ??= p['user_name'];
            u['avatar_url'] ??= p['avatar_url'];
          }
        }
      } catch (e) {
        debugPrint('[UlasanPublik] Batch fetch profiles: $e');
      }
    }

    await _siapkanMedia(semua);

    // Urutkan ulasan terbaru lebih dulu
    semua.sort(
      (a, b) =>
          '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'),
    );

    // Hitung rating agregat & distribusi bintang
    final rating = [
      for (final u in semua)
        if ((u['rating'] as num?)?.toDouble() case final r?
            when r >= 1 && r <= 5)
          r,
    ];

    final distribusi = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
    for (final r in rating) {
      final bintang = r.round().clamp(1, 5);
      distribusi[bintang] = (distribusi[bintang] ?? 0) + 1;
    }

    final double avg = rating.isEmpty
        ? 0.0
        : rating.reduce((a, b) => a + b) / rating.length;

    return RingkasanUlasan(
      ulasan: semua,
      rataRata: avg,
      jumlahRating: rating.length,
      distribusi: distribusi,
    );
  }

  /// Tulis ulang kolom `media` setiap ulasan dengan URL yang bisa dimuat:
  ///   * path Storage (`<user_id>/berkas.jpg`) -> URL publik ulasan-media;
  ///   * URL publik lama bucket bukti_transfer (sejak migrasi
  ///     20261007000200 bucket itu privat, URL-nya 400) -> signed URL,
  ///     satu permintaan untuk semua ulasan. Butuh kebijakan baca folder
  ///     review/ (migrasi 20261015000100); bila gagal URL asli dibiarkan
  ///     dan layar menampilkan logo cadangan.
  static Future<void> _siapkanMedia(List<Map<String, dynamic>> semua) async {
    final mediaPublik = _db.storage.from(KeranjangService.bucketMediaUlasan);
    final entri = <Map<String, dynamic>>[];

    for (final u in semua) {
      final daftar = [
        for (final m in MediaUlasan.dariUlasan(u))
          {
            ...m.toJson(),
            if (!m.url.startsWith('http'))
              'url': mediaPublik.getPublicUrl(m.url),
          },
      ];
      u['media'] = daftar;
      entri.addAll(daftar);
    }

    // URL lain (ulasan-media, Google, dst.) tidak dikenali sebagai berkas
    // bukti_transfer, jadi tidak ikut ditandatangani.
    await BuktiTransfer.tandatangani(entri, 'url');
  }

  static const _statusSelesai = {'selesai', 'completed', 'finished'};

  /// True bila akun yang login punya minimal satu pesanan/booking yang
  /// sudah selesai untuk penyedia ini. Hanya pembeli seperti itu yang
  /// boleh menulis ulasan.
  ///
  /// * pesanan_item (keranjang/checkout): item untuk penyedia ini yang
  ///   statusnya selesai, atau group-nya sudah selesai.
  /// * booking_sanggar (sewa jadwal sanggar): status selesai.
  ///
  /// [pemusikId] dicocokkan ke pemusik_id maupun komunitas_id, sama
  /// seperti [pemusikAtauKomunitas]. Galat jaringan dianggap belum
  /// memenuhi syarat.
  static Future<bool> bolehMengulas({
    String? sanggarId,
    String? pemusikId,
    String? komunitasId,
  }) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;

    bool selesai(Object? status) =>
        _statusSelesai.contains(status?.toString().toLowerCase());

    bool cocok(Map item) =>
        (sanggarId != null && item['sanggar_id']?.toString() == sanggarId) ||
        (pemusikId != null &&
            (item['pemusik_id']?.toString() == pemusikId ||
                item['komunitas_id']?.toString() == pemusikId)) ||
        (komunitasId != null &&
            item['komunitas_id']?.toString() == komunitasId);

    try {
      final groups = await _db
          .from('pesanan_group')
          .select(
            'status, pesanan_item(status, sanggar_id, pemusik_id, komunitas_id)',
          )
          .eq('user_id', uid);
      for (final group in groups) {
        final groupSelesai = selesai(group['status']);
        for (final item in List<dynamic>.from(group['pesanan_item'] ?? [])) {
          if (item is Map &&
              cocok(item) &&
              (groupSelesai || selesai(item['status']))) {
            return true;
          }
        }
      }
    } catch (e) {
      debugPrint('[UlasanPublik] Cek pesanan selesai: $e');
    }

    if (sanggarId == null) return false;
    try {
      final bookings = await _db
          .from('booking_sanggar')
          .select('status')
          .eq('user_id', uid)
          .eq('sanggar_id', sanggarId);
      return bookings.any((b) => selesai(b['status']));
    } catch (e) {
      debugPrint('[UlasanPublik] Cek booking selesai: $e');
      return false;
    }
  }

  /// Tambahkan ulasan baru oleh user yang sedang login (user_id = auth.currentUser!.id).
  /// Data ulasan dan profil tersimpan otomatis dan langsung dapat dibaca oleh publik.
  static Future<void> tambahUlasan({
    String? sanggarId,
    String? pemusikId,
    String? komunitasId,
    required int rating,
    required String ulasan,
    List<String> fotoUrls = const [],
  }) async {
    final user = _db.auth.currentUser;
    if (user == null) {
      throw Exception(
        tr(
          'Harus login untuk memberikan ulasan.',
          'You must sign in to write a review.',
        ),
      );
    }

    final meta = user.userMetadata;
    final userName =
        KontakProfil.nama ??
        meta?['nama']?.toString().trim() ??
        meta?['name']?.toString().trim() ??
        meta?['full_name']?.toString().trim() ??
        user.email?.split('@').first ??
        'Pengguna';
    final avatarUrl =
        meta?['avatar_url']?.toString().trim() ??
        meta?['picture']?.toString().trim() ??
        '';

    // 1. Simpan/update profil ke tabel profiles agar selalu dapat di-join oleh publik
    try {
      await _db.from('profiles').upsert({
        'id': user.id,
        'user_name': userName,
        'avatar_url': avatarUrl,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('[UlasanPublik] Upsert profile: $e');
    }

    // 2. Simpan ulasan ke ulasan_pesanan (mendukung sanggar, pemusik, & komunitas)
    final payload = <String, dynamic>{
      'user_id': user.id,
      'user_name': userName,
      'avatar_url': avatarUrl,
      'rating': rating,
      'ulasan': ulasan.trim(),
      'sanggar_id': ?sanggarId,
      'pemusik_id': ?pemusikId,
      'komunitas_id': ?komunitasId,
      if (fotoUrls.isNotEmpty) 'foto_url': fotoUrls.first,
      if (fotoUrls.isNotEmpty) 'foto_urls': fotoUrls,
    };

    payload.removeWhere((_, v) => v == null);

    try {
      await _db.from('ulasan_pesanan').insert(payload);
    } catch (e) {
      // Jika kolom user_name atau avatar_url belum ada di ulasan_pesanan (PGRST204),
      // coba simpan tanpa kolom tersebut
      payload.remove('user_name');
      payload.remove('avatar_url');
      await _db.from('ulasan_pesanan').insert(payload);
    }
  }

  /// Langganan realtime untuk perubahan tabel ulasan_pesanan & ulasan_booking.
  static RealtimeChannel langgananRealtime({required VoidCallback onBerubah}) {
    final channelName = 'ulasan-live-${DateTime.now().microsecondsSinceEpoch}';
    return _db
        .channel(channelName)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'ulasan_pesanan',
          callback: (_) => onBerubah(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'ulasan_booking',
          callback: (_) => onBerubah(),
        )
        .subscribe();
  }
}
