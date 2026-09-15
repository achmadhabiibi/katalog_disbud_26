import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/keranjang_service.dart';
import 'keranjang_screen.dart';

class BookingPemusikScreen
    extends StatefulWidget {
  final String providerId;

  final bool komunitas;

  final String nama;

  // Produk dari etalase pemusik.
  final String? produkNama;

  final String? produkInstrumen;

  // true:
  // setelah booking berhasil langsung
  // menuju keranjang.
  //
  // false:
  // setelah booking berhasil tampil dialog
  // dan user bisa memilih lanjut belanja
  // atau melihat keranjang.
  final bool langsungKeKeranjang;

  const BookingPemusikScreen({
    super.key,
    required this.providerId,
    required this.nama,
    this.komunitas = false,
    this.produkNama,
    this.produkInstrumen,
    this.langsungKeKeranjang = false,
  });

  @override
  State<BookingPemusikScreen>
      createState() =>
          _BookingPemusikScreenState();
}

class _BookingPemusikScreenState
    extends State<BookingPemusikScreen> {
  final formKey =
      GlobalKey<FormState>();

  final service =
      KeranjangService();

  final namaController =
      TextEditingController();

  final nomorController =
      TextEditingController();

  final lokasiController =
      TextEditingController();

  final catatanController =
      TextEditingController();

  DateTime? tanggalAcara;

  TimeOfDay? waktuAcara;

  bool submitting = false;

  @override
  void initState() {
    super.initState();

    // ==========================================================
    // PRODUK OTOMATIS MASUK CATATAN
    // ==========================================================

    if (widget.produkNama != null &&
        widget.produkNama!
            .trim()
            .isNotEmpty) {
      final instrumen =
          widget.produkInstrumen != null &&
                  widget.produkInstrumen!
                      .trim()
                      .isNotEmpty
              ? ' (${widget.produkInstrumen})'
              : '';

      catatanController.text =
          'Pesan produk: '
          '${widget.produkNama}'
          '$instrumen';
    }
  }

  @override
  void dispose() {
    namaController.dispose();
    nomorController.dispose();
    lokasiController.dispose();
    catatanController.dispose();

    super.dispose();
  }

  // ============================================================
  // PILIH TANGGAL
  // ============================================================

  Future<void> _pickDate() async {
    final date =
        await showDatePicker(
      context: context,
      initialDate:
          DateTime.now().add(
        const Duration(
          days: 3,
        ),
      ),
      firstDate:
          DateTime.now(),
      lastDate:
          DateTime.now().add(
        const Duration(
          days: 365,
        ),
      ),
    );

    if (date != null &&
        mounted) {
      setState(() {
        tanggalAcara =
            date;
      });
    }
  }

  // ============================================================
  // PILIH JAM
  // ============================================================

  Future<void> _pickTime() async {
    final time =
        await showTimePicker(
      context: context,
      initialTime:
          const TimeOfDay(
        hour: 19,
        minute: 0,
      ),
    );

    if (time != null &&
        mounted) {
      setState(() {
        waktuAcara =
            time;
      });
    }
  }

  // ============================================================
  // SUBMIT BOOKING
  // ============================================================

  Future<void> _submit() async {
    if (!formKey.currentState!
        .validate()) {
      return;
    }

    if (tanggalAcara ==
        null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        const SnackBar(
          content: Text(
            'Pilih tanggal acara dulu',
          ),
        ),
      );

      return;
    }

    setState(() {
      submitting = true;
    });

    try {
      // ========================================================
      // FORMAT JAM
      // ========================================================

      final time =
          waktuAcara == null
              ? null
              : '${waktuAcara!.hour.toString().padLeft(2, '0')}:'
                '${waktuAcara!.minute.toString().padLeft(2, '0')}:00';

      // ========================================================
      // MASUK KERANJANG
      // ========================================================

      await service.tambahKeKeranjang(
        pemusikId:
            widget.komunitas
                ? null
                : widget.providerId,

        komunitasId:
            widget.komunitas
                ? widget.providerId
                : null,

        jumlahTarian:
            0,

        harga:
            0,

        namaPemesan:
            namaController.text
                .trim(),

        nomorTelepon:
            nomorController.text
                .trim(),

        tanggalAcara:
            tanggalAcara!,

        waktuAcara:
            time,

        lokasiAcara:
            lokasiController.text
                .trim(),

        catatan:
            catatanController
                    .text
                    .trim()
                    .isEmpty
                ? null
                : catatanController
                    .text
                    .trim(),

        tarianDipilih:
            const [],
      );

      if (!mounted) {
        return;
      }

      // ========================================================
      // PESAN SEKARANG
      //
      // Langsung menuju keranjang.
      // ========================================================

      if (widget
          .langsungKeKeranjang) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(
          const SnackBar(
            content: Text(
              'Produk berhasil ditambahkan ke keranjang',
            ),
          ),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) =>
                const KeranjangScreen(),
          ),
        );

        return;
      }

      // ========================================================
      // + KERANJANG
      //
      // Beri pilihan lanjut belanja
      // atau lihat keranjang.
      // ========================================================

      final showCart =
          await showDialog<bool>(
        context: context,
        barrierDismissible:
            false,
        builder:
            (dialogContext) =>
                AlertDialog(
          title:
              const Text(
            'Berhasil masuk keranjang',
          ),
          content:
              Text(
            widget.produkNama != null &&
                    widget.produkNama!
                        .trim()
                        .isNotEmpty
                ? '${widget.produkNama} dari ${widget.nama} '
                  'berhasil ditambahkan ke keranjang.'
                : '${widget.nama} berhasil ditambahkan ke keranjang.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child:
                  const Text(
                'Lanjut belanja',
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              style:
                  ElevatedButton
                      .styleFrom(
                backgroundColor:
                    const Color(
                  0xFFFF7A00,
                ),
                foregroundColor:
                    Colors.white,
              ),
              child:
                  const Text(
                'Lihat keranjang',
              ),
            ),
          ],
        ),
      );

      if (showCart ==
              true &&
          mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) =>
                const KeranjangScreen(),
          ),
        );
      }
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal menambah pesanan: $error',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          submitting =
              false;
        });
      }
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    final adaProduk =
        widget.produkNama !=
                null &&
            widget.produkNama!
                .trim()
                .isNotEmpty;

    return Scaffold(
      backgroundColor:
          const Color(
        0xFFFFFAF4,
      ),

      appBar:
          AppBar(
        title:
            Text(
          adaProduk
              ? 'Pesan ${widget.produkNama}'
              : 'Pesan ${widget.nama}',
        ),
        backgroundColor:
            const Color(
          0xFFFFFAF4,
        ),
        surfaceTintColor:
            Colors.transparent,
        elevation:
            0,
      ),

      body:
          Form(
        key:
            formKey,
        child:
            ListView(
          padding:
              const EdgeInsets
                  .fromLTRB(
            20,
            12,
            20,
            30,
          ),
          children: [
            // ==================================================
            // PRODUK YANG DIPILIH
            // ==================================================

            if (adaProduk)
              Container(
                margin:
                    const EdgeInsets
                        .only(
                  bottom:
                      18,
                ),
                padding:
                    const EdgeInsets
                        .all(
                  15,
                ),
                decoration:
                    BoxDecoration(
                  color:
                      Colors.white,
                  borderRadius:
                      BorderRadius
                          .circular(
                    16,
                  ),
                  border:
                      Border.all(
                    color:
                        const Color(
                      0xFFFFD6B0,
                    ),
                  ),
                ),
                child:
                    Row(
                  crossAxisAlignment:
                      CrossAxisAlignment
                          .start,
                  children: [
                    Container(
                      width:
                          44,
                      height:
                          44,
                      decoration:
                          BoxDecoration(
                        color:
                            const Color(
                          0xFFFFF0E1,
                        ),
                        borderRadius:
                            BorderRadius
                                .circular(
                          12,
                        ),
                      ),
                      child:
                          const Icon(
                        Icons
                            .music_note_rounded,
                        color:
                            Color(
                          0xFFFF7A00,
                        ),
                      ),
                    ),

                    const SizedBox(
                      width:
                          12,
                    ),

                    Expanded(
                      child:
                          Column(
                        crossAxisAlignment:
                            CrossAxisAlignment
                                .start,
                        children: [
                          const Text(
                            'Produk yang dipilih',
                            style:
                                TextStyle(
                              fontSize:
                                  11,
                              color:
                                  Colors.grey,
                            ),
                          ),

                          const SizedBox(
                            height:
                                3,
                          ),

                          Text(
                            widget
                                .produkNama!,
                            style:
                                const TextStyle(
                              fontSize:
                                  16,
                              fontWeight:
                                  FontWeight
                                      .w800,
                            ),
                          ),

                          if (widget
                                      .produkInstrumen !=
                                  null &&
                              widget
                                  .produkInstrumen!
                                  .trim()
                                  .isNotEmpty)
                            Padding(
                              padding:
                                  const EdgeInsets
                                      .only(
                                top:
                                    3,
                              ),
                              child:
                                  Text(
                                'Instrumen: '
                                '${widget.produkInstrumen}',
                                style:
                                    TextStyle(
                                  fontSize:
                                      12,
                                  color:
                                      Colors.grey.shade700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // ==================================================
            // JUDUL
            // ==================================================

            Text(
              'Detail acara',
              style:
                  Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(
                    fontWeight:
                        FontWeight.w800,
                  ),
            ),

            const SizedBox(
              height:
                  16,
            ),

            // ==================================================
            // NAMA
            // ==================================================

            _field(
              namaController,
              'Nama pemesan',
            ),

            // ==================================================
            // WHATSAPP
            // ==================================================

            _field(
              nomorController,
              'Nomor WhatsApp',
              keyboard:
                  TextInputType.phone,
            ),

            // ==================================================
            // LOKASI
            // ==================================================

            _field(
              lokasiController,
              'Lokasi acara',
            ),

            // ==================================================
            // TANGGAL + JAM
            // ==================================================

            Row(
              children: [
                Expanded(
                  child:
                      _dateButton(),
                ),

                const SizedBox(
                  width:
                      10,
                ),

                Expanded(
                  child:
                      _timeButton(),
                ),
              ],
            ),

            const SizedBox(
              height:
                  12,
            ),

            // ==================================================
            // CATATAN
            // ==================================================

            _field(
              catatanController,
              'Catatan tambahan',
              required:
                  false,
              maxLines:
                  3,
            ),

            const SizedBox(
              height:
                  8,
            ),

            // ==================================================
            // INFO HARGA
            // ==================================================

            Container(
              padding:
                  const EdgeInsets
                      .all(
                13,
              ),
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                  0xFFFFF4E9,
                ),
                borderRadius:
                    BorderRadius.circular(
                  12,
                ),
              ),
              child:
                  const Row(
                crossAxisAlignment:
                    CrossAxisAlignment
                        .start,
                children: [
                  Icon(
                    Icons
                        .info_outline,
                    size:
                        18,
                    color:
                        Color(
                      0xFFFF7A00,
                    ),
                  ),
                  SizedBox(
                    width:
                        8,
                  ),
                  Expanded(
                    child:
                        Text(
                      'Harga dan ketersediaan akan '
                      'dikonfirmasi oleh penyedia jasa.',
                      style:
                          TextStyle(
                        fontSize:
                            11,
                        height:
                            1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(
              height:
                  20,
            ),

            // ==================================================
            // TOMBOL
            // ==================================================

            SizedBox(
              width:
                  double.infinity,
              child:
                  ElevatedButton.icon(
                onPressed:
                    submitting
                        ? null
                        : _submit,
                icon:
                    submitting
                        ? const SizedBox(
                            width:
                                18,
                            height:
                                18,
                            child:
                                CircularProgressIndicator(
                              strokeWidth:
                                  2,
                              color:
                                  Colors.white,
                            ),
                          )
                        : Icon(
                            widget
                                    .langsungKeKeranjang
                                ? Icons
                                    .shopping_bag_outlined
                                : Icons
                                    .shopping_cart_outlined,
                          ),
                label:
                    Text(
                  submitting
                      ? 'Menyimpan...'
                      : widget
                              .langsungKeKeranjang
                          ? 'Pesan Sekarang'
                          : 'Tambahkan ke Keranjang',
                ),
                style:
                    ElevatedButton
                        .styleFrom(
                  backgroundColor:
                      const Color(
                    0xFFFF7A00,
                  ),
                  foregroundColor:
                      Colors.white,
                  padding:
                      const EdgeInsets
                          .symmetric(
                    vertical:
                        16,
                  ),
                  shape:
                      RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius
                            .circular(
                      14,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // FIELD
  // ============================================================

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = true,
    TextInputType? keyboard,
    int maxLines = 1,
  }) {
    return Padding(
      padding:
          const EdgeInsets
              .only(
        bottom:
            12,
      ),
      child:
          TextFormField(
        controller:
            controller,
        keyboardType:
            keyboard,
        maxLines:
            maxLines,
        validator:
            required
                ? (value) {
                    if (value ==
                            null ||
                        value
                            .trim()
                            .isEmpty) {
                      return '$label wajib diisi';
                    }

                    return null;
                  }
                : null,
        decoration:
            InputDecoration(
          labelText:
              label,
          filled:
              true,
          fillColor:
              Colors.white,
          border:
              OutlineInputBorder(
            borderRadius:
                BorderRadius
                    .circular(
              14,
            ),
            borderSide:
                BorderSide.none,
          ),
          enabledBorder:
              OutlineInputBorder(
            borderRadius:
                BorderRadius
                    .circular(
              14,
            ),
            borderSide:
                BorderSide(
              color:
                  Colors.grey.shade200,
            ),
          ),
          focusedBorder:
              OutlineInputBorder(
            borderRadius:
                BorderRadius
                    .circular(
              14,
            ),
            borderSide:
                const BorderSide(
              color:
                  Color(
                0xFFFF7A00,
              ),
              width:
                  1.5,
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // BUTTON TANGGAL
  // ============================================================

  Widget _dateButton() {
    return OutlinedButton.icon(
      onPressed:
          _pickDate,
      icon:
          const Icon(
        Icons
            .calendar_month_outlined,
      ),
      label:
          Text(
        tanggalAcara ==
                null
            ? 'Tanggal acara'
            : DateFormat(
                'd MMM y',
                'id_ID',
              ).format(
                tanggalAcara!,
              ),
        overflow:
            TextOverflow
                .ellipsis,
      ),
      style:
          OutlinedButton
              .styleFrom(
        padding:
            const EdgeInsets
                .symmetric(
          vertical:
              15,
        ),
        foregroundColor:
            const Color(
          0xFFFF7A00,
        ),
        side:
            BorderSide(
          color:
              Colors.grey.shade300,
        ),
        shape:
            RoundedRectangleBorder(
          borderRadius:
              BorderRadius
                  .circular(
            12,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // BUTTON JAM
  // ============================================================

  Widget _timeButton() {
    return OutlinedButton.icon(
      onPressed:
          _pickTime,
      icon:
          const Icon(
        Icons
            .schedule_outlined,
      ),
      label:
          Text(
        waktuAcara ==
                null
            ? 'Jam acara'
            : waktuAcara!
                .format(
                context,
              ),
        overflow:
            TextOverflow
                .ellipsis,
      ),
      style:
          OutlinedButton
              .styleFrom(
        padding:
            const EdgeInsets
                .symmetric(
          vertical:
              15,
        ),
        foregroundColor:
            const Color(
          0xFFFF7A00,
        ),
        side:
            BorderSide(
          color:
              Colors.grey.shade300,
        ),
        shape:
            RoundedRectangleBorder(
          borderRadius:
              BorderRadius
                  .circular(
            12,
          ),
        ),
      ),
    );
  }
}