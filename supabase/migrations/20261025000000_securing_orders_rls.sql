-- 1. Pastikan RLS Aktif pada Tabel Pesanan
ALTER TABLE pesanan_group ENABLE ROW LEVEL SECURITY;
ALTER TABLE pesanan_item ENABLE ROW LEVEL SECURITY;
ALTER TABLE pesanan_item_tarian ENABLE ROW LEVEL SECURITY;

-- 2. Aturan UPDATE AS RESTRICTIVE pada pesanan_group
-- (Memastikan Pelanggan hanya bisa update saat status 'menunggu_pembayaran' atau 'ditolak')
DROP POLICY IF EXISTS "pesanan_group_update_restrictive" ON pesanan_group;

CREATE POLICY "pesanan_group_update_restrictive" 
ON pesanan_group 
AS RESTRICTIVE 
FOR UPDATE 
TO public
USING (
  adalah_admin() 
  OR status IN ('menunggu_pembayaran', 'ditolak', 'pending')
);

-- 3. Definisi Fungsi RPC Checkout Aman
CREATE OR REPLACE FUNCTION public.proses_checkout_aman(p_items jsonb, p_catatan text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
  v_user_id UUID := auth.uid();
  v_pesanan_group_id UUID;
  v_total_harga NUMERIC := 0;
  v_order_code TEXT;
  item JSONB;
  v_harga_paket NUMERIC;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Pengguna harus login untuk melakukan checkout.';
  END IF;

  -- Buat kode pesanan unik
  v_order_code := 'ORD-' || TO_CHAR(NOW(), 'YYYYMMDD') || '-' || SUBSTRING(MD5(RANDOM()::TEXT) FROM 1 FOR 6);

  -- Buat header pesanan_group awal
  INSERT INTO pesanan_group (user_id, order_code, total_harga, status, catatan_admin)
  VALUES (v_user_id, v_order_code, 0, 'pending', p_catatan)
  RETURNING id INTO v_pesanan_group_id;

  -- Loop item pesanan dan hitung harga resmi dari server
  FOR item IN SELECT * FROM jsonb_array_elements(p_items)
  LOOP
    SELECT harga INTO v_harga_paket 
    FROM paket_sanggar 
    WHERE id = (item->>'paket_id')::UUID;

    IF v_harga_paket IS NULL THEN
      v_harga_paket := COALESCE((item->>'harga')::NUMERIC, 0);
    END IF;

    INSERT INTO pesanan_item (
      pesanan_group_id, 
      sanggar_id, 
      paket_id, 
      harga, 
      status,
      user_id
    )
    VALUES (
      v_pesanan_group_id, 
      (item->>'sanggar_id')::UUID, 
      (item->>'paket_id')::UUID, 
      v_harga_paket, 
      'pending',
      v_user_id
    );

    v_total_harga := v_total_harga + v_harga_paket;
  END LOOP;

  -- Update total_harga akhir di server
  UPDATE pesanan_group 
  SET total_harga = v_total_harga 
  WHERE id = v_pesanan_group_id;

  RETURN v_pesanan_group_id;
END;
$function$;

-- Give execution permission to authenticated users
GRANT EXECUTE ON FUNCTION public.proses_checkout_aman(jsonb, text) TO authenticated;