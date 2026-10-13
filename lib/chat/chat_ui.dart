import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';
import '../widgets/gambar_jaringan.dart';
import '../l10n/localized_text.dart';

// ============================================================
// KOMPONEN BERSAMA CHAT
// ============================================================

/// Foto profil bulat; tanpa foto tampil inisial di atas warna aksen.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    super.key,
    required this.nama,
    this.fotoUrl,
    this.ukuran = 48,
  });

  final String nama;
  final String? fotoUrl;
  final double ukuran;

  String get _inisial {
    final kata = nama
        .trim()
        .split(RegExp(r'\s+'))
        .where((k) => k.isNotEmpty)
        .toList();
    if (kata.isEmpty) return '?';
    final huruf = kata.length == 1
        ? kata.first.substring(0, 1)
        : '${kata.first[0]}${kata.last[0]}';
    return huruf.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final inisial = Container(
      width: ukuran,
      height: ukuran,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.orangeTint,
        shape: BoxShape.circle,
      ),
      child: Text(
        _inisial,
        style: TextStyle(
          fontSize: ukuran * 0.34,
          fontWeight: FontWeight.w800,
          color: AppColors.orangeDeep,
          letterSpacing: 0.5,
        ),
      ),
    );

    final url = fotoUrl?.trim() ?? '';
    if (url.isEmpty) return inisial;

    return ClipOval(
      child: SizedBox.square(
        dimension: ukuran,
        child: GambarJaringan(
          url,
          lebarTampil: ukuran,
          tinggiTampil: ukuran,
          saatGagal: inisial,
        ),
      ),
    );
  }
}

DateTime? waktuChat(dynamic nilai) =>
    nilai == null ? null : DateTime.tryParse(nilai.toString())?.toLocal();

bool hariSama(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Waktu ringkas di kotak masuk: 14:02, Kemarin, Senin, 3 Sep.
String waktuDaftarChat(DateTime waktu) {
  final sekarang = DateTime.now();
  final hariIni = DateTime(sekarang.year, sekarang.month, sekarang.day);
  final hari = DateTime(waktu.year, waktu.month, waktu.day);
  final selisih = hariIni.difference(hari).inDays;

  if (selisih == 0) return DateFormat('HH:mm').format(waktu);
  if (selisih == 1) return tr('Kemarin', 'Yesterday');
  if (selisih < 7) return DateFormat('EEEE', lokalTanggal).format(waktu);
  if (waktu.year == sekarang.year) {
    return DateFormat('d MMM', lokalTanggal).format(waktu);
  }
  return DateFormat('d MMM y', lokalTanggal).format(waktu);
}

/// Pratinjau satu baris di kotak masuk. Null bila percakapan baru
/// dibuka dan belum berisi pesan.
String? pratinjauChat(Map<String, dynamic> percakapan, String peranSaya) {
  final pesan = percakapan['pesan_terakhir']
      ?.toString()
      .replaceAll(RegExp(r'\s*\n\s*'), ' ')
      .trim();
  if (pesan == null || pesan.isEmpty) return null;
  final dariSaya = percakapan['pengirim_terakhir'] == peranSaya;
  return '${dariSaya ? tr('Kamu: ', 'You: ') : ''}$pesan';
}

/// Pemisah hari di ruang chat.
String labelHariChat(DateTime waktu) {
  final sekarang = DateTime.now();
  if (hariSama(waktu, sekarang)) return tr('Hari ini', 'Today');
  if (hariSama(waktu, sekarang.subtract(const Duration(days: 1)))) {
    return tr('Kemarin', 'Yesterday');
  }
  return DateFormat('EEEE, d MMMM y', lokalTanggal).format(waktu);
}
