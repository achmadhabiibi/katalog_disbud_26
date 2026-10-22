-- ============================================================
-- DAFTAR AKUN SANGGAR: INFORMASI PENDAFTAR / PIC
-- ============================================================
--
-- Formulir Pendaftaran Sanggar (SanggarClaimScreen) kini meminta
-- identitas penanggung jawab sebelum Dokumen Profil diunggah:
--
--   pic_nama     Nama lengkap pendaftar / PIC        (wajib di aplikasi)
--   pic_telepon  Nomor WhatsApp / telepon            (wajib di aplikasi)
--   pic_jabatan  Jabatan di sanggar, mis. Ketua Sanggar, Pengurus,
--                Anggota                             (opsional)
--
-- Ditampilkan ke Admin Pusat di Verifikasi Daftar Akun Sanggar.
-- Kolom boleh null: pengajuan lama dibuat sebelum kolom ini ada.
-- Kebijakan RLS & trigger jaga_pengajuan_sanggar tidak berubah (trigger
-- tidak menyentuh kolom ini; pengaju hanya bisa INSERT miliknya sendiri).
--
-- Prasyarat: 20261012000000_pengajuan_sanggar. Aman dijalankan berulang.
-- ============================================================

alter table public.pengajuan_sanggar
  add column if not exists pic_nama text,
  add column if not exists pic_telepon text,
  add column if not exists pic_jabatan text;

alter table public.pengajuan_sanggar
  drop constraint if exists pengajuan_sanggar_pic_panjang;
alter table public.pengajuan_sanggar
  add constraint pengajuan_sanggar_pic_panjang check (
    char_length(coalesce(pic_nama, '')) <= 120
    and char_length(coalesce(pic_telepon, '')) <= 30
    and char_length(coalesce(pic_jabatan, '')) <= 60
  );

-- PostgREST memuat ulang skema agar kolom baru langsung bisa dipakai.
notify pgrst, 'reload schema';
