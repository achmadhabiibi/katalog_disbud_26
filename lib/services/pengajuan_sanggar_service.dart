import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/localized_text.dart';

// ============================================================
// KLAIM SANGGAR (PENGAJUAN PENGELOLA)
// ============================================================
//
// Lihat migrasi 20261012000000_pengajuan_sanggar:
//   pengajuan_sanggar  status 'pending' | 'approved' | 'rejected'
//   dokumen_sanggar    bucket privat, '<user_id>/<waktu>.<ext>'
//   RPC putuskan_pengajuan_sanggar (Admin Pusat)
//
// Disetujui = akun mendapat peran pengelola ('sanggar') untuk sanggar
// itu, sehingga login berikutnya langsung ke Dashboard Sanggar.
// ============================================================

enum StatusPengajuan {
  pending('Menunggu Verifikasi', 'Pending Verification'),
  approved('Disetujui', 'Approved'),
  rejected('Ditolak', 'Rejected');

  const StatusPengajuan(this._labelId, this._labelEn);

  final String _labelId, _labelEn;

  String get label => tr(_labelId, _labelEn);

  static StatusPengajuan dari(Object? nilai) => switch (nilai?.toString()) {
    'approved' => StatusPengajuan.approved,
    'rejected' => StatusPengajuan.rejected,
    _ => StatusPengajuan.pending,
  };
}

/// Dokumen yang dipilih pengguna, siap diunggah.
class DokumenTerpilih {
  const DokumenTerpilih({required this.nama, required this.bytes});

  final String nama;
  final Uint8List bytes;

  String get ekstensi {
    final titik = nama.lastIndexOf('.');
    return titik < 0 ? '' : nama.substring(titik + 1).toLowerCase();
  }

  bool get pdf => ekstensi == 'pdf';

  /// MIME bila ekstensinya PDF/JPG/PNG DAN isi berkas memang format itu
  /// (tanda tangan berkas); selain itu null. Bucket hanya memeriksa
  /// contentType kiriman aplikasi, jadi berkas lain yang sekadar diganti
  /// namanya (mis. .exe -> .pdf) harus ditolak di sini.
  String? get tipeKonten {
    bool awalan(List<int> tanda) {
      if (bytes.length < tanda.length) return false;
      for (var i = 0; i < tanda.length; i++) {
        if (bytes[i] != tanda[i]) return false;
      }
      return true;
    }

    return switch (ekstensi) {
      // Pembaca PDF menerima "%PDF-" di 1024 byte pertama.
      'pdf' when _cari(bytes.take(1024).toList(), '%PDF-'.codeUnits) =>
        'application/pdf',
      'jpg' || 'jpeg' when awalan(const [0xFF, 0xD8, 0xFF]) => 'image/jpeg',
      'png'
          when awalan(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) =>
        'image/png',
      _ => null,
    };
  }

  static bool _cari(List<int> isi, List<int> pola) {
    for (var i = 0; i + pola.length <= isi.length; i++) {
      var cocok = true;
      for (var j = 0; j < pola.length && cocok; j++) {
        cocok = isi[i + j] == pola[j];
      }
      if (cocok) return true;
    }
    return false;
  }
}

class PengajuanSanggarService {
  PengajuanSanggarService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static const bucket = 'dokumen_sanggar';
  static const ekstensiDiizinkan = ['pdf', 'jpg', 'jpeg', 'png'];
  static const ukuranMaks = 10 * 1024 * 1024;

  /// Umur tautan dokumen untuk admin (detik).
  static const _umurTautan = 10 * 60;

  static const _kolomSanggar = 'sanggar(id, nama_sanggar, alamat_sanggar)';

  /// Pesan galat untuk pengguna; null bila galat tak dikenal.
  static String? pesanGalat(Object e) {
    if (e is PostgrestException) {
      return switch (e.code) {
        '23505' => tr(
          'Kamu sudah punya pengajuan yang menunggu verifikasi untuk '
              'sanggar ini.',
          'You already have a request awaiting verification for this studio.',
        ),
        'PGRST205' || 'PGRST202' || '42P01' => tr(
          'Fitur pendaftaran akun sanggar belum aktif di server. Hubungi Admin Pusat.',
          'The studio account registration feature is not active on the server yet. Contact the Central Admin.',
        ),
        '42501' =>
          e.message.contains('row-level security')
              ? tr(
                  'Akun ini tidak dapat mengajukan pendaftaran akun sanggar.',
                  'This account cannot submit a studio account registration.',
                )
              : e.message,
        'P0001' || 'P0002' || '22023' => e.message,
        _ => null,
      };
    }
    if (e is StorageException) {
      if (e.statusCode == '413' || e.message.contains('size')) {
        return tr(
          'Ukuran dokumen melebihi 10 MB.',
          'The document size exceeds 10 MB.',
        );
      }
      if (e.message.toLowerCase().contains('bucket not found')) {
        return tr(
          'Fitur pendaftaran akun sanggar belum aktif di server. Hubungi Admin '
              'Pusat.',
          'The studio account registration feature is not active on the server yet. Contact the Central Admin.',
        );
      }
      return tr(
        'Dokumen gagal diunggah: ${e.message}',
        'The document failed to upload: ${e.message}',
      );
    }
    return null;
  }

