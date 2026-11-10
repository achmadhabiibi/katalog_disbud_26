import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/pilih_jam_dialog.dart';
import '../widgets/tombol_gradien.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminJadwalScreen extends StatefulWidget {
  final String? initialSanggarId;

  const AdminJadwalScreen({
    super.key,
    this.initialSanggarId,
  });

  @override
  State<AdminJadwalScreen> createState() => _AdminJadwalScreenState();
}

class _AdminJadwalScreenState extends State<AdminJadwalScreen> {
  static const Color orange = Color(0xFFF27A00);
  static const Color background = Color(0xFFFFFAF4);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  final SupabaseClient supabase = Supabase.instance.client;

  bool isLoading = true;
  bool isSaving = false;

  List<Map<String, dynamic>> jadwalList = [];
  List<Map<String, dynamic>> sanggarList = [];

  String? selectedSanggarFilter;
  String searchQuery = '';
  String selectedStatus = 'all';
  DateTime? selectedDate;

  @override
  void initState() {
    super.initState();
    selectedSanggarFilter = widget.initialSanggarId;
    loadAll();
  }

  // ============================================================
  // LOAD DATA
  // ============================================================

  Future<void> loadAll() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      await loadSanggar();
      await loadJadwal();
    } catch (e) {
      debugPrint('ADMIN JADWAL LOAD ERROR: $e');

      if (mounted) {
        _showSnackBar(
          tr(
            'Gagal memuat data jadwal: ${pesanGalatUmum(e)}',
            'Failed to load schedule data: ${pesanGalatUmum(e)}',
          ),
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> loadSanggar() async {
    final data = await supabase
        .from('sanggar')
        .select('id, nama_sanggar')
        .order('nama_sanggar');

    sanggarList = List<Map<String, dynamic>>.from(data);
  }

  Future<void> loadJadwal() async {
    var query = supabase.from('jadwal_sanggar').select('*');

    if (selectedSanggarFilter != null && selectedSanggarFilter!.isNotEmpty) {
      query = query.eq('sanggar_id', selectedSanggarFilter!);
    }

    final data = await query
        .order('tanggal', ascending: true)
        .order('jam_mulai', ascending: true);

    final list = List<Map<String, dynamic>>.from(data);

    // Cocokkan data sanggar secara manual berdasarkan sanggar_id
    for (final item in list) {
      final matchId = item['sanggar_id']?.toString();
      final match = sanggarList.firstWhere(
        (s) => s['id']?.toString() == matchId,
        orElse: () => <String, dynamic>{},
      );
      item['sanggar'] = match;
    }

    jadwalList = list;
  }

  // ============================================================
  // FILTER
  // ============================================================

  List<Map<String, dynamic>> get filteredJadwal {
    return jadwalList.where((item) {
      final sanggar = _mapValue(item['sanggar']);
      final namaSanggar =
          sanggar['nama_sanggar']?.toString().toLowerCase() ?? '';

      final paket = item['nama_paket']?.toString().toLowerCase() ?? '';
      final kategori = item['kategori_paket']?.toString().toLowerCase() ?? '';
      final rawStatus = (item['status']?.toString() ?? '').toLowerCase();

      final isBooked = rawStatus == 'booked' || item['is_booked'] == true;
      final isAvailable = (rawStatus == 'available' ||
              rawStatus == 'active' ||
              item['is_available'] == true) &&
          !isBooked;
      final isInactive = rawStatus == 'inactive' ||
          rawStatus == 'unavailable' ||
          (!isBooked && !isAvailable);

      final keyword = searchQuery.trim().toLowerCase();

      final matchesSearch = keyword.isEmpty ||
          namaSanggar.contains(keyword) ||
          paket.contains(keyword) ||
          kategori.contains(keyword);

      final matchesSanggar = selectedSanggarFilter == null ||
          selectedSanggarFilter!.isEmpty ||
          item['sanggar_id']?.toString() == selectedSanggarFilter.toString();

      final matchesStatus = selectedStatus == 'all' ||
          (selectedStatus == 'available' && isAvailable) ||
          (selectedStatus == 'booked' && isBooked) ||
          (selectedStatus == 'unavailable' && isInactive);

      final matchesDate = selectedDate == null ||
          _sameDate(_parseDate(item['tanggal']), selectedDate!);

      return matchesSearch && matchesSanggar && matchesStatus && matchesDate;
    }).toList();
  }

  Future<void> _pickFilterDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('id', 'ID'),
    );

    if (picked != null && mounted) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  // ============================================================
  // TAMBAH / EDIT
  // ============================================================

  Future<void> _showJadwalForm({Map<String, dynamic>? existing}) async {
    if (sanggarList.isEmpty) {
      _showSnackBar(
        tr(
          'Data sanggar belum tersedia. Tambahkan sanggar terlebih dahulu.',
          'Studio data is not available yet. Add a studio first.',
        ),
        error: true,
      );
      return;
    }

    final isEdit = existing != null;

    dynamic selectedSanggarId =
        existing?['sanggar_id'] ?? selectedSanggarFilter;

    DateTime selectedTanggal =
        _parseDate(existing?['tanggal']) ?? DateTime.now();

    TimeOfDay selectedJamMulai =
        _parseTime(existing?['jam_mulai']) ??
        const TimeOfDay(hour: 9, minute: 0);

    TimeOfDay selectedJamSelesai =
        _parseTime(existing?['jam_selesai']) ??
        const TimeOfDay(hour: 12, minute: 0);

    final paketController = TextEditingController(
      text: existing?['nama_paket']?.toString() ?? '',
    );

    final deskripsiController = TextEditingController(
      text: existing?['deskripsi']?.toString() ?? '',
    );

    bool negotiable = existing?['negotiable'] == true;

    final hargaController = TextEditingController(
      text: _numberText(existing?['harga']),
    );

    final hargaPerMenitController = TextEditingController(
      text: _numberText(existing?['harga_per_menit']),
    );

    String formStatus = existing?['status']?.toString() ?? 'available';

    try {
      final result = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setModalState) {
              return Container(
                decoration: const BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  20 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 45,
                            height: 5,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade300,
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: orange.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.calendar_month_rounded,
                                color: orange,
                              ),
                            ),

                            const SizedBox(width: 12),

                            Expanded(
                              child: Text(
                                isEdit
                                    ? tr('Edit Jadwal', 'Edit Schedule')
                                    : tr('Tambah Jadwal', 'Add Schedule'),
                                style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  color: textDark,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 22),

                        // SANGGAR (searchable)
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            final picked = await _pickSanggarDialog(
                              context,
                              selectedSanggarId,
                            );

                            if (picked != null) {
                              setModalState(() {
                                selectedSanggarId = picked;
                              });
                            }
                          },
                          child: InputDecorator(
                            decoration: _inputDecoration(
                              tr('Sanggar', 'Studio'),
                              Icons.theater_comedy_outlined,
                            ),
                            child: Text(
                              sanggarList
                                      .firstWhere(
                                        (s) => s['id']?.toString() == selectedSanggarId?.toString(),
                                        orElse: () => <String, dynamic>{},
                                      )['nama_sanggar']
                                      ?.toString() ??
                                  tr('Pilih sanggar', 'Select studio'),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selectedSanggarId == null
                                    ? textGrey
                                    : textDark,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // PAKET
                        TextField(
                          controller: paketController,
                          decoration: _inputDecoration(
                            tr('Nama / Kategori Paket', 'Package Name / Category'),
                            Icons.local_offer_outlined,
                          ).copyWith(
                            hintText: tr(
                              'Contoh: Paket Siang / Paket Tarian',
                              'e.g. Afternoon Package / Dance Package',
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // DESKRIPSI
                        TextField(
                          controller: deskripsiController,
                          minLines: 2,
                          maxLines: 4,
                          decoration: _inputDecoration(
                            tr('Deskripsi Penampilan', 'Performance Description'),
                            Icons.notes_outlined,
                          ).copyWith(
                            alignLabelWithHint: true,
                            hintText: tr(
                              'Deskripsi penampilan tari atau catatan khusus...',
                              'Dance performance description or special notes...',
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // TANGGAL
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: selectedTanggal,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                              locale: const Locale('id', 'ID'),
                            );

                            if (picked != null) {
                              setModalState(() {
                                selectedTanggal = picked;
                              });
                            }
                          },
                          child: InputDecorator(
                            decoration: _inputDecoration(
                              tr('Tanggal', 'Date'),
                              Icons.calendar_today_outlined,
                            ),
                            child: Text(
                              DateFormat(
                                'dd MMMM yyyy',
                                lokalTanggal,
                              ).format(selectedTanggal),
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // JAM
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () async {
                                  final picked = await pilihJam24(
                                    context,
                                    initialTime: selectedJamMulai,
                                    helpText: tr(
                                      'Jam Mulai (WIB)',
                                      'Start Time (WIB)',
                                    ),
                                  );

                                  if (picked != null) {
                                    setModalState(() {
                                      selectedJamMulai = picked;
                                    });
                                  }
                                },
                                child: InputDecorator(
                                  decoration: _inputDecoration(
                                    tr('Jam mulai', 'Start time'),
                                    Icons.access_time_outlined,
                                  ),
                                  child: Text(
                                    '${formatJamWib(selectedJamMulai)} WIB',
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(width: 12),

                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () async {
                                  final picked = await pilihJam24(
                                    context,
                                    initialTime: selectedJamSelesai,
                                    helpText: tr(
                                      'Jam Selesai (WIB)',
                                      'End Time (WIB)',
                                    ),
                                  );

                                  if (picked != null) {
                                    setModalState(() {
                                      selectedJamSelesai = picked;
                                    });
                                  }
                                },
                                child: InputDecorator(
                                  decoration: _inputDecoration(
                                    tr('Jam selesai', 'End time'),
                                    Icons.access_time_filled_outlined,
                                  ),
                                  child: Text(
                                    '${formatJamWib(selectedJamSelesai)} WIB',
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        // HARGA
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: hargaController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: _inputDecoration(
                                  tr('Harga', 'Price'),
                                  Icons.payments_outlined,
                                ).copyWith(prefixText: 'Rp '),
                              ),
                            ),

                            const SizedBox(width: 12),

                            Expanded(
                              child: TextField(
                                controller: hargaPerMenitController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: _inputDecoration(
                                  tr('Harga / menit', 'Price / minute'),
                                  Icons.timer_outlined,
                                ).copyWith(prefixText: 'Rp '),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        // NEGOSIASI
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: SwitchListTile(
                            value: negotiable,
                            activeThumbColor: orange,
                            secondary: const Icon(
                              Icons.handshake_outlined,
                              color: orange,
                            ),
                            title: Text(
                              tr(
                                'Boleh negosiasi harga',
                                'Allow price negotiation',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              tr(
                                'Pelanggan dapat mengajukan penawaran harga.',
                                'Customers can propose a price quote.',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                color: textGrey,
                              ),
                            ),
                            onChanged: (value) {
                              setModalState(() {
                                negotiable = value;
                              });
                            },
                          ),
                        ),

                        const SizedBox(height: 14),

                        // STATUS
                        DropdownButtonFormField<String>(
                          initialValue: formStatus,
                          decoration: _inputDecoration(
                            tr('Status Slot', 'Slot Status'),
                            Icons.toggle_on_outlined,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'available',
                              child: Text(tr('Tersedia', 'Available')),
                            ),
                            DropdownMenuItem(
                              value: 'booked',
                              child: Text(tr('Sudah Dipesan', 'Booked')),
                            ),
                            DropdownMenuItem(
                              value: 'unavailable',
                              child: Text(tr('Nonaktif', 'Inactive')),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() {
                                formStatus = val;
                              });
                            }
                          },
                        ),

                        const SizedBox(height: 22),

                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: TombolGradien.ikon(
                            height: 52,
                            memuat: isSaving,
                            onPressed: isSaving
                                ? null
                                : () async {
                                    final valid = await _saveJadwal(
                                      existing: existing,
                                      sanggarId: selectedSanggarId,
                                      tanggal: selectedTanggal,
                                      jamMulai: selectedJamMulai,
                                      jamSelesai: selectedJamSelesai,
                                      namaPaket: paketController.text.trim(),
                                      deskripsi: deskripsiController.text.trim(),
                                      negotiable: negotiable,
                                      harga: hargaController.text.trim(),
                                      hargaPerMenit:
                                          hargaPerMenitController.text.trim(),
                                      status: formStatus,
                                    );

                                    if (valid && context.mounted) {
                                      Navigator.of(context).pop(true);
                                    }
                                  },
                            icon: Icon(
                              isEdit ? Icons.save_rounded : Icons.add_rounded,
                            ),
                            label: Text(
                              isEdit
                                  ? tr('Simpan Perubahan', 'Save Changes')
                                  : tr('Simpan Jadwal', 'Save Schedule'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );

      if (result == true && mounted) {
        await loadJadwal();
        if (mounted) setState(() {});
      }
    } finally {
      paketController.dispose();
      deskripsiController.dispose();
      hargaController.dispose();
      hargaPerMenitController.dispose();
    }
  }

  // ============================================================
  // PILIH SANGGAR (SEARCHABLE)
  // ============================================================

  Future<dynamic> _pickSanggarDialog(BuildContext context, dynamic currentId) {
    String keyword = '';

    return showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final filtered = sanggarList.where((s) {
              final nama = s['nama_sanggar']?.toString().toLowerCase() ?? '';
              return keyword.isEmpty || nama.contains(keyword.toLowerCase());
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              decoration: const BoxDecoration(
                color: background,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 45,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    Text(
                      tr('Pilih Sanggar', 'Select Studio'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: textDark,
                      ),
                    ),

                    const SizedBox(height: 14),

                    TextField(
                      autofocus: true,
                      decoration: _inputDecoration(
                        tr('Cari nama sanggar...', 'Search studio name...'),
                        Icons.search,
                      ),
                      onChanged: (value) {
                        setSheetState(() {
                          keyword = value;
                        });
                      },
                    ),

                    const SizedBox(height: 10),

                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                tr(
                                  'Sanggar tidak ditemukan.',
                                  'Studio not found.',
                                ),
                                style: const TextStyle(color: textGrey),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final sanggar = filtered[index];
                                final isSelected =
                                    sanggar['id']?.toString() == currentId?.toString();

                                return ListTile(
                                  title: Text(
                                    sanggar['nama_sanggar']?.toString() ??
                                        tr('Sanggar', 'Studio'),
                                  ),
                                  trailing: isSelected
                                      ? const Icon(
                                          Icons.check_circle_rounded,
                                          color: orange,
                                        )
                                      : null,
                                  onTap: () =>
                                      Navigator.of(context).pop(sanggar['id']),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // SAVE
  // ============================================================

  Future<bool> _saveJadwal({
    Map<String, dynamic>? existing,
    required dynamic sanggarId,
    required DateTime tanggal,
    required TimeOfDay jamMulai,
    required TimeOfDay jamSelesai,
    required String namaPaket,
    required String deskripsi,
    required bool negotiable,
    required String harga,
    required String hargaPerMenit,
    required String status,
  }) async {
    if (sanggarId == null) {
      _showSnackBar(
        tr('Sanggar wajib dipilih.', 'Studio is required.'),
        error: true,
      );
      return false;
    }

    final finalPaket = namaPaket.isEmpty
        ? tr('Paket Tarian Tradisional', 'Traditional Dance Package')
        : namaPaket;

    final hargaValue = _parseNumber(harga);

    final hargaPerMenitValue = hargaPerMenit.isEmpty
        ? null
        : _parseNumber(hargaPerMenit);

    if (hargaValue == null) {
      _showSnackBar(tr('Harga tidak valid.', 'Invalid price.'), error: true);
      return false;
    }

    if (hargaPerMenit.isNotEmpty && hargaPerMenitValue == null) {
      _showSnackBar(
        tr('Harga per menit tidak valid.', 'Invalid price per minute.'),
        error: true,
      );
      return false;
    }

    final startMinutes = jamMulai.hour * 60 + jamMulai.minute;
    final endMinutes = jamSelesai.hour * 60 + jamSelesai.minute;

    if (endMinutes <= startMinutes) {
      _showSnackBar(
        tr(
          'Jam selesai harus lebih besar dari jam mulai.',
          'End time must be later than the start time.',
        ),
        error: true,
      );
      return false;
    }

    final tanggalString = DateFormat('yyyy-MM-dd').format(tanggal);
    final mulaiString = _timeString(jamMulai);
    final selesaiString = _timeString(jamSelesai);

    final hasConflict = await _hasScheduleConflict(
      sanggarId: sanggarId,
      tanggal: tanggalString,
      jamMulai: mulaiString,
      jamSelesai: selesaiString,
      existingId: existing?['id'],
    );

    if (hasConflict) {
      _showSnackBar(
        tr(
          'Jadwal bentrok dengan jadwal lain pada sanggar dan tanggal tersebut.',
          'The schedule clashes with another schedule for that studio and date.',
        ),
        error: true,
      );
      return false;
    }

    if (!mounted) return false;

    setState(() {
      isSaving = true;
    });

    try {
      final payload = <String, dynamic>{
        'sanggar_id': sanggarId,
        'tanggal': tanggalString,
        'jam_mulai': mulaiString,
        'jam_selesai': selesaiString,
        'nama_paket': finalPaket,
        'deskripsi': deskripsi.isEmpty ? null : deskripsi,
        'negotiable': negotiable,
        'harga': hargaValue,
        'harga_per_menit': hargaPerMenitValue,
        'status': status.isEmpty ? 'available' : status,
      };

      if (existing == null) {
        await supabase.from('jadwal_sanggar').insert(payload);

        _showSnackBar(
          tr('Jadwal berhasil ditambahkan.', 'Schedule added successfully.'),
        );
      } else {
        await supabase
            .from('jadwal_sanggar')
            .update(payload)
            .eq('id', existing['id']);

        _showSnackBar(
          tr('Jadwal berhasil diperbarui.', 'Schedule updated successfully.'),
        );
      }

      return true;
    } on PostgrestException catch (e) {
      debugPrint('SAVE JADWAL POSTGRES ERROR: ${e.code} - ${e.message}');

      _showSnackBar(
        tr(
          'Gagal menyimpan jadwal: ${e.message}',
          'Failed to save schedule: ${e.message}',
        ),
        error: true,
      );

      return false;
    } catch (e) {
      debugPrint('SAVE JADWAL ERROR: $e');

      _showSnackBar(
        tr(
          'Gagal menyimpan jadwal: ${pesanGalatUmum(e)}',
          'Failed to save schedule: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );

      return false;
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // ============================================================
  // CEK BENTROK
  // ============================================================

  Future<bool> _hasScheduleConflict({
    required dynamic sanggarId,
    required String tanggal,
    required String jamMulai,
    required String jamSelesai,
    dynamic existingId,
  }) async {
    final data = await supabase
        .from('jadwal_sanggar')
        .select('id, jam_mulai, jam_selesai')
        .eq('sanggar_id', sanggarId)
        .eq('tanggal', tanggal);

    final start = _minutesFromString(jamMulai);
    final end = _minutesFromString(jamSelesai);

    if (start == null || end == null) {
      return false;
    }

    for (final row in List<Map<String, dynamic>>.from(data)) {
      if (existingId != null && row['id'].toString() == existingId.toString()) {
        continue;
      }

      final otherStart = _minutesFromString(row['jam_mulai']?.toString());
      final otherEnd = _minutesFromString(row['jam_selesai']?.toString());

      if (otherStart == null || otherEnd == null) {
        continue;
      }

      final overlaps = start < otherEnd && end > otherStart;

      if (overlaps) {
        return true;
      }
    }

    return false;
  }

  // ============================================================
  // DELETE
  // ============================================================

  Future<void> _deleteJadwal(Map<String, dynamic> item) async {
    final namaPaket =
        item['nama_paket']?.toString() ?? tr('jadwal ini', 'this schedule');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            tr('Hapus Jadwal', 'Delete Schedule'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Text(
            tr(
              'Yakin ingin menghapus $namaPaket? Jadwal yang masih direferensikan booking bisa ditolak oleh database.',
              'Are you sure you want to delete $namaPaket? Schedules still referenced by bookings may be rejected by the database.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: Text(tr('Batal', 'Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(tr('Hapus', 'Delete')),
            ),
          ],
        );
      },
    );

    if (confirm != true) {
      return;
    }

    try {
      await supabase.from('jadwal_sanggar').delete().eq('id', item['id']);

      if (!mounted) return;

      _showSnackBar(
        tr('Jadwal berhasil dihapus.', 'Schedule deleted successfully.'),
      );

      await loadJadwal();

      if (mounted) setState(() {});
    } on PostgrestException catch (e) {
      if (!mounted) return;

      _showSnackBar(
        tr(
          'Jadwal tidak bisa dihapus: ${e.message}',
          'The schedule cannot be deleted: ${e.message}',
        ),
        error: true,
      );
    } catch (e) {
      if (!mounted) return;

      _showSnackBar(
        tr(
          'Gagal menghapus jadwal: ${pesanGalatUmum(e)}',
          'Failed to delete schedule: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  // ============================================================
  // TOGGLE STATUS
  // ============================================================

  Future<void> _toggleStatus(Map<String, dynamic> item) async {
    final current = (item['status']?.toString() ?? '').toLowerCase();
    final isBooked = current == 'booked' || item['is_booked'] == true;

    if (isBooked) {
      _showSnackBar(
        tr(
          'Jadwal ini sudah dipesan dan tidak dapat dinonaktifkan.',
          'This schedule is already booked and cannot be deactivated.',
        ),
        error: true,
      );
      return;
    }

    final isCurrentlyActive = current == 'available' ||
        current == 'active' ||
        item['is_available'] == true;

    final next = isCurrentlyActive ? 'unavailable' : 'available';

    try {
      await supabase
          .from('jadwal_sanggar')
          .update({'status': next})
          .eq('id', item['id']);

      if (!mounted) return;

      _showSnackBar(
        next == 'available'
            ? tr('Jadwal diaktifkan.', 'Schedule activated.')
            : tr('Jadwal dinonaktifkan.', 'Schedule deactivated.'),
      );

      await loadJadwal();

      if (mounted) setState(() {});
    } on PostgrestException catch (e) {
      if (!mounted) return;

      _showSnackBar(
        tr(
          'Status gagal diubah: ${e.message}',
          'Failed to change status: ${e.message}',
        ),
        error: true,
      );
    } catch (e) {
      if (!mounted) return;

      _showSnackBar(
        tr(
          'Status gagal diubah: ${pesanGalatUmum(e)}',
          'Failed to change status: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final data = filteredJadwal;

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 20,

        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Jadwal Sanggar', 'Studio Schedules'),
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: textDark,
              ),
            ),
            Text(
              tr(
                'Kelola slot tanggal, waktu, paket tarian, dan harga',
                'Manage dates, time slots, dance packages and prices',
              ),
              style: const TextStyle(fontSize: 11, color: textGrey),
            ),
          ],
        ),

        actions: [
          IconButton(
            tooltip: tr('Muat ulang', 'Reload'),
            onPressed: isLoading ? null : loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),

      floatingActionButton: TombolGradien.ikon(
        onPressed: () => _showJadwalForm(),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        icon: const Icon(Icons.add_rounded, size: 22),
        label: Text(
          tr('Tambah Jadwal', 'Add Schedule'),
          style: const TextStyle(fontSize: 15),
        ),
      ),

      body: Column(
        children: [
          _buildHeaderStats(),
          _buildFilters(),

          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator(color: orange))
                : data.isEmpty
                ? _emptyState()
                : RefreshIndicator(
                    color: orange,
                    onRefresh: loadAll,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      itemCount: data.length,
                      itemBuilder: (context, index) {
                        return _jadwalCard(data[index]);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STATISTICS (RESPONSIVE FLEXIBLE WRAP)
  // ============================================================

  Widget _buildHeaderStats() {
    final total = jadwalList.length;

    final booked = jadwalList.where((e) {
      final s = (e['status']?.toString() ?? '').toLowerCase();
      return s == 'booked' || e['is_booked'] == true;
    }).length;

    final active = jadwalList.where((e) {
      final s = (e['status']?.toString() ?? '').toLowerCase();
      final isBooked = s == 'booked' || e['is_booked'] == true;
      return (s == 'available' || s == 'active' || e['is_available'] == true) &&
          !isBooked;
    }).length;

    final inactive = total - active - booked;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const count = 4;
          const spacing = 8.0;
          final singleRowWidth =
              (constraints.maxWidth - (spacing * (count - 1))) / count;

          final isNarrow = singleRowWidth < 74;
          final cardWidth = isNarrow
              ? (constraints.maxWidth - spacing) / 2
              : singleRowWidth;

          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              SizedBox(
                width: cardWidth,
                child: _statCard(
                  tr('Total', 'Total'),
                  total.toString(),
                  Icons.calendar_month_rounded,
                  orange,
                ),
              ),
              SizedBox(
                width: cardWidth,
                child: _statCard(
                  tr('Aktif', 'Active'),
                  active.toString(),
                  Icons.check_circle_outline_rounded,
                  Colors.green,
                ),
              ),
              SizedBox(
                width: cardWidth,
                child: _statCard(
                  tr('Dipesan', 'Booked'),
                  booked.toString(),
                  Icons.bookmark_added_rounded,
                  const Color(0xFFD97706),
                ),
              ),
              SizedBox(
                width: cardWidth,
                child: _statCard(
                  tr('Nonaktif', 'Inactive'),
                  inactive.toString(),
                  Icons.pause_circle_outline_rounded,
                  Colors.grey,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _statCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // FILTER
  // ============================================================

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Column(
        children: [
          // 1. Search Bar (Cari sanggar atau nama paket...)
          TextField(
            onChanged: (value) {
              setState(() {
                searchQuery = value;
              });
            },
            decoration: InputDecoration(
              hintText: tr(
                'Cari sanggar atau nama paket...',
                'Search studio or package name...',
              ),
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: const BorderSide(color: orange, width: 1.5),
              ),
            ),
          ),

          const SizedBox(height: 9),

          // 2. Sanggar Filter Dropdown & Date Picker
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String?>(
                      isExpanded: true,
                      value: selectedSanggarFilter,
                      hint: Row(
                        children: [
                          const Icon(
                            Icons.theater_comedy_outlined,
                            size: 18,
                            color: orange,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              tr('Semua Sanggar', 'All Studios'),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: textDark,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            tr('Semua Sanggar', 'All Studios'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        ...sanggarList.map((s) {
                          return DropdownMenuItem<String?>(
                            value: s['id']?.toString(),
                            child: Text(
                              s['nama_sanggar']?.toString() ?? '-',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          );
                        }),
                      ],
                      onChanged: (val) {
                        setState(() {
                          selectedSanggarFilter = val;
                        });
                      },
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 8),

              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: _pickFilterDate,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      side: BorderSide(color: Colors.grey.shade300),
                      backgroundColor: Colors.white,
                    ),
                    icon: const Icon(
                      Icons.event_outlined,
                      size: 16,
                      color: orange,
                    ),
                    label: Text(
                      selectedDate == null
                          ? tr('Semua tgl', 'All dates')
                          : DateFormat(
                              'dd MMM yy',
                              lokalTanggal,
                            ).format(selectedDate!),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: textDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),

              if (selectedDate != null)
                IconButton(
                  tooltip: tr('Hapus filter tanggal', 'Clear date filter'),
                  onPressed: () {
                    setState(() {
                      selectedDate = null;
                    });
                  },
                  icon: const Icon(Icons.clear_rounded, size: 20),
                ),
            ],
          ),

          const SizedBox(height: 8),

          // 3. Status Filter Chips
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _statusChip('all', tr('Semua', 'All')),
                _statusChip('available', tr('Tersedia', 'Available')),
                _statusChip('booked', tr('Sudah Dipesan', 'Booked')),
                _statusChip('unavailable', tr('Nonaktif', 'Inactive')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String value, String label) {
    final selected = selectedStatus == value;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: orange,
        backgroundColor: Colors.white,
        side: BorderSide(color: selected ? orange : Colors.grey.shade300),
        labelStyle: TextStyle(
          color: selected ? Colors.white : textDark,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        onSelected: (_) {
          setState(() {
            selectedStatus = value;
          });
        },
      ),
    );
  }

  // ============================================================
  // CARD
  // ============================================================

  Widget _jadwalCard(Map<String, dynamic> item) {
    final sanggar = _mapValue(item['sanggar']);
    final rawStatus = (item['status']?.toString() ?? '').toLowerCase();
    final isBooked = rawStatus == 'booked' || item['is_booked'] == true;
    final isActive = (rawStatus == 'available' ||
            rawStatus == 'active' ||
            item['is_available'] == true) &&
        !isBooked;

    final tanggal = _parseDate(item['tanggal']);
    final jamMulai = _formatTime(item['jam_mulai']);
    final jamSelesai = _formatTime(item['jam_selesai']);

    final namaSanggar =
        sanggar['nama_sanggar']?.toString() ?? tr('Sanggar', 'Studio');
    final packageCategory = _getPackageCategory(item);
    final dynamicDesc = _getPackageDescription(item);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: orange.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.theater_comedy_rounded,
                    color: orange,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Sanggar Name (e.g. "Ayodhya Pala")
                      Text(
                        namaSanggar,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: textDark,
                        ),
                      ),

                      const SizedBox(height: 4),

                      // Package Category (e.g. "Paket Siang / Paket Tarian")
                      Text(
                        packageCategory,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: orange.withValues(alpha: 0.95),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Human-readable status badge
                _statusBadge(item),
              ],
            ),

            const SizedBox(height: 14),

            // Date ("20 Agustus 2026")
            _infoRow(
              Icons.calendar_today_outlined,
              tanggal == null
                  ? '-'
                  : DateFormat('dd MMMM yyyy', lokalTanggal).format(tanggal),
            ),

            // Time Slot ("13:00 - 16:00 WIB")
            _infoRow(
              Icons.access_time_rounded,
              '$jamMulai - $jamSelesai WIB',
            ),

            // Price ("Rp 350.000")
            _infoRow(
              Icons.payments_outlined,
              formatRupiah(item['harga']),
            ),

            // Negotiation Badge ("Harga bisa dinegosiasikan")
            if (item['negotiable'] == true) ...[
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: orange.withValues(alpha: 0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.handshake_outlined,
                      size: 14,
                      color: orange,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tr('Harga bisa dinegosiasikan', 'Price is negotiable'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: orange,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (item['harga_per_menit'] != null)
              _infoRow(
                Icons.timer_outlined,
                tr(
                  '${formatRupiah(item['harga_per_menit'])} / menit',
                  '${formatRupiah(item['harga_per_menit'])} / minute',
                ),
              ),

            // Dynamic package performance description (field removed if empty/legacy)
            if (dynamicDesc != null && dynamicDesc.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: Colors.grey.shade600,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        dynamicDesc,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showJadwalForm(existing: item),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(tr('Ubah', 'Edit')),
                  ),
                ),

                const SizedBox(width: 8),

                OutlinedButton(
                  onPressed: isBooked ? null : () => _toggleStatus(item),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isActive
                        ? Colors.grey.shade800
                        : Colors.green,
                  ),
                  child: Icon(
                    isActive ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                ),

                const SizedBox(width: 8),

                OutlinedButton(
                  onPressed: () => _deleteJadwal(item),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  child: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // STATUS BADGE (HUMAN READABLE BADGES)
  // ============================================================

  Widget _statusBadge(Map<String, dynamic> item) {
    final status = (item['status']?.toString() ?? '').toLowerCase();
    final isBooked = status == 'booked' || item['is_booked'] == true;
    final isAvailable = (status == 'active' ||
            status == 'available' ||
            item['is_available'] == true) &&
        !isBooked;

    Color fg;
    Color bg;
    String label;

    if (isBooked) {
      // Soft orange / amber badge for already booked slots
      fg = const Color(0xFFD97706);
      bg = const Color(0xFFFEF3C7);
      label = tr('Sudah Dipesan', 'Booked');
    } else if (isAvailable) {
      // Green badge for available / active slots
      fg = const Color(0xFF15803D);
      bg = const Color(0xFFDCFCE7);
      label = tr('Tersedia', 'Available');
    } else {
      // Grey badge for inactive slots
      fg = const Color(0xFF4B5563);
      bg = const Color(0xFFF3F4F6);
      label = tr('Nonaktif', 'Inactive');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ============================================================
  // DYNAMIC PACKAGE & DESCRIPTION HELPERS
  // ============================================================

  String _getPackageCategory(Map<String, dynamic> item) {
    final rawPaket = item['nama_paket']?.toString().trim();
    final kategori = item['kategori_paket']?.toString().trim() ??
        item['kategori']?.toString().trim();

    if (kategori != null && kategori.isNotEmpty) {
      if (rawPaket != null &&
          rawPaket.isNotEmpty &&
          !rawPaket.toLowerCase().contains('sewa sanggar')) {
        return '$kategori / $rawPaket';
      }
      return kategori;
    }

    if (rawPaket != null && rawPaket.isNotEmpty) {
      if (rawPaket.toLowerCase().contains('sewa sanggar')) {
        return tr('Paket Tarian Tradisional', 'Traditional Dance Package');
      }
      return rawPaket;
    }

    return tr('Paket Tarian Tradisional', 'Traditional Dance Package');
  }

  String? _getPackageDescription(Map<String, dynamic> item) {
    final rawDesc = item['deskripsi']?.toString().trim();

    // Filter out outdated legacy fallback strings like "Sewa sanggar selama 3 jam"
    if (rawDesc != null &&
        rawDesc.isNotEmpty &&
        !rawDesc.toLowerCase().contains('sewa sanggar selama 3 jam') &&
        !rawDesc.toLowerCase().contains('sewa sanggar')) {
      return rawDesc;
    }

    // Dynamic performance description fallback based on package title
    final namaPaket = item['nama_paket']?.toString().trim() ?? '';
    if (namaPaket.isNotEmpty &&
        !namaPaket.toLowerCase().contains('sewa sanggar')) {
      return tr(
        'Penampilan pertunjukan: $namaPaket',
        'Performance presentation: $namaPaket',
      );
    }

    // Otherwise remove field if empty
    return null;
  }

  Widget _infoRow(IconData icon, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                color: textDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: orange.withValues(alpha: 0.09),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.event_busy_rounded,
                size: 40,
                color: orange,
              ),
            ),

            const SizedBox(height: 18),

            Text(
              tr('Belum ada jadwal', 'No schedules yet'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),

            const SizedBox(height: 7),

            Text(
              tr(
                'Tambahkan jadwal baru atau ubah filter pencarian.',
                'Add a new schedule or change the search filter.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),

            const SizedBox(height: 18),

            TombolGradien.ikon(
              onPressed: () => _showJadwalForm(),
              icon: const Icon(Icons.add_rounded),
              label: Text(tr('Tambah Jadwal', 'Add Schedule')),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: orange, width: 1.5),
      ),
    );
  }

  Map<String, dynamic> _mapValue(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  DateTime? _parseDate(dynamic value) {
    if (value == null) {
      return null;
    }

    try {
      return DateTime.parse(value.toString());
    } catch (_) {
      return null;
    }
  }

  TimeOfDay? _parseTime(dynamic value) {
    if (value == null) {
      return null;
    }

    final text = value.toString();
    final parts = text.split(':');

    if (parts.length < 2) {
      return null;
    }

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) {
      return null;
    }

    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatTime(dynamic value) {
    final time = _parseTime(value);

    if (time == null) {
      return '-';
    }

    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }

  String _timeString(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:00';
  }

  int? _minutesFromString(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    final parts = value.split(':');

    if (parts.length < 2) {
      return null;
    }

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) {
      return null;
    }

    return hour * 60 + minute;
  }

  bool _sameDate(DateTime? a, DateTime b) {
    if (a == null) {
      return false;
    }

    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _numberText(dynamic value) {
    if (value == null) {
      return '';
    }

    final number = double.tryParse(value.toString());

    if (number == null) {
      return value.toString();
    }

    if (number == number.roundToDouble()) {
      return number.toInt().toString();
    }

    return number.toString();
  }

  double? _parseNumber(String value) {
    var normalized = value.trim().replaceAll(' ', '');

    if (normalized.isEmpty) {
      return null;
    }

    if (normalized.contains('.') && normalized.contains(',')) {
      normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
    } else {
      normalized = normalized.replaceAll(',', '.');
    }

    return double.tryParse(normalized);
  }

  String formatRupiah(dynamic value) {
    final number = double.tryParse(value?.toString() ?? '') ?? 0;

    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(number);
  }

  void _showSnackBar(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? Colors.red.shade700 : null,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }
}

/// Compatibility alias for JadwalSanggarScreen
typedef JadwalSanggarScreen = AdminJadwalScreen;

