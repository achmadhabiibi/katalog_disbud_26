import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/localized_text.dart';
import '../models/status_partner.dart';

// ============================================================
// KARTU RUANG TUNGGU VERIFIKASI MITRA (EXECUTIVE WAITING ROOM)
// ============================================================
//
// Menampilkan status verifikasi pengajuan akun Pengelola Sanggar
// atau Pemusik secara bersih, tenang, dan eksekutif.
//
// Desain:
// - Tanpa icon box pastel, floating decorative badges, atau ilustrasi generic.
// - Menggunakan tipografi tegas, whitespace proporsional, hairline 1px
//   (Colors.grey.shade200), dan aksen terakota hangat (#D9531E).
// ============================================================

class KartuVerifikasiPartner extends StatelessWidget {
  final PartnerApplication application;
  final VoidCallback? onLihatDetail;
  final VoidCallback? onHubungiAdmin;
  final VoidCallback? onPerbaiki;
  final VoidCallback? onMasukDashboard;

  const KartuVerifikasiPartner({
    super.key,
    required this.application,
    this.onLihatDetail,
    this.onHubungiAdmin,
    this.onPerbaiki,
    this.onMasukDashboard,
  });

  static const Color terracotta = Color(0xFFD9531E);
  static const Color inkDark = Color(0xFF1B1A17);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200, width: 1),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeaderRow(),
          const SizedBox(height: 20),
          Divider(color: Colors.grey.shade200, height: 1, thickness: 1),
          const SizedBox(height: 20),
          _buildProgressTracker(),
          const SizedBox(height: 20),
          Divider(color: Colors.grey.shade200, height: 1, thickness: 1),
          const SizedBox(height: 20),
          _buildFooterAndActions(context),
        ],
      ),
    );
  }

  // ============================================================
  // HEADER ROW
  // ============================================================

  Widget _buildHeaderRow() {
    final dibuat = application.createdAt?.toLocal();
    String waktuTeks = '';
    if (dibuat != null) {
      String tglFormat;
      try {
        tglFormat =
            DateFormat('d MMM yyyy, HH:mm', lokalTanggal).format(dibuat);
      } catch (_) {
        tglFormat = DateFormat('d MMM yyyy, HH:mm').format(dibuat);
      }
      waktuTeks = tr('Diajukan $tglFormat WIB', 'Submitted $tglFormat WIB');
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                application.tipe.labelUppercase,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                application.entityName,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: inkDark,
                  letterSpacing: -0.3,
                  height: 1.25,
                ),
              ),
              if (waktuTeks.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  waktuTeks,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        _buildStatusPill(application.status),
      ],
    );
  }

  /// Minimal text status pill (no flashy icons)
  Widget _buildStatusPill(PartnerStatus status) {
    final (textColor, bgColor, borderColor) = switch (status) {
      PartnerStatus.pending => (
          const Color(0xFFB45309), // Warm amber
          const Color(0xFFFFFBEB), // Subtle cream tint
          const Color(0xFFFDE68A),
        ),
      PartnerStatus.approved => (
          const Color(0xFF15803D), // Deep forest green
          const Color(0xFFF0FDF4), // Subtle tint
          const Color(0xFFBBF7D0),
        ),
      PartnerStatus.rejected => (
          const Color(0xFFB91C1C), // Muted crimson
          const Color(0xFFFEF2F2), // Subtle tint
          const Color(0xFFFECACA),
        ),
      PartnerStatus.none => (
          Colors.grey.shade700,
          Colors.grey.shade100,
          Colors.grey.shade300,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Text(
        status.labelPill,
        style: TextStyle(
          color: textColor,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  // ============================================================
  // PROGRESS TRACKER (MINIMAL 3-STEP)
  // ============================================================

  Widget _buildProgressTracker() {
    final isApproved = application.isApproved;
    final isPending = application.isPending;
    final isRejected = application.isRejected;

    // Step 1: Pengajuan Terkirim (Selalu Completed)
    // Step 2: Pemeriksaan Dokumen oleh Admin Pusat (Active when pending)
    // Step 3: Aktivasi Dashboard Pengelola (Completed when approved)

    final step2Status = isApproved
        ? _StepStatus.completed
        : isRejected
            ? _StepStatus.rejected
            : isPending
                ? _StepStatus.active
                : _StepStatus.inactive;

    final step3Status = isApproved ? _StepStatus.completed : _StepStatus.inactive;

    return Column(
      children: [
        _buildTrackerStep(
          status: _StepStatus.completed,
          stepNumber: 1,
          title: tr('Pengajuan Terkirim', 'Application Submitted'),
          subtitle: tr(
            'Berkas profil dan formulir telah diterima sistem',
            'Profile documents and form received by system',
          ),
          isLast: false,
        ),
        _buildTrackerStep(
          status: step2Status,
          stepNumber: 2,
          title: tr(
            'Pemeriksaan Dokumen oleh Admin Pusat',
            'Document Verification by Central Admin',
          ),
          subtitle: switch (step2Status) {
            _StepStatus.active => tr(
                'Sedang dalam proses review oleh Tim Admin',
                'Under review by the Admin Team',
              ),
            _StepStatus.rejected => tr(
                'Pemeriksaan selesai, diperlukan revisi berkas',
                'Review completed, revision required',
              ),
            _StepStatus.completed => tr(
                'Dokumen telah terverifikasi dan memenuhi syarat',
                'Documents verified and approved',
              ),
            _StepStatus.inactive => tr(
                'Menunggu antrean verifikasi berkas',
                'Awaiting verification queue',
              ),
          },
          isLast: false,
        ),
        _buildTrackerStep(
          status: step3Status,
          stepNumber: 3,
          title: tr('Aktivasi Dashboard Pengelola', 'Manager Dashboard Activation'),
          subtitle: isApproved
              ? tr(
                  'Hak akses pengelolaan aktif penuh',
                  'Management access is fully active',
                )
              : tr(
                  'Akses portal terbuka setelah pengajuan disetujui',
                  'Portal access opens once application is approved',
                ),
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildTrackerStep({
    required _StepStatus status,
    required int stepNumber,
    required String title,
    required String subtitle,
    required bool isLast,
  }) {
    final dotColor = switch (status) {
      _StepStatus.completed => const Color(0xFF15803D),
      _StepStatus.active => terracotta,
      _StepStatus.rejected => const Color(0xFFB91C1C),
      _StepStatus.inactive => Colors.grey.shade300,
    };

    final lineColor = (status == _StepStatus.completed || status == _StepStatus.active)
        ? dotColor
        : Colors.grey.shade200;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Kolom Dot & Garis Penghubung
        SizedBox(
          width: 24,
          child: Column(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: status == _StepStatus.active ? Colors.white : dotColor,
                  border: Border.all(
                    color: dotColor,
                    width: status == _StepStatus.active ? 2.5 : 1.5,
                  ),
                ),
                child: status == _StepStatus.active
                    ? Center(
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: terracotta,
                          ),
                        ),
                      )
                    : null,
              ),
              if (!isLast)
                Container(
                  width: 1.5,
                  height: 38,
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  color: lineColor,
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        // Keterangan Step
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: status == _StepStatus.inactive
                        ? FontWeight.w500
                        : FontWeight.w700,
                    color: status == _StepStatus.inactive
                        ? Colors.grey.shade500
                        : inkDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.grey.shade600,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // FOOTER & ACTIONS
  // ============================================================

  Widget _buildFooterAndActions(BuildContext context) {
    if (application.isPending) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFBF9F5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Text(
              tr(
                'Tim Admin Dinas Kebudayaan sedang meninjau dokumen profil Anda. '
                    'Proses verifikasi maksimal 1x24 jam hari kerja.',
                'The Department of Culture Admin Team is reviewing your profile documents. '
                    'Verification takes at most 1 business day.',
              ),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: Colors.grey.shade700,
              ),
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: onLihatDetail,
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: terracotta, width: 1.2),
              foregroundColor: terracotta,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              tr(
                'Lihat Detail & Dokumen Pengajuan',
                'View Application Details & Documents',
              ),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: onHubungiAdmin,
            style: TextButton.styleFrom(
              foregroundColor: Colors.grey.shade700,
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
            child: Text(
              tr('Hubungi Admin Pusat', 'Contact Central Admin'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
            ),
          ),
        ],
      );
    }

    if (application.isRejected) {
      final reason = application.rejectionReason ??
          tr(
            'Dokumen tidak memenuhi persyaratan. Silakan periksa kembali dan ajukan ulang.',
            'Documents do not meet the requirements. Please review and resubmit.',
          );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFECACA), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Catatan dari Admin Pusat:', 'Central Admin Note:'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB91C1C),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  reason,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: Color(0xFF7F1D1D),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: onPerbaiki,
            style: ElevatedButton.styleFrom(
              backgroundColor: terracotta,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              tr('Perbaiki & Ajukan Ulang', 'Revise & Resubmit'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ),
        ],
      );
    }

    if (application.isApproved) {
      final dashboardLabel = application.tipe == PartnerType.sanggar
          ? tr('Masuk ke Dashboard Sanggar', 'Enter Studio Dashboard')
          : tr('Masuk ke Dashboard Pemusik', 'Enter Musician Dashboard');

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Text(
              tr(
                'Selamat! Pendaftaran kemitraan Anda telah diverifikasi dan disetujui oleh Dinas Kebudayaan.',
                'Congratulations! Your partner registration has been verified and approved by the Department of Culture.',
              ),
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: Color(0xFF14532D),
              ),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: onMasukDashboard,
            style: ElevatedButton.styleFrom(
              backgroundColor: terracotta,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              dashboardLabel,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }
}

enum _StepStatus {
  completed,
  active,
  inactive,
  rejected,
}
