-- ============================================================
-- PERBAIKAN AKUN PENGELOLA AYODYA PALA
-- ============================================================
--
-- Menyusul 20260929000000_pengelola_sanggar.sql:
--   1. Aplikasi kini membaca user_roles langsung setelah login,
--      jadi setiap user perlu izin membaca baris perannya sendiri.
--   2. Penautan akun demo sebelumnya hanya cocok dengan nama yang
--      DIAWALI "Ayodya Pala"; nama seperti "Sanggar Ayodya Pala"
--      tidak tertaut. Di sini pencocokan memakai '%ayodya pala%'
--      dan baris role 'sanggar' yang sanggar_id-nya kosong ikut
--      dilengkapi.
--
-- Aman dijalankan berulang.
-- ============================================================

drop policy if exists "User membaca perannya sendiri" on public.user_roles;
create policy "User membaca perannya sendiri"
on public.user_roles for select to authenticated
using (user_id = auth.uid());

-- Lengkapi baris role 'sanggar' yang belum punya sanggar_id.
update public.user_roles r
set sanggar_id = s.id
from auth.users u,
     lateral (
       select id from public.sanggar
       where nama_sanggar ilike '%ayodya pala%'
       order by length(nama_sanggar)
       limit 1
     ) s
where r.user_id = u.id
  and lower(u.email) = 'ayodyapala@admin.com'
  and r.role = 'sanggar'
  and r.sanggar_id is null;

-- Tautkan bila belum ada baris role 'sanggar' sama sekali.
insert into public.user_roles (user_id, role, sanggar_id)
select u.id, 'sanggar', s.id
from auth.users u
cross join lateral (
  select id from public.sanggar
  where nama_sanggar ilike '%ayodya pala%'
  order by length(nama_sanggar)
  limit 1
) s
where lower(u.email) = 'ayodyapala@admin.com'
  and not exists (
    select 1 from public.user_roles r
    where r.user_id = u.id and r.role = 'sanggar'
  );

-- ============================================================
-- DIAGNOSA (jalankan manual di SQL Editor bila login masih gagal)
-- ============================================================
--
-- -- a. User ada dan sudah dikonfirmasi?
-- select id, email, email_confirmed_at
-- from auth.users where lower(email) = 'ayodyapala@admin.com';
--
-- -- b. Nama sanggar persis di database:
-- select id, nama_sanggar from public.sanggar
-- where nama_sanggar ilike '%ayodya%';
--
-- -- c. Peran yang tertaut ke user:
-- select r.* from public.user_roles r
-- join auth.users u on u.id = r.user_id
-- where lower(u.email) = 'ayodyapala@admin.com';
