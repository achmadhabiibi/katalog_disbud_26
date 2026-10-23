-- ============================================================
-- DASHBOARD PEMUSIK: PESANAN & PENAUTAN PROFIL KATALOG
-- ============================================================
--
-- 1. Pengelola pemusik MELIHAT pesanan untuk pemusiknya (sama dengan
--    pengelola sanggar, migrasi 20260929000000). Dipakai menu
--    "Pesanan & Booking" di Dashboard Pemusik.
--
-- 2. putuskan_pengajuan_pemusik (migrasi 20261023000100) selalu
--    membuat baris pemusik baru. Bila pemusiknya sudah ada di katalog
--    (mis. Sumitra Adi Kusuma beserta karya "Jawara Ngotek"), akun
--    pengaju tertaut ke salinan kosong: dashboard menampilkan 0 karya
--    dan kelengkapan rendah, padahal halaman publik pemusik aslinya
--    lengkap. Kini profil katalog yang belum punya pengelola, cocok
--    lewat email lalu nama musisi, dipakai lebih dulu.
--
-- 3. Perbaikan akun yang sudah terlanjur tertaut ke salinan kosong:
--    tautan dipindah ke profil katalog bila salinannya belum punya
--    karya maupun pesanan dan hanya ada SATU profil katalog yang
--    cocok. Salinan kosong tidak dihapus di sini.
--
-- Prasyarat: 20261016000500 (pemusik_kelolaan), 20261023000100.
-- Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Pesanan untuk pengelola pemusik (baca saja)
-- ------------------------------------------------------------

create or replace function public.pesanan_group_pemusik_kelolaan()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select distinct pi.pesanan_group_id
  from public.pesanan_item pi
  where pi.pemusik_id in (select public.pemusik_kelolaan())
$$;

revoke all on function public.pesanan_group_pemusik_kelolaan() from public, anon;
grant execute on function public.pesanan_group_pemusik_kelolaan() to authenticated;

drop policy if exists "Pengelola pemusik melihat item pesanan" on public.pesanan_item;
create policy "Pengelola pemusik melihat item pesanan"
on public.pesanan_item for select to authenticated
using (pemusik_id in (select public.pemusik_kelolaan()));

drop policy if exists "Pengelola pemusik melihat pesanan" on public.pesanan_group;
create policy "Pengelola pemusik melihat pesanan"
on public.pesanan_group for select to authenticated
using (id in (select public.pesanan_group_pemusik_kelolaan()));

-- ------------------------------------------------------------
-- 2. Persetujuan memakai profil katalog yang sudah ada
-- ------------------------------------------------------------

-- Profil katalog tanpa pengelola yang cocok dengan pengajuan: email
-- pengaju lebih dulu, lalu nama musisi (tanpa beda huruf besar/kecil).
create or replace function public.pemusik_katalog_untuk_pengajuan(
  p_email text,
  p_nama text
)
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select p.id
  from public.pemusik p
  where not exists (
      select 1 from public.user_roles r where r.pemusik_id = p.id
    )
    and (
      (nullif(p_email, '') is not null
        and lower(trim(coalesce(p.email::text, ''))) = lower(trim(p_email)))
      or lower(trim(coalesce(p.nama_musisi::text, '')))
         = lower(trim(coalesce(p_nama, '')))
    )
  order by
    (nullif(p_email, '') is not null
      and lower(trim(coalesce(p.email::text, ''))) = lower(trim(p_email))) desc,
    p.id
$$;

revoke all on function public.pemusik_katalog_untuk_pengajuan(text, text)
  from public, anon, authenticated;