  // ------------------------------------------------------------
  // Pengaju
  // ------------------------------------------------------------

  /// Semua sanggar di katalog untuk dipilih (nama urut abjad), dengan
  /// kolom foto untuk thumbnail (lihat fotoSanggar).
  static Future<List<Map<String, dynamic>>> daftarSanggar() async {
    final rows = await _db
        .from('sanggar')
        .select(
          'id, nama_sanggar, alamat_sanggar, grade, '
          'foto_url, foto_grup_url, logo_url',
        )
        .order('nama_sanggar');
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Pengajuan milik akun yang login, terbaru dulu.
  static Future<List<Map<String, dynamic>>> milikSaya() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return const [];
    final rows = await _db
        .from('pengajuan_sanggar')
        .select('*, $_kolomSanggar')
        .eq('user_id', uid)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Pengajuan terbaru akun yang login; null bila tidak ada atau fitur
  /// belum aktif di server (untuk pesan di Portal Pengelola).
  static Future<Map<String, dynamic>?> terakhirSaya() async {
    try {
      return (await milikSaya()).firstOrNull;
    } catch (e) {
      debugPrint('[KlaimSanggar] pengajuan terakhir: $e');
      return null;
    }
  }

  /// Unggah [dokumen] lalu simpan pengajuan berstatus pending, beserta
  /// Informasi Pendaftar / PIC. Bila pengajuan gagal disimpan, berkas
  /// yang telanjur diunggah dihapus.
  static Future<void> ajukan({
    required String sanggarId,
    required DokumenTerpilih dokumen,
    required String picNama,
    required String picTelepon,
    String? picJabatan,
    String? catatan,
  }) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw StateError(tr('Belum login.', 'Not signed in.'));

    final tipe = dokumen.tipeKonten;
    if (tipe == null) {
      throw ArgumentError('Format dokumen harus PDF, JPG, atau PNG.');
    }
    if (dokumen.bytes.length > ukuranMaks) {
      throw ArgumentError('Ukuran dokumen melebihi 10 MB.');
    }

    final path =
        '$uid/${DateTime.now().millisecondsSinceEpoch}.${dokumen.ekstensi}';
    final berkas = _db.storage.from(bucket);
    await berkas.uploadBinary(
      path,
      dokumen.bytes,
      fileOptions: FileOptions(contentType: tipe),
    );

    final jabatan = picJabatan?.trim() ?? '';
    final catatanBersih = catatan?.trim() ?? '';
    final dasar = <String, dynamic>{
      'user_id': uid,
      'sanggar_id': sanggarId,
      'dokumen_url': path,
      'nama_dokumen': dokumen.nama,
    };

    try {
      try {
        await _db.from('pengajuan_sanggar').insert({
          ...dasar,
          'pic_nama': picNama.trim(),
          'pic_telepon': picTelepon.trim(),
          if (jabatan.isNotEmpty) 'pic_jabatan': jabatan,
          if (catatanBersih.isNotEmpty) 'catatan': catatanBersih,
        });
      } on PostgrestException catch (e) {
        // Migrasi 20261022000000 (kolom pic_*) belum dijalankan: data
        // PIC tetap sampai ke Admin Pusat lewat catatan.
        if (e.code != 'PGRST204' && e.code != '42703') rethrow;
        debugPrint('[KlaimSanggar] kolom PIC belum ada, pakai catatan: $e');
        await _db.from('pengajuan_sanggar').insert({
          ...dasar,
          'catatan': [
            'PIC: ${picNama.trim()}'
                '${jabatan.isEmpty ? '' : ' ($jabatan)'}'
                ' · ${picTelepon.trim()}',
            if (catatanBersih.isNotEmpty) catatanBersih,
          ].join('\n'),
        });
      }
    } catch (e) {
      try {
        await berkas.remove([path]);
      } catch (hapus) {
        debugPrint('[KlaimSanggar] berkas yatim $path: $hapus');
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
        .from('pengajuan_sanggar')
        .select('*, $_kolomSanggar')
        .eq('status', status.name)
        .order('created_at', ascending: status != StatusPengajuan.pending);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Jumlah pengajuan menunggu; 0 bila fitur belum aktif di server.
  static Future<int> jumlahMenunggu() async {
    try {
      return await _db
          .from('pengajuan_sanggar')
          .count()
          .eq('status', StatusPengajuan.pending.name);
    } catch (e) {
      debugPrint('[KlaimSanggar] jumlah menunggu: $e');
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
          'putuskan_pengajuan_sanggar',
          params: {'p_id': id, 'p_setuju': setuju, 'p_alasan': alasan},
        )
        .timeout(const Duration(seconds: 20));
  }
}
