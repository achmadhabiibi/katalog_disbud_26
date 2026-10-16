-- ============================================================
-- DAFTAR MANDIRI PENGELOLA PEMUSIK
-- ============================================================
--
-- Alur RegisterPemusikScreen (lib/auth/register_pemusik_screen.dart):
--   A. auth.signUp(email, password)            -> akun Supabase Auth
--   B. baris baru public.pemusik (profil awal)  -> pemusik_id
--   C. baris public.user_roles (role 'pemusik', pemusik_id)
--
-- Langkah B & C dijalankan RPC daftar_pengelola_pemusik() dalam satu
-- transaksi, bukan insert langsung dari aplikasi: kebijakan INSERT
-- terbuka di user_roles akan membuat akun mana pun bisa memberi dirinya
-- peran lain atau menautkan diri ke pemusik milik orang lain. Fungsi
-- ini hanya pernah membuat pemusik BARU dan menautkannya ke
-- auth.uid() dengan peran 'pemusik'.
--
-- Satu akun = satu pemusik. Memanggil ulang (mis. jaringan putus
-- setelah commit) mengembalikan pemusik_id yang sudah ada. Akun admin
-- dan pengelola sanggar ditolak.
--
-- Prasyarat: 20261006000100 (adalah_admin, pemusik.wilayah) dan
-- 20261016000500 (user_roles.pemusik_id). Aman dijalankan berulang.
-- ============================================================

create or replace function public.daftar_pengelola_pemusik(
  p_nama_musisi text,
  p_nama_panggung text default null,
  p_kontak_wa text default null,
  p_wilayah text default null,
  p_genre_musik text[] default '{}',
  p_alat_musik text[] default '{}'
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_email text := nullif(lower(coalesce(auth.jwt() ->> 'email', '')), '');
  v_nama text := nullif(trim(coalesce(p_nama_musisi, '')), '');
  v_panggung text := nullif(trim(coalesce(p_nama_panggung, '')), '');
  v_wa text := nullif(regexp_replace(coalesce(p_kontak_wa, ''), '[^0-9+]', '', 'g'), '');
  v_wilayah text := nullif(trim(coalesce(p_wilayah, '')), '');
  v_genre text[];
  v_alat text[];
  v_baris public.pemusik;
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'belum_login' using errcode = '28000';
  end if;

  if public.adalah_admin() then
    raise exception 'akun_admin' using errcode = '42501';
  end if;

  -- Sudah terdaftar sebagai pengelola pemusik: kembalikan yang ada.
  select r.pemusik_id into v_id
  from public.user_roles r
  where r.user_id = v_uid and r.role = 'pemusik' and r.pemusik_id is not null
  limit 1;
  if v_id is not null then
    return v_id;
  end if;

  if exists (
    select 1 from public.user_roles r
    where r.user_id = v_uid and r.role = 'sanggar'
  ) then
    raise exception 'akun_sanggar' using errcode = '42501';
  end if;

  -- ---- Validasi ----
  if v_nama is null or char_length(v_nama) > 120 then
    raise exception 'nama_tidak_valid' using errcode = '22023';
  end if;
  if char_length(coalesce(v_panggung, '')) > 120 then
    raise exception 'nama_panggung_tidak_valid' using errcode = '22023';
  end if;
  if v_wa is not null and v_wa !~ '^\+?[0-9]{8,15}$' then
    raise exception 'kontak_wa_tidak_valid' using errcode = '22023';
  end if;
  if v_wilayah is not null and v_wilayah not in (
    'Jakarta Selatan', 'Jakarta Timur', 'Jakarta Pusat',
    'Jakarta Barat', 'Jakarta Utara'
  ) then
    raise exception 'wilayah_tidak_valid' using errcode = '22023';
  end if;

  -- Rapikan daftar: buang kosong & duplikat, batasi jumlah & panjang.
  select coalesce(array_agg(t order by urut), '{}') into v_genre
  from (
    select distinct on (lower(trim(x))) trim(x) as t, n as urut
    from unnest(coalesce(p_genre_musik, '{}')) with ordinality as u(x, n)
    where trim(coalesce(x, '')) <> ''
    order by lower(trim(x)), n
  ) s;
  select coalesce(array_agg(t order by urut), '{}') into v_alat
  from (
    select distinct on (lower(trim(x))) trim(x) as t, n as urut
    from unnest(coalesce(p_alat_musik, '{}')) with ordinality as u(x, n)
    where trim(coalesce(x, '')) <> ''
    order by lower(trim(x)), n
  ) s;
  if cardinality(v_genre) > 20 or cardinality(v_alat) > 30
     or exists (select 1 from unnest(v_genre || v_alat) x where char_length(x) > 60)
  then
    raise exception 'daftar_terlalu_panjang' using errcode = '22023';
  end if;

  -- ---- B. Profil pemusik ----
  -- jsonb_populate_record menyesuaikan nilai dengan tipe kolom yang
  -- sebenarnya (genre_musik / alat_musik bisa text[] atau jsonb).
  v_baris := jsonb_populate_record(
    null::public.pemusik,
    jsonb_build_object(
      'nama_musisi', v_nama,
      'nama_panggung', v_panggung,
      'kontak_wa', v_wa,
      'email', v_email,
      'wilayah', v_wilayah,
      'jenis_pemusik', 'solo',
      'genre_musik', to_jsonb(v_genre),
      'alat_musik', to_jsonb(v_alat)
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

  -- ---- C. Peran pengelola ----
  update public.user_roles
  set pemusik_id = v_id
  where user_id = v_uid and role = 'pemusik';

  if not found then
    begin
      insert into public.user_roles (user_id, role, pemusik_id)
      values (v_uid, 'pemusik', v_id);
    exception when unique_violation then
      -- user_roles bisa unik per user_id (dibuat lewat Dashboard):
      -- ubah baris peran lain (bukan admin / sanggar) menjadi pemusik.
      update public.user_roles
      set role = 'pemusik', pemusik_id = v_id
      where user_id = v_uid and role not in ('admin', 'sanggar');
    end;
  end if;

  return v_id;
end;
$$;

revoke all on function public.daftar_pengelola_pemusik(
  text, text, text, text, text[], text[]
) from public, anon;
grant execute on function public.daftar_pengelola_pemusik(
  text, text, text, text, text[], text[]
) to authenticated;
