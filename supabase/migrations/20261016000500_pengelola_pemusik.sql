-- ============================================================
-- PENGELOLA PEMUSIK (Admin Pemusik)
-- ============================================================
--
-- Akun pengelola pemusik = user Supabase Auth biasa + baris
-- user_roles (role = 'pemusik', pemusik_id = pemusik yang dikelola).
-- Dari Dashboard Pemusik (lib/pengelola/dashboard_pemusik_screen.dart)
-- akun ini mengubah profilnya sendiri (edit_pemusik_screen.dart) serta
-- karya & jasanya (kelola_produk_pemusik_screen.dart). Semua izin tulis
-- di bawah dibatasi ke pemusik milik akun itu.
--
-- Kebijakan di sini hanya MENAMBAH izin untuk pengelola; kebijakan
-- admin / publik yang sudah ada tidak diubah.
--
-- Menautkan akun (setelah user dibuat di Authentication -> Add user):
--   insert into public.user_roles (user_id, role, pemusik_id)
--   select u.id, 'pemusik', p.id
--   from auth.users u, public.pemusik p
--   where lower(u.email) = '<email akun>' and p.nama_musisi = '<nama>';
--
-- Kolom profil & karya dari migrasi 20261016000100-0400 diulang
-- (if not exists) agar form admin selalu punya kolomnya.
-- Aman dijalankan berulang.
-- ============================================================

alter table public.pemusik
  add column if not exists organisasi text,
  add column if not exists link_facebook text,
  add column if not exists link_tiktok text,
  add column if not exists link_dokumentasi text,
  add column if not exists pengalaman_berkesenian text[],
  add column if not exists pengalaman_berkesenian_en text[];

alter table public.pemusik_karya
  add column if not exists tahun_karya smallint;

alter table public.user_roles
  add column if not exists pemusik_id uuid references public.pemusik (id) on delete cascade;

-- ------------------------------------------------------------
-- Helper (security definer: tidak terkena RLS, aman dipakai di
-- dalam kebijakan tanpa risiko rekursi).
-- ------------------------------------------------------------

create or replace function public.pemusik_kelolaan()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select r.pemusik_id
  from public.user_roles r
  where r.user_id = auth.uid()
    and r.role = 'pemusik'
    and r.pemusik_id is not null
$$;

-- Dipanggil aplikasi setelah login untuk menentukan dashboard.
create or replace function public.pemusik_kelolaan_saya()
returns table (id uuid, nama_musisi text)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.nama_musisi::text
  from public.pemusik p
  where p.id in (select public.pemusik_kelolaan())
$$;

revoke all on function public.pemusik_kelolaan() from public, anon;
revoke all on function public.pemusik_kelolaan_saya() from public, anon;
grant execute on function public.pemusik_kelolaan() to authenticated;
grant execute on function public.pemusik_kelolaan_saya() to authenticated;

-- ------------------------------------------------------------
-- Profil pemusik
-- ------------------------------------------------------------

drop policy if exists "Pengelola membaca pemusiknya" on public.pemusik;
create policy "Pengelola membaca pemusiknya"
on public.pemusik for select to authenticated
using (id in (select public.pemusik_kelolaan()));

drop policy if exists "Pengelola mengubah pemusiknya" on public.pemusik;
create policy "Pengelola mengubah pemusiknya"
on public.pemusik for update to authenticated
using (id in (select public.pemusik_kelolaan()))
with check (id in (select public.pemusik_kelolaan()));

-- ------------------------------------------------------------
-- Karya & jasa
-- ------------------------------------------------------------

drop policy if exists "Pengelola mengelola karya pemusik" on public.pemusik_karya;
create policy "Pengelola mengelola karya pemusik"
on public.pemusik_karya for all to authenticated
using (pemusik_id in (select public.pemusik_kelolaan()))
with check (pemusik_id in (select public.pemusik_kelolaan()));

-- ------------------------------------------------------------
-- Foto sampul karya: path <pemusik_id>/karya/<waktu>.jpg
-- ------------------------------------------------------------

drop policy if exists "Pengelola mengelola pemusik-media" on storage.objects;
create policy "Pengelola mengelola pemusik-media"
on storage.objects for all to authenticated
using (
  bucket_id = 'pemusik-media'
  and (storage.foldername(name))[1] in (
    select id::text from public.pemusik_kelolaan() as id
  )
)
with check (
  bucket_id = 'pemusik-media'
  and (storage.foldername(name))[1] in (
    select id::text from public.pemusik_kelolaan() as id
  )
);
