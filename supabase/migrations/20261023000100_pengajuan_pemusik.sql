-- ============================================================
-- DAFTAR AKUN PEMUSIK (PENGAJUAN, DIVERIFIKASI ADMIN PUSAT)
-- ============================================================
--
-- Sebelumnya RegisterPemusikScreen langsung membuat profil pemusik dan
-- peran pengelola lewat RPC daftar_pengelola_pemusik (migrasi
-- 20261016000600). Kini alurnya sama dengan Daftar Akun Sanggar
-- (20261012000000 + 20261022000000):
--
--   pengajuan_pemusik      satu baris per pengajuan: profil awal
--                          pemusik, Informasi Pendaftar / PIC, dokumen;
--                          status 'pending' (menunggu verifikasi) ->
--                          'approved' / 'rejected'
--   bucket dokumen_pemusik privat; '<user_id>/<waktu>.<ext>'
--   putuskan_pengajuan_pemusik(p_id, p_setuju, p_alasan)
--                          hanya Admin Pusat (adalah_admin)
--
-- Disetujui = baris public.pemusik dibuat dari isian pengajuan dan
-- akun pengaju ditautkan sebagai pengelolanya (user_roles role
-- 'pemusik' + pemusik_id), sama dengan langkah B & C RPC lama. Login
-- berikutnya langsung ke Dashboard Pemusik.
--
-- RPC daftar_pengelola_pemusik tidak lagi boleh dipanggil akun biasa:
-- tanpa itu verifikasi Admin Pusat bisa dilewati lewat API.
--
-- Prasyarat: 20261006000100 (adalah_admin, pemusik.wilayah),
-- 20261016000500 (user_roles.pemusik_id). Aman dijalankan berulang.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Tabel pengajuan
-- ------------------------------------------------------------

create table if not exists public.pengajuan_pemusik (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,

  -- Profil awal pemusik (dibuat saat disetujui).
  nama_musisi text not null,
  nama_panggung text,
  wilayah text,
  genre_musik text[] not null default '{}',
  alat_musik text[] not null default '{}',

  -- Informasi Pendaftar / PIC. pic_telepon menjadi kontak_wa pemusik.
  pic_nama text not null,
  pic_telepon text not null,
  pic_jabatan text,

  -- Dokumen Profil / Portofolio: path di bucket dokumen_pemusik.
  dokumen_url text not null,
  nama_dokumen text,
  catatan text,

  -- Diisi trigger dari token login, untuk ditampilkan ke admin.
  pemohon_email text,
  pemohon_nama text,

  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  alasan_penolakan text,
  diputuskan_oleh uuid references auth.users (id) on delete set null,
  diputuskan_at timestamptz,
  -- Pemusik yang dibuat saat disetujui.
  pemusik_id uuid references public.pemusik (id) on delete set null,
  created_at timestamptz not null default now(),

  constraint pengajuan_pemusik_panjang check (
    char_length(nama_musisi) between 1 and 120
    and char_length(coalesce(nama_panggung, '')) <= 120
    and char_length(pic_nama) between 1 and 120
    and char_length(pic_telepon) <= 30
    and char_length(coalesce(pic_jabatan, '')) <= 60
    and char_length(coalesce(catatan, '')) <= 500
    and cardinality(genre_musik) <= 20
    and cardinality(alat_musik) <= 30
  ),
  constraint pengajuan_pemusik_wilayah check (
    wilayah is null or wilayah in (
      'Jakarta Selatan', 'Jakarta Timur', 'Jakarta Pusat',
      'Jakarta Barat', 'Jakarta Utara'
    )
  )
);

create index if not exists pengajuan_pemusik_status_idx
  on public.pengajuan_pemusik (status, created_at desc);
create index if not exists pengajuan_pemusik_user_idx
  on public.pengajuan_pemusik (user_id, created_at desc);

