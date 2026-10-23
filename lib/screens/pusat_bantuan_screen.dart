import 'package:flutter/material.dart';

import '../auth/auth_guard.dart';
import '../l10n/localized_text.dart';
import '../services/whatsapp_helper.dart';
import '../theme/app_theme.dart';
import 'riwayat_pesanan_screen.dart';

// ============================================================
// PUSAT BANTUAN
// ============================================================
//
// Dibuka dari Pengaturan > Pusat Bantuan, Detail Pesanan > Bantuan &
// Aksi, dan tombol FAQ di lembar Kontak Kami ([bukaPusatBantuan]).
//
//   1. Sapaan + pintasan "Cek Status Pesanan".
//   2. FAQ: Grade A & B, cara pesan & diskusi, pembayaran, pembatalan,
//      penyelesaian & ulasan. Isinya mengikuti alur aplikasi yang
//      sebenarnya (Checkout, Detail Pesanan, migrasi batalkan_pesanan).
//   3. Bilah bawah tetap: "Hubungi Kami via WhatsApp".
//
// Lembar Kontak Kami ([bukaKontakKami], ikon headset di Profil):
// WhatsApp Layanan Pelanggan + pintasan ke halaman ini.
// ============================================================

/// WhatsApp Layanan Pelanggan Katalog Disbud.
const _nomorWaAdmin = '6281286458884';
const _pesanWaAdmin = 'Halo Admin Katalog Disbud, saya butuh bantuan';

/// Hijau WhatsApp: tombol langsung dikenali sebagai WhatsApp.
const _hijauWa = Color(0xFF1FA855);

Future<void> bukaPusatBantuan(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute<void>(builder: (_) => const PusatBantuanScreen()),
);

