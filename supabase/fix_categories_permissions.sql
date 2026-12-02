-- ==============================================================================
-- FIX CATEGORIES PERMISSIONS & REALTIME SYNC SCRIPT
-- Jalankan query ini di Supabase SQL Editor agar pembuatan, pembaruan, dan 
-- penghapusan kategori oleh Admin/Curator di CMS berjalan lancar tanpa error RLS 42501.
-- ==============================================================================

-- 1. Pastikan tabel categories mengaktifkan Row Level Security
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;

-- 2. Hapus kebijakan lama yang mungkin membatasi
DROP POLICY IF EXISTS "Categories are readable by everyone" ON public.categories;
DROP POLICY IF EXISTS "Authenticated users can insert categories" ON public.categories;
DROP POLICY IF EXISTS "Admins can insert categories" ON public.categories;
DROP POLICY IF EXISTS "Admins and curators can insert categories" ON public.categories;
DROP POLICY IF EXISTS "Admins can update categories" ON public.categories;
DROP POLICY IF EXISTS "Admins and curators can update categories" ON public.categories;
DROP POLICY IF EXISTS "Admins can delete categories" ON public.categories;
DROP POLICY IF EXISTS "Admins and curators can delete categories" ON public.categories;
DROP POLICY IF EXISTS "Authenticated users and admins can insert categories" ON public.categories;
DROP POLICY IF EXISTS "Authenticated users can update categories" ON public.categories;
DROP POLICY IF EXISTS "Authenticated users can delete categories" ON public.categories;

-- 3. Buat kebijakan baru khusus Admin/Curator; pengguna login biasa tetap ditolak.
-- SELECT: Terbuka untuk semua (anon & authenticated)
CREATE POLICY "Categories are readable by everyone" 
ON public.categories FOR SELECT 
USING (true);

-- INSERT: Diizinkan untuk semua pengguna login (Curator/Admin)
CREATE POLICY "Admins and curators can insert categories" 
ON public.categories FOR INSERT 
WITH CHECK (public.is_admin());

-- UPDATE: Diizinkan untuk pengguna login (Curator/Admin)
CREATE POLICY "Admins and curators can update categories" 
ON public.categories FOR UPDATE 
USING (public.is_admin())
WITH CHECK (public.is_admin());

-- DELETE: Diizinkan untuk pengguna login (Curator/Admin)
CREATE POLICY "Admins and curators can delete categories" 
ON public.categories FOR DELETE 
USING (public.is_admin());

-- 4. Tambahkan tabel categories ke publikasi Realtime Supabase agar perubahan langsung tersinkron
ALTER TABLE public.categories REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'categories'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.categories;
  END IF;
END $$;

-- 5. Berikan hak akses tabel ke role postgres
GRANT ALL ON TABLE public.categories TO authenticated;
GRANT SELECT ON TABLE public.categories TO anon;
