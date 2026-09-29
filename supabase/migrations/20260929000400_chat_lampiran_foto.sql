-- ============================================================
-- CHAT: LAMPIRAN FOTO
-- ============================================================
--
-- Menyusul 20260929000300_chat_sanggar.sql. Pesan kini boleh
-- membawa satu foto (teks menjadi keterangan opsional).
--
-- Foto disimpan di bucket PRIVAT `chat_lampiran` dengan path
--   <percakapan_id>/<nama-file>.jpg
-- Hanya peserta percakapan yang bisa mengunggah dan melihatnya;
-- aplikasi menampilkan foto lewat signed URL berumur pendek.
-- ============================================================

-- ------------------------------------------------------------
-- Kolom foto & aturan isi
-- ------------------------------------------------------------

alter table public.chat_pesan
  add column if not exists gambar_path text,
  add column if not exists gambar_lebar integer,
  add column if not exists gambar_tinggi integer;

alter table public.chat_pesan alter column isi set default '';

alter table public.chat_pesan drop constraint if exists chat_pesan_isi_check;
alter table public.chat_pesan drop constraint if exists chat_pesan_isi_atau_foto;
alter table public.chat_pesan add constraint chat_pesan_isi_atau_foto check (
  char_length(isi) <= 2000
  and (gambar_path is not null or char_length(btrim(isi)) >= 1)
);

-- Pratinjau di kotak masuk: "Foto" / "Foto · keterangan".
create or replace function public.chat_setelah_pesan()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_pratinjau text;
begin
  v_pratinjau := case
    when new.gambar_path is not null and btrim(new.isi) = '' then 'Foto'
    when new.gambar_path is not null then 'Foto · ' || btrim(new.isi)
    else new.isi
  end;

  update public.chat_percakapan
  set pesan_terakhir = left(v_pratinjau, 280),
      pengirim_terakhir = new.peran,
      updated_at = new.created_at,
      belum_dibaca_sanggar = belum_dibaca_sanggar
        + case when new.peran = 'pelanggan' then 1 else 0 end,
      belum_dibaca_pelanggan = belum_dibaca_pelanggan
        + case when new.peran = 'sanggar' then 1 else 0 end
  where id = new.percakapan_id;
  return new;
end;
$$;

-- Foto harus berada di folder percakapannya sendiri.
drop policy if exists "Peserta mengirim pesan" on public.chat_pesan;
create policy "Peserta mengirim pesan"
on public.chat_pesan for insert to authenticated
with check (
  pengirim_id = auth.uid()
  and dibaca_at is null
  and (gambar_path is null or split_part(gambar_path, '/', 1) = percakapan_id::text)
  and (
    (peran = 'pelanggan' and percakapan_id in (
      select c.id from public.chat_percakapan c where c.user_id = auth.uid()
    ))
    or
    (peran = 'sanggar' and percakapan_id in (
      select c.id from public.chat_percakapan c
      where c.sanggar_id in (select public.sanggar_kelolaan())
    ))
  )
);

-- ------------------------------------------------------------
-- Bucket privat + kebijakan storage
-- ------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'chat_lampiran',
  'chat_lampiran',
  false,
  8 * 1024 * 1024,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Peserta percakapan yang pemiliknya ada di folder pertama path.
create or replace function public.peserta_chat(p_folder text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.chat_percakapan c
    where c.id::text = p_folder
      and (
        c.user_id = auth.uid()
        or c.sanggar_id in (select public.sanggar_kelolaan())
      )
  )
$$;

revoke all on function public.peserta_chat(text) from public, anon;
grant execute on function public.peserta_chat(text) to authenticated;

drop policy if exists "Peserta chat mengunggah foto" on storage.objects;
create policy "Peserta chat mengunggah foto"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'chat_lampiran'
  and public.peserta_chat((storage.foldername(name))[1])
);

drop policy if exists "Peserta chat melihat foto" on storage.objects;
create policy "Peserta chat melihat foto"
on storage.objects for select to authenticated
using (
  bucket_id = 'chat_lampiran'
  and public.peserta_chat((storage.foldername(name))[1])
);
