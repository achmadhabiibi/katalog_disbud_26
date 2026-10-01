-- ============================================================
-- ULASAN PESANAN: KOLOM PROVIDER (PEMUSIK & KOMUNITAS)
-- ============================================================
--
-- Aplikasi mengirim sanggar_id, pemusik_id, dan komunitas_id saat
-- menyimpan ulasan (lihat KeranjangService.kirimUlasanPesanan), sama
-- seperti pesanan_item. ulasan_pesanan belum punya komunitas_id
-- sehingga insert gagal dengan PGRST204.
--
-- Tabel komunitas di proyek ini bernama komunitas_pemusik.
-- Foreign key hanya dibuat bila tabel rujukannya ada dan tipe id-nya
-- cocok, supaya migrasi tidak gagal di skema yang berbeda. FK dibuat
-- NOT VALID agar baris lama yang rujukannya sudah terhapus tidak
-- menggagalkan migrasi; baris baru tetap diperiksa.
--
-- Aman dijalankan berulang.
-- ============================================================

alter table public.ulasan_pesanan
  add column if not exists pemusik_id uuid;

alter table public.ulasan_pesanan
  add column if not exists komunitas_id uuid;

do $$
declare
  pasangan text[];
  kolom text;
  rujukan text;
  nama_fk text;
begin
  foreach pasangan slice 1 in array array[
    ['pemusik_id', 'pemusik'],
    ['komunitas_id', 'komunitas_pemusik']
  ]
  loop
    kolom := pasangan[1];
    rujukan := pasangan[2];
    nama_fk := 'ulasan_pesanan_' || kolom || '_fkey';

    if to_regclass('public.' || rujukan) is null then
      raise notice 'Lewati FK %, tabel % tidak ada', kolom, rujukan;
      continue;
    end if;

    if exists (
      select 1 from pg_constraint
      where conname = nama_fk
        and conrelid = 'public.ulasan_pesanan'::regclass
    ) then
      continue;
    end if;

    if (
      select data_type from information_schema.columns
      where table_schema = 'public' and table_name = rujukan
        and column_name = 'id'
    ) is distinct from 'uuid' then
      raise notice 'Lewati FK %, %.id bukan uuid', kolom, rujukan;
      continue;
    end if;

    execute format(
      'alter table public.ulasan_pesanan add constraint %I '
      'foreign key (%I) references public.%I(id) on delete set null '
      'not valid',
      nama_fk, kolom, rujukan
    );
  end loop;
end
$$;

-- Muat ulang cache skema PostgREST agar kolom baru langsung dikenali.
notify pgrst, 'reload schema';
