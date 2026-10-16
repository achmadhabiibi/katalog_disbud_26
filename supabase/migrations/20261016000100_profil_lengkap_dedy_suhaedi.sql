-- ============================================================
-- PEMUSIK: PROFIL LENGKAP DEDY SUHAEDI (DHECONK)
-- ============================================================
--
-- 1. Kolom profil tambahan yang ditampilkan detail_pemusik_screen.dart:
--      link_facebook              : nama halaman / URL Facebook
--      pengalaman_berkesenian(_en): daftar pengalaman pentas (text[])
--      link_dokumentasi           : URL folder dokumentasi (Google Drive)
-- 2. Data profil Dedy Suhaedi sesuai dokumen profil pemusik. Baris yang
--    sudah ada (dicocokkan lewat nama / nama panggung) diperbarui;
--    bila belum ada, baris baru dibuat.
--
-- Aman dijalankan berulang.
-- ============================================================

alter table public.pemusik
  add column if not exists link_facebook text,
  add column if not exists pengalaman_berkesenian text[],
  add column if not exists pengalaman_berkesenian_en text[],
  add column if not exists link_dokumentasi text;

do $$
declare
  v_id uuid;
begin
  select id into v_id
  from public.pemusik
  where nama_musisi ilike '%dedy%suhaedi%'
     or nama_musisi ilike '%dheconk%'
     or nama_panggung ilike '%dheconk%'
  order by id
  limit 1;

  if v_id is null then
    insert into public.pemusik (nama_musisi, jenis_pemusik)
    values ('Dedy Suhaedi', 'solo')
    returning id into v_id;
  end if;

  update public.pemusik
  set
    nama_musisi = 'Dedy Suhaedi',
    nama_musisi_en = 'Dedy Suhaedi',
    nama_panggung = 'dheconk',
    nama_panggung_en = 'dheconk',
    kontak_wa = '082220436316',
    email = 'adedheconk@gmail.com',
    link_instagram = 'dh3conk naira',
    link_facebook = 'dheconk percussion',
    alamat_lengkap = 'Perum Cimanggu 4 RT 02 RW 02, Jatisampurna, Bekasi Kota',
    alamat_lengkap_en = 'Perum Cimanggu 4 RT 02 RW 02, Jatisampurna, Bekasi City',
    genre_musik = array[
      'Musik Tradisi Nusantara',
      'Band Pop',
      'Band Melayu',
      'Musik Gambus',
      'Gambang Kromong',
      'Orkes Melayu'
    ],
    genre_musik_en = array[
      'Indonesian Traditional Music',
      'Pop Band',
      'Malay Band',
      'Gambus Music',
      'Gambang Kromong',
      'Malay Orchestra (Orkes Melayu)'
    ],
    alat_musik = array[
      'Drum',
      'Alat Perkusi Modern & Tradisi',
      'Sape Kalimantan',
      'Suling',
      'Gitar',
      'Bass'
    ],
    alat_musik_en = array[
      'Drums',
      'Modern & Traditional Percussion',
      'Sape (Kalimantan Lute)',
      'Suling (Bamboo Flute)',
      'Guitar',
      'Bass'
    ],
    deskripsi_biografi =
      'Dedy Suhaedi, yang dikenal dengan nama panggung Dheconk, adalah '
      'pemusik perkusi asal Bekasi. Ia menguasai drum, alat perkusi modern '
      'dan tradisi, sape Kalimantan, suling, gitar, serta bass.' || E'\n\n' ||
      'Perjalanan bermusiknya menjangkau musik tradisi Nusantara, band pop, '
      'band Melayu, musik gambus, gambang kromong, hingga orkes Melayu. '
      'Dheconk pernah tampil di Istana Negara dan membawa musik Indonesia '
      'ke panggung internasional di New York, Paris, Cape Town, Seoul, '
      'Singapura, dan Malaysia.',
    deskripsi_biografi_en =
      'Dedy Suhaedi, known by his stage name Dheconk, is a percussionist '
      'from Bekasi. He plays drums, modern and traditional percussion, the '
      'Kalimantan sape, suling, guitar and bass.' || E'\n\n' ||
      'His musical journey spans Indonesian traditional music, pop bands, '
      'Malay bands, gambus, gambang kromong and orkes Melayu. Dheconk has '
      'performed at the Presidential Palace (Istana Negara) and taken '
      'Indonesian music to international stages in New York, Paris, '
      'Cape Town, Seoul, Singapore and Malaysia.',
    pengalaman_berkesenian = array[
      'Pentas di Istana Negara, Jakarta',
      'Pertunjukan internasional di New York, Amerika Serikat',
      'Pertunjukan internasional di Paris, Prancis',
      'Pertunjukan internasional di Cape Town, Afrika Selatan',
      'Pertunjukan internasional di Seoul, Korea Selatan',
      'Pertunjukan internasional di Singapura',
      'Pertunjukan internasional di Malaysia'
    ],
    pengalaman_berkesenian_en = array[
      'Performance at the Presidential Palace (Istana Negara), Jakarta',
      'International performance in New York, United States',
      'International performance in Paris, France',
      'International performance in Cape Town, South Africa',
      'International performance in Seoul, South Korea',
      'International performance in Singapore',
      'International performance in Malaysia'
    ],
    prestasi_penghargaan =
      '• Pemusik bersertifikat resmi.' || E'\n' ||
      '• Pengalaman misi kebudayaan Indonesia di mancanegara: New York, '
      'Paris, Cape Town, Seoul, Singapura, dan Malaysia.' || E'\n' ||
      '• Pernah tampil di Istana Negara.',
    prestasi_penghargaan_en =
      '• Officially certified musician.' || E'\n' ||
      '• Indonesian cultural mission experience abroad: New York, Paris, '
      'Cape Town, Seoul, Singapore and Malaysia.' || E'\n' ||
      '• Performed at the Presidential Palace (Istana Negara).'
    -- Isi URL folder Google Drive dari dokumen profil:
    -- , link_dokumentasi = 'https://drive.google.com/drive/folders/...'
  where id = v_id;
end $$;
