-- ============================================================
-- PEMUSIK: PROFIL LENGKAP & KARYA EGA ARFIAN SANDI (EGA)
-- ============================================================
--
-- 1. Kolom tambahan yang ditampilkan detail_pemusik_screen.dart:
--      pemusik.organisasi        : sanggar / organisasi tempat bernaung
--      pemusik_karya.tahun_karya : tahun cipta karya musik
-- 2. Profil Ega Arfian Sandi. Baris yang sudah ada (dicocokkan lewat
--    nama) diperbarui; bila belum ada, baris baru dibuat.
-- 3. Enam karya musik Ega di pemusik_karya. Karya yang sudah ada
--    (judul sama) diperbarui, bukan dihapus, agar pesanan yang
--    merujuk pemusik_karya_id tetap utuh. Harga = harga contoh.
--
-- Aman dijalankan berulang.
-- ============================================================

alter table public.pemusik
  add column if not exists organisasi text;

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
  where nama_musisi ilike '%ega%arfian%'
     or nama_musisi ilike '%arfian%sandi%'
  order by id
  limit 1;

  if v_id is null then
    insert into public.pemusik (nama_musisi, jenis_pemusik)
    values ('EGA ARFIAN SANDI', 'solo')
    returning id into v_id;
  end if;

  update public.pemusik
  set
    nama_musisi = 'EGA ARFIAN SANDI',
    nama_musisi_en = 'EGA ARFIAN SANDI',
    nama_panggung = 'Ega',
    nama_panggung_en = 'Ega',
    kontak_wa = '087800040676',
    email = 'Egarfiansandi@gmail.com',
    link_instagram = 'egarfiansandi',
    alamat_lengkap =
      'Jl. Lebak Para RT 08/RW 02 No. 46, Cijantung, Pasar Rebo, Jakarta Timur',
    alamat_lengkap_en =
      'Jl. Lebak Para RT 08/RW 02 No. 46, Cijantung, Pasar Rebo, East Jakarta',
    wilayah = 'Jakarta Timur',
    organisasi = 'Sanggar Putra Mayang Sari Cijantung',
    genre_musik = array['Traditional', 'Musik Betawi', 'Tanjidor'],
    genre_musik_en = array['Traditional', 'Betawi Music', 'Tanjidor'],
    alat_musik = array[
      'Trumpet', 'Gendang', 'Kromong', 'Gambang', 'Trumpet Ajeng'
    ],
    alat_musik_en = array[
      'Trumpet',
      'Gendang (Hand Drum)',
      'Kromong (Gong Chime)',
      'Gambang (Xylophone)',
      'Ajeng Trumpet'
    ],
    layanan = array[
      'Pemain Trumpet Event', 'Recording', 'Produksi Musik Betawi'
    ],
    layanan_en = array[
      'Event Trumpet Player', 'Recording', 'Betawi Music Production'
    ],
    prestasi_penghargaan =
      '• Penata Musik Terbaik Karya Cipta Musik Betawi 2019' || E'\n' ||
      '• Resepsi Diplomatik Kenegaraan di Geneva, Switzerland' || E'\n' ||
      '• Promosi Jakarta International Marathon di Brussel, Belgia' || E'\n' ||
      '• Penyambutan Tamu Negara Yordania & Thailand di Istana Negara',
    prestasi_penghargaan_en =
      '• Best Music Arranger, Betawi Music Composition 2019' || E'\n' ||
      '• State Diplomatic Reception in Geneva, Switzerland' || E'\n' ||
      '• Jakarta International Marathon promotion in Brussels, Belgium' || E'\n' ||
      '• Welcoming state guests from Jordan & Thailand at the '
      'Presidential Palace (Istana Negara)',
    -- Biografi singkat hanya bila belum ada; biografi yang sudah diisi
    -- admin tidak ditimpa.
    deskripsi_biografi = coalesce(
      nullif(trim(deskripsi_biografi), ''),
      'Ega Arfian Sandi (Ega) adalah pemusik tradisi Betawi dari Cijantung, '
      'Jakarta Timur, yang bernaung di Sanggar Putra Mayang Sari Cijantung. '
      'Ia memainkan trumpet, gendang, kromong, gambang, dan trumpet ajeng, '
      'serta aktif di musik Betawi dan tanjidor sebagai pemain trumpet, '
      'pemusik rekaman, dan penata musik.'
    ),
    deskripsi_biografi_en = coalesce(
      nullif(trim(deskripsi_biografi_en), ''),
      'Ega Arfian Sandi (Ega) is a traditional Betawi musician from '
      'Cijantung, East Jakarta, and a member of Sanggar Putra Mayang Sari '
      'Cijantung. He plays the trumpet, gendang, kromong, gambang and ajeng '
      'trumpet, and works in Betawi music and tanjidor as a trumpet player, '
      'recording musician and music arranger.'
    )
  where id = v_id;

  for v_karya in
    select *
    from (values
      (1, 'Conggah', 2019::smallint, '9 menit', '9 min', 2500000),
      (2, 'Bangglenan', 2023::smallint, '9 menit', '9 min', 2500000),
      (3, 'Leloncatan', 2024::smallint, '4 menit', '4 min', 1500000),
      (4, 'Tepak Jipeng', 2025::smallint, '5 menit', '5 min', 1750000),
      (5, 'Nandak Manis', 2024::smallint, '5 menit', '5 min', 1750000),
      (6, 'Brastropolitan', 2026::smallint, '3 menit', '3 min', 1250000)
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
        'Kategori: Karya Cipta Musik Betawi.' || E'\n' ||
        'Komposisi musik Betawi karya Ega Arfian Sandi (' || v_karya.tahun ||
        '), berdurasi ' || v_karya.durasi || '. Dapat dipesan untuk '
        'dipentaskan di acara, festival, maupun penyambutan tamu.',
      deskripsi_en =
        'Category: Betawi Music Composition.' || E'\n' ||
        'A Betawi music composition by Ega Arfian Sandi (' || v_karya.tahun ||
        '), running ' || v_karya.durasi_en || '. Available to book for '
        'events, festivals and welcoming ceremonies.'
    where id = v_karya_id;
  end loop;
end $$;
