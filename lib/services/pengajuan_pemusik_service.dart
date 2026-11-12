import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import 'pengajuan_sanggar_service.dart';

// ============================================================
// DAFTAR AKUN PEMUSIK (PENGAJUAN PENGELOLA)
// ============================================================
//
// Lihat migrasi 20261023000100_pengajuan_pemusik:
//   pengajuan_pemusik  status 'pending' | 'approved' | 'rejected'
//                      (StatusPengajuan, sama dengan sanggar)
//   dokumen_pemusik    bucket privat, '<user_id>/<waktu>.<ext>'
//   RPC putuskan_pengajuan_pemusik (Admin Pusat)
//
// Disetujui = profil pemusik dibuat dari isian pengajuan dan akun
// mendapat peran pengelola ('pemusik'), sehingga login berikutnya
// langsung ke Dashboard Pemusik.
// ============================================================

class PengajuanPemusikService {
  PengajuanPemusikService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static const bucket = 'dokumen_pemusik';

  /// Umur tautan dokumen untuk admin (detik).
  static const _umurTautan = 10 * 60;

  /// Pesan galat untuk pengguna; null bila galat tak dikenal.
  static String? pesanGalat(Object e) {
    if (e is PostgrestException) {
      return switch (e.code) {
        '23505' => tr(
          'Kamu sudah punya pengajuan akun pemusik yang menunggu verifikasi.',
          'You already have a musician account request awaiting verification.',
        ),
        'PGRST205' || 'PGRST202' || '42P01' => tr(
          'Fitur pendaftaran akun pemusik belum aktif di server. Hubungi '
              'Admin Pusat.',
          'The musician account registration feature is not active on the '
              'server yet. Contact the Central Admin.',
        ),
        '42501' =>
          e.message.contains('row-level security')
              ? tr(
                  'Akun ini tidak dapat mengajukan pendaftaran akun pemusik.',
                  'This account cannot submit a musician account registration.',
                )
              : e.message,
        '23514' => tr(
          'Isian pengajuan terlalu panjang atau wilayah tidak valid.',
          'Some fields are too long or the area is invalid.',
        ),
        'P0001' || 'P0002' || '22023' => e.message,
        _ => null,
      };
    }
    if (e is StorageException &&
        e.message.toLowerCase().contains('bucket not found')) {
      return tr(
        'Fitur pendaftaran akun pemusik belum aktif di server. Hubungi Admin '
            'Pusat.',
        'The musician account registration feature is not active on the '
            'server yet. Contact the Central Admin.',
      );
    }
    // Ukuran & galat unggah lain: pesan yang sama dengan sanggar.
    return PengajuanSanggarService.pesanGalat(e);
  }

  // ------------------------------------------------------------
  // Pengaju
  // ------------------------------------------------------------

  /// Semua pemusik dan komunitas di katalog untuk dipilih (nama urut abjad).
  static Future<List<Map<String, dynamic>>> daftarKatalog() async {
    final hasil = <Map<String, dynamic>>[];
    try {
      final rowsPemusik = await _db
          .from('pemusik')
          .select(
            'id, nama_musisi, nama_panggung, wilayah, jenis_pemusik, genre_musik, foto_url',
          )
          .order('nama_musisi');
      for (final p in rowsPemusik) {
        final nama = (p['nama_musisi'] ?? p['nama_panggung'] ?? '').toString();
        if (nama.trim().isNotEmpty) {
          hasil.add({
            'id': p['id'],
            'nama': nama,
            'nama_panggung': p['nama_panggung']?.toString(),
            'wilayah': p['wilayah']?.toString(),
            'genre_musik': p['genre_musik'],
            'foto_url': p['foto_url']?.toString(),
            'kategori': 'Pemusik Perorangan',
            'is_komunitas': false,
          });
        }
      }
    } catch (e) {
      debugPrint('[PengajuanPemusik] gagal memuat pemusik: $e');
    }

    try {
      final rowsKomunitas = await _db
          .from('komunitas_pemusik')
          .select('id, nama_komunitas, wilayah, foto_url')
          .order('nama_komunitas');
      for (final k in rowsKomunitas) {
        final nama = (k['nama_komunitas'] ?? '').toString();
        if (nama.trim().isNotEmpty) {
          hasil.add({
            'id': k['id'],
            'nama': nama,
            'wilayah': k['wilayah']?.toString(),
            'foto_url': k['foto_url']?.toString(),
            'kategori': 'Komunitas Musik',
            'is_komunitas': true,
          });
        }
      }
    } catch (e) {
      debugPrint('[PengajuanPemusik] gagal memuat komunitas: $e');
    }

    hasil.sort(
      (a, b) => (a['nama'] as String).toLowerCase().compareTo(
        (b['nama'] as String).toLowerCase(),
      ),
    );
    return hasil;
  }

