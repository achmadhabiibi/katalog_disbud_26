-- ============================================================
-- "TERJUAL X" SANGGAR / PEMUSIK / KOMUNITAS (REAL-TIME, PUBLIK)
-- ============================================================
--
-- Halaman detail sanggar & pemusik menampilkan jumlah pesanan yang
-- selesai ("Terjual 24") untuk setiap pengunjung, tamu maupun akun
-- mana pun, seperti Tokopedia.
--
-- pesanan_item / pesanan_group / booking_sanggar dilindungi RLS:
-- pengunjung hanya bisa membaca pesanannya sendiri, dan Realtime
-- postgres_changes ikut RLS. Karena itu:
--   1. jumlah_terjual(p_id): security definer, hanya mengembalikan
--      angka (tanpa data pesanan). Dipanggil aplikasi lewat RPC
--      (SanggarService / PemusikService.getSoldQuantityCount).
--   2. terjual_penyedia: satu baris per penyedia berisi angka yang
--      sama, dapat dibaca publik dan masuk publikasi
--      supabase_realtime. Trigger pada tabel pesanan menghitung ulang
--      setiap kali pesanan dibuat, berubah status, atau dihapus,
--      sehingga halaman detail menerima angka baru secara real-time.
--
-- Terjual = item pesanan yang selesai (status item atau status
-- pesanan_group 'selesai'/'completed'; item yang ditolak sanggar
-- tidak dihitung) + booking_sanggar lama berstatus 'completed'/'selesai'.
-- id sanggar, pemusik, dan komunitas sama-sama uuid, jadi satu p_id
-- dicocokkan ke ketiga kolom penyedia.
--
-- Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Hitung jumlah terjual
-- ------------------------------------------------------------

create index if not exists pesanan_item_sanggar_id_idx
  on public.pesanan_item (sanggar_id);
create index if not exists pesanan_item_pemusik_id_idx
  on public.pesanan_item (pemusik_id);
create index if not exists pesanan_item_komunitas_id_idx
  on public.pesanan_item (komunitas_id);

create or replace function public.jumlah_terjual(p_id uuid)
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_pesanan integer := 0;
  v_booking integer := 0;
begin
  if p_id is null then
    return 0;
  end if;

  select count(*) into v_pesanan
  from public.pesanan_item pi
  left join public.pesanan_group pg on pg.id = pi.pesanan_group_id
  where (pi.sanggar_id = p_id or pi.pemusik_id = p_id or pi.komunitas_id = p_id)
    and lower(coalesce(pi.status::text, '')) <> 'ditolak'
    and (
      lower(coalesce(pi.status::text, '')) in ('selesai', 'completed')
      or lower(coalesce(pg.status::text, '')) in ('selesai', 'completed')
    );

  -- Tabel booking lama (dibuat manual di Dashboard): dibaca dinamis
  -- agar fungsi tetap jalan bila tabelnya tidak ada.
  if to_regclass('public.booking_sanggar') is not null then
    execute $q$
      select count(*) from public.booking_sanggar
      where sanggar_id::text = $1
        and lower(coalesce(status::text, '')) in ('selesai', 'completed')
    $q$
    into v_booking
    using p_id::text;
  end if;

  return v_pesanan + v_booking;
end;
$$;

revoke all on function public.jumlah_terjual(uuid) from public;
grant execute on function public.jumlah_terjual(uuid) to anon, authenticated;

-- ------------------------------------------------------------
-- 2. Tabel publik untuk Realtime
-- ------------------------------------------------------------

create table if not exists public.terjual_penyedia (
  penyedia_id uuid primary key,
  jumlah integer not null default 0,
  diperbarui_at timestamptz not null default now()
);

alter table public.terjual_penyedia enable row level security;

-- Hanya trigger (security definer) yang menulis.
revoke all on public.terjual_penyedia from anon, authenticated;
grant select on public.terjual_penyedia to anon, authenticated;

drop policy if exists "Semua orang membaca jumlah terjual"
  on public.terjual_penyedia;
create policy "Semua orang membaca jumlah terjual"
on public.terjual_penyedia for select
to anon, authenticated
using (true);

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'terjual_penyedia'
  ) then
    alter publication supabase_realtime add table public.terjual_penyedia;
  end if;
end
$$;

