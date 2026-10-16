-- ============================================================
-- PEMUSIK: PROFIL LENGKAP & KARYA LAMBARA DIMAS (DIMS)
-- ============================================================
--
-- 1. Profil Lambara Dimas. Baris yang sudah ada (dicocokkan lewat
--    nama / nama panggung) diperbarui; bila belum ada, baris baru dibuat.
--    Peran & penugasan masuk Prestasi; pentas mancanegara masuk
--    Pengalaman Berkesenian (keduanya tampil di detail pemusik).
-- 2. Empat karya musik di pemusik_karya. Karya yang sudah ada (judul
--    sama) diperbarui, bukan dihapus, agar pesanan yang merujuk
--    pemusik_karya_id tetap utuh. Harga = harga contoh.
--
-- Kolom tambahan berasal dari migrasi 20261016000100 & 20261016000200;
-- diulang di sini (if not exists) agar migrasi ini berdiri sendiri.
-- Aman dijalankan berulang.
-- ============================================================

alter table public.pemusik
  add column if not exists organisasi text,
  add column if not exists pengalaman_berkesenian text[],
  add column if not exists pengalaman_berkesenian_en text[];

alter table public.pemusik_karya
  add column if not exists tahun_karya smallint;

do $$
declare
  v_id uuid;
  v_karya record;
  v_karya_id uuid;
begin
  select id into v_id
  from public.pemusik
  where nama_musisi ilike '%lambara%dimas%'
     or nama_musisi ilike '%dimas%lambara%'
     or nama_panggung ilike 'dims'
  order by id
  limit 1;

  if v_id is null then
    insert into public.pemusik (nama_musisi, jenis_pemusik)
    values ('Lambara Dimas', 'solo')
    returning id into v_id;
  end if;

  update public.pemusik
  set
    nama_musisi = 'Lambara Dimas',
    nama_musisi_en = 'Lambara Dimas',
    nama_panggung = 'Dims',
    nama_panggung_en = 'Dims',
    kontak_wa = '081288868717',
    email = 'Lambaradimas2@gmail.com',
    link_instagram = 'dimaslambara',
    alamat_lengkap = 'Jl. AMD28 No. 56 RT. 06/005',
    alamat_lengkap_en = 'Jl. AMD28 No. 56 RT. 06/005',
    organisasi = 'Sanggar Widya Pelangi',
    genre_musik = array['Tradisional Betawi', 'Gambang Kromong Modern'],
    genre_musik_en = array['Traditional Betawi', 'Modern Gambang Kromong'],
    alat_musik = array['Accordion', 'Gambang Kromong', 'Bass'],
    alat_musik_en = array['Accordion', 'Gambang Kromong', 'Bass'],
    layanan = array['Penata Musik', 'Music Director', 'Audio Engineer'],
    layanan_en = array['Music Arranger', 'Music Director', 'Audio Engineer'],
    prestasi_penghargaan =
      '• Music Director Upacara HUT RI di IKN 2024' || E'\n' ||
      '• Music Director Pangeran Astawana Kemenparekraf 2020' || E'\n' ||
      '• Pengajar Musik Tradisional PPSB Disbud DKI',
    prestasi_penghargaan_en =
      '• Music Director, Indonesian Independence Day Ceremony at IKN 2024'
      || E'\n' ||
      '• Music Director, Pangeran Astawana, Ministry of Tourism and '
      'Creative Economy (Kemenparekraf) 2020' || E'\n' ||
      '• Traditional Music Instructor, PPSB Disbud DKI Jakarta',
    pengalaman_berkesenian = array[
      'Fête de l''archipel, Paris, Prancis 2023 & 2024',
      'Cultural Forum Bangkok, Thailand 2022'
    ],
    pengalaman_berkesenian_en = array[
      'Fête de l''archipel, Paris, France 2023 & 2024',
      'Cultural Forum Bangkok, Thailand 2022'
    ],
    -- Biografi singkat hanya bila belum ada; biografi yang sudah diisi
    -- admin tidak ditimpa.
    deskripsi_biografi = coalesce(
      nullif(trim(deskripsi_biografi), ''),
      'Lambara Dimas (Dims) adalah penata musik dan music director tradisi '
      'Betawi yang bernaung di Sanggar Widya Pelangi. Ia memainkan '
      'accordion, gambang kromong, dan bass, serta mengembangkan gambang '
      'kromong modern. Selain mengajar musik tradisional di PPSB Disbud DKI, '
      'Dims pernah menjadi music director Upacara HUT RI di IKN 2024 dan '
      'tampil di Cultural Forum Bangkok 2022 serta Fête de l''archipel '
      'di Paris pada 2023 dan 2024.'
    ),
    deskripsi_biografi_en = coalesce(
      nullif(trim(deskripsi_biografi_en), ''),
      'Lambara Dimas (Dims) is a Betawi traditional music arranger and '
      'music director from Sanggar Widya Pelangi. He plays the accordion, '
      'gambang kromong and bass, and develops modern gambang kromong. '
      'Besides teaching traditional music at PPSB Disbud DKI, Dims was the '
      'music director of the 2024 Independence Day Ceremony at IKN and has '
      'performed at the Cultural Forum Bangkok 2022 and Fête de l''archipel '
      'in Paris in 2023 and 2024.'
    )
  where id = v_id;

  for v_karya in
    select *
    from (values
      (1, 'Kembang Tji Ondet', 2019::smallint, '4 menit', '4 min', 1500000),
      (2, 'Di Rumeh Aje', 2020::smallint, '5 menit', '5 min', 1750000),
      (3, 'Jakarta Ceria', 2024::smallint, '5 menit', '5 min', 1750000),
      (4, 'Topeng Perjalanan', 2024::smallint,
        '4 menit 50 detik', '4 min 50 sec', 1650000)
    ) as k(urutan, judul, tahun, durasi, durasi_en, harga)
  loop
    select id into v_karya_id
    from public.pemusik_karya
    where pemusik_id = v_id and judul_karya ilike v_karya.judul
    limit 1;

    if v_karya_id is null then
      insert into public.pemusik_karya (pemusik_id, judul_karya, is_unggulan)
      values (v_id, v_karya.judul, false)
      returning id into v_karya_id;
    end if;

    update public.pemusik_karya
    set
      judul_karya = v_karya.judul,
      judul_karya_en = v_karya.judul,
      jenis_karya = 'musik',
      jenis_karya_en = 'Music',
      tahun_karya = v_karya.tahun,
      durasi = v_karya.durasi,
      durasi_en = v_karya.durasi_en,
      harga = v_karya.harga,
      urutan = v_karya.urutan,
      instrumen = coalesce(instrumen, '{}'),
      instrumen_en = coalesce(instrumen_en, '{}'),
      deskripsi =
        'Kategori: Karya Musik Tradisi Betawi.' || E'\n' ||
        'Karya musik Betawi bernuansa gambang kromong oleh Lambara Dimas ('
        || v_karya.tahun || '), berdurasi ' || v_karya.durasi || '. Dapat '
        'dipesan untuk dipentaskan di acara, festival, maupun upacara.',
      deskripsi_en =
        'Category: Betawi Traditional Music Work.' || E'\n' ||
        'A gambang kromong-flavoured Betawi music work by Lambara Dimas ('
        || v_karya.tahun || '), running ' || v_karya.durasi_en || '. '
        'Available to book for events, festivals and ceremonies.'
    where id = v_karya_id;
  end loop;
end $$;
