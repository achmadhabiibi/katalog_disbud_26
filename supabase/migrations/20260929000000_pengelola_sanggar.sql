-- ============================================================
-- PENGELOLA SANGGAR (vendor dashboard)
-- ============================================================
--
-- Akun pengelola sanggar = user Supabase Auth biasa + baris
-- user_roles (role = 'sanggar', sanggar_id = sanggar yang dikelola).
-- Semua izin tulis di bawah dibatasi ke sanggar milik akun itu,
-- jadi pengelola Ayodya Pala hanya bisa mengubah data Ayodya Pala.
--
-- Kebijakan di sini hanya MENAMBAH izin untuk pengelola; kebijakan
-- admin / publik yang sudah ada tidak diubah.
--
-- PRASYARAT akun demo Ayodya Pala:
--   Buat user di Supabase Dashboard -> Authentication -> Add user:
--     email    : ayodyapala@admin.com
--     password : ayodyapala2026
--     (centang "Auto Confirm User")
--   Lalu jalankan migrasi ini. Kalau user dibuat SETELAH migrasi
--   dijalankan, jalankan ulang blok "AKUN DEMO AYODYA PALA" di bawah.
-- ============================================================

alter table public.user_roles
  add column if not exists sanggar_id uuid references public.sanggar (id) on delete cascade;

-- ------------------------------------------------------------
-- Helper (security definer: tidak terkena RLS, jadi aman dipakai
-- di dalam kebijakan tanpa risiko rekursi).
-- ------------------------------------------------------------

create or replace function public.sanggar_kelolaan()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select r.sanggar_id
  from public.user_roles r
  where r.user_id = auth.uid()
    and r.role = 'sanggar'
    and r.sanggar_id is not null
$$;

create or replace function public.pesanan_group_kelolaan()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select distinct pi.pesanan_group_id
  from public.pesanan_item pi
  where pi.sanggar_id in (select public.sanggar_kelolaan())
$$;

-- Dipanggil aplikasi setelah login untuk menentukan dashboard.
create or replace function public.sanggar_kelolaan_saya()
returns table (id uuid, nama_sanggar text)
language sql
stable
security definer
set search_path = public
as $$
  select s.id, s.nama_sanggar::text
  from public.sanggar s
  where s.id in (select public.sanggar_kelolaan())
$$;

revoke all on function public.sanggar_kelolaan() from public, anon;
revoke all on function public.pesanan_group_kelolaan() from public, anon;
revoke all on function public.sanggar_kelolaan_saya() from public, anon;
grant execute on function public.sanggar_kelolaan() to authenticated;
grant execute on function public.pesanan_group_kelolaan() to authenticated;
grant execute on function public.sanggar_kelolaan_saya() to authenticated;

-- ------------------------------------------------------------
-- Profil sanggar
-- ------------------------------------------------------------

drop policy if exists "Pengelola membaca sanggarnya" on public.sanggar;
create policy "Pengelola membaca sanggarnya"
on public.sanggar for select to authenticated
using (id in (select public.sanggar_kelolaan()));

drop policy if exists "Pengelola mengubah sanggarnya" on public.sanggar;
create policy "Pengelola mengubah sanggarnya"
on public.sanggar for update to authenticated
using (id in (select public.sanggar_kelolaan()))
with check (id in (select public.sanggar_kelolaan()));

-- Grade adalah kurasi admin: pengelola sanggar tidak bisa mengubahnya.
create or replace function public.jaga_grade_sanggar()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
       select 1 from public.user_roles
       where user_id = auth.uid() and role = 'sanggar'
     )
     and not exists (
       select 1 from public.user_roles
       where user_id = auth.uid() and role = 'admin'
     ) then
    new.grade := old.grade;
  end if;
  return new;
end;
$$;

drop trigger if exists jaga_grade_sanggar on public.sanggar;
create trigger jaga_grade_sanggar
before update on public.sanggar
for each row execute function public.jaga_grade_sanggar();

-- ------------------------------------------------------------
-- Katalog: tarian, foto, prestasi, paket
-- ------------------------------------------------------------

drop policy if exists "Pengelola mengelola karya" on public.sanggar_karya;
create policy "Pengelola mengelola karya"
on public.sanggar_karya for all to authenticated
using (sanggar_id in (select public.sanggar_kelolaan()))
with check (sanggar_id in (select public.sanggar_kelolaan()));

drop policy if exists "Pengelola mengelola foto karya" on public.sanggar_karya_foto;
create policy "Pengelola mengelola foto karya"
on public.sanggar_karya_foto for all to authenticated
using (
  sanggar_karya_id in (
    select k.id from public.sanggar_karya k
    where k.sanggar_id in (select public.sanggar_kelolaan())
  )
)
with check (
  sanggar_karya_id in (
    select k.id from public.sanggar_karya k
    where k.sanggar_id in (select public.sanggar_kelolaan())
  )
);

drop policy if exists "Pengelola mengelola foto sanggar" on public.sanggar_foto;
create policy "Pengelola mengelola foto sanggar"
on public.sanggar_foto for all to authenticated
using (sanggar_id in (select public.sanggar_kelolaan()))
with check (sanggar_id in (select public.sanggar_kelolaan()));

drop policy if exists "Pengelola mengelola prestasi" on public.sanggar_prestasi;
create policy "Pengelola mengelola prestasi"
on public.sanggar_prestasi for all to authenticated
using (sanggar_id in (select public.sanggar_kelolaan()))
with check (sanggar_id in (select public.sanggar_kelolaan()));

drop policy if exists "Pengelola mengelola paket" on public.paket_sanggar;
create policy "Pengelola mengelola paket"
on public.paket_sanggar for all to authenticated
using (sanggar_id in (select public.sanggar_kelolaan()))
with check (sanggar_id in (select public.sanggar_kelolaan()));

-- ------------------------------------------------------------
-- Pesanan: pengelola hanya MELIHAT pesanan untuk sanggarnya.
-- (Konfirmasi pembayaran tetap wewenang admin.)
-- ------------------------------------------------------------

drop policy if exists "Pengelola melihat item pesanan" on public.pesanan_item;
create policy "Pengelola melihat item pesanan"
on public.pesanan_item for select to authenticated
using (sanggar_id in (select public.sanggar_kelolaan()));

drop policy if exists "Pengelola melihat pesanan" on public.pesanan_group;
create policy "Pengelola melihat pesanan"
on public.pesanan_group for select to authenticated
using (id in (select public.pesanan_group_kelolaan()));

drop policy if exists "Pengelola melihat tarian pesanan" on public.pesanan_item_tarian;
create policy "Pengelola melihat tarian pesanan"
on public.pesanan_item_tarian for select to authenticated
using (
  pesanan_item_id in (
    select pi.id from public.pesanan_item pi
    where pi.sanggar_id in (select public.sanggar_kelolaan())
  )
);

-- ============================================================
-- AKUN DEMO AYODYA PALA
-- ============================================================
-- Menautkan user ayodyapala@admin.com ke sanggar "Ayodya Pala".
-- Aman dijalankan berulang; tidak melakukan apa-apa bila user
-- atau sanggarnya belum ada.

insert into public.user_roles (user_id, role, sanggar_id)
select u.id, 'sanggar', s.id
from auth.users u
cross join lateral (
  select id from public.sanggar
  where nama_sanggar ilike 'ayodya pala%'
  order by nama_sanggar
  limit 1
) s
where lower(u.email) = 'ayodyapala@admin.com'
  and not exists (
    select 1 from public.user_roles r
    where r.user_id = u.id and r.role = 'sanggar'
  );
