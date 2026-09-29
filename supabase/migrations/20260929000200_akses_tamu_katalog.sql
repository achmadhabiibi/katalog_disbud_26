-- ============================================================
-- AKSES TAMU KE KATALOG
-- ============================================================
--
-- Aplikasi kini bisa dijelajahi tanpa login (lihat
-- lib/auth/auth_guard.dart). Tanpa login, query Supabase berjalan
-- sebagai role `anon`. Bila kebijakan RLS katalog hanya mengizinkan
-- `authenticated`, tamu akan melihat daftar kosong.
--
-- Migrasi ini hanya MENAMBAH izin baca (SELECT) untuk tamu pada
-- tabel katalog publik. Tabel milik pengguna (keranjang, pesanan,
-- booking, favorit, user_roles) TIDAK dibuka.
--
-- Tabel yang belum ada dilewati, dan aman dijalankan berulang.
-- Tabel yang RLS-nya nonaktif sudah bisa dibaca siapa pun; kebijakan
-- ini tidak mengubah apa-apa di sana.
-- ============================================================

do $$
declare
  nama text;
begin
  foreach nama in array array[
    'sanggar',
    'sanggar_karya',
    'sanggar_karya_foto',
    'sanggar_foto',
    'sanggar_prestasi',
    'paket_sanggar',
    'paket_kursus',
    'jadwal_sanggar',
    'pemusik',
    'pemusik_karya',
    'pemusik_foto',
    'komunitas_pemusik',
    'ulasan_pesanan',
    'ulasan_booking'
  ]
  loop
    if to_regclass('public.' || nama) is null then
      raise notice 'Lewati %, tabel tidak ada', nama;
      continue;
    end if;

    execute format(
      'drop policy if exists "Tamu dapat melihat katalog" on public.%I',
      nama
    );
    execute format(
      'create policy "Tamu dapat melihat katalog" on public.%I '
      'for select to anon using (true)',
      nama
    );
  end loop;
end
$$;
