-- ============================================================
-- RATING & REVIEW SYSTEM: PUBLIC READ & REALTIME SYNC (TOKOPEDIA STYLE)
-- ============================================================
--
-- 1. Kebijakan BACA PUBLIK (SELECT) untuk anon & authenticated
--    agar semua akun (Akun A, Akun B, Tamu) dapat melihat seluruh
--    ulasan dan rating rata-rata global yang sama.
-- 2. Kebijakan TULIS (INSERT) untuk authenticated dengan
--    isolasi hak akses: auth.uid() = user_id.
-- 3. Tabel profil publik (public.profiles) agar nama & avatar
--    dapat di-join secara publik tanpa membuka tabel auth.users.
-- 4. Publikasi Supabase Realtime agar ulasan baru langsung
--    muncul secara instan di layar pengguna lain tanpa reload manual.
-- ============================================================

-- ------------------------------------------------------------
-- 1. TABEL PROFIL PUBLIK (PROFILES)
-- ------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  user_name text,
  avatar_url text,
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
grant select on public.profiles to anon, authenticated;
grant insert, update on public.profiles to authenticated;

drop policy if exists "Public read profiles" on public.profiles;
create policy "Public read profiles"
  on public.profiles for select
  to anon, authenticated
  using (true);

drop policy if exists "Users can manage own profile" on public.profiles;
create policy "Users can manage own profile"
  on public.profiles for all
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- Sinkronisasi data user dari auth.users ke public.profiles
insert into public.profiles (id, user_name, avatar_url)
select 
  id,
  coalesce(
    nullif(btrim(raw_user_meta_data ->> 'nama'), ''),
    nullif(btrim(raw_user_meta_data ->> 'name'), ''),
    nullif(btrim(raw_user_meta_data ->> 'full_name'), ''),
    split_part(email, '@', 1)
  ) as user_name,
  coalesce(
    nullif(btrim(raw_user_meta_data ->> 'avatar_url'), ''),
    nullif(btrim(raw_user_meta_data ->> 'picture'), ''),
    ''
  ) as avatar_url
from auth.users
on conflict (id) do update set
  user_name = excluded.user_name,
  avatar_url = excluded.avatar_url,
  updated_at = now();

-- Trigger otomatis saat user baru daftar / update metadata
create or replace function public.handle_profile_user_sync()
returns trigger as $$
begin
  insert into public.profiles (id, user_name, avatar_url, updated_at)
  values (
    new.id,
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'nama'), ''),
      nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
      nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
      split_part(new.email, '@', 1)
    ),
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'avatar_url'), ''),
      nullif(btrim(new.raw_user_meta_data ->> 'picture'), ''),
      ''
    ),
    now()
  )
  on conflict (id) do update set
    user_name = excluded.user_name,
    avatar_url = excluded.avatar_url,
    updated_at = now();
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_sync_profile on auth.users;
create trigger on_auth_user_sync_profile
  after insert or update on auth.users
  for each row execute function public.handle_profile_user_sync();

-- ------------------------------------------------------------
-- 2. KOLOM TAMBAHAN PADA ULASAN (UNTUK DUKUNGAN LANGSUNG)
-- ------------------------------------------------------------
alter table public.ulasan_pesanan
  add column if not exists user_name text,
  add column if not exists avatar_url text;

alter table public.ulasan_booking
  add column if not exists user_name text,
  add column if not exists avatar_url text;

-- ------------------------------------------------------------
-- 3. KEBIJAKAN RLS: ULASAN_PESANAN
-- ------------------------------------------------------------
alter table public.ulasan_pesanan enable row level security;

grant select on public.ulasan_pesanan to anon, authenticated;
grant insert on public.ulasan_pesanan to authenticated;
grant update, delete on public.ulasan_pesanan to authenticated;

drop policy if exists "Semua orang membaca ulasan" on public.ulasan_pesanan;
drop policy if exists "Public read ulasan_pesanan" on public.ulasan_pesanan;
create policy "Semua orang membaca ulasan"
  on public.ulasan_pesanan for select
  to anon, authenticated
  using (true);

drop policy if exists "Pengguna menambahkan ulasan sendiri" on public.ulasan_pesanan;
drop policy if exists "Authenticated insert ulasan_pesanan" on public.ulasan_pesanan;
create policy "Pengguna menambahkan ulasan sendiri"
  on public.ulasan_pesanan for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Pengguna mengubah ulasan sendiri" on public.ulasan_pesanan;
create policy "Pengguna mengubah ulasan sendiri"
  on public.ulasan_pesanan for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- ------------------------------------------------------------
-- 4. KEBIJAKAN RLS: ULASAN_BOOKING
-- ------------------------------------------------------------
alter table public.ulasan_booking enable row level security;

grant select on public.ulasan_booking to anon, authenticated;
grant insert on public.ulasan_booking to authenticated;
grant update, delete on public.ulasan_booking to authenticated;

drop policy if exists "Semua orang membaca ulasan" on public.ulasan_booking;
drop policy if exists "Public read ulasan_booking" on public.ulasan_booking;
create policy "Semua orang membaca ulasan"
  on public.ulasan_booking for select
  to anon, authenticated
  using (true);

drop policy if exists "Pengguna menambahkan ulasan booking sendiri" on public.ulasan_booking;
drop policy if exists "Authenticated insert ulasan_booking" on public.ulasan_booking;
create policy "Pengguna menambahkan ulasan booking sendiri"
  on public.ulasan_booking for insert
  to authenticated
  with check (auth.uid() = user_id);

-- ------------------------------------------------------------
-- 5. REALTIME REPLICATION (INSTANT REFLECT ACROSS SESSIONS)
-- ------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin
      alter publication supabase_realtime add table public.ulasan_pesanan;
    exception when duplicate_object then
      null;
    end;
    begin
      alter publication supabase_realtime add table public.ulasan_booking;
    exception when duplicate_object then
      null;
    end;
  end if;
end $$;

-- Muat ulang skema PostgREST
notify pgrst, 'reload schema';

