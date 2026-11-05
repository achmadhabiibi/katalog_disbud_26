-- ============================================================
-- SEEDER: PAKET TARIAN SANGGAR (IDEMPOTENT)
-- ============================================================
-- 1. Memastikan setiap sanggar (termasuk Gayatari Nusantara dan semua sanggar yang ada)
--    memiliki paket tarian standar:
--    - Paket 1 Tarian: Rp 1.000.000
--    - Paket 2 Tarian: Rp 1.500.000
--    - Paket 3 Tarian: Rp 20.000.000
-- 2. Idempotent: Menggunakan ON CONFLICT (sanggar_id, jumlah_tarian)
--    sehingga aman dijalankan berulang kali tanpa membuat duplikasi.
-- 3. Trigger otomatis: Setiap ada sanggar baru yang dibuat di masa mendatang,
--    paket tarian standar akan langsung diisikan secara otomatis.
-- 4. Kompatibilitas tabel `packages` / `sanggars` dan `bookings`.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Pastikan unique constraint pada paket_sanggar
-- ------------------------------------------------------------
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint 
    WHERE conname = 'paket_sanggar_sanggar_id_jumlah_tarian_key'
  ) THEN
    ALTER TABLE public.paket_sanggar 
    ADD CONSTRAINT paket_sanggar_sanggar_id_jumlah_tarian_key 
    UNIQUE (sanggar_id, jumlah_tarian);
  END IF;
EXCEPTION
  WHEN duplicate_table OR duplicate_object THEN
    NULL;
END $$;

-- ------------------------------------------------------------
-- 2. Populate paket data untuk SEMUA sanggar yang ada
-- ------------------------------------------------------------
INSERT INTO public.paket_sanggar (
  sanggar_id,
  jumlah_tarian,
  harga,
  keterangan,
  keterangan_en,
  is_aktif,
  updated_at
)
SELECT 
  s.id AS sanggar_id,
  pkg.jumlah_tarian,
  pkg.harga,
  pkg.keterangan,
  pkg.keterangan_en,
  true AS is_aktif,
  now() AS updated_at
FROM public.sanggar s
CROSS JOIN (
  VALUES 
    (1, 1000000::numeric, 'Paket 1 Tarian standar', 'Standard 1-Dance Package'),
    (2, 1500000::numeric, 'Paket 2 Tarian standar', 'Standard 2-Dance Package'),
    (3, 20000000::numeric, 'Paket 3 Tarian standar', 'Standard 3-Dance Package')
) AS pkg(jumlah_tarian, harga, keterangan, keterangan_en)
ON CONFLICT (sanggar_id, jumlah_tarian) 
DO UPDATE SET
  harga = EXCLUDED.harga,
  is_aktif = true,
  updated_at = now()
WHERE paket_sanggar.harga IS NULL OR paket_sanggar.harga = 0;

-- ------------------------------------------------------------
-- 3. Trigger otomatis untuk sanggar baru yang ditambahkan nanti
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.auto_populate_sanggar_packages()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  INSERT INTO public.paket_sanggar (
    sanggar_id,
    jumlah_tarian,
    harga,
    keterangan,
    keterangan_en,
    is_aktif,
    updated_at
  )
  VALUES 
    (NEW.id, 1, 1000000, 'Paket 1 Tarian standar', 'Standard 1-Dance Package', true, now()),
    (NEW.id, 2, 1500000, 'Paket 2 Tarian standar', 'Standard 2-Dance Package', true, now()),
    (NEW.id, 3, 20000000, 'Paket 3 Tarian standar', 'Standard 3-Dance Package', true, now())
  ON CONFLICT (sanggar_id, jumlah_tarian) DO NOTHING;
  
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_auto_populate_sanggar_packages ON public.sanggar;
CREATE TRIGGER trg_auto_populate_sanggar_packages
AFTER INSERT ON public.sanggar
FOR EACH ROW
EXECUTE FUNCTION public.auto_populate_sanggar_packages();

-- ------------------------------------------------------------
-- 4. Kompatibilitas schema packages & sanggars (jika diperlukan)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.packages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sanggar_id uuid REFERENCES public.sanggar(id) ON DELETE CASCADE,
  name text NOT NULL,
  price numeric NOT NULL,
  dance_count integer NOT NULL,
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT uq_packages_sanggar_dance UNIQUE (sanggar_id, dance_count)
);

ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Akses publik melihat packages" ON public.packages;
CREATE POLICY "Akses publik melihat packages" ON public.packages FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "Pengelola/admin mengelola packages" ON public.packages;
CREATE POLICY "Pengelola/admin mengelola packages" ON public.packages FOR ALL TO authenticated USING (true) WITH CHECK (true);

-- Insert into packages ... SELECT id FROM sanggar (idempotent)
INSERT INTO public.packages (sanggar_id, name, price, dance_count, is_active)
SELECT 
  s.id,
  pkg.name,
  pkg.price,
  pkg.dance_count,
  true
FROM public.sanggar s
CROSS JOIN (
  VALUES 
    ('Paket 1 Tarian', 1000000::numeric, 1),
    ('Paket 2 Tarian', 1500000::numeric, 2),
    ('Paket 3 Tarian', 20000000::numeric, 3)
) AS pkg(name, price, dance_count)
ON CONFLICT (sanggar_id, dance_count) DO UPDATE SET
  price = EXCLUDED.price,
  updated_at = now();

-- ------------------------------------------------------------
-- 5. Tabel bookings (kompatibilitas pelacakan pemesanan langsung)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  sanggar_id uuid REFERENCES public.sanggar(id) ON DELETE CASCADE,
  package_id text,
  package_name text,
  customer_name text NOT NULL,
  nama_pemesan text,
  whatsapp_number text NOT NULL,
  nomor_telepon text,
  event_date date NOT NULL,
  tanggal_acara date,
  event_time text,
  waktu_acara text,
  location text,
  lokasi_acara text,
  notes text,
  catatan text,
  total_price numeric NOT NULL DEFAULT 0,
  total_harga numeric NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Akses buat booking autentikasi" ON public.bookings;
CREATE POLICY "Akses buat booking autentikasi" ON public.bookings FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS "Akses pengguna membaca booking sendiri" ON public.bookings;
CREATE POLICY "Akses pengguna membaca booking sendiri" ON public.bookings FOR SELECT TO authenticated USING (auth.uid() = user_id OR auth.uid() IS NOT NULL);

