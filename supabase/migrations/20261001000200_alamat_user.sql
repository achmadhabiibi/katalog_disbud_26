-- ============================================================
-- DAFTAR ALAMAT ACARA PELANGGAN
-- ============================================================
--
-- Lokasi acara yang disimpan pelanggan (gedung, rumah, lapangan,
-- ...), dikelola dari Profil > Alamat & Lokasi dan dipilih saat
-- Checkout (lib/screens/daftar_alamat_screen.dart).
--
-- Kolom: label, nama_penanggung_jawab, nomor_hp, alamat_lengkap,
-- catatan_lokasi (patokan), latitude/longitude (titik peta),
-- is_primary (alamat utama, paling banyak satu per pengguna).
--
-- Aman dijalankan berulang, dan juga menyesuaikan tabel yang sudah
-- dibuat lebih dulu:
--   * versi awal migrasi ini (kolom alamat / patokan / is_utama)
--     -> kolomnya diganti nama;
--   * dibuat manual di SQL Editor tanpa default user_id -> user_id
--     diberi default auth.uid() supaya insert dari aplikasi lolos RLS.
-- ============================================================

create table if not exists public.alamat_user (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  label varchar(50) not null default 'Gedung Acara',
  nama_penanggung_jawab varchar(100),
  nomor_hp varchar(20),
  alamat_lengkap text not null,
  catatan_lokasi text,Please ensure automatic address auto-fill from Profile to Checkout across both Sanggar and Pemusik flows:

1. **Profile to Checkout Fallback Logic**:
   - Query the default/primary address from Supabase (`alamat_user` table where `user_id = auth.uid()` AND `is_primary = true`).
   - If the user did not specify a venue location during the "Pesan Paket" selection step, automatically set the Checkout page's "Lokasi Acara" to this primary Profile address.

2. **State Sync & Realtime UI Update**:
   - When returning to Checkout after selecting or adding a new address in "Daftar Alamat" / Profile, update the Checkout location state instantly without requiring a page refresh.
   - Maintain a clean, luxury card layout for the autofilled address with a simple "Ubah" text action button.
  latitude double precision,
  longitude double precision,
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------
-- Penyesuaian tabel yang sudah ada
-- ------------------------------------------------------------

do $$
declare
  ganti record;
begin
  for ganti in
    select * from (values
      ('alamat', 'alamat_lengkap'),
      ('patokan', 'catatan_lokasi'),
      ('is_utama', 'is_primary')
    ) as v(lama, baru)
  loop
    if exists (
      select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'alamat_user'
        and column_name = ganti.lama
    ) and not exists (
      select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'alamat_user'
        and column_name = ganti.baru
    ) then
      execute format(
        'alter table public.alamat_user rename column %I to %I',
        ganti.lama, ganti.baru
      );
    end if;
  end loop;
end
$$;

alter table public.alamat_user
  add column if not exists label varchar(50) not null default 'Gedung Acara',
  add column if not exists nama_penanggung_jawab varchar(100),
  add column if not exists nomor_hp varchar(20),
  add column if not exists alamat_lengkap text,
  add column if not exists catatan_lokasi text,
  add column if not exists latitude double precision,
  add column if not exists longitude double precision,
  add column if not exists is_primary boolean not null default false,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

-- Insert dari aplikasi tidak mengirim user_id; RLS memeriksa
-- user_id = auth.uid(), jadi kolom ini wajib berdefault auth.uid().
alter table public.alamat_user alter column user_id set default auth.uid();
alter table public.alamat_user alter column is_primary set default false;

create index if not exists alamat_user_user_idx
  on public.alamat_user (user_id, created_at desc);

drop index if exists public.alamat_user_satu_utama;
create unique index if not exists alamat_user_satu_primary
  on public.alamat_user (user_id)
  where is_primary;

-- ------------------------------------------------------------
-- updated_at otomatis
-- ------------------------------------------------------------

create or replace function public.sentuh_alamat_user()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists sentuh_alamat_user on public.alamat_user;
create trigger sentuh_alamat_user
before update on public.alamat_user
for each row execute function public.sentuh_alamat_user();

-- ------------------------------------------------------------
-- Jadikan alamat utama (atomik: lepas utama lama, pasang baru)
-- ------------------------------------------------------------

drop function if exists public.jadikan_alamat_utama(uuid);
create function public.jadikan_alamat_utama(p_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  if not exists (
    select 1 from public.alamat_user
    where id = p_id and user_id = auth.uid()
  ) then
    raise exception 'Alamat tidak ditemukan';
  end if;

  update public.alamat_user
  set is_primary = false
  where user_id = auth.uid() and is_primary and id <> p_id;

  update public.alamat_user
  set is_primary = true
  where id = p_id and user_id = auth.uid();
end;
$$;

revoke all on function public.jadikan_alamat_utama(uuid) from public, anon;
grant execute on function public.jadikan_alamat_utama(uuid) to authenticated;

-- ------------------------------------------------------------
-- RLS: hanya pemilik
-- ------------------------------------------------------------

alter table public.alamat_user enable row level security;

revoke all on public.alamat_user from anon;
grant select, insert, update, delete on public.alamat_user to authenticated;

-- Kebijakan dari SQL manual (tanpa WITH CHECK) diganti yang lengkap.
drop policy if exists "Users can manage own addresses" on public.alamat_user;
drop policy if exists "Pemilik mengelola alamatnya" on public.alamat_user;
create policy "Pemilik mengelola alamatnya"
on public.alamat_user for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

-- Muat ulang cache skema PostgREST agar tabel baru langsung dikenali.
notify pgrst, 'reload schema';
