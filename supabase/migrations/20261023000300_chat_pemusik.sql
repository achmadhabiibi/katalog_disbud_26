-- ============================================================
-- CHAT PELANGGAN <-> PEMUSIK / KOMUNITAS
-- ============================================================
--
-- Menyusul 20260929000300_chat_sanggar & 20260929000400. Satu
-- percakapan kini milik TEPAT SATU penyedia:
--
--   sanggar_id     pengelola sanggar (sanggar_kelolaan)
--   pemusik_id     pengelola pemusik (pemusik_kelolaan, 20261016000500)
--   komunitas_id   komunitas_pemusik; belum punya akun pengelola, jadi
--                  ada_pengelola = false dan pesan menunggu
--
-- Peran pesan tetap 'pelanggan' / 'sanggar': 'sanggar' berarti pihak
-- penyedia (pengelola sanggar ATAU pemusik), sehingga trigger
-- ringkasan, penghitung belum dibaca, dan aplikasi tidak berubah.
--
-- Pelanggan membuka percakapan lewat RPC mulai_chat_pemusik dari ikon
-- chat di bilah bawah detail pemusik / komunitas; pengelola pemusik
-- membalas dari Dashboard Pemusik > Chat Pelanggan.
--
-- Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Kolom penyedia
-- ------------------------------------------------------------

alter table public.chat_percakapan
  alter column sanggar_id drop not null,
  add column if not exists pemusik_id uuid
    references public.pemusik (id) on delete cascade,
  add column if not exists komunitas_id uuid
    references public.komunitas_pemusik (id) on delete cascade;

alter table public.chat_percakapan
  drop constraint if exists chat_percakapan_satu_penyedia;
alter table public.chat_percakapan
  add constraint chat_percakapan_satu_penyedia
  check (num_nonnulls(sanggar_id, pemusik_id, komunitas_id) = 1);

-- Satu percakapan per pasangan (pelanggan, penyedia).
create unique index if not exists chat_percakapan_user_pemusik
  on public.chat_percakapan (user_id, pemusik_id)
  where pemusik_id is not null;
create unique index if not exists chat_percakapan_user_komunitas
  on public.chat_percakapan (user_id, komunitas_id)
  where komunitas_id is not null;

create index if not exists chat_percakapan_pemusik
  on public.chat_percakapan (pemusik_id, updated_at desc)
  where pemusik_id is not null;

-- ------------------------------------------------------------
-- 2. Percakapan yang dikelola akun ini (sanggar atau pemusik)
-- ------------------------------------------------------------

-- security definer: tidak terkena RLS chat_percakapan, aman dipakai di
-- dalam kebijakan tabel itu sendiri tanpa rekursi.
create or replace function public.chat_percakapan_kelolaan()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select c.id
  from public.chat_percakapan c
  where c.sanggar_id in (select public.sanggar_kelolaan())
     or c.pemusik_id in (select public.pemusik_kelolaan())
$$;

revoke all on function public.chat_percakapan_kelolaan() from public, anon;
grant execute on function public.chat_percakapan_kelolaan() to authenticated;

-- ------------------------------------------------------------
-- 3. RLS
-- ------------------------------------------------------------

drop policy if exists "Peserta melihat percakapan" on public.chat_percakapan;
create policy "Peserta melihat percakapan"
on public.chat_percakapan for select to authenticated
using (
  user_id = auth.uid()
  or id in (select public.chat_percakapan_kelolaan())
);

drop policy if exists "Peserta melihat pesan" on public.chat_pesan;
create policy "Peserta melihat pesan"
on public.chat_pesan for select to authenticated
using (
  percakapan_id in (
    select c.id from public.chat_percakapan c where c.user_id = auth.uid()
  )
  or percakapan_id in (select public.chat_percakapan_kelolaan())
);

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
    (peran = 'sanggar'
      and percakapan_id in (select public.chat_percakapan_kelolaan()))
  )
);

-- Foto lampiran: peserta percakapan di folder pertama path.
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
        or c.pemusik_id in (select public.pemusik_kelolaan())
      )
  )
$$;

-- ------------------------------------------------------------
-- 4. RPC
-- ------------------------------------------------------------

-- Ambil atau buat percakapan pelanggan yang login dengan pemusik
-- ([p_komunitas] false) atau komunitas_pemusik ([p_komunitas] true).
create or replace function public.mulai_chat_pemusik(
  p_id uuid,
  p_komunitas boolean default false
)
returns table (percakapan_id uuid, ada_pengelola boolean)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_nama text;
begin
  if v_uid is null then
    raise exception 'Harus login untuk memulai chat.';
  end if;

  if not p_komunitas and p_id in (select public.pemusik_kelolaan()) then
    raise exception 'Ini pemusik yang kamu kelola.';
  end if;

  select coalesce(
           nullif(btrim(u.raw_user_meta_data ->> 'nama'), ''),
           nullif(btrim(u.raw_user_meta_data ->> 'name'), ''),
           nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
           u.email
         )
  into v_nama
  from auth.users u
  where u.id = v_uid;

  if p_komunitas then
    insert into public.chat_percakapan (user_id, komunitas_id, nama_pelanggan)
    values (v_uid, p_id, v_nama)
    on conflict (user_id, komunitas_id) where komunitas_id is not null
    do update set nama_pelanggan = excluded.nama_pelanggan
    returning id into v_id;

    -- Komunitas belum punya akun pengelola.
    return query select v_id, false;
    return;
  end if;

  insert into public.chat_percakapan (user_id, pemusik_id, nama_pelanggan)
  values (v_uid, p_id, v_nama)
  on conflict (user_id, pemusik_id) where pemusik_id is not null
  do update set nama_pelanggan = excluded.nama_pelanggan
  returning id into v_id;

  return query
  select v_id,
         exists (
           select 1 from public.user_roles r
           where r.role = 'pemusik' and r.pemusik_id = p_id
         );
end;
$$;

revoke all on function public.mulai_chat_pemusik(uuid, boolean) from public, anon;
grant execute on function public.mulai_chat_pemusik(uuid, boolean) to authenticated;

-- Tandai pesan dari pihak lawan sebagai dibaca & nolkan penghitung.
create or replace function public.tandai_chat_dibaca(p_percakapan uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_percakapan public.chat_percakapan;
  v_peran text;
begin
  select * into v_percakapan
  from public.chat_percakapan
  where id = p_percakapan;

  if not found then
    return;
  end if;

  if v_percakapan.user_id = v_uid then
    v_peran := 'pelanggan';
  elsif v_percakapan.sanggar_id in (select public.sanggar_kelolaan())
     or v_percakapan.pemusik_id in (select public.pemusik_kelolaan()) then
    v_peran := 'sanggar';
  else
    raise exception 'Bukan peserta percakapan ini.';
  end if;

  update public.chat_pesan
  set dibaca_at = now()
  where percakapan_id = p_percakapan
    and peran <> v_peran
    and dibaca_at is null;

  if v_peran = 'pelanggan' then
    update public.chat_percakapan
    set belum_dibaca_pelanggan = 0
    where id = p_percakapan and belum_dibaca_pelanggan <> 0;
  else
    update public.chat_percakapan
    set belum_dibaca_sanggar = 0
    where id = p_percakapan and belum_dibaca_sanggar <> 0;
  end if;
end;
$$;

notify pgrst, 'reload schema';
