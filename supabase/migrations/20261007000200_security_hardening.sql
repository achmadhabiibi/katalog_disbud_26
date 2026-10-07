-- ============================================================
-- PENGERASAN KEAMANAN: PESANAN, GALERI, BUKTI TRANSFER
-- ============================================================
--
-- 1. jaga_pesanan_group: pelanggan hanya boleh mengganti
--    bukti_transfer_url (berkas di folder akunnya sendiri) dan
--    mengubah status ke 'menunggu_konfirmasi' setelah ada bukti.
--    Sebelumnya penjaga hanya memeriksa status LAMA, sehingga
--    pelanggan bisa menulis status 'dibayar' atau mengubah
--    total_harga lewat API selama pesanan masih
--    'menunggu_pembayaran' / 'ditolak'.
-- 2. Bucket galeri_sanggar: unggah, ganti & hapus hanya admin, atau
--    pengelola untuk folder sanggar/<sanggar_id>/ miliknya.
--    Sebelumnya semua akun login (termasuk pelanggan) boleh mengunggah
--    dan menghapus.
-- 3. Bucket bukti_transfer: privat. Berkas di '<user_id>/...', dibaca
--    lewat signed URL oleh pemilik, admin, dan pengelola sanggar pada
--    pesanan itu. Aplikasi menyimpan path, bukan URL publik.
-- 4. Batas ukuran (5 MB) & jenis berkas (JPEG/PNG) untuk kedua bucket.
--
-- Terapkan bersama versi aplikasi yang mengunggah bukti ke folder
-- <user_id>/ dan memakai signed URL: versi lama gagal mengunggah
-- bukti transfer dan tidak bisa menampilkannya.
--
-- Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Penjaga pesanan_group
-- ------------------------------------------------------------

create or replace function public.jaga_pesanan_group()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  -- Kolom yang boleh berubah oleh pelanggan. bukti_diunggah_at diisi
  -- trigger catat_waktu_bukti (berjalan lebih dulu), updated_at oleh
  -- trigger cap waktu bila ada.
  bebas constant text[] := array[
    'bukti_transfer_url', 'status', 'bukti_diunggah_at', 'updated_at'
  ];
begin
  -- RPC resmi (putuskan_pesanan_sanggar, selesaikan_pesanan): sudah
  -- memeriksa wewenangnya sendiri sebelum memasang penanda ini.
  if coalesce(current_setting('app.lewati_penjaga_pesanan', true), '') = '1' then
    return new;
  end if;

  -- Tanpa sesi pengguna: SQL editor, service role, webhook.
  if auth.uid() is null then
    return new;
  end if;

  -- Admin Dinas.
  if public.adalah_admin() then
    return new;
  end if;

  -- Pengelola sanggar yang punya item di pesanan ini.
  if exists (
       select 1
       from public.pesanan_item pi
       where pi.pesanan_group_id = old.id
         and pi.sanggar_id in (select public.sanggar_kelolaan())
     ) then
    return new;
  end if;

  -- Selebihnya (pelanggan): hanya sebelum pesanan diproses, atau saat
  -- bukti transfer ditolak admin (unggah ulang).
  if lower(coalesce(old.status::text, ''))
       not in ('menunggu_pembayaran', 'ditolak') then
    raise exception 'pesanan sudah tidak bisa diubah oleh pelanggan';
  end if;

  if (to_jsonb(new) - bebas) is distinct from (to_jsonb(old) - bebas) then
    raise exception 'pelanggan hanya dapat mengubah bukti transfer pesanan'
      using errcode = '42501';
  end if;

  -- Bukti harus berkas di folder akun sendiri: tanpa ini pelanggan bisa
  -- menunjuk bukti transfer milik orang lain (admin dapat membacanya).
  if new.bukti_transfer_url is distinct from old.bukti_transfer_url
     and new.bukti_transfer_url is not null
     and new.bukti_transfer_url not like auth.uid()::text || '/%' then
    raise exception 'bukti transfer harus diunggah dari akun pemesan'
      using errcode = '42501';
  end if;

  -- Status hanya tetap, atau maju ke menunggu_konfirmasi dengan bukti.
  if new.status::text is distinct from old.status::text
     and not (
       new.status::text = 'menunggu_konfirmasi'
       and nullif(btrim(new.bukti_transfer_url), '') is not null
     ) then
    raise exception 'pelanggan hanya dapat mengirim bukti transfer'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

drop trigger if exists jaga_pesanan_group_trigger on public.pesanan_group;
create trigger jaga_pesanan_group_trigger
before update on public.pesanan_group
for each row execute function public.jaga_pesanan_group();

-- Trigger BEFORE UPDATE lain yang berjalan lebih dulu (urutan nama) dan
-- mengubah kolom selain daftar `bebas` akan membuat unggah bukti
-- pelanggan ditolak. Tampilkan supaya bisa diperiksa.
do $$
declare
  r record;
begin
  for r in
    select t.tgname
    from pg_trigger t
    where t.tgrelid = 'public.pesanan_group'::regclass
      and not t.tgisinternal
      and (t.tgtype & 2) = 2    -- BEFORE
      and (t.tgtype & 16) = 16  -- UPDATE
      and t.tgname::text collate "C" < 'jaga_pesanan_group_trigger'
      and t.tgname <> 'catat_waktu_bukti'
  loop
    raise warning 'Periksa trigger %: berjalan sebelum jaga_pesanan_group_trigger.',
      r.tgname;
  end loop;