  /// Pengajuan milik akun yang login, terbaru dulu.
  static Future<List<Map<String, dynamic>>> milikSaya() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return const [];
    final rows = await _db
        .from('pengajuan_pemusik')
        .select()
        .eq('user_id', uid)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Unggah [dokumen] lalu simpan pengajuan berstatus pending (menunggu
  /// verifikasi Admin Pusat). Bila pengajuan gagal disimpan, berkas yang
  /// telanjur diunggah dihapus.
  static Future<void> ajukan({
    required String namaMusisi,
    String? namaPanggung,
    String? wilayah,
    List<String> genreMusik = const [],
    List<String> alatMusik = const [],
    required String picNama,
    required String picTelepon,
    String? picJabatan,
    required DokumenTerpilih dokumen,
    String? catatan,
  }) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw StateError(tr('Belum login.', 'Not signed in.'));

    final tipe = dokumen.tipeKonten;
    if (tipe == null) {
      throw ArgumentError(
        tr(
          'Format dokumen harus PDF, JPG, atau PNG.',
          'The document must be a PDF, JPG or PNG.',
        ),
      );
    }
    if (dokumen.bytes.length > PengajuanSanggarService.ukuranMaks) {
      throw ArgumentError(
        tr(
          'Ukuran dokumen melebihi 10 MB.',
          'The document size exceeds 10 MB.',
        ),
      );
    }

    final path =
        '$uid/${DateTime.now().millisecondsSinceEpoch}.${dokumen.ekstensi}';
    final berkas = _db.storage.from(bucket);
    await berkas.uploadBinary(
      path,
      dokumen.bytes,
      fileOptions: FileOptions(contentType: tipe),
    );

    String? isi(String? nilai) {
      final teks = nilai?.trim() ?? '';
      return teks.isEmpty ? null : teks;
    }

    try {
      await _db.from('pengajuan_pemusik').insert({
        'user_id': uid,
        'nama_musisi': namaMusisi.trim(),
        'nama_panggung': ?isi(namaPanggung),
        'wilayah': ?isi(wilayah),
        'genre_musik': genreMusik,
        'alat_musik': alatMusik,
        'pic_nama': picNama.trim(),
        'pic_telepon': picTelepon.trim(),
        'pic_jabatan': ?isi(picJabatan),
        'dokumen_url': path,
        'nama_dokumen': dokumen.nama,
        'catatan': ?isi(catatan),
      });
    } catch (e) {
      try {
        await berkas.remove([path]);
      } catch (hapus) {
        debugPrint('[DaftarPemusik] berkas yatim $path: $hapus');
      }
      rethrow;
    }
  }

  // ------------------------------------------------------------
  // Admin Pusat
  // ------------------------------------------------------------

  static Future<List<Map<String, dynamic>>> daftarAdmin(
    StatusPengajuan status,
  ) async {
    final rows = await _db
        .from('pengajuan_pemusik')
        .select()
        .eq('status', status.name)
        .order('created_at', ascending: status != StatusPengajuan.pending);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Jumlah pengajuan menunggu; 0 bila fitur belum aktif di server.
  static Future<int> jumlahMenunggu() async {
    try {
      return await _db
          .from('pengajuan_pemusik')
          .count()
          .eq('status', StatusPengajuan.pending.name);
    } catch (e) {
      debugPrint('[DaftarPemusik] jumlah menunggu: $e');
      return 0;
    }
  }

  /// Tautan sementara untuk melihat / mengunduh dokumen pengajuan.
  static Future<String> tautanDokumen(String path) =>
      _db.storage.from(bucket).createSignedUrl(path, _umurTautan);

  static Future<void> putuskan({
    required String id,
    required bool setuju,
    String? alasan,
  }) async {
    await _db
        .rpc(
          'putuskan_pengajuan_pemusik',
          params: {'p_id': id, 'p_setuju': setuju, 'p_alasan': alasan},
        )
        .timeout(const Duration(seconds: 20));
  }
}
