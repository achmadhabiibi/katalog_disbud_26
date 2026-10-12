-- ============================================================
-- KLAIM SANGGAR (PENGAJUAN PENGELOLA LEWAT DOKUMEN PROFIL)
-- ============================================================
--
-- Akun pribadi (email pelanggan biasa) mengklaim sanggar yang sudah
-- ada di katalog dengan mengunggah satu Dokumen Profil Sanggar (PDF
-- atau gambar: wilayah, tagline, deskripsi, daftar tarian). Admin
-- Pusat memeriksa dokumen lalu menyetujui atau menolak.
--
--   pengajuan_sanggar      satu baris per pengajuan; status
--                          'pending' -> 'approved' / 'rejected'
--   bucket dokumen_sanggar privat; '<user_id>/<waktu>.<ext>'
--   putuskan_pengajuan_sanggar(p_id, p_setuju, p_alasan)
--                          hanya Admin Pusat (adalah_admin)
--
-- Disetujui = akun ditautkan sebagai pengelola sanggar itu: baris
-- user_roles (role 'sanggar', sanggar_id). Peran 'sanggar' adalah
-- peran "Admin Sanggar" di aplikasi ini: semua kebijakan RLS
-- pengelola (sanggar_kelolaan) dan rute login ke Dashboard Sanggar
-- (AuthService.cekPengelolaSanggar / ruteAwal) memakai nilai itu.
--
-- Pengaju tidak bisa mengubah status sendiri: tidak ada kebijakan
-- UPDATE/DELETE, dan trigger memaksa nilai awal yang aman.
--
-- Prasyarat: migrasi 20260929000000 (user_roles.sanggar_id) dan
-- 20261006000100 (adalah_admin). Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Tabel pengajuan
-- ------------------------------------------------------------

create table if not exists public.pengajuan_sanggar (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  sanggar_id uuid not null references public.sanggar (id) on delete cascade,
  -- Path storage di bucket dokumen_sanggar (bukan URL publik).
  dokumen_url text not null,
  nama_dokumen text,
  catatan text,
  -- Diisi trigger dari token login, untuk ditampilkan ke admin.
  pemohon_email text,
  pemohon_nama text,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  alasan_penolakan text,
  diputuskan_oleh uuid references auth.users (id) on delete set null,
  diputuskan_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists pengajuan_sanggar_status_idx
  on public.pengajuan_sanggar (status, created_at desc);
create index if not exists pengajuan_sanggar_user_idx
  on public.pengajuan_sanggar (user_id, created_at desc);

-- Satu pengajuan menunggu per akun per sanggar (kirim ulang setelah
-- ditolak tetap boleh).
create unique index if not exists pengajuan_sanggar_satu_pending
  on public.pengajuan_sanggar (user_id, sanggar_id)
  where status = 'pending';

-- Nilai awal dipaksa server: pengaju tidak bisa mengirim pengajuan
-- yang sudah "approved" atau atas nama akun lain.
create or replace function public.jaga_pengajuan_sanggar()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_meta jsonb := coalesce(auth.jwt() -> 'user_metadata', '{}'::jsonb);
begin
  new.user_id := auth.uid();
  new.status := 'pending';
  new.alasan_penolakan := null;
  new.diputuskan_oleh := null;
  new.diputuskan_at := null;
  new.created_at := now();
  new.pemohon_email := nullif(lower(coalesce(auth.jwt() ->> 'email', '')), '');
  new.pemohon_nama := coalesce(
    nullif(trim(v_meta ->> 'full_name'), ''),
    nullif(trim(v_meta ->> 'nama'), ''),
    nullif(trim(v_meta ->> 'name'), '')
  );
  return new;
end;
$$;

drop trigger if exists jaga_pengajuan_sanggar on public.pengajuan_sanggar;
create trigger jaga_pengajuan_sanggar
before insert on public.pengajuan_sanggar
for each row execute function public.jaga_pengajuan_sanggar();

alter table public.pengajuan_sanggar enable row level security;

revoke all on public.pengajuan_sanggar from anon;
grant select, insert on public.pengajuan_sanggar to authenticated;

drop policy if exists "Pengaju & admin membaca pengajuan sanggar"
  on public.pengajuan_sanggar;
create policy "Pengaju & admin membaca pengajuan sanggar"
on public.pengajuan_sanggar for select to authenticated
using (user_id = auth.uid() or public.adalah_admin());

-- Akun pribadi saja (bukan admin), dokumen di folder akunnya sendiri.
drop policy if exists "Akun pribadi mengajukan klaim sanggar"
  on public.pengajuan_sanggar;
create policy "Akun pribadi mengajukan klaim sanggar"
on public.pengajuan_sanggar for insert to authenticated
with check (
  user_id = auth.uid()
  and not public.adalah_admin()
  and split_part(dokumen_url, '/', 1) = auth.uid()::text
);

-- ------------------------------------------------------------
-- 2. Bucket dokumen_sanggar (privat)
-- ------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'dokumen_sanggar',
  'dokumen_sanggar',
  false,
  10 * 1024 * 1024,
  array['application/pdf', 'image/jpeg', 'image/png']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Pemilik mengunggah dokumen sanggar" on storage.objects;
create policy "Pemilik mengunggah dokumen sanggar"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'dokumen_sanggar'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Pemilik & admin membaca dokumen sanggar" on storage.objects;
create policy "Pemilik & admin membaca dokumen sanggar"
on storage.objects for select to authenticated
using (
  bucket_id = 'dokumen_sanggar'
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.adalah_admin()
  )
);