end;
$$;

-- ------------------------------------------------------------
-- 2. Bucket galeri_sanggar (logo, foto sanggar & pemusik)
-- ------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'galeri_sanggar',
  'galeri_sanggar',
  true,
  5 * 1024 * 1024,
  array['image/jpeg', 'image/png']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Admin: semua path. Pengelola: hanya sanggar/<sanggar_id kelolaan>/...
-- (path yang dipakai edit_sanggar, admin_upload_gambar_sanggar, dan
-- kelola_karya). pemusik/, sanggar_assets/, tari/ hanya admin.
create or replace function public.boleh_kelola_galeri(p_nama text)
returns boolean
language sql
stable
set search_path = public
as $$
  select public.adalah_admin()
      or (
        (storage.foldername(p_nama))[1] = 'sanggar'
        and (storage.foldername(p_nama))[2] in (
          select s::text from public.sanggar_kelolaan() as s
        )
      )
$$;

drop policy if exists "Authenticated users can upload studio images" on storage.objects;
drop policy if exists "Authenticated users can delete studio images" on storage.objects;

-- Kebijakan tulis lain untuk bucket ini (mis. dibuat lewat Dashboard).
-- Kebijakan baca publik dipertahankan.
do $$
declare
  r record;
begin
  for r in
    select policyname, cmd
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and cmd <> 'SELECT'
      and (coalesce(qual, '') || coalesce(with_check, '')) like '%galeri_sanggar%'
      and policyname not in (
        'Admin & pengelola mengunggah galeri',
        'Admin & pengelola mengganti galeri',
        'Admin & pengelola menghapus galeri'
      )
  loop
    raise notice 'Menghapus kebijakan galeri_sanggar lama: % (%)',
      r.policyname, r.cmd;
    execute format('drop policy %I on storage.objects', r.policyname);
  end loop;
end;
$$;

drop policy if exists "Admin & pengelola mengunggah galeri" on storage.objects;
create policy "Admin & pengelola mengunggah galeri"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'galeri_sanggar' and public.boleh_kelola_galeri(name)
);

drop policy if exists "Admin & pengelola mengganti galeri" on storage.objects;
create policy "Admin & pengelola mengganti galeri"
on storage.objects for update to authenticated
using (bucket_id = 'galeri_sanggar' and public.boleh_kelola_galeri(name))
with check (
  bucket_id = 'galeri_sanggar' and public.boleh_kelola_galeri(name)
);

drop policy if exists "Admin & pengelola menghapus galeri" on storage.objects;
create policy "Admin & pengelola menghapus galeri"
on storage.objects for delete to authenticated
using (bucket_id = 'galeri_sanggar' and public.boleh_kelola_galeri(name));

-- ------------------------------------------------------------
-- 3. Bucket bukti_transfer (privat)
-- ------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'bukti_transfer',
  'bukti_transfer',
  false,
  5 * 1024 * 1024,
  array['image/jpeg', 'image/png']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Pemilik folder, admin, atau pengelola sanggar yang punya item di
-- pesanan itu (bukti pesanan: <user_id>/<pesanan_group_id>.jpg).
-- Bukti booking lama di akar bucket (booking_<id>_...) hanya terbaca
-- admin.
create or replace function public.boleh_lihat_bukti(p_nama text)
returns boolean
language sql
stable
set search_path = public
as $$
  select (storage.foldername(p_nama))[1] = auth.uid()::text
      or public.adalah_admin()
      or split_part(storage.filename(p_nama), '.', 1) in (
           select g::text from public.pesanan_group_kelolaan() as g
         )
$$;

-- Semua kebijakan lama bucket ini (dibuat lewat Dashboard, mungkin
-- termasuk baca publik) diganti kebijakan di bawah.
do $$
declare
  r record;
begin
  for r in
    select policyname, cmd
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and (coalesce(qual, '') || coalesce(with_check, '')) like '%bukti_transfer%'
      and policyname not in (
        'Pemilik, admin & pengelola melihat bukti transfer',
        'Pemilik mengunggah bukti transfer',
        'Pemilik mengganti bukti transfer',
        'Admin menghapus bukti transfer'
      )
  loop
    raise notice 'Menghapus kebijakan bukti_transfer lama: % (%)',
      r.policyname, r.cmd;
    execute format('drop policy %I on storage.objects', r.policyname);
  end loop;
end;
$$;

drop policy if exists "Pemilik, admin & pengelola melihat bukti transfer" on storage.objects;
create policy "Pemilik, admin & pengelola melihat bukti transfer"
on storage.objects for select to authenticated
using (bucket_id = 'bukti_transfer' and public.boleh_lihat_bukti(name));

drop policy if exists "Pemilik mengunggah bukti transfer" on storage.objects;
create policy "Pemilik mengunggah bukti transfer"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'bukti_transfer'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- Unggah ulang setelah ditolak menimpa path yang sama (upsert).
drop policy if exists "Pemilik mengganti bukti transfer" on storage.objects;
create policy "Pemilik mengganti bukti transfer"
on storage.objects for update to authenticated
using (
  bucket_id = 'bukti_transfer'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'bukti_transfer'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- Pelanggan tidak menghapus bukti yang sudah dikirim.
drop policy if exists "Admin menghapus bukti transfer" on storage.objects;
create policy "Admin menghapus bukti transfer"
on storage.objects for delete to authenticated
using (bucket_id = 'bukti_transfer' and public.adalah_admin());
