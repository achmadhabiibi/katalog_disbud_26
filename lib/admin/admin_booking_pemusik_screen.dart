import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminBookingPemusikScreen extends StatefulWidget {
  const AdminBookingPemusikScreen({super.key});

  @override
  State<AdminBookingPemusikScreen> createState() =>
      _AdminBookingPemusikScreenState();
}

class _AdminBookingPemusikScreenState extends State<AdminBookingPemusikScreen> {
  final supabase = Supabase.instance.client;
  static const orange = Color(0xFFFF7A00);
  static const background = Color(0xFFFFFAF4);

  bool loading = true;
  List<Map<String, dynamic>> bookings = [];

  @override
  void initState() {
    super.initState();
    loadBookings();
  }

  Future<void> loadBookings() async {
    if (!mounted) return;
    setState(() => loading = true);
    try {
      final data = await supabase
          .from('pesanan_item')
          .select('''
            id,
            user_id,
            pemusik_id,
            pemusik_karya_id,
            harga,
            nama_pemesan,
            nomor_telepon,
            tanggal_acara,
            waktu_acara,
            lokasi_acara,
            catatan,
            status,
            created_at,
            pemusik:pemusik_id (id, nama_musisi, nama_panggung),
            karya:pemusik_karya_id (id, judul_karya, instrumen)
          ''')
          .not('pemusik_id', 'is', null)
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        bookings = List<Map<String, dynamic>>.from(data);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      _snack(
        tr(
          'Gagal memuat pemesanan pemusik: ${pesanGalatUmum(e)}',
          'Failed to load musician bookings: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<void> updateStatus(Map<String, dynamic> booking, String status) async {
    try {
      await supabase
          .from('pesanan_item')
          .update({'status': status})
          .eq('id', booking['id']);
      if (!mounted) return;
      _snack(tr('Status pemesanan diperbarui.', 'Booking status updated.'));
      await loadBookings();
    } catch (e) {
      if (!mounted) return;
      _snack(
        tr(
          'Gagal memperbarui status: ${pesanGalatUmum(e)}',
          'Failed to update status: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  Future<void> deleteBooking(Map<String, dynamic> booking) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Hapus pemesanan?', 'Delete booking?')),
        content: Text(
          tr(
            'Data pemesanan ini akan dihapus.',
            'This booking data will be deleted.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await supabase.from('pesanan_item').delete().eq('id', booking['id']);
      if (!mounted) return;
      _snack(
        tr('Pemesanan berhasil dihapus.', 'Booking deleted successfully.'),
      );
      await loadBookings();
    } catch (e) {
      if (!mounted) return;
      _snack(
        tr(
          'Gagal menghapus pemesanan: ${pesanGalatUmum(e)}',
          'Failed to delete booking: ${pesanGalatUmum(e)}',
        ),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        title: Text(
          tr('Pemesanan Pemusik', 'Musician Bookings'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: orange))
          : RefreshIndicator(
              onRefresh: loadBookings,
              child: bookings.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 180),
                        Center(
                          child: Text(
                            tr(
                              'Belum ada pemesanan pemusik.',
                              'No musician bookings yet.',
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: bookings.length,
                      itemBuilder: (_, index) => _bookingCard(bookings[index]),
                    ),
            ),
    );
  }

  Widget _bookingCard(Map<String, dynamic> b) {
    final pemusik = Map<String, dynamic>.from(b['pemusik'] ?? {});
    final karya = Map<String, dynamic>.from(b['karya'] ?? {});
    final harga = _toDouble(b['harga']);
    final status = b['status']?.toString() ?? 'pending';
    final tanggal = b['tanggal_acara']?.toString();
    final waktu = b['waktu_acara']?.toString();
    final created = DateTime.tryParse(b['created_at']?.toString() ?? '');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    pemusik['nama_musisi']?.toString() ??
                        tr('Pemusik', 'Musician'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                _status(status),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              karya['judul_karya']?.toString() ??
                  tr('Jasa musik', 'Music service'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (_arrayToString(karya['instrumen']).isNotEmpty)
              Text(
                _arrayToString(karya['instrumen']),
                style: TextStyle(color: Colors.grey.shade600),
              ),
            const Divider(height: 22),
            _row(tr('Pemesan', 'Booker'), b['nama_pemesan']?.toString() ?? '-'),
            _row(tr('Telepon', 'Phone'), b['nomor_telepon']?.toString() ?? '-'),
            _row(tr('Tanggal', 'Date'), tanggal ?? '-'),
            _row(tr('Waktu', 'Time'), waktu ?? '-'),
            _row(
              tr('Lokasi', 'Location'),
              b['lokasi_acara']?.toString() ?? '-',
            ),
            _row(tr('Harga', 'Price'), _formatRupiah(harga)),
            if ((b['catatan']?.toString() ?? '').trim().isNotEmpty)
              _row(tr('Catatan', 'Notes'), b['catatan'].toString()),
            if (created != null)
              _row(
                tr('Dibuat', 'Created'),
                DateFormat('dd/MM/yyyy HH:mm').format(created.toLocal()),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _chooseStatus(b),
                    child: Text(tr('Ubah Status', 'Change Status')),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => deleteBooking(b),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: Text(tr('Hapus', 'Delete')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseStatus(Map<String, dynamic> booking) async {
    const statuses = ['pending', 'diterima', 'ditolak', 'selesai'];
    final current = booking['status']?.toString() ?? 'pending';
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Status pemesanan', 'Booking status')),
        children: statuses
            .map(
              (status) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, status),
                child: Row(
                  children: [
                    Expanded(child: Text(status)),
                    if (status == current)
                      Text(
                        tr('Saat ini', 'Current'),
                        style: const TextStyle(
                          color: orange,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
    if (selected != null && selected != current) {
      await updateStatus(booking, selected);
    }
  }

  Widget _status(String status) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: status == 'diterima'
            ? Colors.green.withValues(alpha: .1)
            : status == 'ditolak'
            ? Colors.red.withValues(alpha: .1)
            : Colors.orange.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 78,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5))),
        ],
      ),
    );
  }

  List<String> _arrayToList(dynamic value) {
    if (value == null) return [];
    if (value is List) {
      return value
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
    }
    return value
        .toString()
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  String _arrayToString(dynamic value) => _arrayToList(value).join(', ');

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '.')) ?? 0;
  }

  String _formatRupiah(num value) {
    final chars = value.round().toString().split('').reversed.toList();
    final out = <String>[];
    for (var i = 0; i < chars.length; i++) {
      if (i > 0 && i % 3 == 0) out.add('.');
      out.add(chars[i]);
    }
    return 'Rp ${out.reversed.join()}';
  }

  void _snack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red : null,
      ),
    );
  }
}
