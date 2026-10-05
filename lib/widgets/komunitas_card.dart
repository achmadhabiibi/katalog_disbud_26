import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../utils/localized_data.dart';

class KomunitasCard extends StatelessWidget {
  final Map<String, dynamic> komunitas;
  final VoidCallback? onTap;

  const KomunitasCard({super.key, required this.komunitas, this.onTap});

  // tahun_berdiri / jumlah_anggota bisa datang sebagai int, num, atau String
  // tergantung driver, jadi kita parse dengan aman daripada langsung
  // diasumsikan int.
  String? _asDisplayNumber(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt().toString();
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final nama = localizedDataValue(
      context,
      komunitas,
      idKeys: const ['nama_komunitas'],
      enKeys: const ['nama_komunitas_en', 'english_name'],
      fallback: l10n.translate('defaultCommunityName'),
    );
    final tahunBerdiri = _asDisplayNumber(komunitas['tahun_berdiri']);
    final jumlahAnggota = _asDisplayNumber(komunitas['jumlah_anggota']);
    final jenisMusik = localizedDataList(
      context,
      komunitas,
      idKeys: const ['jenis_musik'],
      enKeys: const ['jenis_musik_en'],
    );
    final isUnggulan = komunitas['is_unggulan'] == true;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 132),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          // mainAxisSize.min + Column biasa (bukan Expanded) supaya
          // tinggi card menyesuaikan konten, bukan dipaksa mengisi
          // parent -> mencegah "BOTTOM OVERFLOWED" saat teks panjang.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isUnggulan)
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      l10n.translate('featured'),
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Colors.orange,
                      ),
                    ),
                  ),
                ),

              if (isUnggulan) const SizedBox(height: 9),

              Text(
                nama,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),

              if (jenisMusik.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  jenisMusik.take(2).join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
                ),
              ],

              if (tahunBerdiri != null || jumlahAnggota != null) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    if (tahunBerdiri != null) ...[
                      Text(
                        tahunBerdiri,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      if (jumlahAnggota != null) const SizedBox(width: 10),
                    ],
                    if (jumlahAnggota != null) ...[
                      Flexible(
                        child: Text(
                          '$jumlahAnggota ${l10n.translate('members')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
