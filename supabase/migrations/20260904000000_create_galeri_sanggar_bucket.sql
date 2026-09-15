insert into storage.buckets (id, name, public)
values ('galeri_sanggar', 'galeri_sanggar', true)
on conflict (id) do update set public = excluded.public;

create policy "Public can view studio images"
on storage.objects
for select
using (bucket_id = 'galeri_sanggar');

create policy "Authenticated users can upload studio images"
on storage.objects
for insert
to authenticated
with check (bucket_id = 'galeri_sanggar');

create policy "Authenticated users can delete studio images"
on storage.objects
for delete
to authenticated
using (bucket_id = 'galeri_sanggar');
