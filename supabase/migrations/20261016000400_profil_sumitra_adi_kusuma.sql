-- ============================================================
-- PEMUSIK: PROFIL LENGKAP & KARYA SUMITRA ADI KUSUMA (MITRA)
-- ============================================================
--
-- 1. Profil Sumitra Adi Kusuma. Baris yang sudah ada (dicocokkan lewat
--    nama / nama panggung) diperbarui; bila belum ada, baris baru dibuat.
--    Penghargaan & ringkasan misi kebudayaan masuk Prestasi; negara
--    tujuan misi kebudayaan masuk Pengalaman Berkesenian (keduanya
--    tampil di detail pemusik).
-- 2. Satu karya musik di pemusik_karya. Karya yang sudah ada (judul
--    sama) diperbarui, bukan dihapus, agar pesanan yang merujuk
--    pemusik_karya_id tetap utuh. Harga = harga contoh.
--
-- Kolom tambahan berasal dari migrasi 20261016000100 & 20261016000200;
-- diulang di sini (if not exists) agar migrasi ini berdiri sendiri.
-- Aman dijalankan berulang.
-- ============================================================

alter table public.pemusik
  add column if not exists link_facebook text,
  add column if not exists link_tiktok text,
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
  where nama_musisi ilike '%sumitra%adi%'
     or nama_musisi ilike '%sumitra%kusuma%'
     or nama_panggung ilike 'mitra'
  order by id
  limit 1;

  if v_id is null then
    insert into public.pemusik (nama_musisi, jenis_pemusik)
    values ('Sumitra Adi Kusuma', 'solo')
    returning id into v_id;
  end if;

  update public.pemusik
  set
    nama_musisi = 'Sumitra Adi Kusuma',
    nama_musisi_en = 'Sumitra Adi Kusuma',
    nama_panggung = 'Mitra',
    nama_panggung_en = 'Mitra',
    kontak_wa = '081384071940',
    email = 'sumitraadikusuma12@gmail.com',
    link_instagram = 'Sumitraadi',
    link_facebook = 'Sumitra Adi Kusuma Tohir',
    link_tiktok = 'Sumitraadikusuma',
    alamat_lengkap =
      'Jl. Buni Gg. Mangga RT.02 RW.04, Munjul, Cipayung, Jakarta Timur',
    alamat_lengkap_en =
      'Jl. Buni Gg. Mangga RT.02 RW.04, Munjul, Cipayung, East Jakarta',
    wilayah = 'Jakarta Timur',
    organisasi = 'Ketua Betawi Section Orkes Gambang Kromong Suara Lama',
    genre_musik = array['All Genre', 'Gambang Kromong', 'Tradisional Betawi'],
    genre_musik_en = array[
      'All Genres', 'Gambang Kromong', 'Traditional Betawi'
    ],
    alat_musik = array[
      'Gambang', 'Kromong', 'Samhyan', 'Kong Ahyan', 'Tehyan', 'Jihyan',
      'Sukong', 'Trombone', 'Conga Bongo', 'Vocal Tradisi Betawi'
    ],
    alat_musik_en = array[
      'Gambang (Xylophone)', 'Kromong (Gong Chime)', 'Samhyan',
      'Kong Ahyan', 'Tehyan', 'Jihyan', 'Sukong', 'Trombone',
      'Conga & Bongo', 'Betawi Traditional Vocals'
    ],
    layanan = array[
      'Edukasi Pengenalan Musik Tradisional Betawi',
      'Pengembangan & Pertunjukan Musik Betawi'
    ],
    layanan_en = array[
      'Betawi Traditional Music Introduction & Education',
      'Betawi Music Development & Performance'
    ],
    prestasi_penghargaan =
      '• Pemain Tehyan Terbaik 2019' || E'\n' ||
      '• Penata Musik Terbaik 2019' || E'\n' ||
      '• Penata Musik Terbaik Parade TMII 2022' || E'\n' ||
      '• 17 kali misi kebudayaan internasional: Australia, Singapura, '
      'Korea, Malaysia, Hongkong, Jepang, Thailand, Rusia, Arab Saudi, '
      'Dubai Expo, Finlandia, dan Denmark 2026',
    prestasi_penghargaan_en =
      '• Best Tehyan Player 2019' || E'\n' ||
      '• Best Music Arranger 2019' || E'\n' ||
      '• Best Music Arranger, TMII Parade 2022' || E'\n' ||
      '• 17 international cultural missions: Australia, Singapore, Korea, '
      'Malaysia, Hong Kong, Japan, Thailand, Russia, Saudi Arabia, '
      'Dubai Expo, Finland and Denmark 2026',
    pengalaman_berkesenian = array[
      'Misi kebudayaan ke Australia',
      'Misi kebudayaan ke Singapura',
      'Misi kebudayaan ke Korea',
      'Misi kebudayaan ke Malaysia',
      'Misi kebudayaan ke Hongkong',
      'Misi kebudayaan ke Jepang',
      'Misi kebudayaan ke Thailand',
      'Misi kebudayaan ke Rusia',
      'Misi kebudayaan ke Arab Saudi',
      'Misi kebudayaan di Dubai Expo, Uni Emirat Arab',
      'Misi kebudayaan ke Finlandia',
      'Misi kebudayaan ke Denmark 2026'
    ],
    pengalaman_berkesenian_en = array[
      'Cultural mission to Australia',
      'Cultural mission to Singapore',
      'Cultural mission to Korea',
      'Cultural mission to Malaysia',
      'Cultural mission to Hong Kong',
      'Cultural mission to Japan',
      'Cultural mission to Thailand',
      'Cultural mission to Russia',
      'Cultural mission to Saudi Arabia',
      'Cultural mission at Dubai Expo, United Arab Emirates',
      'Cultural mission to Finland',
      'Cultural mission to Denmark 2026'
    ],
    -- Biografi singkat hanya bila belum ada; biografi yang sudah diisi
    -- admin tidak ditimpa.
    deskripsi_biografi = coalesce(
      nullif(trim(deskripsi_biografi), ''),
      'Sumitra Adi Kusuma (Mitra) adalah pemusik gambang kromong dan '
      'tradisi Betawi asal Cipayung, Jakarta Timur, yang menjabat Ketua '
      'Betawi Section Orkes Gambang Kromong Suara Lama. Mitra menguasai '
      'gambang, kromong, samhyan, kong ahyan, tehyan, jihyan, sukong, '
      'trombone, conga bongo, serta vokal tradisi Betawi.' || E'\n\n' ||
      'Ia meraih Pemain Tehyan Terbaik dan Penata Musik Terbaik 2019, '
      'serta Penata Musik Terbaik Parade TMII 2022. Mitra telah 17 kali '
      'mengikuti misi kebudayaan internasional, antara lain ke Australia, '
      'Jepang, Rusia, Arab Saudi, Dubai Expo, Finlandia, dan Denmark 2026.'
    ),
    deskripsi_biografi_en = coalesce(
      nullif(trim(deskripsi_biografi_en), ''),
      'Sumitra Adi Kusuma (Mitra) is a gambang kromong and Betawi '
      'traditional musician from Cipayung, East Jakarta, and chairs the '
      'Betawi Section of Orkes Gambang Kromong Suara Lama. Mitra plays the '
      'gambang, kromong, samhyan, kong ahyan, tehyan, jihyan, sukong, '
      'trombone and conga bongo, and sings Betawi traditional vocals.'
      || E'\n\n' ||
      'Mitra won Best Tehyan Player and Best Music Arranger in 2019, and '
      'Best Music Arranger at the TMII Parade 2022, and has joined 17 '
      'international cultural missions, including Australia, Japan, Russia, '
      'Saudi Arabia, Dubai Expo, Finland and Denmark 2026.'
    )
  where id = v_id;

  for v_karya in
    select *
    from (values
      (1, 'Jawara Ngotek', 2019::smallint, '7 menit', '7 min', 2250000)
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
        'Kategori: Karya Musik Gambang Kromong Modern.' || E'\n' ||
        'Karya gambang kromong aransemen modern oleh Sumitra Adi Kusuma ('
        || v_karya.tahun || '), berdurasi ' || v_karya.durasi || '. '
        'Pola gambang dan kromong khas Betawi dipadukan dengan gesekan '
        'tehyan, kong ahyan, dan sukong, tiupan trombone, serta ritme '
        'conga bongo, sehingga nuansa tradisi tetap terjaga dengan warna '
        'yang segar. Dapat dipesan untuk dipentaskan di acara, festival, '
        'maupun upacara.',
      deskripsi_en =
        'Category: Modern Gambang Kromong Music Work.' || E'\n' ||
        'A modern gambang kromong arrangement by Sumitra Adi Kusuma ('
        || v_karya.tahun || '), running ' || v_karya.durasi_en || '. '
        'Classic Betawi gambang and kromong patterns meet bowed tehyan, '
        'kong ahyan and sukong, trombone lines and conga bongo rhythms, '
        'keeping the traditional feel while adding a fresh colour. '
        'Available to book for events, festivals and ceremonies.'
    where id = v_karya_id;
  end loop;
end $$;
