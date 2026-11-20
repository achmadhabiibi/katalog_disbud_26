# katalog_disbud

Aplikasi katalog seni budaya dan pemesanan jasa pertunjukan untuk **Dinas Kebudayaan DKI Jakarta**, dibangun menggunakan **Flutter** dengan backend **Supabase** untuk kebutuhan *mobile* (Android) dan web.

## Fitur Utama

- **Eksplorasi Katalog:** Penelusuran dan penyaringan data **Sanggar Tari**, **Pemusik**, dan **Komunitas Musik** beserta detail profil, galeri foto, karya/paket, dan video pertunjukan.
- **Alur Pemesanan Jasa (`Pesan Jasa`):** Pemilihan paket/layanan, penentuan tanggal dan lokasi acara, keranjang belanja, *checkout*, unggah bukti pembayaran, serta pemantauan status pesanan (termasuk aturan kedaluwarsa otomatis untuk pesanan yang melewati batas waktu/jadwal).
- **Komunikasi & Kontak:** Percakapan langsung di dalam aplikasi (*In-App Chat*) dengan dukungan tautan kontak **WhatsApp** sebagai opsi terpisah.
- **Registrasi & Verifikasi Mitra:** Pengajuan akun pengelola Sanggar atau Pemusik, halaman ruang tunggu verifikasi, serta dashboard pengelolaan sesuai peran (*Pelanggan*, *Pengelola Sanggar*, *Pemusik*, dan *Admin Pusat*).

## Teknologi yang Digunakan

- **Frontend:** Flutter, Dart
- **Backend & Database:** Supabase (Auth, PostgreSQL, Row-Level Security / RPC / Trigger, Storage, Realtime)
- **Web Hosting:** Vercel

## Menjalankan Proyek Secara Lokal

1. *Clone* repositori ini:
   ```bash
   git clone <url-repository-anda>
   cd katalog_disbud_26
