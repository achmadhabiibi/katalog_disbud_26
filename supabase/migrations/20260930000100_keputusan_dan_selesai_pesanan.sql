-- ============================================================
-- PERBAIKAN KEPUTUSAN SANGGAR & PENYELESAIAN OLEH PELANGGAN
-- ============================================================
--
-- 1. putuskan_pesanan_sanggar (20260929000600) hanya menerima item
--    berstatus 'pending'/'menunggu'. Checkout tidak mengisi
--    pesanan_item.status, jadi item baru memakai default tabel (yang
--    dibuat manual di Dashboard). Bila default itu nilai lain, setiap
--    "Setujui" ditolak dengan "Pesanan ini sudah diputuskan" padahal
--    aplikasi menampilkannya sebagai menunggu. Kini yang ditolak hanya
--    status yang memang berarti sudah diputuskan, sama dengan cara
--    aplikasi membacanya (PesananSanggarX.keputusan).
--
-- 2. selesaikan_pesanan(p_group): pelanggan menandai pesanannya
--    selesai. Sebelumnya aplikasi meng-update pesanan_group langsung
--    dan ikut mengubah item yang ditolak sanggar menjadi 'selesai'.
--    RPC ini memeriksa pemilik, tahap (sudah disetujui), dan jadwal
--    (acara terakhir sudah dimulai, waktu Jakarta), lalu hanya
--    menyelesaikan item yang tidak ditolak. Admin Dinas ("Tandai
--    Selesai") boleh menutup pesanan apa pun tanpa cek jadwal.
--
-- 3. Bila kolom status berupa enum, nilai yang dipakai RPC
--    ditambahkan bila belum ada.
--
-- Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 3. Nilai status (hanya bila kolomnya enum)
-- ------------------------------------------------------------

do $$
declare
  kolom record;
  tipe regtype;
  nilai text;
begin
  for kolom in
    select * from (values
      ('pesanan_item',  array['diterima', 'ditolak', 'selesai']),
      ('pesanan_group', array['dibayar', 'selesai'])
    ) as t(tabel, nilai)
  loop
    select a.atttypid::regtype into tipe
    from pg_attribute a
    join pg_type t on t.oid = a.atttypid
    where a.attrelid = to_regclass('public.' || kolom.tabel)
      and a.attname = 'status'
      and not a.attisdropped
      and t.typtype = 'e';

    if tipe is null then
      continue;
    end if;

    foreach nilai in array kolom.nilai loop
      execute format('alter type %s add value if not exists %L', tipe, nilai);
    end loop;
  end loop;
end
$$;

-- ------------------------------------------------------------
-- 1. Setujui / tolak (penjaga status diperbaiki)
-- ------------------------------------------------------------

create or replace function public.putuskan_pesanan_sanggar(
  p_item uuid,
  p_setuju boolean,
  p_alasan text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item public.pesanan_item;
  v_status_item text;
  v_status_group text;
  v_alasan text := nullif(btrim(coalesce(p_alasan, '')), '');
  v_menunggu integer;
  v_diterima integer;
begin
  select * into v_item
  from public.pesanan_item
  where id = p_item
  for update;

  if not found then
    raise exception 'Pesanan tidak ditemukan.';
  end if;

  if v_item.sanggar_id is null
     or not exists (
       select 1 from public.sanggar_kelolaan() s(id)
       where s.id = v_item.sanggar_id
     ) then
    raise exception 'Pesanan ini bukan milik sanggar yang kamu kelola.';
  end if;

  v_status_item := lower(coalesce(v_item.status::text, ''));
  if v_item.diputuskan_at is not null
     or v_status_item in (
       'diterima', 'dikonfirmasi', 'confirmed',
       'ditolak', 'selesai', 'completed'
     ) then
    raise exception 'Pesanan ini sudah diputuskan.';
  end if;

  if not p_setuju and v_alasan is null then
    raise exception 'Alasan penolakan wajib diisi.';
  end if;

  select lower(coalesce(status::text, '')) into v_status_group
  from public.pesanan_group
  where id = v_item.pesanan_group_id
  for update;

  if v_status_group in ('selesai', 'completed') then
    raise exception 'Pesanan sudah selesai.';
  end if;

  -- Literal terpisah (bukan CASE): CASE bertipe text dan tidak bisa
  -- langsung disimpan bila kolom status berupa enum.
  if p_setuju then
    update public.pesanan_item
    set status = 'diterima', catatan_sanggar = v_alasan, diputuskan_at = now()
    where id = p_item;
  else
    update public.pesanan_item
    set status = 'ditolak', catatan_sanggar = v_alasan, diputuskan_at = now()
    where id = p_item;
  end if;

  -- Item lain dianggap menunggu selama belum berstatus keputusan.
  select
    count(*) filter (
      where diputuskan_at is null
        and lower(coalesce(status::text, '')) not in (
          'diterima', 'dikonfirmasi', 'confirmed',
          'ditolak', 'selesai', 'completed'
        )
    ),
    count(*) filter (
      where lower(coalesce(status::text, ''))
        in ('diterima', 'dikonfirmasi', 'confirmed')
    )
  into v_menunggu, v_diterima
  from public.pesanan_item
  where pesanan_group_id = v_item.pesanan_group_id;

  if v_menunggu = 0 and v_diterima > 0
     and v_status_group is distinct from 'dibayar' then
    update public.pesanan_group
    set status = 'dibayar', confirmed_at = now()
    where id = v_item.pesanan_group_id;
  else
    -- Sentuh baris agar riwayat pelanggan menerima pembaruan real-time.
    update public.pesanan_group
    set status = status
    where id = v_item.pesanan_group_id;
  end if;

  return case when p_setuju then 'diterima' else 'ditolak' end;
end;
$$;

revoke all on function public.putuskan_pesanan_sanggar(uuid, boolean, text)
  from public, anon;
grant execute on function public.putuskan_pesanan_sanggar(uuid, boolean, text)
  to authenticated;

-- ------------------------------------------------------------
-- 2. Pelanggan menyelesaikan pesanan
-- ------------------------------------------------------------

create or replace function public.selesaikan_pesanan(p_group uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.pesanan_group;
  v_status text;
  v_disetujui integer;
  v_mulai_terakhir timestamp;
  -- Admin Dinas (role 'admin' atau email admin utama, sama dengan
  -- AuthService.isAdmin) boleh menutup pesanan kapan saja.
  v_admin boolean := exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'admin'
  ) or lower(coalesce(auth.jwt() ->> 'email', ''))
       = 'magangdinaskebudayaan@gmail.com';
begin
  if v_uid is null then
    raise exception 'Harus login untuk menyelesaikan pesanan.';
  end if;

  select * into v_group
  from public.pesanan_group
  where id = p_group
  for update;

  if not found or (v_group.user_id is distinct from v_uid and not v_admin) then
    raise exception 'Pesanan tidak ditemukan.';
  end if;

  v_status := lower(coalesce(v_group.status::text, ''));
  if v_status in ('selesai', 'completed') then
    return 'selesai';
  end if;

  -- Harus sudah disetujui: status group dibayar, atau ada item yang
  -- disetujui sanggar.
  select count(*) filter (
           where lower(coalesce(status::text, ''))
             in ('diterima', 'dikonfirmasi', 'confirmed')
         )
  into v_disetujui
  from public.pesanan_item
  where pesanan_group_id = p_group;

  if not v_admin and v_status <> 'dibayar' and v_disetujui = 0 then
    raise exception 'Pesanan belum disetujui sanggar.';
  end if;

  -- Acara terakhir (yang tidak ditolak) harus sudah dimulai.
  select max(
           tanggal_acara::date
           + coalesce(nullif(btrim(waktu_acara::text), ''), '00:00')::time
         )
  into v_mulai_terakhir
  from public.pesanan_item
  where pesanan_group_id = p_group
    and lower(coalesce(status::text, '')) <> 'ditolak';

  if not v_admin
     and v_mulai_terakhir is not null
     and v_mulai_terakhir > (now() at time zone 'Asia/Jakarta') then
    raise exception 'Pesanan bisa diselesaikan setelah acara dimulai.';
  end if;

  update public.pesanan_item
  set status = 'selesai'
  where pesanan_group_id = p_group
    and lower(coalesce(status::text, '')) <> 'ditolak';

  update public.pesanan_group
  set status = 'selesai'
  where id = p_group;

  return 'selesai';
end;
$$;

revoke all on function public.selesaikan_pesanan(uuid) from public, anon;
grant execute on function public.selesaikan_pesanan(uuid) to authenticated;
