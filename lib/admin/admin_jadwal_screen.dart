import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminJadwalScreen extends StatefulWidget {
  const AdminJadwalScreen({super.key});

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

  String searchQuery = '';
  String selectedStatus = 'all';
  DateTime? selectedDate;

  @override
  void initState() {
    super.initState();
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
        _showSnackBar('Gagal memuat data jadwal: $e', error: true);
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
    final data = await supabase
        .from('jadwal_sanggar')
        .select('''
          id,
          sanggar_id,
          tanggal,
          jam_mulai,
          jam_selesai,
          nama_paket,
          deskripsi,
          harga,
          harga_per_menit,
          negotiable,
          status
        ''')
        .order('tanggal', ascending: true)
        .order('jam_mulai', ascending: true);

    final list = List<Map<String, dynamic>>.from(data);

    // sanggar_id di jadwal_sanggar bertipe text (bukan uuid) sehingga tidak
    // ada foreign key resmi ke tabel sanggar, jadi PostgREST tidak bisa
    // meng-embed relasinya secara otomatis. Di sini kita cocokkan manual
    // dari sanggarList yang sudah dimuat lewat loadSanggar().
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

      final status = item['status']?.toString().toLowerCase() ?? '';

      final keyword = searchQuery.trim().toLowerCase();

      final matchesSearch =
          keyword.isEmpty ||
          namaSanggar.contains(keyword) ||
          paket.contains(keyword);

      final matchesStatus = selectedStatus == 'all' || status == selectedStatus;

      final matchesDate =
          selectedDate == null ||
          _sameDate(_parseDate(item['tanggal']), selectedDate!);

      return matchesSearch && matchesStatus && matchesDate;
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
        'Data sanggar belum tersedia. Tambahkan sanggar terlebih dahulu.',
        error: true,
      );
      return;
    }

    final isEdit = existing != null;

    dynamic selectedSanggarId = existing?['sanggar_id'];

    DateTime selectedTanggal =
        _parseDate(existing?['tanggal']) ?? DateTime.now();

    TimeOfDay selectedJamMulai =
        _parseTime(existing?['jam_mulai']) ??
        const TimeOfDay(hour: 9, minute: 0);

    TimeOfDay selectedJamSelesai =
        _parseTime(existing?['jam_selesai']) ??
        const TimeOfDay(hour: 10, minute: 0);

    final paketController = TextEditingController(
      text: existing?['nama_paket']?.toString() ?? 'Jadwal Sanggar',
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

    final statusController = TextEditingController(
      text: existing?['status']?.toString() ?? 'available',
    );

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
                                isEdit ? 'Edit Jadwal' : 'Tambah Jadwal',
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
                              'Sanggar',
                              Icons.theater_comedy_outlined,
                            ),
                            child: Text(
                              sanggarList
                                      .firstWhere(
                                        (s) => s['id'] == selectedSanggarId,
                                        orElse: () => <String, dynamic>{},
                                      )['nama_sanggar']
                                      ?.toString() ??
                                  'Pilih sanggar',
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
                            'Nama paket',
                            Icons.local_offer_outlined,
                          ),
                        ),

                        const SizedBox(height: 14),

                        // DESKRIPSI
                        TextField(
                          controller: deskripsiController,
                          minLines: 2,
                          maxLines: 4,
                          decoration: _inputDecoration(
                            'Deskripsi / keterangan',
                            Icons.notes_outlined,
                          ).copyWith(alignLabelWithHint: true),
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
                              'Tanggal',
                              Icons.calendar_today_outlined,
                            ),
                            child: Text(
                              DateFormat(
                                'dd MMMM yyyy',
                                'id_ID',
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
                                  final picked = await showTimePicker(
                                    context: context,
                                    initialTime: selectedJamMulai,
                                  );

                                  if (picked != null) {
                                    setModalState(() {
                                      selectedJamMulai = picked;
                                    });
                                  }
                                },
                                child: InputDecorator(
                                  decoration: _inputDecoration(
                                    'Jam mulai',
                                    Icons.access_time_outlined,
                                  ),
                                  child: Text(selectedJamMulai.format(context)),
                                ),
                              ),
                            ),

                            const SizedBox(width: 12),

                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () async {
                                  final picked = await showTimePicker(
                                    context: context,
                                    initialTime: selectedJamSelesai,
                                  );

                                  if (picked != null) {
                                    setModalState(() {
                                      selectedJamSelesai = picked;
                                    });
                                  }
                                },
                                child: InputDecorator(
                                  decoration: _inputDecoration(
                                    'Jam selesai',
                                    Icons.access_time_filled_outlined,
                                  ),
                                  child: Text(
                                    selectedJamSelesai.format(context),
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
                                  'Harga',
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
                                  'Harga / menit',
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
                            title: const Text(
                              'Boleh negosiasi harga',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: const Text(
                              'Pelanggan dapat mengajukan harga usulan.',
                              style: TextStyle(fontSize: 11, color: textGrey),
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
                        TextField(
                          controller: statusController,
                          decoration:
                              _inputDecoration(
                                'Status jadwal',
                                Icons.toggle_on_outlined,
                              ).copyWith(
                                helperText:
                                    'Gunakan nilai status sesuai constraint tabel jadwal.',
                              ),
                        ),

                        const SizedBox(height: 22),

                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton.icon(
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
                                      deskripsi: deskripsiController.text
                                          .trim(),
                                      negotiable: negotiable,
                                      harga: hargaController.text.trim(),
                                      hargaPerMenit: hargaPerMenitController
                                          .text
                                          .trim(),
                                      status: statusController.text.trim(),
                                    );

                                    if (valid && context.mounted) {
                                      Navigator.of(context).pop(true);
                                    }
                                  },
                            icon: isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    isEdit
                                        ? Icons.save_rounded
                                        : Icons.add_rounded,
                                  ),
                            label: Text(
                              isEdit ? 'Simpan Perubahan' : 'Simpan Jadwal',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: orange,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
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

        setState(() {});
      }
    } finally {
      paketController.dispose();
      deskripsiController.dispose();
      hargaController.dispose();
      hargaPerMenitController.dispose();
      statusController.dispose();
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

                    const Text(
                      'Pilih Sanggar',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: textDark,
                      ),
                    ),

                    const SizedBox(height: 14),

                    TextField(
                      autofocus: true,
                      decoration: _inputDecoration(
                        'Cari nama sanggar...',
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
                          ? const Center(
                              child: Text(
                                'Sanggar tidak ditemukan.',
                                style: TextStyle(color: textGrey),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final sanggar = filtered[index];
                                final isSelected = sanggar['id'] == currentId;

                                return ListTile(
                                  title: Text(
                                    sanggar['nama_sanggar']?.toString() ??
                                        'Sanggar',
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
      _showSnackBar('Sanggar wajib dipilih.', error: true);
      return false;
    }

    if (namaPaket.isEmpty) {
      _showSnackBar('Nama paket wajib diisi.', error: true);
      return false;
    }

    final hargaValue = _parseNumber(harga);

    final hargaPerMenitValue = hargaPerMenit.isEmpty
        ? null
        : _parseNumber(hargaPerMenit);

    if (hargaValue == null) {
      _showSnackBar('Harga tidak valid.', error: true);
      return false;
    }

    if (hargaPerMenit.isNotEmpty && hargaPerMenitValue == null) {
      _showSnackBar('Harga per menit tidak valid.', error: true);
      return false;
    }

    final startMinutes = jamMulai.hour * 60 + jamMulai.minute;

    final endMinutes = jamSelesai.hour * 60 + jamSelesai.minute;

    if (endMinutes <= startMinutes) {
      _showSnackBar(
        'Jam selesai harus lebih besar dari jam mulai.',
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
        'Jadwal bentrok dengan jadwal lain pada sanggar dan tanggal tersebut.',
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
        'nama_paket': namaPaket,
        'deskripsi': deskripsi.isEmpty ? null : deskripsi,
        'negotiable': negotiable,
        'harga': hargaValue,
        'harga_per_menit': hargaPerMenitValue,
        'status': status.isEmpty ? 'available' : status,
      };

      if (existing == null) {
        await supabase.from('jadwal_sanggar').insert(payload);

        _showSnackBar('Jadwal berhasil ditambahkan.');
      } else {
        await supabase
            .from('jadwal_sanggar')
            .update(payload)
            .eq('id', existing['id']);

        _showSnackBar('Jadwal berhasil diperbarui.');
      }

      return true;
    } on PostgrestException catch (e) {
      debugPrint(
        'SAVE JADWAL POSTGRES ERROR: '
        '${e.code} - ${e.message}',
      );

      _showSnackBar('Gagal menyimpan jadwal: ${e.message}', error: true);

      return false;
    } catch (e) {
      debugPrint('SAVE JADWAL ERROR: $e');

      _showSnackBar('Gagal menyimpan jadwal: $e', error: true);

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
    final namaPaket = item['nama_paket']?.toString() ?? 'jadwal ini';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Hapus Jadwal',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Text(
            'Yakin ingin menghapus '
            '$namaPaket? Jadwal yang masih '
            'direferensikan booking bisa '
            'ditolak oleh database.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Hapus'),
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

      _showSnackBar('Jadwal berhasil dihapus.');

      await loadJadwal();

      setState(() {});
    } on PostgrestException catch (e) {
      if (!mounted) return;

      _showSnackBar('Jadwal tidak bisa dihapus: ${e.message}', error: true);
    } catch (e) {
      if (!mounted) return;

      _showSnackBar('Gagal menghapus jadwal: $e', error: true);
    }
  }

  // ============================================================
  // TOGGLE STATUS
  // ============================================================

  Future<void> _toggleStatus(Map<String, dynamic> item) async {
    final current = item['status']?.toString() ?? 'available';

    final next = current.toLowerCase() == 'available'
        ? 'unavailable'
        : 'available';

    try {
      await supabase
          .from('jadwal_sanggar')
          .update({'status': next})
          .eq('id', item['id']);

      if (!mounted) return;

      _showSnackBar(
        next == 'available' ? 'Jadwal diaktifkan.' : 'Jadwal dinonaktifkan.',
      );

      await loadJadwal();

      setState(() {});
    } on PostgrestException catch (e) {
      if (!mounted) return;

      _showSnackBar('Status gagal diubah: ${e.message}', error: true);
    } catch (e) {
      if (!mounted) return;

      _showSnackBar('Status gagal diubah: $e', error: true);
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

        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Jadwal Sanggar',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: textDark,
              ),
            ),
            Text(
              'Kelola tanggal, waktu, paket, dan harga',
              style: TextStyle(fontSize: 11, color: textGrey),
            ),
          ],
        ),

        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: isLoading ? null : loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showJadwalForm(),
        backgroundColor: orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Tambah Jadwal',
          style: TextStyle(fontWeight: FontWeight.w700),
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
  // STATISTICS
  // ============================================================

  Widget _buildHeaderStats() {
    final total = jadwalList.length;

    final active = jadwalList.where((e) {
      return (e['status']?.toString().toLowerCase() ?? '') == 'available';
    }).length;

    final inactive = total - active;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: _statCard(
              'Total',
              total.toString(),
              Icons.calendar_month_rounded,
              orange,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: _statCard(
              'Aktif',
              active.toString(),
              Icons.check_circle_outline_rounded,
              Colors.green,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: _statCard(
              'Nonaktif',
              inactive.toString(),
              Icons.pause_circle_outline_rounded,
              Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          Text(
            title,
            style: TextStyle(
              fontSize: 10,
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
          TextField(
            onChanged: (value) {
              setState(() {
                searchQuery = value;
              });
            },
            decoration: InputDecoration(
              hintText: 'Cari sanggar atau nama paket...',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
            ),
          ),

          const SizedBox(height: 9),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickFilterDate,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(
                    selectedDate == null
                        ? 'Semua tanggal'
                        : DateFormat(
                            'dd MMM yyyy',
                            'id_ID',
                          ).format(selectedDate!),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),

              if (selectedDate != null)
                IconButton(
                  tooltip: 'Hapus filter tanggal',
                  onPressed: () {
                    setState(() {
                      selectedDate = null;
                    });
                  },
                  icon: const Icon(Icons.clear_rounded),
                ),
            ],
          ),

          const SizedBox(height: 8),

          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _statusChip('all', 'Semua'),
                _statusChip('available', 'Aktif'),
                _statusChip('unavailable', 'Nonaktif'),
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

    final status = item['status']?.toString() ?? 'available';

    final isActive = status.toLowerCase() == 'available';

    final tanggal = _parseDate(item['tanggal']);

    final jamMulai = _formatTime(item['jam_mulai']);

    final jamSelesai = _formatTime(item['jam_selesai']);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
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
                    Icons.calendar_month_rounded,
                    color: orange,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sanggar['nama_sanggar']?.toString() ?? 'Sanggar',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: textDark,
                        ),
                      ),

                      const SizedBox(height: 4),

                      Text(
                        item['nama_paket']?.toString() ?? 'Sewa Sanggar',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),

                _statusBadge(status),
              ],
            ),

            const SizedBox(height: 15),

            _infoRow(
              Icons.calendar_today_outlined,
              tanggal == null
                  ? '-'
                  : DateFormat('dd MMMM yyyy', 'id_ID').format(tanggal),
            ),

            _infoRow(Icons.access_time_rounded, '$jamMulai - $jamSelesai'),

            _infoRow(Icons.payments_outlined, formatRupiah(item['harga'])),

            if (item['negotiable'] == true)
              _infoRow(Icons.handshake_outlined, 'Harga bisa dinegosiasikan'),

            if (item['harga_per_menit'] != null)
              _infoRow(
                Icons.timer_outlined,
                '${formatRupiah(item['harga_per_menit'])} / menit',
              ),

            if ((item['deskripsi']?.toString().trim() ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item['deskripsi'].toString(),
                style: const TextStyle(
                  fontSize: 12,
                  color: textGrey,
                  height: 1.4,
                ),
              ),
            ],

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showJadwalForm(existing: item),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit'),
                  ),
                ),

                const SizedBox(width: 8),

                OutlinedButton(
                  onPressed: () => _toggleStatus(item),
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

  Widget _statusBadge(String status) {
    final active = status.toLowerCase() == 'available';

    final color = active ? Colors.green : Colors.grey.shade700;

    final label = active ? 'Aktif' : status;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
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

            const Text(
              'Belum ada jadwal',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),

            const SizedBox(height: 7),

            Text(
              'Tambahkan jadwal baru atau ubah filter pencarian.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),

            const SizedBox(height: 18),

            FilledButton.icon(
              onPressed: () => _showJadwalForm(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tambah Jadwal'),
              style: FilledButton.styleFrom(backgroundColor: orange),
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
