-- ============================================================================
-- WRITTLE F4-C1 — HARDENING RPC: public.cleanup_expired_deleted_stories()
-- ============================================================================
-- Tujuan   : membatasi purge retensi 14 hari hanya kepada administrator platform
--            (public.profiles.role = 'admin'), mencabut privilege PUBLIC & anon,
--            dan mempertahankan EXECUTE untuk `authenticated` (dibutuhkan klien
--            Admin CMS setelah lolos gate role).
-- Sumber   : audit F4-C1; body kanonik ada di supabase/schema.sql bagian 14.9.
-- Sifat    : idempoten — aman dijalankan berulang.
-- Urutan   : jalankan SETELAH supabase/schema.sql, supabase/retention_and_reports_fix.sql,
--            dan seluruh SQL setup lain. Lihat GOOGLE_PLAY_RELEASE_CHECKLIST.md 1.4.
--
-- Yang TIDAK berubah: isi proses penghapusan (likes -> bookmarks -> reports ->
-- stories) dan aturan retensi 14 hari (`deleted_at < NOW() - INTERVAL '14 days'`).
-- Perbedaan dari versi kanonik hanya dua: gate role dan kualifikasi pg_catalog.
--
-- Catatan keamanan:
--   * Sengaja TIDAK memakai public.is_admin(), karena helper tersebut juga
--     meloloskan role 'curator' (lihat supabase/schema.sql:392-405).
--   * SET search_path = '' + seluruh objek ter-qualify penuh mencegah shadowing
--     lewat schema sementara maupun search_path milik pemanggil.
-- ============================================================================

-- Restore the connection role if the SQL Editor selected an application role.
RESET ROLE;

BEGIN;

CREATE OR REPLACE FUNCTION public.cleanup_expired_deleted_stories()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  deleted_count INTEGER;
  caller_role   TEXT;
  purged_urls   TEXT[];
BEGIN
  -- GATE OTORISASI: hanya role 'admin'.
  -- Curator, user biasa, dan anon (auth.uid() IS NULL) ditolak.
  SELECT p.role
    INTO caller_role
    FROM public.profiles AS p
   WHERE p.id = auth.uid();

  IF caller_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Only platform administrators can purge expired tales.'
      USING ERRCODE = '42501';
  END IF;

  -- ==== awal: logika retensi 14 hari, identik dengan schema.sql 14.9 ====
  SELECT pg_catalog.array_agg(s.cover_url)
    INTO purged_urls
    FROM public.stories AS s
   WHERE s.deleted_at IS NOT NULL
     AND s.deleted_at < (pg_catalog.now() - INTERVAL '14 days')
     AND s.cover_url IS NOT NULL;

  -- Cascade delete dependent child records first
  DELETE FROM public.likes
  WHERE story_id IN (
    SELECT id FROM public.stories
    WHERE deleted_at IS NOT NULL AND deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );

  DELETE FROM public.bookmarks
  WHERE story_id IN (
    SELECT id FROM public.stories
    WHERE deleted_at IS NOT NULL AND deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );

  DELETE FROM public.reports
  WHERE story_id IN (
    SELECT id FROM public.stories
    WHERE deleted_at IS NOT NULL AND deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );

  DELETE FROM public.stories
  WHERE deleted_at IS NOT NULL
    AND deleted_at < (pg_catalog.now() - INTERVAL '14 days');
  -- ==== akhir: logika retensi 14 hari ====

  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object(
    'success', true,
    'purged_count', deleted_count,
    'cover_urls', COALESCE(pg_catalog.to_jsonb(purged_urls), '[]'::pg_catalog.jsonb)
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- ACL least privilege (transaksi yang sama dengan CREATE OR REPLACE)
-- ----------------------------------------------------------------------------
-- Cabut default EXECUTE untuk PUBLIC (PostgreSQL memberikannya otomatis).
REVOKE ALL ON FUNCTION public.cleanup_expired_deleted_stories() FROM PUBLIC;

-- Cabut aclitem eksplisit milik anon yang berasal dari blanket grant
-- `GRANT ALL ON ALL ROUTINES IN SCHEMA public TO anon, authenticated;`
-- (supabase/schema.sql bagian 17). Tanpa baris ini, anon tetap bisa EXECUTE.
REVOKE ALL ON FUNCTION public.cleanup_expired_deleted_stories() FROM anon;

-- Klien Admin CMS memanggil lewat PostgREST sebagai role `authenticated`;
-- otorisasi sebenarnya dilakukan gate role di dalam function.
GRANT EXECUTE ON FUNCTION public.cleanup_expired_deleted_stories() TO authenticated;

-- service_role sengaja TIDAK diberi grant: belum ada pemanggil server-side
-- (tidak ada pg_cron / Edge Function yang memakai purge). Tambahkan hanya jika
-- purge benar-benar dijadwalkan di server, pada migration terpisah.

NOTIFY pgrst, 'reload schema';

COMMIT;

-- ============================================================================
-- VERIFIKASI PASCA-DEPLOY (jalankan manual, read-only)
-- ============================================================================
-- 1. Definisi & atribut function:
--    SELECT prosecdef, proconfig, proowner::regrole, proacl
--      FROM pg_proc
--     WHERE oid = 'public.cleanup_expired_deleted_stories()'::regprocedure;
--    -- harapan: prosecdef = true, proconfig berisi search_path=""
--
-- 2. Hak eksekusi per role:
--    SELECT has_function_privilege('anon', 'public.cleanup_expired_deleted_stories()', 'EXECUTE');          -- false
--    SELECT has_function_privilege('authenticated', 'public.cleanup_expired_deleted_stories()', 'EXECUTE'); -- true
--    SELECT has_function_privilege('service_role', 'public.cleanup_expired_deleted_stories()', 'EXECUTE');  -- false
--
-- 3. Uji gate dengan sesi non-admin (staging, bukan produksi):
--    -- sebagai curator / user biasa akan gagal: ERROR 42501 insufficient_privilege
--
-- ============================================================================
-- IDEMPOTENSI, KEGAGALAN, DAN PEMULIHAN (tidak pernah membuka akses non-admin)
-- ============================================================================
-- * Sifat file ini: idempoten untuk MENERAPKAN atau MEMPERTAHANKAN kondisi
--   hardening. Menjalankan ulang file ini TIDAK mengembalikan kondisi rentan
--   sebelumnya — ia hanya menegakkan ulang gate admin dan ACL yang sama.
-- * File ini TIDAK menyediakan rollback ke kondisi pra-hardening. Mengembalikan
--   body lama tanpa gate akan membuat purge dapat dipicu curator, user biasa,
--   dan anon, sehingga sengaja tidak disediakan di sini.
-- * Jika migration gagal: seluruh transaksi (BEGIN ... COMMIT) dibatalkan dan
--   tidak ada perubahan yang tersisa — function maupun ACL tetap seperti sebelum
--   eksekusi. Perbaiki penyebab kegagalan (mis. `auth.uid()`/`public.profiles`
--   tidak tersedia, nilai role tidak valid, atau hak owner function), lalu
--   jalankan ulang file ini dari awal. Jangan menambal sebagian statement di luar
--   transaksi.
-- * Menonaktifkan purge untuk sementara TANPA membuka akses:
--     REVOKE EXECUTE ON FUNCTION public.cleanup_expired_deleted_stories() FROM authenticated;
--   (admin menerima permission denied; curator/user/anon tetap tertutup)
-- * Jangan pernah menjalankan:
--     GRANT EXECUTE ... TO PUBLIC;  /  GRANT EXECUTE ... TO anon;
-- ============================================================================
