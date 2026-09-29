-- ============================================================
-- REALTIME PESANAN UNTUK DASHBOARD PENGELOLA
-- ============================================================
--
-- Dashboard pengelola sanggar mendengarkan:
--   pesanan_item   INSERT/UPDATE dengan filter sanggar_id  -> pesanan baru
--   pesanan_group  UPDATE (bukti transfer, konfirmasi admin)
-- Realtime tetap tunduk pada RLS: pengelola hanya menerima baris yang
-- boleh ia baca (kebijakan dari 20260929000000_pengelola_sanggar.sql).
--
-- Aman dijalankan berulang.
-- ============================================================

do $$
declare
  nama text;
begin
  foreach nama in array array['pesanan_item', 'pesanan_group'] loop
    if to_regclass('public.' || nama) is null then
      continue;
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = nama
    ) then
      execute format(
        'alter publication supabase_realtime add table public.%I',
        nama
      );
    end if;
  end loop;
end
$$;
