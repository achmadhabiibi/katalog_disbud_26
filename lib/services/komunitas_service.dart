import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../models/komunitas.dart';
import '../utils/image_compress_helper.dart';

// ============================================================
// KOMUNITAS SERVICE (admin)
// ============================================================
//
// CRUD tabel komunitas_pemusik + foto di bucket galeri_sanggar folder
// komunitas/ (bucket publik yang sama dengan foto sanggar & pemusik).
// Akses tulis: kebijakan "Admin mengelola komunitas" (migrasi
// 20261015000000_komunitas_admin.sql).
// ============================================================

/// Hasil simpan. [koordinatTersimpan] false bila kolom latitude/longitude
/// belum ada di server (migrasi belum dijalankan) sehingga data disimpan
/// tanpa koordinat.
typedef HasilSimpanKomunitas = ({Komunitas komunitas, bool koordinatTersimpan});

class KomunitasService {
  KomunitasService({SupabaseClient? client})
    : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;

  static const _tabel = 'komunitas_pemusik';
  static const _bucket = 'galeri_sanggar';
  static const _folder = 'komunitas';

  // ------------------------------------------------------------
  // READ
  // ------------------------------------------------------------

  Future<List<Komunitas>> fetchKomunitas() async {
    final rows = await _db
        .from(_tabel)
        .select()
        .order('created_at', ascending: false);
    return [
      for (final row in rows) Komunitas.fromMap(Map<String, dynamic>.from(row)),
    ];
  }

