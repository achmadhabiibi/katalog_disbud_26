-- Community profiles share the existing musician media and catalogue tables,
-- but use their own owner key so UUIDs cannot be confused across catalogues.
alter table public.komunitas_pemusik
  add column if not exists nama_kontak_pic text,
  add column if not exists alat_musik text[] not null default '{}',
  add column if not exists layanan text[] not null default '{}',
  add column if not exists pengalaman_berkesenian text[] not null default '{}',
  add column if not exists prestasi_penghargaan text,
  add column if not exists is_verified boolean not null default false,
  add column if not exists is_published boolean not null default true;

alter table public.pemusik_foto
  alter column pemusik_id drop not null,
  add column if not exists komunitas_id uuid
    references public.komunitas_pemusik (id) on delete cascade,
  add column if not exists kategori text;

alter table public.pemusik_karya
  alter column pemusik_id drop not null,
  add column if not exists komunitas_id uuid
    references public.komunitas_pemusik (id) on delete cascade;

create index if not exists pemusik_foto_komunitas_urutan_idx
  on public.pemusik_foto (komunitas_id, urutan);
create index if not exists pemusik_karya_komunitas_urutan_idx
  on public.pemusik_karya (komunitas_id, urutan);

drop policy if exists "Publik membaca foto komunitas pemusik" on public.pemusik_foto;
create policy "Publik membaca foto komunitas pemusik"
on public.pemusik_foto for select to anon, authenticated
using (komunitas_id is not null);

drop policy if exists "Admin mengelola foto komunitas pemusik" on public.pemusik_foto;
create policy "Admin mengelola foto komunitas pemusik"
on public.pemusik_foto for all to authenticated
using (komunitas_id is not null and public.adalah_admin())
with check (komunitas_id is not null and public.adalah_admin());

drop policy if exists "Publik membaca karya komunitas pemusik" on public.pemusik_karya;
create policy "Publik membaca karya komunitas pemusik"
on public.pemusik_karya for select to anon, authenticated
using (komunitas_id is not null);

drop policy if exists "Admin mengelola karya komunitas pemusik" on public.pemusik_karya;
create policy "Admin mengelola karya komunitas pemusik"
on public.pemusik_karya for all to authenticated
using (komunitas_id is not null and public.adalah_admin())
with check (komunitas_id is not null and public.adalah_admin());

notify pgrst, 'reload schema';
