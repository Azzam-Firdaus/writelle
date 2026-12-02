-- ==============================================================================
-- FIX FOLLOWS (READERS & FOLLOWING) PERMISSIONS & REALTIME SYNC
-- ==============================================================================
-- Masalah: Query remote ke tabel `follows` gagal dengan error 42501 (permission denied)
-- karena peran 'anon' dan 'authenticated' belum diberikan privilege GRANT table level,
-- serta kebijakan RLS belum mencakup UPDATE untuk kebutuhan upsert.
-- Akibatnya, follow hanya tersimpan di cache lokal (SharedPreferences) masing-masing
-- perangkat dan tereset menjadi 0 saat aplikasi dihapus/di-install ulang.
-- ==============================================================================

-- 1. Pastikan tabel follows ada
CREATE TABLE IF NOT EXISTS public.follows (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  follower_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  following_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT unique_user_follow UNIQUE (follower_id, following_id)
);

-- Indeks performa query
CREATE INDEX IF NOT EXISTS idx_follows_follower ON public.follows (follower_id);
CREATE INDEX IF NOT EXISTS idx_follows_following ON public.follows (following_id);

-- 2. Berikan izin hak akses tabel (GRANT) ke peran anon & authenticated
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.follows TO anon, authenticated, service_role;

-- 3. Konfigurasi Row Level Security (RLS)
ALTER TABLE public.follows ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view follows" ON public.follows;
CREATE POLICY "Anyone can view follows" 
ON public.follows FOR SELECT 
USING (true);

DROP POLICY IF EXISTS "Authenticated users can follow" ON public.follows;
CREATE POLICY "Authenticated users can follow" 
ON public.follows FOR INSERT 
WITH CHECK (auth.uid() = follower_id);

DROP POLICY IF EXISTS "Authenticated users can update follow" ON public.follows;
CREATE POLICY "Authenticated users can update follow" 
ON public.follows FOR UPDATE 
USING (auth.uid() = follower_id)
WITH CHECK (auth.uid() = follower_id);

DROP POLICY IF EXISTS "Users can unfollow" ON public.follows;
CREATE POLICY "Users can unfollow" 
ON public.follows FOR DELETE 
USING (auth.uid() = follower_id);

-- 4. Aktifkan Supabase Realtime Publication untuk tabel follows
ALTER TABLE public.follows REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'follows'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.follows;
  END IF;
END $$;

-- 5. Pastikan hak akses untuk likes & bookmarks juga terjamin untuk sinkronisasi offline
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.likes TO anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.bookmarks TO anon, authenticated, service_role;
