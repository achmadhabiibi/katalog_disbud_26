-- Allow musician managers to keep their profile gallery in sync with the
-- same pemusik_foto rows read by the public detail page and Central Admin.
-- Existing admin and public policies remain in place (policies are additive).
alter table public.pemusik
  add column if not exists foto_profil_url text;

drop policy if exists "Pengelola mengelola foto pemusik" on public.pemusik_foto;
create policy "Pengelola mengelola foto pemusik"
on public.pemusik_foto for all to authenticated
using (pemusik_id in (select public.pemusik_kelolaan()))
with check (pemusik_id in (select public.pemusik_kelolaan()));

notify pgrst, 'reload schema';
