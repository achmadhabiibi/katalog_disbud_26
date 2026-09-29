-- ============================================================
-- CHAT PELANGGAN <-> SANGGAR (real-time)
-- ============================================================
--
-- Satu percakapan per pasangan (pelanggan, sanggar). Pelanggan
-- membuka percakapan dari halaman detail sanggar; pengelola sanggar
-- (user_roles.role = 'sanggar', lihat 20260929000000) membalas dari
-- dashboard pengelola.
--
--   chat_percakapan  ringkasan: pesan terakhir, penghitung belum dibaca
--   chat_pesan       isi pesan
--
-- Ringkasan diperbarui oleh trigger, jadi aplikasi cukup INSERT
-- pesan. Perubahan dikirim lewat Supabase Realtime dan tetap tunduk
-- pada RLS: tiap pihak hanya menerima percakapannya sendiri.
--
-- Bergantung pada fungsi public.sanggar_kelolaan() dari migrasi
-- 20260929000000_pengelola_sanggar.sql.
-- ============================================================

create table if not exists public.chat_percakapan (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  sanggar_id uuid not null references public.sanggar (id) on delete cascade,
  nama_pelanggan text,
  pesan_terakhir text,
  pengirim_terakhir text check (pengirim_terakhir in ('pelanggan', 'sanggar')),
  belum_dibaca_pelanggan integer not null default 0,
  belum_dibaca_sanggar integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, sanggar_id)
);

create table if not exists public.chat_pesan (
  id uuid primary key default gen_random_uuid(),
  percakapan_id uuid not null references public.chat_percakapan (id) on delete cascade,
  pengirim_id uuid not null references auth.users (id) on delete cascade,
  peran text not null check (peran in ('pelanggan', 'sanggar')),
  isi text not null check (char_length(btrim(isi)) between 1 and 2000),
  created_at timestamptz not null default now(),
  dibaca_at timestamptz
);

create index if not exists chat_pesan_percakapan_waktu
  on public.chat_pesan (percakapan_id, created_at desc);
create index if not exists chat_percakapan_user
  on public.chat_percakapan (user_id, updated_at desc);
create index if not exists chat_percakapan_sanggar
  on public.chat_percakapan (sanggar_id, updated_at desc);

alter table public.chat_percakapan enable row level security;
alter table public.chat_pesan enable row level security;

-- ------------------------------------------------------------
-- RLS
-- ------------------------------------------------------------

drop policy if exists "Peserta melihat percakapan" on public.chat_percakapan;
create policy "Peserta melihat percakapan"
on public.chat_percakapan for select to authenticated
using (
  user_id = auth.uid()
  or sanggar_id in (select public.sanggar_kelolaan())
);

-- Tidak ada kebijakan INSERT/UPDATE untuk chat_percakapan: baris dibuat
-- lewat mulai_chat_sanggar() dan diperbarui oleh trigger / RPC.

drop policy if exists "Peserta melihat pesan" on public.chat_pesan;
create policy "Peserta melihat pesan"
on public.chat_pesan for select to authenticated
using (
  percakapan_id in (
    select c.id from public.chat_percakapan c
    where c.user_id = auth.uid()
       or c.sanggar_id in (select public.sanggar_kelolaan())
  )
);

drop policy if exists "Peserta mengirim pesan" on public.chat_pesan;
create policy "Peserta mengirim pesan"
on public.chat_pesan for insert to authenticated
with check (
  pengirim_id = auth.uid()
  and dibaca_at is null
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
-- Trigger: ringkasan percakapan
-- ------------------------------------------------------------

create or replace function public.chat_setelah_pesan()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.chat_percakapan
  set pesan_terakhir = left(new.isi, 280),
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

drop trigger if exists chat_setelah_pesan on public.chat_pesan;
create trigger chat_setelah_pesan
after insert on public.chat_pesan
for each row execute function public.chat_setelah_pesan();

-- ------------------------------------------------------------
-- RPC
-- ------------------------------------------------------------

-- Ambil atau buat percakapan pelanggan yang login dengan sanggar.
create or replace function public.mulai_chat_sanggar(p_sanggar uuid)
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

  if p_sanggar in (select public.sanggar_kelolaan()) then
    raise exception 'Ini sanggar yang kamu kelola.';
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

  insert into public.chat_percakapan (user_id, sanggar_id, nama_pelanggan)
  values (v_uid, p_sanggar, v_nama)
  on conflict (user_id, sanggar_id)
  do update set nama_pelanggan = excluded.nama_pelanggan
  returning id into v_id;

  return query
  select v_id,
         exists (
           select 1 from public.user_roles r
           where r.role = 'sanggar' and r.sanggar_id = p_sanggar
         );
end;
$$;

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
  elsif v_percakapan.sanggar_id in (select public.sanggar_kelolaan()) then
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

revoke all on function public.mulai_chat_sanggar(uuid) from public, anon;
revoke all on function public.tandai_chat_dibaca(uuid) from public, anon;
grant execute on function public.mulai_chat_sanggar(uuid) to authenticated;
grant execute on function public.tandai_chat_dibaca(uuid) to authenticated;

-- ------------------------------------------------------------
-- Realtime
-- ------------------------------------------------------------

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'chat_pesan'
  ) then
    alter publication supabase_realtime add table public.chat_pesan;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'chat_percakapan'
  ) then
    alter publication supabase_realtime add table public.chat_percakapan;
  end if;
end
$$;
