-- ============================================================
-- ULASAN BISA DIBACA SEMUA PENGUNJUNG
-- ============================================================
--
-- Gejala: setiap akun melihat daftar ulasan & rata-rata rating yang
-- berbeda di halaman sanggar/pemusik, dan tamu tidak melihat ulasan
-- sama sekali. Aplikasi sudah membaca ulasan per penyedia
-- (sanggar_id / pemusik_id / komunitas_id, lihat
-- lib/services/ulasan_publik_service.dart), tetapi kebijakan RLS
-- tabel ulasan hanya mengizinkan penulisnya membaca barisnya sendiri.
--
-- Migrasi ini menambah kebijakan BACA untuk semua orang (anon &
-- authenticated) pada tabel ulasan. Kebijakan tulis (insert/update/
-- delete hanya oleh pemilik) TIDAK diubah, dan status RLS tabel
-- tidak disentuh.
--
-- Foto/video ulasan: bucket ulasan-media (migrasi 20261001000100)
-- dan bucket lama bukti_transfer sudah publik, sehingga URL publiknya
-- terbuka untuk semua; kebijakan baca ulasan-media dipastikan ulang
-- di bawah.
--
-- Aman dijalankan berulang.
-- ============================================================

do $$
declare
  nama text;
begin
  foreach nama in array array['ulasan_pesanan', 'ulasan_booking'] loop
    if to_regclass('public.' || nama) is null then
      raise notice 'Lewati %, tabel tidak ada', nama;
      continue;
    end if;

    execute format('grant select on public.%I to anon, authenticated', nama);

    execute format(
      'drop policy if exists "Semua orang membaca ulasan" on public.%I',
      nama
    );
    execute format(
      'create policy "Semua orang membaca ulasan" on public.%I '
      'for select to anon, authenticated using (true)',
      nama
    );
  end loop;
end
$$;

-- ------------------------------------------------------------
-- Media ulasan: bucket publik + baca publik (dipastikan ulang)
-- ------------------------------------------------------------

update storage.buckets set public = true where id = 'ulasan-media';

drop policy if exists "Publik dapat melihat media ulasan" on storage.objects;
create policy "Publik dapat melihat media ulasan"
on storage.objects for select
using (bucket_id = 'ulasan-media');

-- Muat ulang cache skema PostgREST.
notify pgrst, 'reload schema';
