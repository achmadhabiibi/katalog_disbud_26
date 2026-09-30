-- ============================================================
-- KURSUS & LATIHAN TARI (dikelola pengelola sanggar)
-- ============================================================
--
-- Tabel paket_kursus sudah dibaca halaman publik sanggar
-- (lib/screens/detail_sanggar_screen.dart), tetapi belum pernah
-- dibuat lewat migrasi. Migrasi ini:
--
--   1. Membuat paket_kursus bila belum ada. Bila sudah dibuat
--      manual di Supabase Dashboard, hanya kolom yang kurang yang
--      ditambahkan (data lama tidak diubah).
--   2. Menambah jadwal kelas: hari latihan, jam, dan nama pelatih.
--   3. RLS: pengelola sanggar mengelola kelas sanggarnya sendiri
--      (public.sanggar_kelolaan(), migrasi 20260929000000); tamu dan
--      pelanggan hanya melihat kelas yang aktif.
--
-- hari_latihan memakai nomor hari ISO: 1 = Senin ... 7 = Minggu.
-- Aman dijalankan berulang.
-- ============================================================

create table if not exists public.paket_kursus (
  id uuid primary key default gen_random_uuid(),
  sanggar_id uuid not null references public.sanggar (id) on delete cascade,
  nama_paket text not null check (char_length(btrim(nama_paket)) > 0),
  deskripsi text,
  pelatih text,
  hari_latihan smallint[] not null default '{}'
    check (hari_latihan <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[]),
  jam_mulai time,
  jam_selesai time,
  durasi_bulan integer not null default 1 check (durasi_bulan > 0),
  jumlah_pertemuan integer check (jumlah_pertemuan > 0),
  harga numeric(12, 0) not null default 0 check (harga >= 0),
  foto_url text,
  is_aktif boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint paket_kursus_jam_urut check (
    jam_mulai is null or jam_selesai is null or jam_selesai > jam_mulai
  )
);

-- Tabel lama (dibuat manual): lengkapi kolom yang belum ada.
alter table public.paket_kursus
  add column if not exists nama_paket text,
  add column if not exists deskripsi text,
  add column if not exists pelatih text,
  add column if not exists hari_latihan smallint[] not null default '{}',
  add column if not exists jam_mulai time,
  add column if not exists jam_selesai time,
  add column if not exists durasi_bulan integer not null default 1,
  add column if not exists jumlah_pertemuan integer,
  add column if not exists harga numeric(12, 0) not null default 0,
  add column if not exists foto_url text,
  add column if not exists is_aktif boolean not null default true,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create index if not exists paket_kursus_sanggar_idx
  on public.paket_kursus (sanggar_id);

-- ------------------------------------------------------------
-- updated_at otomatis
-- ------------------------------------------------------------

create or replace function public.sentuh_paket_kursus()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists sentuh_paket_kursus on public.paket_kursus;
create trigger sentuh_paket_kursus
before update on public.paket_kursus
for each row execute function public.sentuh_paket_kursus();

-- ------------------------------------------------------------
-- RLS
-- ------------------------------------------------------------

alter table public.paket_kursus enable row level security;

grant select on public.paket_kursus to anon, authenticated;
grant insert, update, delete on public.paket_kursus to authenticated;

-- Menggantikan kebijakan umum dari 20260929000200_akses_tamu_katalog
-- (using (true)) supaya kelas yang disembunyikan pengelola tidak
-- terbaca publik.
drop policy if exists "Tamu dapat melihat katalog" on public.paket_kursus;

drop policy if exists "Publik melihat kursus aktif" on public.paket_kursus;
create policy "Publik melihat kursus aktif"
on public.paket_kursus for select to anon, authenticated
using (is_aktif);

drop policy if exists "Pengelola mengelola kursus" on public.paket_kursus;
create policy "Pengelola mengelola kursus"
on public.paket_kursus for all to authenticated
using (sanggar_id in (select public.sanggar_kelolaan()))
with check (sanggar_id in (select public.sanggar_kelolaan()));
