-- ============================================================
-- REALTIME KURSUS & LATIHAN UNTUK DASHBOARD SANGGAR
-- ============================================================
--
-- Bagian "Kursus & Latihan" di dashboard pengelola
-- (lib/pengelola/kursus_dashboard.dart) memakai
--   supabase.from('paket_kursus').stream(primaryKey: ['id'])
--          .eq('sanggar_id', ...)
-- Supaya kelas baru / yang diubah (termasuk dari perangkat lain)
-- langsung muncul, paket_kursus perlu masuk publikasi
-- supabase_realtime. Realtime tetap tunduk pada RLS (migrasi
-- 20260930000000_kursus_sanggar.sql).
--
-- Tanpa migrasi ini daftar tetap tampil (dimuat saat dibuka dan
-- setelah tambah/ubah/hapus), hanya tidak diperbarui otomatis.
--
-- Aman dijalankan berulang.
-- ============================================================

do $$
begin
  if to_regclass('public.paket_kursus') is null then
    raise notice 'Lewati: tabel paket_kursus belum ada';
    return;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'paket_kursus'
  ) then
    alter publication supabase_realtime add table public.paket_kursus;
  end if;
end
$$;
