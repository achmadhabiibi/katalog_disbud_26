import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

// ============================================================
// INPUT DAFTAR (chip / baris) untuk kolom array
// ============================================================
//
// Untuk kolom text[] / jsonb berisi daftar teks (genre_musik,
// alat_musik, layanan, pengalaman_berkesenian, ...). Ketik lalu tekan
// Enter atau tombol + untuk menambah; ketuk item untuk mengubahnya
// (item kembali ke kolom ketik), tombol x untuk menghapus.
//
// Teks yang masih di kolom ketik ikut tersimpan lewat
// [DaftarChipController.ambil], jadi isian tidak hilang bila admin
// langsung menekan Simpan.
// ============================================================

class DaftarChipController extends ValueNotifier<List<String>> {
  DaftarChipController(dynamic awal, {this.pisahKoma = true})
    : super(keDaftar(awal));

  /// true: "a, b" ditambahkan sebagai dua item (genre, alat musik).
  /// false: satu baris = satu item (pengalaman yang memuat koma).
  final bool pisahKoma;

  final input = TextEditingController();

  /// Nilai kolom (List / teks dipisah koma / null) -> daftar teks.
  static List<String> keDaftar(dynamic nilai) {
    if (nilai == null) return [];
    final mentah = nilai is List ? nilai : nilai.toString().split(',');
    return mentah
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  void tambahDariInput() {
    final teks = input.text;
    final bagian = (pisahKoma ? teks.split(',') : [teks])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    final hasil = [...value];
    for (final item in bagian) {
      if (!hasil.any((e) => e.toLowerCase() == item.toLowerCase())) {
        hasil.add(item);
      }
    }
    input.clear();
    if (hasil.length != value.length) value = hasil;
  }

  void hapus(int index) => value = [...value]..removeAt(index);

  void ubah(int index) {
    input.text = value[index];
    hapus(index);
  }

  /// Isi akhir, termasuk teks yang belum ditambahkan dari kolom ketik.
  List<String> ambil() {
    tambahDariInput();
    return value;
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }
}

class InputDaftarChip extends StatelessWidget {
  const InputDaftarChip({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.hint,
    this.modeBaris = false,
    this.warna = const Color(0xFFFF7A00),
  });

  final DaftarChipController controller;
  final String label;
  final IconData icon;
  final String? hint;

  /// true: item tampil sebagai baris berpoin (untuk teks panjang).
  final bool modeBaris;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: controller,
      builder: (context, items, _) {
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: warna, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: Colors.grey.shade800,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (items.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        '${items.length}',
                        style: TextStyle(
                          color: warna,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 10),
                if (modeBaris)
                  for (var i = 0; i < items.length; i++) _baris(items[i], i)
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          InputChip(
                            label: Text(
                              items[i],
                              overflow: TextOverflow.ellipsis,
                            ),
                            labelStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            backgroundColor: warna.withValues(alpha: 0.08),
                            side: BorderSide(
                              color: warna.withValues(alpha: 0.25),
                            ),
                            shape: const StadiumBorder(),
                            visualDensity: VisualDensity.compact,
                            tooltip: tr('Ketuk untuk mengubah', 'Tap to edit'),
                            onPressed: () => controller.ubah(i),
                            deleteIcon: const Icon(Icons.close, size: 16),
                            onDeleted: () => controller.hapus(i),
                          ),
                      ],
                    ),
                  ),
              ],
              TextField(
                controller: controller.input,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => controller.tambahDariInput(),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText:
                      hint ??
                      (controller.pisahKoma
                          ? tr(
                              'Ketik lalu Enter (pisahkan dengan koma)',
                              'Type then Enter (separate with commas)',
                            )
                          : tr('Ketik lalu Enter', 'Type then Enter')),
                  hintStyle: TextStyle(
                    color: Colors.grey.shade500,
                    fontSize: 13,
                  ),
                  suffixIcon: IconButton(
                    tooltip: tr('Tambah', 'Add'),
                    onPressed: controller.tambahDariInput,
                    icon: Icon(Icons.add_circle_rounded, color: warna),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _baris(String item, int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Icon(Icons.circle, size: 6, color: warna),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                item,
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
            ),
          ),
          IconButton(
            tooltip: tr('Ubah', 'Edit'),
            visualDensity: VisualDensity.compact,
            onPressed: () => controller.ubah(index),
            icon: Icon(Icons.edit_outlined, size: 18, color: warna),
          ),
          IconButton(
            tooltip: tr('Hapus', 'Delete'),
            visualDensity: VisualDensity.compact,
            onPressed: () => controller.hapus(index),
            icon: Icon(Icons.close, size: 18, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}