-- ------------------------------------------------------------
-- 3. Hitung ulang untuk penyedia yang terdampak
-- ------------------------------------------------------------

create or replace function public._segarkan_terjual(p_ids uuid[])
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.terjual_penyedia as t (penyedia_id, jumlah, diperbarui_at)
  select u.id, public.jumlah_terjual(u.id), now()
  from (select distinct id from unnest(p_ids) as x(id) where id is not null) u
  on conflict (penyedia_id) do update
    set jumlah = excluded.jumlah, diperbarui_at = excluded.diperbarui_at
    -- Angka tidak berubah: tidak ada event Realtime.
    where t.jumlah is distinct from excluded.jumlah;
exception when others then
  -- Penghitung tidak boleh menggagalkan checkout / perubahan status.
  raise warning 'terjual_penyedia tidak diperbarui: %', sqlerrm;
end;
$$;

revoke all on function public._segarkan_terjual(uuid[])
  from public, anon, authenticated;

-- pesanan_item: pesanan baru, status berubah, atau dihapus.
create or replace function public.terjual_dari_pesanan_item()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ids uuid[] := '{}';
begin
  if tg_op in ('UPDATE', 'DELETE') then
    v_ids := v_ids || array[old.sanggar_id, old.pemusik_id, old.komunitas_id];
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    v_ids := v_ids || array[new.sanggar_id, new.pemusik_id, new.komunitas_id];
  end if;
  perform public._segarkan_terjual(v_ids);
  return null;
end;
$$;

drop trigger if exists terjual_pesanan_item_trigger on public.pesanan_item;
create trigger terjual_pesanan_item_trigger
after insert or delete
  or update of status, sanggar_id, pemusik_id, komunitas_id
on public.pesanan_item
for each row execute function public.terjual_dari_pesanan_item();

-- pesanan_group: selesaikan_pesanan mengubah status group lebih dulu,
-- dan status item bisa gagal ikut berubah (lihat migrasi
-- 20260930000600), jadi status group juga dipantau.
create or replace function public.terjual_dari_pesanan_group()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._segarkan_terjual(array(
    select unnest(array[pi.sanggar_id, pi.pemusik_id, pi.komunitas_id])
    from public.pesanan_item pi
    where pi.pesanan_group_id = new.id
  ));
  return null;
end;
$$;

drop trigger if exists terjual_pesanan_group_trigger on public.pesanan_group;
create trigger terjual_pesanan_group_trigger
after update of status on public.pesanan_group
for each row
when (old.status is distinct from new.status)
execute function public.terjual_dari_pesanan_group();

-- booking_sanggar (lama), bila ada.
create or replace function public.terjual_dari_booking_sanggar()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ids uuid[] := '{}';
begin
  if tg_op in ('UPDATE', 'DELETE') then
    v_ids := v_ids || nullif(old.sanggar_id::text, '')::uuid;
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    v_ids := v_ids || nullif(new.sanggar_id::text, '')::uuid;
  end if;
  perform public._segarkan_terjual(v_ids);
  return null;
end;
$$;

do $$
begin
  if to_regclass('public.booking_sanggar') is null then
    raise notice 'Lewati: tabel booking_sanggar belum ada';
    return;
  end if;
  drop trigger if exists terjual_booking_sanggar_trigger
    on public.booking_sanggar;
  create trigger terjual_booking_sanggar_trigger
  after insert or delete or update of status, sanggar_id
  on public.booking_sanggar
  for each row execute function public.terjual_dari_booking_sanggar();
end
$$;

-- ------------------------------------------------------------
-- 4. Isi awal dari pesanan yang sudah ada
-- ------------------------------------------------------------

do $$
declare
  v_ids uuid[];
  v_booking uuid[] := '{}';
begin
  select coalesce(array_agg(distinct x.id), '{}') into v_ids
  from public.pesanan_item pi,
       unnest(array[pi.sanggar_id, pi.pemusik_id, pi.komunitas_id]) as x(id)
  where x.id is not null;

  if to_regclass('public.booking_sanggar') is not null then
    execute $q$
      select coalesce(array_agg(distinct nullif(sanggar_id::text, '')::uuid), '{}')
      from public.booking_sanggar
      where sanggar_id is not null
    $q$
    into v_booking;
  end if;

  perform public._segarkan_terjual(v_ids || v_booking);
end
$$;
