-- ============================================================
-- PENJAGA pesanan_group: IZINKAN KEPUTUSAN SANGGAR & ADMIN
-- ============================================================
--
-- Trigger enforce_pesanan_group_update (dibuat manual di Dashboard)
-- menolak SETIAP update saat old.status <> 'menunggu_pembayaran'
-- dengan pesan "pesanan sudah tidak bisa diubah oleh pelanggan".
-- Akibatnya RPC putuskan_pesanan_sanggar ikut ditolak: begitu
-- pengelola menekan "Setujui Pesanan", update status pesanan_group
-- dianggap perubahan oleh pelanggan.
--
-- Migrasi ini mengganti trigger itu dengan penjaga yang aturannya
-- sama untuk pelanggan, tetapi tidak berlaku untuk:
--   1. RPC resmi (putuskan_pesanan_sanggar, selesaikan_pesanan), yang
--      sudah memeriksa wewenangnya sendiri lalu memasang penanda
--      transaksi lewat public._penjaga_pesanan(false);
--   2. admin Dinas (user_roles.role = 'admin' atau email admin utama);
--   3. akses tanpa sesi pengguna (SQL editor, service role, webhook).
--
-- Pelanggan tetap hanya boleh mengubah pesanannya saat masih
-- 'menunggu_pembayaran', ditambah 'ditolak' supaya unggah ulang bukti
-- transfer setelah ditolak admin (fitur aplikasi) tidak ikut terblokir.
--
-- Cara sebelumnya (mematikan trigger lewat session_replication_role,
-- migrasi 20260930000200) diganti penanda transaksi: tidak butuh hak
-- khusus dan hanya memengaruhi penjaga ini.
--
-- Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- Penanda "perubahan resmi" (dipanggil RPC, bukan klien)
-- ------------------------------------------------------------
-- Nama & tanda tangan fungsi tetap, jadi RPC dari migrasi
-- 20260930000200 langsung memakainya tanpa dibuat ulang.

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
-- Penjaga baru
-- ------------------------------------------------------------

create or replace function public.jaga_pesanan_group()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- 1. Perubahan oleh RPC resmi.
  if coalesce(current_setting('app.lewati_penjaga_pesanan', true), '') = '1' then
    return new;
  end if;

  -- 3. Tanpa sesi pengguna: SQL editor, service role, webhook.
  if auth.uid() is null then
    return new;
  end if;

  -- 2. Admin Dinas.
  if exists (
       select 1 from public.user_roles
       where user_id = auth.uid() and role = 'admin'
     )
     or lower(coalesce(auth.jwt() ->> 'email', ''))
        = 'magangdinaskebudayaan@gmail.com' then
    return new;
  end if;

  -- Selebihnya (pelanggan): hanya sebelum pesanan diproses.
  if lower(coalesce(old.status::text, ''))
       not in ('menunggu_pembayaran', 'ditolak') then
    raise exception 'pesanan sudah tidak bisa diubah oleh pelanggan';
  end if;

  return new;
end;
$$;

drop trigger if exists enforce_pesanan_group_update on public.pesanan_group;
drop trigger if exists jaga_pesanan_group on public.pesanan_group;
create trigger jaga_pesanan_group
before update on public.pesanan_group
for each row execute function public.jaga_pesanan_group();

-- ------------------------------------------------------------
-- DIAGNOSA: trigger lain yang masih bisa memblokir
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
      and c.relname in ('pesanan_item', 'pesanan_group')
      and p.proname <> 'jaga_pesanan_group'
      and p.prosrc ilike '%tidak bisa diubah%'
  loop
    raise warning 'Masih ada penjaga lama: %.% (fungsi %). Kirim nama ini.',
      r.tabel, r.trigger, r.fungsi;
  end loop;
  raise notice 'Penjaga pesanan_group diperbarui.';
end
$$;
