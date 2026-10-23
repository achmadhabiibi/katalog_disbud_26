-- ============================================================
-- RPC: PELANGGAN MEMBATALKAN PESANAN
-- ============================================================
--
-- Penjaga jaga_pesanan_group (migrasi 20261007000200) hanya
-- mengizinkan pelanggan mengirim bukti transfer, jadi pembatalan
-- lewat update langsung selalu ditolak. RPC ini memeriksa sendiri
-- wewenangnya lalu memasang penanda public._penjaga_pesanan(false),
-- sama seperti putuskan_pesanan_sanggar & selesaikan_pesanan.
--
-- Pesanan boleh dibatalkan pemiliknya selama:
--   * status group 'menunggu_pembayaran' atau 'ditolak' (bukti
--     transfer ditolak admin), dan
--   * belum ada item yang diputuskan sanggar.
-- Sama dengan StatusPesanan.bisaDibatalkan di aplikasi.
--
-- Item ikut diberi diputuskan_at: putuskan_pesanan_sanggar menolak
-- item yang sudah diputuskan, sehingga pesanan yang dibatalkan tidak
-- bisa lagi disetujui pengelola.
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

  if v_status not in ('menunggu_pembayaran', 'ditolak') then
    raise exception 'Pesanan sudah diproses dan tidak dapat dibatalkan.';
  end if;

  if exists (
       select 1 from public.pesanan_item
       where pesanan_group_id = p_group
         and (
           diputuskan_at is not null
           or lower(coalesce(status::text, '')) in (
             'diterima', 'dikonfirmasi', 'confirmed', 'selesai', 'completed'
           )
         )
     ) then
    raise exception 'Sanggar sudah memutuskan pesanan ini. Hubungi sanggar untuk pembatalan.';
  end if;

  perform public._penjaga_pesanan(false);

  update public.pesanan_group
  set status = 'dibatalkan'
  where id = p_group;

  -- Penanda saja: kegagalan di sini (mis. trigger item buatan Dashboard)
  -- tidak menggagalkan pembatalan.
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