create or replace function public.putuskan_pengajuan_pemusik(
  p_id uuid,
  p_setuju boolean,
  p_alasan text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.pengajuan_pemusik;
  v_baris public.pemusik;
  v_id uuid;
  v_wa text;
begin
  if not public.adalah_admin() then
    raise exception 'Hanya Admin Pusat yang dapat memverifikasi pengajuan.'
      using errcode = '42501';
  end if;

  select * into v
  from public.pengajuan_pemusik
  where id = p_id
  for update;

  if not found then
    raise exception 'Pengajuan tidak ditemukan.' using errcode = 'P0002';
  end if;
  if v.status <> 'pending' then
    raise exception 'Pengajuan ini sudah diputuskan (%).', v.status
      using errcode = 'P0001';
  end if;

  if not p_setuju then
    if coalesce(trim(p_alasan), '') = '' then
      raise exception 'Alasan penolakan wajib diisi.' using errcode = '22023';
    end if;
    update public.pengajuan_pemusik
    set status = 'rejected',
        alasan_penolakan = trim(p_alasan),
        diputuskan_oleh = auth.uid(),
        diputuskan_at = now()
    where id = p_id;
    return 'rejected';
  end if;

  if exists (
    select 1 from public.user_roles r
    where r.user_id = v.user_id and r.role = 'sanggar'
  ) then
    raise exception 'Akun pengaju sudah mengelola sanggar dan tidak dapat '
      'menjadi pengelola pemusik.' using errcode = 'P0001';
  end if;

  -- Akun sudah tertaut ke pemusik (mis. lewat alur lama): pakai yang ada.
  select r.pemusik_id into v_id
  from public.user_roles r
  where r.user_id = v.user_id and r.role = 'pemusik'
    and r.pemusik_id is not null
  limit 1;

  if v_id is null then
    v_wa := nullif(regexp_replace(coalesce(v.pic_telepon, ''), '[^0-9+]', '', 'g'), '');

    select k into v_id
    from public.pemusik_katalog_untuk_pengajuan(v.pemohon_email, v.nama_musisi) k
    limit 1;

    if v_id is not null then
      -- Profil katalog sudah dikurasi admin: hanya kolom kosong yang
      -- dilengkapi dari pengajuan.
      update public.pemusik
      set nama_panggung = coalesce(
            nullif(trim(coalesce(nama_panggung, '')), ''),
            nullif(trim(coalesce(v.nama_panggung, '')), '')
          ),
          kontak_wa = coalesce(nullif(trim(coalesce(kontak_wa, '')), ''), v_wa),
          email = coalesce(nullif(trim(coalesce(email, '')), ''), v.pemohon_email),
          wilayah = coalesce(nullif(trim(coalesce(wilayah, '')), ''), v.wilayah)
      where id = v_id;
    else
      -- jsonb_populate_record menyesuaikan nilai dengan tipe kolom yang
      -- sebenarnya (genre_musik / alat_musik bisa text[] atau jsonb).
      v_baris := jsonb_populate_record(
        null::public.pemusik,
        jsonb_build_object(
          'nama_musisi', trim(v.nama_musisi),
          'nama_panggung', nullif(trim(coalesce(v.nama_panggung, '')), ''),
          'kontak_wa', v_wa,
          'email', v.pemohon_email,
          'wilayah', v.wilayah,
          'jenis_pemusik', 'solo',
          'genre_musik', to_jsonb(v.genre_musik),
          'alat_musik', to_jsonb(v.alat_musik)
        )
      );

      insert into public.pemusik (
        nama_musisi, nama_panggung, kontak_wa, email, wilayah,
        jenis_pemusik, genre_musik, alat_musik
      )
      values (
        v_baris.nama_musisi, v_baris.nama_panggung, v_baris.kontak_wa,
        v_baris.email, v_baris.wilayah, v_baris.jenis_pemusik,
        v_baris.genre_musik, v_baris.alat_musik
      )
      returning id into v_id;
    end if;

    update public.user_roles
    set pemusik_id = v_id
    where user_id = v.user_id and role = 'pemusik';

    if not found then
      begin
        insert into public.user_roles (user_id, role, pemusik_id)
        values (v.user_id, 'pemusik', v_id);
      exception when unique_violation then
        -- user_roles bisa unik per user_id (dibuat lewat Dashboard):
        -- ubah baris peran lain (bukan admin / sanggar) menjadi pemusik.
        update public.user_roles
        set role = 'pemusik', pemusik_id = v_id
        where user_id = v.user_id and role not in ('admin', 'sanggar');
      end;
    end if;
  end if;

  update public.pengajuan_pemusik
  set status = 'approved',
      alasan_penolakan = null,
      diputuskan_oleh = auth.uid(),
      diputuskan_at = now(),
      pemusik_id = v_id
  where id = p_id;

  return 'approved';
end;
$$;

revoke all on function public.putuskan_pengajuan_pemusik(uuid, boolean, text)
  from public, anon;
grant execute on function public.putuskan_pengajuan_pemusik(uuid, boolean, text)
  to authenticated;

-- ------------------------------------------------------------
-- 3. Pindahkan akun yang tertaut ke salinan kosong
-- ------------------------------------------------------------

do $$
declare
  v record;
  v_katalog uuid[];
begin
  for v in
    select pp.id, pp.user_id, pp.pemusik_id, pp.pemohon_email, pp.nama_musisi
    from public.pengajuan_pemusik pp
    join public.user_roles r
      on r.user_id = pp.user_id
     and r.role = 'pemusik'
     and r.pemusik_id = pp.pemusik_id
    where pp.status = 'approved'
      and pp.pemusik_id is not null
      and not exists (
        select 1 from public.pemusik_karya k where k.pemusik_id = pp.pemusik_id
      )
      and not exists (
        select 1 from public.pesanan_item pi where pi.pemusik_id = pp.pemusik_id
      )
  loop
    select array_agg(k) into v_katalog
    from public.pemusik_katalog_untuk_pengajuan(v.pemohon_email, v.nama_musisi) k
    where k <> v.pemusik_id;

    -- Lebih dari satu kandidat: dibiarkan, diputuskan admin manual.
    if coalesce(cardinality(v_katalog), 0) <> 1 then
      continue;
    end if;

    update public.user_roles
    set pemusik_id = v_katalog[1]
    where user_id = v.user_id and role = 'pemusik'
      and pemusik_id = v.pemusik_id;

    update public.pengajuan_pemusik
    set pemusik_id = v_katalog[1]
    where id = v.id;

    raise notice 'Pengajuan %: akun dipindah dari pemusik % ke profil katalog %',
      v.id, v.pemusik_id, v_katalog[1];
  end loop;
end
$$;

notify pgrst, 'reload schema';
