-- ============================================================
-- PEMBATALAN PESANAN SELAMA MASIH "MENUNGGU"
-- ============================================================
--
-- Menyusul 20261023000000_batalkan_pesanan. Sebelumnya pelanggan hanya
-- boleh membatalkan sebelum mengirim bukti transfer
-- ('menunggu_pembayaran' / 'ditolak'). Kini pembatalan juga boleh
-- selama pesanan masih menunggu keputusan penyedia:
--
--   'menunggu_pembayaran', 'ditolak', 'menunggu_konfirmasi', 'pending'
--
-- Syarat lain tetap: belum ada item yang diputuskan (disetujui /
-- ditolak) sanggar atau pemusik. Setelah ada keputusan, pembatalan
-- lewat chat dengan penyedia. Sama dengan StatusPesanan.bisaDibatalkan
-- di aplikasi.
--
-- Catatan: pesanan 'menunggu_konfirmasi' bisa jadi sudah ditransfer.
-- Pengembalian dana tidak diurus RPC ini (ditangani Admin Dinas).
--
-- Aman dijalankan berulang.
-- ============================================================

create or replace function public.batalkan_pesanan(p_group uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.pesanan_group;
  v_status text;
begin
  if v_uid is null then
    raise exception 'Harus login untuk membatalkan pesanan.';
  end if;

  select * into v_group
  from public.pesanan_group
  where id = p_group
  for update;

  if not found or v_group.user_id is distinct from v_uid then
    raise exception 'Pesanan tidak ditemukan.';
  end if;

  v_status := lower(coalesce(v_group.status::text, ''));
  if v_status = 'dibatalkan' then
    return 'dibatalkan';
  end if;

  if v_status not in (
       'menunggu_pembayaran', 'ditolak', 'menunggu_konfirmasi', 'pending'
     ) then
    raise exception 'Pesanan sudah diproses dan tidak dapat dibatalkan.';
  end if;

  if exists (
       select 1 from public.pesanan_item
       where pesanan_group_id = p_group
         and (
           diputuskan_at is not null
           or lower(coalesce(status::text, '')) in (
             'diterima', 'dikonfirmasi', 'confirmed', 'ditolak',
             'selesai', 'completed'
           )
         )
     ) then
    raise exception 'Penyedia sudah memutuskan pesanan ini. Hubungi penyedia untuk pembatalan.';
  end if;

  perform public._penjaga_pesanan(false);

  update public.pesanan_group
  set status = 'dibatalkan'
  where id = p_group;

  -- Penanda saja: kegagalan di sini (mis. trigger item buatan Dashboard)
  -- tidak menggagalkan pembatalan. diputuskan_at membuat pesanan ini
  -- tidak bisa lagi disetujui pengelola.
  begin
    update public.pesanan_item
    set diputuskan_at = now()
    where pesanan_group_id = p_group
      and diputuskan_at is null;
  exception when others then
    raise warning 'batalkan_pesanan: item % tidak ditandai (%).', p_group, sqlerrm;
  end;

  perform public._penjaga_pesanan(true);

  return 'dibatalkan';
end;
$$;

revoke all on function public.batalkan_pesanan(uuid) from public, anon;
grant execute on function public.batalkan_pesanan(uuid) to authenticated;