-- Pengaju boleh menghapus berkasnya sendiri (unggahan yang gagal
-- tersimpan sebagai pengajuan); admin boleh merapikan.
drop policy if exists "Pemilik & admin menghapus dokumen sanggar" on storage.objects;
create policy "Pemilik & admin menghapus dokumen sanggar"
on storage.objects for delete to authenticated
using (
  bucket_id = 'dokumen_sanggar'
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.adalah_admin()
  )
);

-- ------------------------------------------------------------
-- 3. Keputusan Admin Pusat
-- ------------------------------------------------------------

create or replace function public.putuskan_pengajuan_sanggar(
  p_id uuid,
  p_setuju boolean,
  p_alasan text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.pengajuan_sanggar;
begin
  if not public.adalah_admin() then
    raise exception 'Hanya Admin Pusat yang dapat memverifikasi pengajuan.'
      using errcode = '42501';
  end if;

  select * into v
  from public.pengajuan_sanggar
  where id = p_id
  for update;

  if not found then
    raise exception 'Pengajuan tidak ditemukan.' using errcode = 'P0002';
  end if;
  if v.status <> 'pending' then
    raise exception 'Pengajuan ini sudah diputuskan (%).', v.status
      using errcode = 'P0001';
  end if;

  if not p_setuju then
    if coalesce(trim(p_alasan), '') = '' then
      raise exception 'Alasan penolakan wajib diisi.' using errcode = '22023';
    end if;
    update public.pengajuan_sanggar
    set status = 'rejected',
        alasan_penolakan = trim(p_alasan),
        diputuskan_oleh = auth.uid(),
        diputuskan_at = now()
    where id = p_id;
    return 'rejected';
  end if;

  -- Tautkan akun sebagai pengelola (Admin Sanggar) sanggar ini. Satu
  -- akun mengelola satu sanggar: peran 'sanggar' yang sudah ada
  -- dipindahkan ke sanggar baru.
  update public.user_roles
  set sanggar_id = v.sanggar_id
  where user_id = v.user_id and role = 'sanggar';

  if not found then
    begin
      insert into public.user_roles (user_id, role, sanggar_id)
      values (v.user_id, 'sanggar', v.sanggar_id);
    exception when unique_violation then
      -- user_roles dibuat lewat Dashboard dan bisa unik per user_id:
      -- ubah baris peran lain (bukan admin) menjadi pengelola.
      update public.user_roles
      set role = 'sanggar', sanggar_id = v.sanggar_id
      where user_id = v.user_id and role <> 'admin';
    end;
  end if;

  update public.pengajuan_sanggar
  set status = 'approved',
      alasan_penolakan = null,
      diputuskan_oleh = auth.uid(),
      diputuskan_at = now()
  where id = p_id;

  -- Pengajuan lain akun ini yang masih menunggu tidak berlaku lagi.
  update public.pengajuan_sanggar
  set status = 'rejected',
      alasan_penolakan = 'Akun sudah ditautkan ke sanggar lain.',
      diputuskan_oleh = auth.uid(),
      diputuskan_at = now()
  where user_id = v.user_id and status = 'pending' and id <> p_id;

  return 'approved';
end;
$$;

revoke all on function public.putuskan_pengajuan_sanggar(uuid, boolean, text)
  from public, anon;
grant execute on function public.putuskan_pengajuan_sanggar(uuid, boolean, text)
  to authenticated;