-- Satu pengajuan menunggu per akun (kirim ulang setelah ditolak boleh).
create unique index if not exists pengajuan_pemusik_satu_pending
  on public.pengajuan_pemusik (user_id)
  where status = 'pending';

-- Nilai awal dipaksa server: pengaju tidak bisa mengirim pengajuan
-- yang sudah "approved" atau atas nama akun lain.
create or replace function public.jaga_pengajuan_pemusik()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_meta jsonb := coalesce(auth.jwt() -> 'user_metadata', '{}'::jsonb);
begin
  new.user_id := auth.uid();
  new.status := 'pending';
  new.alasan_penolakan := null;
  new.diputuskan_oleh := null;
  new.diputuskan_at := null;
  new.pemusik_id := null;
  new.created_at := now();
  new.pemohon_email := nullif(lower(coalesce(auth.jwt() ->> 'email', '')), '');
  new.pemohon_nama := coalesce(
    nullif(trim(v_meta ->> 'full_name'), ''),
    nullif(trim(v_meta ->> 'nama'), ''),
    nullif(trim(v_meta ->> 'name'), '')
  );
  return new;
end;
$$;

drop trigger if exists jaga_pengajuan_pemusik on public.pengajuan_pemusik;
create trigger jaga_pengajuan_pemusik
before insert on public.pengajuan_pemusik
for each row execute function public.jaga_pengajuan_pemusik();

alter table public.pengajuan_pemusik enable row level security;

revoke all on public.pengajuan_pemusik from anon;
grant select, insert on public.pengajuan_pemusik to authenticated;

drop policy if exists "Pengaju & admin membaca pengajuan pemusik"
  on public.pengajuan_pemusik;
create policy "Pengaju & admin membaca pengajuan pemusik"
on public.pengajuan_pemusik for select to authenticated
using (user_id = auth.uid() or public.adalah_admin());

-- Akun pribadi saja (bukan admin), dokumen di folder akunnya sendiri.
drop policy if exists "Akun pribadi mengajukan akun pemusik"
  on public.pengajuan_pemusik;
create policy "Akun pribadi mengajukan akun pemusik"
on public.pengajuan_pemusik for insert to authenticated
with check (
  user_id = auth.uid()
  and not public.adalah_admin()
  and split_part(dokumen_url, '/', 1) = auth.uid()::text
);

-- ------------------------------------------------------------
-- 2. Bucket dokumen_pemusik (privat)
-- ------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'dokumen_pemusik',
  'dokumen_pemusik',
  false,
  10 * 1024 * 1024,
  array['application/pdf', 'image/jpeg', 'image/png']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Pemilik mengunggah dokumen pemusik" on storage.objects;
create policy "Pemilik mengunggah dokumen pemusik"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'dokumen_pemusik'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Pemilik & admin membaca dokumen pemusik" on storage.objects;
create policy "Pemilik & admin membaca dokumen pemusik"
on storage.objects for select to authenticated
using (
  bucket_id = 'dokumen_pemusik'
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.adalah_admin()
  )
);

drop policy if exists "Pemilik & admin menghapus dokumen pemusik" on storage.objects;
create policy "Pemilik & admin menghapus dokumen pemusik"
on storage.objects for delete to authenticated
using (
  bucket_id = 'dokumen_pemusik'
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.adalah_admin()
  )
);

-- ------------------------------------------------------------
-- 3. Keputusan Admin Pusat
-- ------------------------------------------------------------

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
-- 4. Tutup jalur daftar langsung (tanpa verifikasi)
-- ------------------------------------------------------------

do $$
begin
  if to_regprocedure(
       'public.daftar_pengelola_pemusik(text, text, text, text, text[], text[])'
     ) is not null then
    revoke execute on function public.daftar_pengelola_pemusik(
      text, text, text, text, text[], text[]
    ) from authenticated;
  end if;
end
$$;

-- PostgREST memuat ulang skema agar tabel baru langsung bisa dipakai.
notify pgrst, 'reload schema';
