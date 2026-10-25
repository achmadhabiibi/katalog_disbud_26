import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../services/pengajuan_sanggar_service.dart';
import '../theme/app_theme.dart';

// ============================================================
// UNGGAH DOKUMEN PENGAJUAN
// ============================================================
//
// Dipakai bersama oleh Daftar Akun Sanggar (Dokumen Profil Sanggar)
// dan Daftar Akun Pemusik (Dokumen Profil / Portofolio Pemusik):
// PDF, JPG, atau PNG, maksimal 10 MB (batas bucket di server sama).
// ============================================================

/// Pilih satu dokumen dan periksa format & ukurannya. null bila batal
/// atau tidak valid (alasannya ditampilkan lewat SnackBar).
Future<DokumenTerpilih?> pilihDokumenPengajuan(
  BuildContext context, {
  required String judul,
}) async {
  final berkas = await FilePicker.pickFile(
    dialogTitle: judul,
    type: FileType.custom,
    allowedExtensions: PengajuanSanggarService.ekstensiDiizinkan,
  );
  if (berkas == null || !context.mounted) return null;

  final dokumen = DokumenTerpilih(
    nama: berkas.name,
    bytes: await berkas.readAsBytes(),
  );
  if (!context.mounted) return null;

  final galat = dokumen.tipeKonten == null
      ? tr(
          'Format dokumen harus PDF, JPG, atau PNG (berkas asli, bukan '
              'sekadar diganti namanya).',
          'The document must be a genuine PDF, JPG or PNG file.',
        )
      : dokumen.bytes.length > PengajuanSanggarService.ukuranMaks
      ? tr('Ukuran dokumen melebihi 10 MB.', 'The document size exceeds 10 MB.')
      : null;
  if (galat != null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(galat)));
    return null;
  }
  return dokumen;
}

/// Kotak unggah: ajakan memilih berkas, atau berkas terpilih beserta
/// ukurannya dengan tombol Ganti & Hapus.
class KotakUnggahDokumen extends StatelessWidget {
  const KotakUnggahDokumen({
    super.key,
    required this.dokumen,
    required this.onPilih,
    required this.onHapus,
  });

  final DokumenTerpilih? dokumen;
  final VoidCallback? onPilih;
  final VoidCallback? onHapus;

  static String _ukuran(int byte) => byte >= 1024 * 1024
      ? '${(byte / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(byte / 1024).ceil()} KB';

  @override
  Widget build(BuildContext context) {
    final d = dokumen;
    final radius = BorderRadius.circular(12);

    if (d == null) {
      return Material(
        color: AppColors.orangeTint.withValues(alpha: 0.5),
        borderRadius: radius,
        child: InkWell(
          onTap: onPilih,
          borderRadius: radius,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: AppColors.orange.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.upload_file_rounded,
                  color: AppColors.orangeDeep,
                  size: 30,
                ),
                const SizedBox(height: 8),
                Text(
                  tr('Pilih dokumen', 'Select document'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.orangeDeep,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tr(
                    'PDF, JPG, atau PNG · maks. 10 MB',
                    'PDF, JPG or PNG · max. 10 MB',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.field,
        borderRadius: radius,
        border: Border.all(color: AppColors.greyLight),
      ),
      child: Row(
        children: [
          Icon(
            d.pdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
            color: d.pdf ? AppColors.danger : AppColors.blue,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  _ukuran(d.bytes.length),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onPilih, child: Text(tr('Ganti', 'Change'))),
          IconButton(
            tooltip: tr('Hapus dokumen', 'Remove document'),
            onPressed: onHapus,
            icon: const Icon(Icons.close_rounded, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
