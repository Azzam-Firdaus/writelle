-- ==============================================================================
-- MIGRATION: Optimasi Integritas Data, Anti-Duplikasi & Performa PostgreSQL
-- Sesuai standar resmi: Supabase Postgres Best Practices
--
-- Masalah yang diselesaikan:
-- 1. Membersihkan duplikasi data eksisting pada likes, bookmarks, dan follows
-- 2. Mencegah duplikasi masa depan via UNIQUE constraints (likes, bookmarks, follows)
-- 3. Memperbaiki relasi tabel follows (tambahkan Foreign Keys & anti self-follow)
-- 4. Mengatasi masalah JOIN & DELETE lambat via Foreign Key Indexes
-- 5. Mengotomatisasi sinkronisasi stories.likes_count via Database Trigger
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- LANGKAH 1: Data Hygiene (Pembersihan Duplikasi Eksisting secara Aman)
-- ------------------------------------------------------------------------------

-- 1a. Bersihkan like duplikat jika ada (simpan row terbaru)
DELETE FROM public.likes a
USING public.likes b
WHERE a.ctid < b.ctid
  AND a.story_id = b.story_id
  AND a.user_id = b.user_id;

-- 1b. Bersihkan bookmark duplikat jika ada (simpan row terbaru)
DELETE FROM public.bookmarks a
USING public.bookmarks b
WHERE a.ctid < b.ctid
  AND a.story_id = b.story_id
  AND a.user_id = b.user_id;

-- 1c. Bersihkan follow duplikat jika ada
DELETE FROM public.follows a
USING public.follows b
WHERE a.ctid < b.ctid
  AND a.follower_id = b.follower_id
  AND a.following_id = b.following_id;

-- 1d. Bersihkan follow ke akun sendiri jika ada
DELETE FROM public.follows
WHERE follower_id = following_id;


-- ------------------------------------------------------------------------------
-- LANGKAH 2: Penerapan Constraint Idempoten (Sesuai schema-constraints.md)
-- ------------------------------------------------------------------------------

-- 2a. Unique Constraint pada public.likes (Mencegah multi-like oleh 1 pengguna)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'likes_story_id_user_id_key'
      AND conrelid = 'public.likes'::regclass
  ) THEN
    ALTER TABLE public.likes
      ADD CONSTRAINT likes_story_id_user_id_key UNIQUE (story_id, user_id);
  END IF;
END $$;

-- 2b. Unique Constraint pada public.bookmarks (Mencegah bookmark ganda)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'bookmarks_story_id_user_id_key'
      AND conrelid = 'public.bookmarks'::regclass
  ) THEN
    ALTER TABLE public.bookmarks
      ADD CONSTRAINT bookmarks_story_id_user_id_key UNIQUE (story_id, user_id);
  END IF;
END $$;

-- 2c. Foreign Keys & Integrity Constraints pada public.follows
DO $$
BEGIN
  -- Foreign Key: follower_id -> auth.users(id) ON DELETE CASCADE
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'follows_follower_id_fkey'
      AND conrelid = 'public.follows'::regclass
  ) THEN
    ALTER TABLE public.follows
      ADD CONSTRAINT follows_follower_id_fkey 
      FOREIGN KEY (follower_id) REFERENCES auth.users(id) ON DELETE CASCADE;
  END IF;

  -- Foreign Key: following_id -> auth.users(id) ON DELETE CASCADE
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'follows_following_id_fkey'
      AND conrelid = 'public.follows'::regclass
  ) THEN
    ALTER TABLE public.follows
      ADD CONSTRAINT follows_following_id_fkey 
      FOREIGN KEY (following_id) REFERENCES auth.users(id) ON DELETE CASCADE;
  END IF;

  -- Unique Constraint: (follower_id, following_id)
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'follows_follower_following_key'
      AND conrelid = 'public.follows'::regclass
  ) THEN
    ALTER TABLE public.follows
      ADD CONSTRAINT follows_follower_following_key UNIQUE (follower_id, following_id);
  END IF;

  -- Check Constraint: Tidak boleh mem-follow diri sendiri
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'follows_no_self_follow'
      AND conrelid = 'public.follows'::regclass
  ) THEN
    ALTER TABLE public.follows
      ADD CONSTRAINT follows_no_self_follow CHECK (follower_id != following_id);
  END IF;
END $$;


-- ------------------------------------------------------------------------------
-- LANGKAH 3: Indeks Kolom Foreign Key (Sesuai schema-foreign-key-indexes.md)
-- Mencegah Full Table Scan saat JOIN dan ON DELETE CASCADE (10x-100x lebih cepat)
-- ------------------------------------------------------------------------------

-- Indeks tabel stories
CREATE INDEX IF NOT EXISTS idx_stories_user_id ON public.stories (user_id);
CREATE INDEX IF NOT EXISTS idx_stories_category_id ON public.stories (category_id);

-- Indeks tabel likes
CREATE INDEX IF NOT EXISTS idx_likes_story_id ON public.likes (story_id);
CREATE INDEX IF NOT EXISTS idx_likes_user_id ON public.likes (user_id);

-- Indeks tabel bookmarks
CREATE INDEX IF NOT EXISTS idx_bookmarks_story_id ON public.bookmarks (story_id);
CREATE INDEX IF NOT EXISTS idx_bookmarks_user_id ON public.bookmarks (user_id);

-- Indeks tabel reports
CREATE INDEX IF NOT EXISTS idx_reports_story_id ON public.reports (story_id);
CREATE INDEX IF NOT EXISTS idx_reports_reporter_id ON public.reports (reporter_id);

-- Indeks tabel curator_audit_logs
CREATE INDEX IF NOT EXISTS idx_curator_audit_logs_curator_id ON public.curator_audit_logs (curator_id);

-- Indeks tabel follows
CREATE INDEX IF NOT EXISTS idx_follows_follower_id ON public.follows (follower_id);
CREATE INDEX IF NOT EXISTS idx_follows_following_id ON public.follows (following_id);


-- ------------------------------------------------------------------------------
-- LANGKAH 4: Trigger Otomatis Sinkronisasi likes_count pada Tabel stories
-- Menjamin kolom stories.likes_count selalu konsisten 100% secara atomik
-- ------------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.sync_story_likes_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  target_story_id UUID;
BEGIN
  IF (TG_OP = 'DELETE') THEN
    target_story_id := OLD.story_id;
  ELSE
    target_story_id := NEW.story_id;
  END IF;

  UPDATE public.stories
  SET likes_count = (
    SELECT COUNT(*)::INTEGER 
    FROM public.likes 
    WHERE story_id = target_story_id
  )
  WHERE id = target_story_id;

  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trigger_sync_story_likes_count ON public.likes;
CREATE TRIGGER trigger_sync_story_likes_count
AFTER INSERT OR DELETE ON public.likes
FOR EACH ROW
EXECUTE FUNCTION public.sync_story_likes_count();


-- ------------------------------------------------------------------------------
-- LANGKAH 5: Sinkronisasi Awal Nilai stories.likes_count Eksisting
-- ------------------------------------------------------------------------------

-- Update nilai cerita yang memiliki likes
UPDATE public.stories s
SET likes_count = COALESCE(l.cnt, 0)
FROM (
  SELECT story_id, COUNT(*)::INTEGER AS cnt
  FROM public.likes
  GROUP BY story_id
) l
WHERE s.id = l.story_id;

-- Pastikan cerita tanpa likes bernilai 0
UPDATE public.stories
SET likes_count = 0
WHERE id NOT IN (SELECT DISTINCT story_id FROM public.likes);

-- Selesai!
