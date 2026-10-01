-- ============================================================
-- ULASAN PESANAN: FOTO & VIDEO PENDEK
-- ============================================================
--
-- Pelanggan dapat melampirkan hingga 3 media (foto, atau satu video
-- maksimal 15 detik / 15 MB; batas jumlah & durasi dijaga aplikasi).
--
-- * Bucket publik `ulasan-media`: berkas disimpan di folder milik
--   pengunggah (<user_id>/...). Ukuran berkas dibatasi 15 MB.
-- * Kolom ulasan_pesanan.media (jsonb): daftar {url, tipe} dengan
--   tipe 'foto' atau 'video', berurutan sesuai pilihan pelanggan.
--   foto_urls & foto_url tetap diisi foto saja supaya tampilan lama
--   (yang belum mengenal video) tidak berubah.
--
-- Aman dijalankan berulang.
-- ============================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'ulasan-media',
  'ulasan-media',
  true,
  15728640,
  array[
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'image/heic',
    'video/mp4',
    'video/quicktime',
    'video/webm',
    'video/3gpp',
    'video/x-matroska'
  ]
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Publik dapat melihat media ulasan" on storage.objects;
create policy "Publik dapat melihat media ulasan"
on storage.objects
for select
using (bucket_id = 'ulasan-media');

drop policy if exists "Pengguna mengunggah media ulasan sendiri" on storage.objects;
create policy "Pengguna mengunggah media ulasan sendiri"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'ulasan-media'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- Untuk membersihkan unggahan bila penyimpanan ulasan gagal.
drop policy if exists "Pengguna menghapus media ulasan sendiri" on storage.objects;
create policy "Pengguna menghapus media ulasan sendiri"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'ulasan-media'
  and (storage.foldername(name))[1] = auth.uid()::text
);

alter table public.ulasan_pesanan
  add column if not exists media jsonb not null default '[]'::jsonb;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'ulasan_pesanan_media_array'
      and conrelid = 'public.ulasan_pesanan'::regclass
  ) then
    alter table public.ulasan_pesanan
      add constraint ulasan_pesanan_media_array
      check (jsonb_typeof(media) = 'array');
  end if;
end
$$;

-- Ulasan lama: salin fotonya ke media.
update public.ulasan_pesanan
set media = (
  select coalesce(
    jsonb_agg(jsonb_build_object('url', url, 'tipe', 'foto') order by urutan),
    '[]'::jsonb
  )
  from unnest(
    case
      when cardinality(foto_urls) > 0 then foto_urls
      when foto_url is not null and btrim(foto_url) <> '' then array[foto_url]
      else '{}'::text[]
    end
  ) with ordinality as f(url, urutan)
)
where media = '[]'::jsonb
  and (
    cardinality(foto_urls) > 0
    or (foto_url is not null and btrim(foto_url) <> '')
  );

-- Muat ulang cache skema PostgREST agar kolom baru langsung dikenali.
notify pgrst, 'reload schema';
