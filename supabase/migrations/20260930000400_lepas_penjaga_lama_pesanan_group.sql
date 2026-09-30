-- ============================================================
-- LEPAS PENJAGA LAMA pesanan_group, PASANG PENJAGA BARU
-- ============================================================
--
-- Migrasi 20260930000300 menghapus trigger bernama
-- enforce_pesanan_group_update, padahal itu nama FUNGSI-nya. Trigger
-- lamanya bernama pesanan_group_before_update, sehingga penjaga lama
-- masih aktif dan "Setujui Pesanan" tetap ditolak dengan pesan
-- "pesanan sudah tidak bisa diubah oleh pelanggan".
--
-- Migrasi ini:
--   1. menghapus trigger pesanan_group_before_update, dan trigger lain
--      apa pun yang masih memakai fungsi penjaga lama;
--   2. menghapus fungsi enforce_pesanan_group_update();
--   3. memperbarui jaga_pesanan_group(): RPC resmi, admin Dinas, dan
--      pengelola sanggar pemilik pesanan diizinkan; pelanggan tetap
--      dibatasi;
--   4. memasang trigger jaga_pesanan_group_trigger (BEFORE UPDATE).
--
-- Bergantung pada RPC dari migrasi 20260930000200 (yang memanggil
-- public._penjaga_pesanan). Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Lepas semua trigger penjaga lama
-- ------------------------------------------------------------

drop trigger if exists pesanan_group_before_update on public.pesanan_group;
drop trigger if exists enforce_pesanan_group_update on public.pesanan_group;
-- Trigger dari migrasi 20260930000300 (diganti nama di langkah 4).
drop trigger if exists jaga_pesanan_group on public.pesanan_group;

-- Trigger lain (nama apa pun, tabel apa pun di public) yang masih
-- menjalankan fungsi penjaga lama atau fungsi lain berpesan sama.
do $$
declare
  r record;
begin
  for r in
    select c.relname as tabel, t.tgname as trigger
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal
      and c.relnamespace = 'public'::regnamespace
      and p.proname <> 'jaga_pesanan_group'
      and (
        p.proname = 'enforce_pesanan_group_update'
        or p.prosrc ilike '%tidak bisa diubah oleh pelanggan%'
      )
  loop
    execute format('drop trigger if exists %I on public.%I', r.trigger, r.tabel);
    raise notice 'Trigger lama dilepas: %.%', r.tabel, r.trigger;
  end loop;
end
$$;

-- ------------------------------------------------------------
-- 2. Hapus fungsi penjaga lama
-- ------------------------------------------------------------

drop function if exists public.enforce_pesanan_group_update();

-- ------------------------------------------------------------
-- Penanda "perubahan resmi" (dipasang RPC, bukan klien)
-- ------------------------------------------------------------

create or replace function public._penjaga_pesanan(p_aktif boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Berlaku hanya sampai akhir transaksi (satu panggilan RPC).
  perform set_config(
    'app.lewati_penjaga_pesanan',
    case when p_aktif then '' else '1' end,
    true
  );
end;
$$;

revoke all on function public._penjaga_pesanan(boolean)
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- 3. Penjaga baru
-- ------------------------------------------------------------

create or replace function public.jaga_pesanan_group()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- RPC resmi (putuskan_pesanan_sanggar, selesaikan_pesanan): sudah
  -- memeriksa wewenangnya sendiri sebelum memasang penanda ini.
  if coalesce(current_setting('app.lewati_penjaga_pesanan', true), '') = '1' then
    return new;
  end if;

  -- Tanpa sesi pengguna: SQL editor, service role, webhook.
  if auth.uid() is null then
    return new;
  end if;

  -- Admin Dinas.
  if exists (
       select 1 from public.user_roles
       where user_id = auth.uid() and role = 'admin'
     )
     or lower(coalesce(auth.jwt() ->> 'email', ''))
        = 'magangdinaskebudayaan@gmail.com' then
    return new;
  end if;

  -- Pengelola sanggar yang punya item di pesanan ini.
  if exists (
       select 1
       from public.pesanan_item pi
       where pi.pesanan_group_id = old.id
         and pi.sanggar_id in (select public.sanggar_kelolaan())
     ) then
    return new;
  end if;

  -- Selebihnya (pelanggan): hanya sebelum pesanan diproses, atau saat
  -- bukti transfer ditolak admin (unggah ulang).
  if lower(coalesce(old.status::text, ''))
       not in ('menunggu_pembayaran', 'ditolak') then
    raise exception 'pesanan sudah tidak bisa diubah oleh pelanggan';
  end if;

  return new;
end;
$$;

-- ------------------------------------------------------------
-- 4. Pasang trigger baru
-- ------------------------------------------------------------

drop trigger if exists jaga_pesanan_group_trigger on public.pesanan_group;
create trigger jaga_pesanan_group_trigger
before update on public.pesanan_group
for each row execute function public.jaga_pesanan_group();

-- ------------------------------------------------------------
-- Periksa hasil: trigger yang kini terpasang di tabel pesanan
-- ------------------------------------------------------------

do $$
declare
  r record;
begin
  for r in
    select c.relname as tabel, t.tgname as trigger, p.proname as fungsi
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal
      and c.relnamespace = 'public'::regnamespace
      and c.relname in ('pesanan_group', 'pesanan_item')
    order by 1, 2
  loop
    raise notice 'Terpasang: %.% -> %()', r.tabel, r.trigger, r.fungsi;
  end loop;
end
$$;