/// Buka chat WhatsApp admin dengan pesan pembuka terisi. WhatsApp tidak
/// terpasang / gagal dibuka: beri tahu lewat SnackBar.
Future<void> hubungiAdminWhatsApp(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final berhasil = await WhatsAppHelper.open(
    nomor: _nomorWaAdmin,
    pesan: _pesanWaAdmin,
  );
  if (!berhasil) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'WhatsApp tidak dapat dibuka. Hubungi +62 812-8645-8884.',
            'WhatsApp could not be opened. Contact +62 812-8645-8884.',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Lembar "Butuh bantuan langsung?": WhatsApp admin (utama) dan Pusat
/// Bantuan / FAQ (kedua).
Future<void> bukaKontakKami(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.orangeTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.headset_mic_outlined,
                  color: AppColors.orangeDeep,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr('Butuh bantuan langsung?', 'Need help right away?'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Tim Layanan Pelanggan Katalog Disbud siap membantu kamu '
                    'seputar pemesanan, pembayaran, atau kendala acara.',
                'The Katalog Disbud Customer Service team is ready to help '
                    'with bookings, payments, or event issues.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.55,
                color: AppColors.inkSoft,
              ),
            ),
            const SizedBox(height: 22),
            _TombolWhatsApp(
              label: tr('Chat via WhatsApp', 'Chat via WhatsApp'),
              onPressed: () {
                Navigator.pop(sheetContext);
                hubungiAdminWhatsApp(context);
              },
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  bukaPusatBantuan(context);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.orangeDeep,
                  side: const BorderSide(color: AppColors.orange),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.help_outline_rounded, size: 20),
                label: Text(
                  tr('Lihat Pusat Bantuan (FAQ)', 'View Help Center (FAQ)'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PusatBantuanScreen extends StatelessWidget {
  const PusatBantuanScreen({super.key});

  Future<void> _cekPesanan(BuildContext context) async {
    if (!await pastikanLogin(
      context,
      alasan: tr(
        'Masuk untuk memantau pesananmu.',
        'Sign in to track your orders.',
      ),
    )) {
      return;
    }
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const RiwayatPesananScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          tr('Pusat Bantuan', 'Help Center'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _sapaan(context),
          const SizedBox(height: 22),
          Text(
            tr(
              'Pertanyaan yang Sering Ditanyakan',
              'Frequently Asked Questions',
            ),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 10),
          _Faq(
            icon: Icons.workspace_premium_outlined,
            judul: tr('Perbedaan Grade A & Grade B', 'Grade A vs Grade B'),
            terbuka: true,
            isi: const _IsiGrade(),
          ),
          _Faq(
            icon: Icons.chat_bubble_outline_rounded,
            judul: tr('Cara Pemesanan & Diskusi', 'How to Book & Discuss'),
            isi: _Langkah(
              pembuka: tr(
                'Pesan seniman buat acaramu semudah belanja online, beneran! '
                    'Cuma butuh beberapa langkah:',
                'Booking artists for your event is as easy as online '
                    'shopping. Just a few steps:',
              ),
              langkah: [
                tr(
                  'Jelajahi tab Sanggar atau Pemusik. Intip foto, video '
                      'penampilan, paket, dan ulasan dari pemesan sebelumnya.',
                  'Browse the Studios or Musicians tab. Check out photos, '
                      'performance videos, packages and reviews from past '
                      'customers.',
                ),
                tr(
                  'Masih bingung pilih konsep? Langsung tekan Chat di halaman '
                      'sanggar buat ngobrol bareng pengelolanya: tanya tema '
                      'tarian, durasi, sampai kebutuhan panggung. Pemusik bisa '
                      'dihubungi lewat WhatsApp.',
                  'Not sure about the concept yet? Tap Chat on the studio '
                      'page to talk with its manager about dance themes, '
                      'duration or stage needs. Musicians can be reached via '
                      'WhatsApp.',
                ),
                tr(
                  'Pilih paket, tentukan tanggal, jam, dan lokasi acara, lalu '
                      'masukkan ke keranjang.',
                  'Choose a package, set the event date, time and location, '
                      'then add it to your cart.',
                ),
                tr(
                  'Checkout dan pilih cara bayar: Transfer Bank atau Bayar di '
                      'Tempat. Beres!',
                  'Check out and pick a payment method: Bank Transfer or Pay '
                      'on Site. Done!',
                ),
                tr(
                  'Pantau statusnya kapan aja di Profil > Transaksi. Kamu juga '
                      'dapat notifikasi begitu pesanan disetujui.',
                  'Track the status anytime in Profile > Transactions. You '
                      'also get a notification once the order is approved.',
                ),
              ],
            ),
          ),
          _Faq(
            icon: Icons.payments_outlined,
            judul: tr('Cara Pembayaran', 'Payment Methods'),
            isi: _Paragraf([
              tr(
                'Transfer Bank: tanya nomor rekening ke sanggar/pemusik lewat '
                    'chat, transfer sesuai Total Tagihan, lalu unggah bukti '
                    'transfernya di Detail Pesanan.',
                'Bank Transfer: ask the studio/musician for their bank '
                    'account via chat, transfer the Total Bill, then upload '
                    'the receipt in Order Details.',
              ),
              tr(
                'Bayar di Tempat: siapkan uang tunai dan bayar langsung ke '
                    'pihak sanggar/pemusik saat acara.',
                'Pay on Site: have cash ready and pay the studio/musician '
                    'directly at the event.',
              ),
            ]),
          ),
          _Faq(
            icon: Icons.cancel_outlined,
            judul: tr('Bisakah pesanan dibatalkan?', 'Can I cancel an order?'),
            isi: _Paragraf([
              tr(
                'Bisa, selama pembayaran belum dikonfirmasi dan sanggar belum '
                    'memutuskan pesananmu. Buka Detail Pesanan lalu pilih '
                    'Batalkan Pesanan.',
                'Yes, as long as the payment has not been confirmed and the '
                    'studio has not decided on your order. Open Order Details '
                    'and choose Cancel Order.',
              ),
              tr(
                'Kalau pesanan sudah diproses, hubungi sanggar/pemusik lewat '
                    'chat untuk membicarakannya.',
                'If the order is already being processed, chat with the '
                    'studio/musician to discuss it.',
              ),
            ]),
          ),
          _Faq(
            icon: Icons.rate_review_outlined,
            judul: tr(
              'Kapan pesanan selesai & bagaimana memberi ulasan?',
              'When is an order completed & how do I review?',
            ),
            isi: _Paragraf([
              tr(
                'Pesanan selesai otomatis beberapa jam setelah acara dimulai, '
                    'atau tekan Selesaikan Pesanan sendiri begitu acara '
                    'berlangsung.',
                'Orders complete automatically a few hours after the event '
                    'starts, or tap Complete Order yourself once the event is '
                    'underway.',
              ),
              tr(
                'Setelah itu kasih bintang, cerita singkat, plus foto atau '
                    'video penampilan. Ulasanmu bantu seniman lokal makin '
                    'dikenal!',
                'Then leave stars, a short story, plus photos or videos of '
                    'the performance. Your review helps local artists get '
                    'discovered!',
              ),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: _barKontak(context),
    );
  }

  /// Bilah bawah tetap: tetap terlihat sepanjang FAQ digulir.
  Widget _barKontak(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F1F1A16),
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Masih butuh bantuan?', 'Still need help?'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 8),
              _TombolWhatsApp(
                label: tr(
                  'Hubungi Kami via WhatsApp',
                  'Contact Us via WhatsApp',
                ),
                onPressed: () => hubungiAdminWhatsApp(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sapaan(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.orangeTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.support_agent,
                  color: AppColors.orangeDeep,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tr('Halo, ada yang bisa dibantu?', 'Hi, how can we help?'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tr(
              'Cari jawabannya di bawah ini, atau cek langsung perkembangan '
                  'pesananmu.',
              'Find answers below, or check on your orders right away.',
            ),
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => _cekPesanan(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.orangeDeep,
              side: const BorderSide(color: AppColors.orange),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.receipt_long_outlined, size: 20),
            label: Text(tr('Cek Status Pesanan', 'Check Order Status')),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// KOMPONEN
// ============================================================

/// Tombol utama hijau WhatsApp (lembar Kontak Kami & bilah bawah).
class _TombolWhatsApp extends StatelessWidget {
  const _TombolWhatsApp({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _hijauWa,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        icon: const Icon(Icons.chat_rounded, size: 20),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// Satu pertanyaan FAQ yang bisa dibuka-tutup.
class _Faq extends StatelessWidget {
  const _Faq({
    required this.icon,
    required this.judul,
    required this.isi,
    this.terbuka = false,
  });

  final IconData icon;
  final String judul;
  final Widget isi;
  final bool terbuka;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: terbuka,
        leading: Icon(icon, color: AppColors.orange),
        title: Text(
          judul,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        iconColor: AppColors.orangeDeep,
        collapsedIconColor: AppColors.muted,
        // Garis bawaan ExpansionTile saat terbuka tidak dipakai.
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [isi],
      ),
    );
  }
}

/// Isi FAQ Grade: kartu Grade A dan Grade B, lalu tips filter grade.
class _IsiGrade extends StatelessWidget {
  const _IsiGrade();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KartuGrade(
          grade: 'A',
          judul: tr('Panggung besar', 'Big stage'),
          isi: tr(
            'Pengalaman tampil di event skala besar & internasional. Pilihan '
                'tepat untuk acara besar yang butuh performa spektakuler dan '
                'personel lengkap.',
            'Experienced at large-scale & international events. The right '
                'pick for big occasions that need a spectacular performance '
                'and a full crew.',
          ),
          warna: AppColors.orangeDeep,
          latar: AppColors.orangeTint,
        ),
        const SizedBox(height: 10),
        _KartuGrade(
          grade: 'B',
          judul: tr('Hangat & fleksibel', 'Warm & flexible'),
          isi: tr(
            'Sangat cocok untuk acara syukuran, pernikahan, atau gathering '
                'dengan konsep hangat dan bajet fleksibel. Kualitas tetap '
                'terkurasi resmi.',
            'Perfect for thanksgiving gatherings, weddings or get-togethers '
                'with a warm concept and a flexible budget. Quality is still '
                'officially curated.',
          ),
          warna: AppColors.blue,
          latar: const Color(0xFFEAF1F0),
        ),
        const SizedBox(height: 12),
        Text(
          tr(
            'Tips: saring sanggar berdasarkan grade lewat chip Grade A / B di '
                'tab Sanggar.',
            'Tip: filter studios by grade with the Grade A / B chips on the '
                'Studios tab.',
          ),
          style: const TextStyle(
            fontSize: 12,
            height: 1.45,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }
}

class _KartuGrade extends StatelessWidget {
  const _KartuGrade({
    required this.grade,
    required this.judul,
    required this.isi,
    required this.warna,
    required this.latar,
  });

  final String grade;
  final String judul;
  final String isi;
  final Color warna;
  final Color latar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: warna,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              grade,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Grade $grade · $judul',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: warna,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isi,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Langkah bernomor dengan kalimat pembuka.
class _Langkah extends StatelessWidget {
  const _Langkah({required this.pembuka, required this.langkah});

  final String pembuka;
  final List<String> langkah;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(pembuka, style: _Paragraf.gaya),
        const SizedBox(height: 10),
        for (final (i, teks) in langkah.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.orangeTint,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.orangeDeep,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(teks, style: _Paragraf.gaya)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Beberapa paragraf pendek.
class _Paragraf extends StatelessWidget {
  const _Paragraf(this.paragraf);

  final List<String> paragraf;

  static const gaya = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: AppColors.inkSoft,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, teks) in paragraf.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          Text(teks, style: gaya),
        ],
      ],
    );
  }
}
