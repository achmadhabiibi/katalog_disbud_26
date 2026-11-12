import '../l10n/localized_text.dart';

// ============================================================
// STATUS & MODEL PENGAJUAN MITRA (SANGGAR & PEMUSIK)
// ============================================================

enum PartnerType {
  sanggar,
  pemusik;

  String get labelUppercase => switch (this) {
        PartnerType.sanggar => tr(
            'PENGAJUAN PENGELOLA SANGGAR',
            'STUDIO MANAGER APPLICATION',
          ),
        PartnerType.pemusik => tr(
            'PENGAJUAN AKUN PEMUSIK',
            'MUSICIAN ACCOUNT APPLICATION',
          ),
      };

  String get labelSingkat => switch (this) {
        PartnerType.sanggar => tr('Pengelola Sanggar', 'Studio Manager'),
        PartnerType.pemusik => tr('Akun Pemusik', 'Musician Account'),
      };
}

enum PartnerStatus {
  none,
  pending,
  rejected,
  approved;

  String get labelPill => switch (this) {
        PartnerStatus.none => '',
        PartnerStatus.pending => tr('Menunggu Verifikasi', 'Pending Verification'),
        PartnerStatus.approved => tr('Terverifikasi', 'Verified'),
        PartnerStatus.rejected => tr('Perlu Perbaikan', 'Needs Revision'),
      };
}

class PartnerApplication {
  final String? id;
  final PartnerType tipe;
  final PartnerStatus status;
  final String entityName;
  final DateTime? createdAt;
  final String? rejectionReason;
  final String? sanggarId;
  final String? pemusikId;
  final String? picNama;
  final String? picTelepon;
  final String? picJabatan;
  final String? dokumenUrl;
  final String? namaDokumen;
  final String? catatan;
  final Map<String, dynamic> rawData;

  const PartnerApplication({
    this.id,
    required this.tipe,
    required this.status,
    required this.entityName,
    this.createdAt,
    this.rejectionReason,
    this.sanggarId,
    this.pemusikId,
    this.picNama,
    this.picTelepon,
    this.picJabatan,
    this.dokumenUrl,
    this.namaDokumen,
    this.catatan,
    this.rawData = const {},
  });

  static const none = PartnerApplication(
    tipe: PartnerType.sanggar,
    status: PartnerStatus.none,
    entityName: '',
  );

  bool get isNone => status == PartnerStatus.none;
  bool get isPending => status == PartnerStatus.pending;
  bool get isRejected => status == PartnerStatus.rejected;
  bool get isApproved => status == PartnerStatus.approved;

  factory PartnerApplication.fromSanggar(Map<String, dynamic> row) {
    final statusStr = row['status']?.toString().toLowerCase().trim();
    final status = switch (statusStr) {
      'approved' => PartnerStatus.approved,
      'rejected' => PartnerStatus.rejected,
      'pending' => PartnerStatus.pending,
      _ => PartnerStatus.none,
    };

    final sanggarData = row['sanggar'];
    String namaSanggar = '';
    if (sanggarData is Map) {
      namaSanggar = sanggarData['nama_sanggar']?.toString().trim() ?? '';
    }
    if (namaSanggar.isEmpty) {
      namaSanggar = row['nama_sanggar']?.toString().trim() ??
          tr('Sanggar Tari', 'Dance Studio');
    }

    final reason = row['alasan_penolakan']?.toString().trim() ??
        row['catatan_admin']?.toString().trim() ??
        row['rejection_reason']?.toString().trim();

    return PartnerApplication(
      id: row['id']?.toString(),
      tipe: PartnerType.sanggar,
      status: status,
      entityName: namaSanggar,
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? ''),
      rejectionReason: (reason != null && reason.isNotEmpty) ? reason : null,
      sanggarId: row['sanggar_id']?.toString(),
      picNama: row['pic_nama']?.toString(),
      picTelepon: row['pic_telepon']?.toString(),
      picJabatan: row['pic_jabatan']?.toString(),
      dokumenUrl: row['dokumen_url']?.toString(),
      namaDokumen: row['nama_dokumen']?.toString(),
      catatan: row['catatan']?.toString(),
      rawData: row,
    );
  }

  factory PartnerApplication.fromPemusik(Map<String, dynamic> row) {
    final statusStr = row['status']?.toString().toLowerCase().trim();
    final status = switch (statusStr) {
      'approved' => PartnerStatus.approved,
      'rejected' => PartnerStatus.rejected,
      'pending' => PartnerStatus.pending,
      _ => PartnerStatus.none,
    };

    final namaMusisi = row['nama_musisi']?.toString().trim() ??
        row['nama_panggung']?.toString().trim() ??
        tr('Pemusik', 'Musician');

    final reason = row['alasan_penolakan']?.toString().trim() ??
        row['catatan_admin']?.toString().trim() ??
        row['rejection_reason']?.toString().trim();

    return PartnerApplication(
      id: row['id']?.toString(),
      tipe: PartnerType.pemusik,
      status: status,
      entityName: namaMusisi,
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? ''),
      rejectionReason: (reason != null && reason.isNotEmpty) ? reason : null,
      pemusikId: row['pemusik_id']?.toString(),
      picNama: row['pic_nama']?.toString(),
      picTelepon: row['pic_telepon']?.toString(),
      picJabatan: row['pic_jabatan']?.toString(),
      dokumenUrl: row['dokumen_url']?.toString(),
      namaDokumen: row['nama_dokumen']?.toString(),
      catatan: row['catatan']?.toString(),
      rawData: row,
    );
  }
}
