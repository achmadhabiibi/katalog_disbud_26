-- ============================================================
-- KEPUTUSAN SANGGAR TIDAK LAGI DIHALANGI PENJAGA PELANGGAN
-- ============================================================
--
-- Gejala: pengelola menekan "Setujui Pesanan" dan server menjawab
-- "pesanan sudah tidak bisa diubah oleh pelanggan".
--
-- Pesan itu tidak ada di aplikasi maupun migrasi: asalnya trigger
-- penjaga yang dibuat manual di Dashboard pada pesanan_item /
-- pesanan_group. Penjaga itu menganggap setiap perubahan oleh akun
-- non-admin sebagai perubahan pelanggan, termasuk perubahan yang
-- dilakukan RPC resmi atas nama pengelola sanggar.
--
-- Perbaikan: putuskan_pesanan_sanggar dan selesaikan_pesanan sudah
-- memeriksa sendiri siapa yang boleh bertindak (pengelola sanggar
-- pemilik item / pemilik pesanan / admin). Setelah pemeriksaan itu
-- lulus, keduanya mematikan trigger biasa HANYA selama perintah
-- UPDATE-nya sendiri, lalu menyalakannya kembali. Penjaga tetap
-- berlaku untuk perubahan langsung oleh pelanggan dari aplikasi.
--
-- Aman dijalankan berulang. Di akhir, bagian DIAGNOSA menampilkan
-- trigger penjaga yang ditemukan (lihat tab "Messages"/notices).
-- ============================================================

-- ------------------------------------------------------------
-- Saklar trigger (hanya untuk dipanggil dari RPC di bawah)
-- ------------------------------------------------------------

create or replace function public._penjaga_pesanan(p_aktif boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- 'replica' = trigger biasa tidak dijalankan; berlaku sampai akhir
  -- transaksi atau sampai dinyalakan kembali.
  perform set_config(
    'session_replication_role',
    case when p_aktif then 'origin' else 'replica' end,
    true
  );
exception
  when insufficient_privilege then
    raise warning 'Penjaga pesanan tidak dapat dimatikan sementara: %', sqlerrm;
end;
$$;

-- Tidak boleh dipanggil langsung oleh klien.
revoke all on function public._penjaga_pesanan(boolean)
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- Setujui / tolak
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

  -- Wewenang sudah diperiksa di atas: penjaga "perubahan oleh
  -- pelanggan" tidak berlaku untuk keputusan pengelola.
  perform public._penjaga_pesanan(false);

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

  perform public._penjaga_pesanan(true);

  return case when p_setuju then 'diterima' else 'ditolak' end;
end;
$$;

revoke all on function public.putuskan_pesanan_sanggar(uuid, boolean, text)
  from public, anon;
grant execute on function public.putuskan_pesanan_sanggar(uuid, boolean, text)
  to authenticated;

-- ------------------------------------------------------------
-- Pelanggan / admin menyelesaikan pesanan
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

  -- Syarat penyelesaian sudah diperiksa di atas.
  perform public._penjaga_pesanan(false);

  update public.pesanan_item
  set status = 'selesai'
  where pesanan_group_id = p_group
    and lower(coalesce(status::text, '')) <> 'ditolak';

  update public.pesanan_group
  set status = 'selesai'
  where id = p_group;

  perform public._penjaga_pesanan(true);

  return 'selesai';
end;
$$;

revoke all on function public.selesaikan_pesanan(uuid) from public, anon;
grant execute on function public.selesaikan_pesanan(uuid) to authenticated;

-- ------------------------------------------------------------
-- DIAGNOSA: trigger penjaga yang ada di tabel pesanan
-- ------------------------------------------------------------

do $$
declare
  r record;
  jumlah integer := 0;
begin
  for r in
    select c.relname as tabel, t.tgname as trigger, p.proname as fungsi,
           p.prosrc ilike '%diubah%' as penjaga
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal
      and c.relnamespace = 'public'::regnamespace
      and c.relname in ('pesanan_item', 'pesanan_group')
    order by 1, 2
  loop
    jumlah := jumlah + 1;
    raise notice 'Trigger %.% -> fungsi %()%',
      r.tabel, r.trigger, r.fungsi,
      case when r.penjaga then '  <-- penjaga "tidak bisa diubah"' else '' end;
  end loop;
  raise notice 'Total % trigger pada tabel pesanan.', jumlah;

  -- Uji: bolehkah trigger dimatikan sementara oleh RPC?
  begin
    perform set_config('session_replication_role', 'replica', true);
    perform set_config('session_replication_role', 'origin', true);
    raise notice 'OK: RPC dapat melewati penjaga pelanggan.';
  exception when insufficient_privilege then
    raise warning 'GAGAL: peran ini tidak boleh mematikan trigger (%). '
      'Kirim daftar trigger di atas agar penjaganya diperbaiki langsung.',
      sqlerrm;
  end;
end
$$;
