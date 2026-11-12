import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/status_partner.dart';
import 'kontak_profil.dart';

// ============================================================
// SERVICE VERIFIKASI MITRA (SANGGAR & PEMUSIK)
// ============================================================
//
// Mendeteksi status pengajuan akun pengelola sanggar atau pemusik
// secara dinamis dari tabel:
//   - public.pengajuan_sanggar
//   - public.pengajuan_pemusik
//   - public.user_roles (peran aktif)
//
// Menentukan apakah akun berstatus:
//   - none: Pelanggan biasa (belum pernah mengajukan)
//   - pending: Menunggu verifikasi Admin Pusat
//   - rejected: Perlu perbaikan (ditolak dengan catatan admin)
//   - approved: Terverifikasi dan disetujui
// ============================================================

class VerifikasiPartnerService {
  VerifikasiPartnerService._();

  static SupabaseClient get _db => Supabase.instance.client;

  /// Mengambil status pengajuan pendaftaran partner paling mutakhir milik pengguna.
  static Future<PartnerApplication> getLatestPartnerApplication({
    String? targetUserId,
  }) async {
    final user = _db.auth.currentUser;
    final uid = targetUserId ?? user?.id;

    if (uid == null) {
      return PartnerApplication.none;
    }

    final email = user?.email?.trim().toLowerCase();
    final phone = KontakProfil.nomor?.trim();
    final cleanPhone = phone?.replaceAll(RegExp(r'[^0-9]'), '');

    PartnerApplication? pengajuanSanggar;
    PartnerApplication? pengajuanPemusik;

    // 1. Query pengajuan sanggar terbaru
    try {
      final rows = await _db
          .from('pengajuan_sanggar')
          .select('*, sanggar:sanggar(id, nama_sanggar, alamat_sanggar, foto_url)')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(1);

      if (rows.isNotEmpty) {
        pengajuanSanggar = PartnerApplication.fromSanggar(rows.first);
      } else if (email != null && email.isNotEmpty) {
        // Fallback query via pemohon_email jika user_id belum terikat
        final emailRows = await _db
            .from('pengajuan_sanggar')
            .select('*, sanggar:sanggar(id, nama_sanggar, alamat_sanggar, foto_url)')
            .eq('pemohon_email', email)
            .order('created_at', ascending: false)
            .limit(1);
        if (emailRows.isNotEmpty) {
          pengajuanSanggar = PartnerApplication.fromSanggar(emailRows.first);
        }
      } else if (cleanPhone != null && cleanPhone.length >= 8) {
        // Fallback query via PIC telepon
        final phoneRows = await _db
            .from('pengajuan_sanggar')
            .select('*, sanggar:sanggar(id, nama_sanggar, alamat_sanggar, foto_url)')
            .ilike('pic_telepon', '%$cleanPhone%')
            .order('created_at', ascending: false)
            .limit(1);
        if (phoneRows.isNotEmpty) {
          pengajuanSanggar = PartnerApplication.fromSanggar(phoneRows.first);
        }
      }
    } catch (e) {
      debugPrint('[VerifikasiPartnerService] Gagal memuat pengajuan sanggar: $e');
    }

    // 2. Query pengajuan pemusik terbaru
    try {
      final rows = await _db
          .from('pengajuan_pemusik')
          .select('*')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(1);

      if (rows.isNotEmpty) {
        pengajuanPemusik = PartnerApplication.fromPemusik(rows.first);
      } else if (email != null && email.isNotEmpty) {
        // Fallback query via pemohon_email jika user_id belum terikat
        final emailRows = await _db
            .from('pengajuan_pemusik')
            .select('*')
            .eq('pemohon_email', email)
            .order('created_at', ascending: false)
            .limit(1);
        if (emailRows.isNotEmpty) {
          pengajuanPemusik = PartnerApplication.fromPemusik(emailRows.first);
        }
      } else if (cleanPhone != null && cleanPhone.length >= 8) {
        // Fallback query via PIC telepon
        final phoneRows = await _db
            .from('pengajuan_pemusik')
            .select('*')
            .ilike('pic_telepon', '%$cleanPhone%')
            .order('created_at', ascending: false)
            .limit(1);
        if (phoneRows.isNotEmpty) {
          pengajuanPemusik = PartnerApplication.fromPemusik(phoneRows.first);
        }
      }
    } catch (e) {
      debugPrint('[VerifikasiPartnerService] Gagal memuat pengajuan pemusik: $e');
    }

    // 3. Periksa user_roles bila akun sudah aktif menjadi pengelola
    // namun baris pengajuan belum diperbarui / dihapus
    try {
      final roles = await _db
          .from('user_roles')
          .select('role, sanggar_id, pemusik_id')
          .eq('user_id', uid);

      for (final r in roles) {
        final role = r['role']?.toString().toLowerCase();
        final sId = r['sanggar_id']?.toString();
        final pId = r['pemusik_id']?.toString();

        if (role == 'sanggar' && sId != null && sId.isNotEmpty) {
          // Ambil nama sanggar jika pengajuanSanggar belum ada atau statusnya belum approved
          String nama = pengajuanSanggar?.entityName ?? '';
          if (nama.isEmpty || pengajuanSanggar?.isApproved != true) {
            try {
              final sRow = await _db
                  .from('sanggar')
                  .select('nama_sanggar')
                  .eq('id', sId)
                  .maybeSingle();
              if (sRow != null) {
                nama = sRow['nama_sanggar']?.toString() ?? '';
              }
            } catch (_) {}
          }
          return PartnerApplication(
            id: pengajuanSanggar?.id,
            tipe: PartnerType.sanggar,
            status: PartnerStatus.approved,
            entityName: nama.isNotEmpty ? nama : 'Sanggar Seni',
            createdAt: pengajuanSanggar?.createdAt,
            sanggarId: sId,
            dokumenUrl: pengajuanSanggar?.dokumenUrl,
            namaDokumen: pengajuanSanggar?.namaDokumen,
          );
        } else if (role == 'pemusik' && pId != null && pId.isNotEmpty) {
          String nama = pengajuanPemusik?.entityName ?? '';
          if (nama.isEmpty || pengajuanPemusik?.isApproved != true) {
            try {
              final pRow = await _db
                  .from('pemusik')
                  .select('nama_musisi')
                  .eq('id', pId)
                  .maybeSingle();
              if (pRow != null) {
                nama = pRow['nama_musisi']?.toString() ?? '';
              }
            } catch (_) {}
          }
          return PartnerApplication(
            id: pengajuanPemusik?.id,
            tipe: PartnerType.pemusik,
            status: PartnerStatus.approved,
            entityName: nama.isNotEmpty ? nama : 'Pemusik / Musisi',
            createdAt: pengajuanPemusik?.createdAt,
            pemusikId: pId,
            dokumenUrl: pengajuanPemusik?.dokumenUrl,
            namaDokumen: pengajuanPemusik?.namaDokumen,
          );
        }
      }
    } catch (e) {
      debugPrint('[VerifikasiPartnerService] Gagal memeriksa user_roles: $e');
    }

    // 4. Resolusi pengajuan aktif
    final sanggar = pengajuanSanggar;
    final pemusik = pengajuanPemusik;

    if (sanggar == null && pemusik == null) {
      return PartnerApplication.none;
    }

    if (sanggar != null && pemusik == null) {
      return sanggar;
    }

    if (sanggar == null && pemusik != null) {
      return pemusik;
    }

    // Keduanya ada: prioritaskan yang sedang 'pending'
    if (sanggar != null && pemusik != null) {
      if (sanggar.isPending && !pemusik.isPending) {
        return sanggar;
      }
      if (pemusik.isPending && !sanggar.isPending) {
        return pemusik;
      }

      // Jika statusnya selevel (sama-sama pending, approved, atau rejected),
      // pilih yang paling baru dibuat
      final dtSanggar =
          sanggar.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final dtPemusik =
          pemusik.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

      return dtSanggar.isAfter(dtPemusik) ? sanggar : pemusik;
    }

    return PartnerApplication.none;
  }
}
