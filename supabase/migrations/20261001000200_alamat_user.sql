-- ============================================================
-- DAFTAR ALAMAT ACARA PELANGGAN
-- ============================================================
--
-- Lokasi acara yang disimpan pelanggan (gedung, rumah, lapangan,
-- ...), dikelola dari Profil > Alamat & Lokasi dan dipilih saat
-- Checkout (lib/screens/daftar_alamat_screen.dart).
--
-- * Setiap baris milik satu pengguna (user_id = auth.uid()); RLS
--   hanya mengizinkan pemiliknya membaca dan mengubah.
-- * Paling banyak satu alamat utama per pengguna; alamat utama
--   menjadi cadangan lokasi di Checkout.
-- * latitude/longitude terisi bila titik dipilih di peta
--   (ditampilkan sebagai "Titik peta terverifikasi").
--
-- Aman dijalankan berulang.
-- ============================================================

create table if not exists public.alamat_user (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  label text not null default 'Lainnya'
    check (char_length(btrim(label)) between 1 and 40),
  nama_penanggung_jawab text not null
    check (char_length(btrim(nama_penanggung_jawab)) > 0),
  nomor_hp text not null check (char_length(btrim(nomor_hp)) >= 8),
  alamat text not null check (char_length(btrim(alamat)) > 0),
  patokan text,
  latitude double precision check (latitude between -90 and 90),
  longitude double precision check (longitude between -180 and 180),
  is_utama boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint alamat_user_titik_lengkap check (
    (latitude is null) = (longitude is null)
  )
);

create index if not exists alamat_user_user_idx
  on public.alamat_user (user_id, created_at desc);

create unique index if not exists alamat_user_satu_utama
  on public.alamat_user (user_id)
  where is_utama;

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

create or replace function public.jadikan_alamat_utama(p_id uuid)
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
  set is_utama = false
  where user_id = auth.uid() and is_utama and id <> p_id;

  update public.alamat_user
  set is_utama = true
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

drop policy if exists "Pemilik mengelola alamatnya" on public.alamat_user;
create policy "Pemilik mengelola alamatnya"
on public.alamat_user for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

-- Muat ulang cache skema PostgREST agar tabel baru langsung dikenali.
notify pgrst, 'reload schema';
