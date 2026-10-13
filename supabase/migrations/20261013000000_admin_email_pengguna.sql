-- ============================================================
-- EMAIL PELANGGAN UNTUK LAPORAN ADMIN
-- ============================================================
--
-- Export laporan pesanan di Dashboard Admin (kolom "Email / Kontak")
-- membutuhkan email akun pemesan. Email hanya tersimpan di
-- auth.users yang tidak bisa dibaca klien, jadi disediakan fungsi
-- SECURITY DEFINER yang:
--   * hanya mengembalikan baris bila pemanggil admin
--     (public.adalah_admin(), migrasi 20261006000100);
--   * hanya untuk id yang diminta (bukan seluruh daftar pengguna).
--
-- Aplikasi tetap berjalan tanpa migrasi ini: kolom kontak cukup
-- berisi nomor telepon.
--
-- Aman dijalankan berulang.
-- ============================================================

create or replace function public.admin_email_pengguna(ids uuid[])
returns table (id uuid, email text)
language sql
stable
security definer
set search_path = public, auth
as $$
  select u.id, u.email::text
  from auth.users u
  where public.adalah_admin()
    and u.id = any(ids)
$$;

revoke all on function public.admin_email_pengguna(uuid[]) from public;
revoke all on function public.admin_email_pengguna(uuid[]) from anon;
grant execute on function public.admin_email_pengguna(uuid[]) to authenticated;

-- Muat ulang cache skema PostgREST agar fungsi baru langsung dikenali.
notify pgrst, 'reload schema';