  Future<List<Map<String, dynamic>>> fetchCommunityPhotos(
    String communityId,
  ) async {
    final rows = await _db
        .from('pemusik_foto')
        .select()
        .eq('komunitas_id', communityId)
        .order('urutan', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> deleteCommunityPhoto(String photoId, String photoUrl) async {
    await _db.from('pemusik_foto').delete().eq('id', photoId);
    await _hapusFotoDiam(photoUrl);
  }

  Future<List<Map<String, dynamic>>> uploadCommunityPhotos(
    String communityId,
    List<({Uint8List bytes, String kategori})> photos,
  ) async {
    if (photos.isEmpty) return const [];

    var session = _db.auth.currentSession;
    if (session == null || session.isExpired) {
      try {
        final refreshRes = await _db.auth.refreshSession();
        session = refreshRes.session ?? _db.auth.currentSession;
      } catch (_) {
        // Biarkan pengecekan berikutnya melempar StateError bila tetap null
      }
      if (session == null) {
        throw StateError(
          tr(
            'Sesi login telah berakhir. Silakan masuk kembali.',
            'Login session expired. Please sign in again.',
          ),
        );
      }
    }

    final uploadedUrls = <String>[];
    try {
      final existing = await _db
          .from('pemusik_foto')
          .select('urutan')
          .eq('komunitas_id', communityId)
          .order('urutan', ascending: false)
          .limit(1);
      var urutan = existing.isEmpty
          ? 0
          : ((existing.first['urutan'] as num?)?.toInt() ?? -1) + 1;
      final rows = <Map<String, dynamic>>[];

      for (final photo in photos) {
        final jpeg = await ImageCompressHelper.compressImage(photo.bytes);
        final path =
            '$_folder/$communityId/gallery/'
            '${DateTime.now().microsecondsSinceEpoch}_$urutan.jpg';
        await _db.storage.from(_bucket).uploadBinary(
          path,
          jpeg,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
        final url = _db.storage.from(_bucket).getPublicUrl(path);
        uploadedUrls.add(url);
        rows.add({
          'komunitas_id': communityId,
          'foto_url': url,
          'jenis_foto': photo.kategori == 'Instrumen' ? 'alat_musik' : 'penampilan',
          'keterangan': photo.kategori,
          'kategori': photo.kategori,
          'urutan': urutan++,
        });
      }

      List<Map<String, dynamic>> insertedRows;
      try {
        final res = await _db.from('pemusik_foto').insert(rows).select();
        insertedRows = List<Map<String, dynamic>>.from(res);
      } on PostgrestException catch (e) {
        // Kolom 'kategori' mungkin belum dimigrasi di server Supabase
        if ((e.code == 'PGRST204' || e.code == '42703') &&
            e.message.contains('kategori')) {
          final cadangan = rows
              .map((r) => Map<String, dynamic>.from(r)..remove('kategori'))
              .toList();
          final res = await _db.from('pemusik_foto').insert(cadangan).select();
          insertedRows = List<Map<String, dynamic>>.from(res);
        } else {
          rethrow;
        }
      }

      if (insertedRows.isEmpty) {
        throw StateError(_pesanTanpaIzin);
      }
      return insertedRows;
    } catch (_) {
      for (final url in uploadedUrls) {
        await _hapusFotoDiam(url);
      }
      rethrow;
    }
  }

  // ------------------------------------------------------------
  // CREATE / UPDATE
  // ------------------------------------------------------------

  /// [foto]: bytes foto baru (opsional), diunggah sebelum baris disimpan.
  Future<HasilSimpanKomunitas> createKomunitas(
    Komunitas komunitas, {
    Uint8List? foto,
  }) async {
    final urlFoto = foto == null ? null : await _unggahFoto(foto);
    final data = komunitas.copyWith(fotoUrl: urlFoto);
    try {
      return await _simpanDenganCadangan(
        data,
        (baris) => _db.from(_tabel).insert(baris).select().single(),
      );
    } catch (_) {
      // Baris gagal disimpan: jangan tinggalkan foto yatim di storage.
      if (urlFoto != null) await _hapusFotoDiam(urlFoto);
      rethrow;
    }
  }

  /// [fotoBaru] mengganti foto; [hapusFoto] mengosongkan foto. Foto lama
  /// dihapus dari storage setelah baris berhasil diperbarui.
  Future<HasilSimpanKomunitas> updateKomunitas(
    Komunitas komunitas, {
    Uint8List? fotoBaru,
    bool hapusFoto = false,
  }) async {
    final id = komunitas.id;
    if (id == null) {
      throw StateError(
        tr('Komunitas belum tersimpan.', 'This community is not saved yet.'),
      );
    }
    final fotoLama = komunitas.fotoUrl;
    final urlBaru = fotoBaru == null ? null : await _unggahFoto(fotoBaru);
    final data = komunitas.copyWith(
      fotoUrl: urlBaru,
      hapusFoto: hapusFoto && urlBaru == null,
    );

    final HasilSimpanKomunitas hasil;
    try {
      hasil = await _simpanDenganCadangan(data, (baris) async {
        final rows = await _db.from(_tabel).update(baris).eq('id', id).select();
        // RLS yang menolak UPDATE tidak melempar error, hanya 0 baris.
        if (rows.isEmpty) throw StateError(_pesanTanpaIzin);
        return rows.first;
      });
    } catch (_) {
      if (urlBaru != null) await _hapusFotoDiam(urlBaru);
      rethrow;
    }

    final fotoDiganti = urlBaru != null || (hapusFoto && urlBaru == null);
    if (fotoDiganti && fotoLama != null && fotoLama != urlBaru) {
      await _hapusFotoDiam(fotoLama);
    }
    return hasil;
  }

  // ------------------------------------------------------------
  // DELETE
  // ------------------------------------------------------------

  Future<void> deleteKomunitas(Komunitas komunitas) async {
    final id = komunitas.id;
    if (id == null) return;
    final media = await Future.wait([
      _db
          .from('pemusik_foto')
          .select('foto_url')
          .eq('komunitas_id', id),
      _db
          .from('pemusik_karya')
          .select('foto_url')
          .eq('komunitas_id', id),
    ]);
    final rows = await _db.from(_tabel).delete().eq('id', id).select('id');
    if (rows.isEmpty) throw StateError(_pesanTanpaIzin);
    final fotoUrls = <String>{
      if (komunitas.fotoUrl != null) komunitas.fotoUrl!,
      for (final sumber in media)
        for (final foto in sumber)
          if (foto['foto_url'] != null) foto['foto_url'].toString(),
    };
    for (final url in fotoUrls) {
      await _hapusFotoDiam(url);
    }
  }

  // ------------------------------------------------------------
  // INTERNAL
  // ------------------------------------------------------------

  String get _pesanTanpaIzin => tr(
    'Perubahan tidak tersimpan. Pastikan akun ini Admin Dinas.',
    'Changes were not saved. Make sure this account is a Culture Office admin.',
  );

  /// Simpan baris; bila server belum punya kolom latitude/longitude,
  /// ulangi tanpa koordinat alih-alih menggagalkan seluruh simpan.
  Future<HasilSimpanKomunitas> _simpanDenganCadangan(
    Komunitas data,
    Future<Map<String, dynamic>> Function(Map<String, dynamic> baris) simpan,
  ) async {
    final baris = data.toMap();
    try {
      final row = await simpan(baris);
      return (komunitas: Komunitas.fromMap(row), koordinatTersimpan: true);
    } on PostgrestException catch (e) {
      final kolomKoordinatHilang =
          (e.code == 'PGRST204' || e.code == '42703') &&
          (e.message.contains('latitude') || e.message.contains('longitude'));
      if (!kolomKoordinatHilang) rethrow;
      debugPrint('[Komunitas] Kolom koordinat belum ada, simpan tanpa: $e');
      final row = await simpan(
        Map.of(baris)
          ..remove('latitude')
          ..remove('longitude'),
      );
      return (
        komunitas: Komunitas.fromMap(row),
        koordinatTersimpan: !data.adaKoordinat,
      );
    }
  }

  /// Kompres (maks. 1080 px, < 1 MB, JPEG) lalu unggah; mengembalikan
  /// URL publik.
  Future<String> _unggahFoto(Uint8List bytes) async {
    final jpeg = await ImageCompressHelper.compressImage(bytes);
    final path = '$_folder/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _db.storage
        .from(_bucket)
        .uploadBinary(
          path,
          jpeg,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return _db.storage.from(_bucket).getPublicUrl(path);
  }

  /// Hapus foto dari storage bila memang berkas komunitas di bucket ini;
  /// gagal hapus hanya dicatat (data utama sudah tersimpan).
  Future<void> _hapusFotoDiam(String urlPublik) async {
    const penanda = '/object/public/$_bucket/';
    final i = urlPublik.indexOf(penanda);
    if (i < 0) return;
    final path = Uri.decodeComponent(
      urlPublik.substring(i + penanda.length).split('?').first,
    );
    if (!path.startsWith('$_folder/')) return;
    try {
      await _db.storage.from(_bucket).remove([path]);
    } catch (e) {
      debugPrint('[Komunitas] Foto lama tidak terhapus ($path): $e');
    }
  }
}
