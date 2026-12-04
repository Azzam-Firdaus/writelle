-- ==============================================================================
-- CATATAN STATUS (2026-12-02):
-- File ini adalah SNAPSHOT skema, bukan sumber kebenaran utama.
-- Sumber kebenaran perubahan skema ada di supabase/migrations/.
-- Snapshot ini BELUM memuat objek dari migration story_comments
-- (public.story_comments, private.is_valid_story_comment_parent,
-- private.is_published_story, policy author delete). Lihat supabase/README.md
-- untuk cara regenerate snapshot ini dengan `supabase db dump`.
-- ==============================================================================
-- ==============================================================================
-- WRITTLE: SUPABASE POSTGRESQL COMPLETE DATABASE SCHEMA
-- Authoritative, production-ready schema consolidating all latest features:
--   1. Comprehensive RBAC (User, Curator, Platform Administrator)
--   2. 14-day soft delete retention with author vs curator segregation
--   3. Privacy-preserving public views with author resolution
--   4. Optimized data integrity, unique constraints & foreign key indexes
--   5. Automated likes count synchronization via database trigger
--   6. Full real-time publication across all chambers (Profiles, Categories, Stories, Likes, Bookmarks, Follows, Reports, Audit Logs)
--   7. Google Play compliance user account deletion & unique reads counter RPCs
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. PROFILES TABLE & SIGNUP TRIGGER (BR-001)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  pen_name VARCHAR(32) NOT NULL UNIQUE,
  bio VARCHAR(200),
  avatar_url TEXT,
  role VARCHAR(20) NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin', 'curator')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Trigger to auto-create profile on user signup (OAuth and Email/Password metadata support)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  extracted_name TEXT;
  candidate_pen_name TEXT;
  extracted_avatar TEXT;
BEGIN
  -- Extract display name from OAuth provider metadata or custom metadata
  extracted_name := COALESCE(
    NEW.raw_user_meta_data->>'full_name',
    NEW.raw_user_meta_data->>'name',
    NEW.raw_user_meta_data->>'user_name',
    NEW.raw_user_meta_data->>'pen_name'
  );

  -- Extract avatar URL from OAuth provider metadata
  extracted_avatar := COALESCE(
    NEW.raw_user_meta_data->>'avatar_url',
    NEW.raw_user_meta_data->>'picture'
  );

  -- If name is present, sanitize and trim to at most 24 characters
  IF extracted_name IS NOT NULL AND TRIM(extracted_name) <> '' THEN
    candidate_pen_name := SUBSTRING(TRIM(extracted_name), 1, 24);

    -- Ensure pen_name is unique by checking existing profiles
    IF EXISTS (SELECT 1 FROM public.profiles WHERE pen_name = candidate_pen_name) THEN
      candidate_pen_name := candidate_pen_name || '_' || SUBSTRING(NEW.id::TEXT, 1, 6);
    END IF;
  ELSE
    candidate_pen_name := 'Author_' || SUBSTRING(NEW.id::TEXT, 1, 6);
  END IF;

  INSERT INTO public.profiles (id, pen_name, avatar_url)
  VALUES (
    NEW.id,
    candidate_pen_name,
    extracted_avatar
  )
  ON CONFLICT (id) DO UPDATE SET
    avatar_url = COALESCE(public.profiles.avatar_url, EXCLUDED.avatar_url);

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();


-- ------------------------------------------------------------------------------
-- 2. CATEGORIES TABLE (Taxonomy Realms)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(50) NOT NULL UNIQUE,
  slug VARCHAR(50) NOT NULL UNIQUE,
  description VARCHAR(255),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Seed default editorial realms
INSERT INTO public.categories (name, slug, description)
VALUES 
  ('Reflections', 'reflections', 'Introspective thoughts and personal growth'),
  ('Romance', 'romance', 'Love, heartbreak, and emotional encounters'),
  ('Life Lessons', 'life-lessons', 'Experiences that shaped perspectives'),
  ('Fiction', 'fiction', 'Creative storytelling and imaginative prose'),
  ('Confessions', 'confessions', 'Secrets and untold burdens shared safely')
ON CONFLICT (slug) DO NOTHING;


-- ------------------------------------------------------------------------------
-- 3. STORIES TABLE (Tales & Chronicles)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.stories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  category_id UUID NOT NULL REFERENCES public.categories(id),
  title VARCHAR(120) NOT NULL,
  content TEXT NOT NULL,
  cover_url TEXT,
  is_anonymous BOOLEAN NOT NULL DEFAULT TRUE,
  status VARCHAR(20) NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived', 'moderated')),
  views_count INTEGER NOT NULL DEFAULT 0,
  likes_count INTEGER NOT NULL DEFAULT 0,
  published_at TIMESTAMPTZ,
  deleted_at TIMESTAMPTZ,
  deleted_by_curator BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Foreign key referencing profiles for seamless PostgREST relationship discovery
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'fk_stories_user_profiles'
  ) THEN
    ALTER TABLE public.stories 
    ADD CONSTRAINT fk_stories_user_profiles 
    FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
END $$;


-- ------------------------------------------------------------------------------
-- 4. LIKES TABLE (Story Endorsements)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.likes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  story_id UUID NOT NULL REFERENCES public.stories(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT unique_story_like UNIQUE (story_id, user_id)
);

-- Trigger to automatically synchronize stories.likes_count atomically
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
-- 5. BOOKMARKS TABLE (Keepsakes Sanctuary)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.bookmarks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  story_id UUID NOT NULL REFERENCES public.stories(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT unique_story_bookmark UNIQUE (story_id, user_id)
);


-- ------------------------------------------------------------------------------
-- 6. FOLLOWS TABLE (Readers & Following Connections)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.follows (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  follower_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  following_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT unique_user_follow UNIQUE (follower_id, following_id),
  CONSTRAINT follows_no_self_follow CHECK (follower_id != following_id)
);

-- Foreign keys to profiles for PostgREST resource joins
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'fk_follows_follower_profiles'
  ) THEN
    ALTER TABLE public.follows 
    ADD CONSTRAINT fk_follows_follower_profiles 
    FOREIGN KEY (follower_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'fk_follows_following_profiles'
  ) THEN
    ALTER TABLE public.follows 
    ADD CONSTRAINT fk_follows_following_profiles 
    FOREIGN KEY (following_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
END $$;


-- ------------------------------------------------------------------------------
-- 7. REPORTS TABLE (Content Moderation Queue)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  story_id UUID NOT NULL REFERENCES public.stories(id) ON DELETE CASCADE,
  reporter_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reason VARCHAR(50) NOT NULL,
  details VARCHAR(500),
  status VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'reviewed', 'dismissed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT unique_story_report UNIQUE (story_id, reporter_id)
);


-- ------------------------------------------------------------------------------
-- 8. CURATOR AUDIT LOGS TABLE (Administrative Accountability)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.curator_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  curator_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  curator_name VARCHAR(50),
  action VARCHAR(50) NOT NULL,
  target_type VARCHAR(30) NOT NULL,
  target_id TEXT,
  target_title TEXT,
  details TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'fk_curator_audit_logs_profiles'
  ) THEN
    ALTER TABLE public.curator_audit_logs 
    ADD CONSTRAINT fk_curator_audit_logs_profiles 
    FOREIGN KEY (curator_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
END $$;


-- ------------------------------------------------------------------------------
-- 9. PLATFORM CONFIGURATION TABLE (Dynamic Settings & Announcements)
-- ------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.platform_config (
  key VARCHAR(64) PRIMARY KEY,
  value JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- ------------------------------------------------------------------------------
-- 10. PRIVACY-PRESERVING PUBLIC STORIES VIEW
-- ------------------------------------------------------------------------------

DROP VIEW IF EXISTS public.public_stories_view CASCADE;
CREATE VIEW public.public_stories_view AS
SELECT 
    s.id,
    CASE 
        WHEN s.is_anonymous THEN NULL 
        ELSE s.user_id 
    END AS user_id,
    s.category_id,
    COALESCE(c.name, 'Reflections') AS category_name,
    COALESCE(c.slug, 'reflections') AS category_slug,
    s.title,
    s.content,
    s.cover_url,
    s.is_anonymous,
    CASE 
        WHEN s.is_anonymous THEN 'Anonymous' 
        ELSE COALESCE(p.pen_name, 'Author')
    END AS author_name,
    CASE 
        WHEN s.is_anonymous THEN NULL 
        ELSE p.avatar_url 
    END AS author_avatar_url,
    COALESCE(s.published_at, s.created_at) AS published_at,
    s.created_at,
    s.views_count,
    COALESCE(s.likes_count, 0)::INTEGER AS likes_count
FROM public.stories s
LEFT JOIN public.categories c ON s.category_id = c.id
LEFT JOIN public.profiles p ON s.user_id = p.id
WHERE s.status = 'published' AND s.deleted_at IS NULL;

-- Grant select permission on the view to public and authenticated users
GRANT SELECT ON public.public_stories_view TO anon, authenticated;


-- ------------------------------------------------------------------------------
-- 11. HIGH-PERFORMANCE INDEXES (Sesuai Supabase Postgres Best Practices)
-- ------------------------------------------------------------------------------

-- Foreign Key Indexes (Eliminates sequential scans during JOINs and cascade operations)
CREATE INDEX IF NOT EXISTS idx_stories_user_id ON public.stories (user_id);
CREATE INDEX IF NOT EXISTS idx_stories_category_id ON public.stories (category_id);
CREATE INDEX IF NOT EXISTS idx_likes_story_id ON public.likes (story_id);
CREATE INDEX IF NOT EXISTS idx_likes_user_id ON public.likes (user_id);
CREATE INDEX IF NOT EXISTS idx_bookmarks_story_id ON public.bookmarks (story_id);
CREATE INDEX IF NOT EXISTS idx_bookmarks_user_id ON public.bookmarks (user_id);
CREATE INDEX IF NOT EXISTS idx_follows_follower_id ON public.follows (follower_id);
CREATE INDEX IF NOT EXISTS idx_follows_following_id ON public.follows (following_id);
CREATE INDEX IF NOT EXISTS idx_reports_story_id ON public.reports (story_id);
CREATE INDEX IF NOT EXISTS idx_reports_reporter_id ON public.reports (reporter_id);
CREATE INDEX IF NOT EXISTS idx_curator_audit_logs_curator_id ON public.curator_audit_logs (curator_id);

-- Compound and Partial Query Indexes (Feed pagination & status filtering)
CREATE INDEX IF NOT EXISTS idx_stories_status_published_at 
ON public.stories (status, published_at DESC) 
WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_stories_category_active 
ON public.stories (category_id) 
WHERE status = 'published' AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_stories_trash_retention 
ON public.stories (deleted_at, deleted_by_curator) 
WHERE deleted_at IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_bookmarks_user_id_created 
ON public.bookmarks (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_reports_status_created 
ON public.reports (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_curator_audit_logs_created 
ON public.curator_audit_logs (created_at DESC);


-- ------------------------------------------------------------------------------
-- 12. ROLE-BASED ACCESS CONTROL (RBAC) HELPER FUNCTIONS
-- ------------------------------------------------------------------------------

-- Check if current user is platform super-admin (role = 'admin')
CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role = 'admin'
  );
END;
$$;

-- Check if current user is curator or platform admin (role IN ('admin', 'curator'))
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role IN ('admin', 'curator')
  );
END;
$$;


-- Guard story writes: keep publication time stable and honour quarantine.
CREATE SCHEMA IF NOT EXISTS private;

CREATE OR REPLACE FUNCTION private.guard_story_writes()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.deleted_at := NULL;
    NEW.deleted_by_curator := FALSE;

    IF NEW.status = 'published' THEN
      NEW.published_at := pg_catalog.now();
    ELSE
      NEW.published_at := NULL;
    END IF;

    RETURN NEW;
  END IF;

  NEW.user_id := OLD.user_id;
  NEW.created_at := OLD.created_at;

  IF NOT public.is_admin() THEN
    NEW.deleted_by_curator := OLD.deleted_by_curator;

    IF OLD.deleted_by_curator THEN
      NEW.deleted_at := OLD.deleted_at;
      NEW.status := OLD.status;
    END IF;
  END IF;

  IF NEW.status = 'published' THEN
    NEW.published_at := CASE
      WHEN OLD.status = 'published'
        THEN COALESCE(OLD.published_at, OLD.created_at, pg_catalog.now())
      ELSE pg_catalog.now()
    END;
  ELSE
    NEW.published_at := OLD.published_at;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_story_writes() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS tr_guard_story_writes ON public.stories;
CREATE TRIGGER tr_guard_story_writes
BEFORE INSERT OR UPDATE OF
  user_id, category_id, title, content, is_anonymous, cover_url,
  status, deleted_at, published_at
ON public.stories
FOR EACH ROW
EXECUTE FUNCTION private.guard_story_writes();


-- ------------------------------------------------------------------------------
-- 13. ROW LEVEL SECURITY (RLS) POLICIES
-- ------------------------------------------------------------------------------

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookmarks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.follows ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.curator_audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_config ENABLE ROW LEVEL SECURITY;

-- 13.1 Profiles Policies
DROP POLICY IF EXISTS "Public profiles are viewable by everyone" ON public.profiles;
CREATE POLICY "Public profiles are viewable by everyone" 
ON public.profiles FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile" 
ON public.profiles FOR UPDATE USING (auth.uid() = id);

DROP POLICY IF EXISTS "Admins can update all profiles" ON public.profiles;
CREATE POLICY "Admins can update all profiles"
ON public.profiles FOR UPDATE
USING (public.is_platform_admin() OR auth.uid() = id);

-- 13.2 Categories Policies
DROP POLICY IF EXISTS "Categories are readable by everyone" ON public.categories;
CREATE POLICY "Categories are readable by everyone" 
ON public.categories FOR SELECT 
USING (true);

DROP POLICY IF EXISTS "Authenticated users can insert categories" ON public.categories;
DROP POLICY IF EXISTS "Admins and curators can insert categories" ON public.categories;
CREATE POLICY "Admins and curators can insert categories" 
ON public.categories FOR INSERT 
WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "Authenticated users can update categories" ON public.categories;
DROP POLICY IF EXISTS "Admins and curators can update categories" ON public.categories;
CREATE POLICY "Admins and curators can update categories" 
ON public.categories FOR UPDATE 
USING (public.is_admin())
WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "Authenticated users can delete categories" ON public.categories;
DROP POLICY IF EXISTS "Admins and curators can delete categories" ON public.categories;
CREATE POLICY "Admins and curators can delete categories" 
ON public.categories FOR DELETE 
USING (public.is_admin());

-- 13.3 Stories Policies
-- Public story reads go through public_stories_view, which masks user_id
-- for anonymous stories. Raw story rows remain visible only to their owner
-- and administrators/curators.
DROP POLICY IF EXISTS "Published stories are viewable by everyone" ON public.stories;

DROP POLICY IF EXISTS "Users can view their own drafts and archived stories" ON public.stories;
CREATE POLICY "Users can view their own drafts and archived stories" 
ON public.stories FOR SELECT 
USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Admins can view all stories" ON public.stories;
CREATE POLICY "Admins can view all stories" 
ON public.stories FOR SELECT 
USING (public.is_admin());

DROP POLICY IF EXISTS "Users can insert their own stories" ON public.stories;
CREATE POLICY "Users can insert their own stories" 
ON public.stories FOR INSERT 
WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own stories" ON public.stories;
CREATE POLICY "Users can update their own stories" 
ON public.stories FOR UPDATE 
USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Admins can update any story status" ON public.stories;
CREATE POLICY "Admins can update any story status" 
ON public.stories FOR UPDATE 
USING (public.is_admin() OR auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own stories" ON public.stories;
CREATE POLICY "Users can delete their own stories" 
ON public.stories FOR DELETE 
USING (auth.uid() = user_id);

-- 13.4 Likes Policies
DROP POLICY IF EXISTS "Users can read likes" ON public.likes;
CREATE POLICY "Users can read likes" 
ON public.likes FOR SELECT 
USING (true);

DROP POLICY IF EXISTS "Authenticated users can toggle like" ON public.likes;
CREATE POLICY "Authenticated users can toggle like" 
ON public.likes FOR INSERT 
WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own like" ON public.likes;
CREATE POLICY "Users can update their own like"
ON public.likes FOR UPDATE
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can remove their own like" ON public.likes;
CREATE POLICY "Users can remove their own like" 
ON public.likes FOR DELETE 
USING (auth.uid() = user_id);

-- 13.5 Bookmarks Policies
DROP POLICY IF EXISTS "Users can only see their own bookmarks" ON public.bookmarks;
CREATE POLICY "Users can only see their own bookmarks" 
ON public.bookmarks FOR SELECT 
USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can create their own bookmark" ON public.bookmarks;
CREATE POLICY "Users can create their own bookmark" 
ON public.bookmarks FOR INSERT 
WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own bookmark" ON public.bookmarks;
CREATE POLICY "Users can update their own bookmark"
ON public.bookmarks FOR UPDATE
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can remove their own bookmark" ON public.bookmarks;
CREATE POLICY "Users can remove their own bookmark" 
ON public.bookmarks FOR DELETE 
USING (auth.uid() = user_id);

-- 13.6 Follows Policies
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

-- 13.7 Reports Policies
DROP POLICY IF EXISTS "Authenticated users can submit a report" ON public.reports;
CREATE POLICY "Authenticated users can submit a report" 
ON public.reports FOR INSERT 
WITH CHECK (auth.uid() = reporter_id);

DROP POLICY IF EXISTS "Admins and reporters can view reports" ON public.reports;
CREATE POLICY "Admins and reporters can view reports" 
ON public.reports FOR SELECT 
USING (public.is_admin() OR auth.uid() = reporter_id);

DROP POLICY IF EXISTS "Admins can update report status" ON public.reports;
CREATE POLICY "Admins can update report status" 
ON public.reports FOR UPDATE 
USING (public.is_admin());

-- 13.8 Curator Audit Logs Policies
DROP POLICY IF EXISTS "Admins and Curators can insert audit logs" ON public.curator_audit_logs;

DROP POLICY IF EXISTS "Admins and Curators can view audit logs" ON public.curator_audit_logs;
CREATE POLICY "Admins and Curators can view audit logs" 
ON public.curator_audit_logs FOR SELECT 
USING (public.is_admin());

-- 13.9 Platform Configuration Policies
DROP POLICY IF EXISTS "Public can view platform_config" ON public.platform_config;
CREATE POLICY "Public can view platform_config" 
ON public.platform_config FOR SELECT 
USING (true);

DROP POLICY IF EXISTS "Admins can update platform_config" ON public.platform_config;
CREATE POLICY "Admins can update platform_config" 
ON public.platform_config FOR ALL 
USING (public.is_platform_admin());


-- ------------------------------------------------------------------------------
-- 14. APPLICATION DEDICATED STORED PROCEDURES (RPCs)
-- ------------------------------------------------------------------------------

-- 14.1 Set user role (Super Administrator only)
CREATE OR REPLACE FUNCTION public.set_user_role(target_user_id UUID, target_role VARCHAR)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role TEXT;
BEGIN
  SELECT role INTO caller_role FROM public.profiles WHERE id = auth.uid();
  IF caller_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Only platform administrators can alter user roles.';
  END IF;

  IF target_role NOT IN ('user', 'curator', 'admin') THEN
    RAISE EXCEPTION 'Invalid role: %', target_role;
  END IF;

  UPDATE public.profiles
  SET role = target_role, updated_at = NOW()
  WHERE id = target_user_id;

  RETURN jsonb_build_object('success', true, 'user_id', target_user_id, 'new_role', target_role);
END;
$$;
GRANT EXECUTE ON FUNCTION public.set_user_role(UUID, VARCHAR) TO authenticated;

-- 14.2 Moderate story status (Curator & Admin)
CREATE OR REPLACE FUNCTION public.moderate_story_admin(target_story_id UUID, new_status VARCHAR)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role TEXT;
BEGIN
  SELECT role INTO caller_role FROM public.profiles WHERE id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can moderate tales.';
  END IF;

  IF new_status NOT IN ('published', 'moderated', 'archived', 'draft') THEN
    RAISE EXCEPTION 'Invalid story status: %', new_status;
  END IF;

  UPDATE public.stories
  SET status = new_status, updated_at = NOW()
  WHERE id = target_story_id;

  RETURN jsonb_build_object('success', true, 'story_id', target_story_id, 'new_status', new_status);
END;
$$;
GRANT EXECUTE ON FUNCTION public.moderate_story_admin(UUID, VARCHAR) TO authenticated;

-- 14.3 Update report status (Curator & Admin)
CREATE OR REPLACE FUNCTION public.update_report_status_admin(target_report_id UUID, new_status VARCHAR)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role TEXT;
BEGIN
  SELECT role INTO caller_role FROM public.profiles WHERE id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can review reports.';
  END IF;

  IF new_status IS NULL OR new_status NOT IN ('pending', 'reviewed', 'dismissed') THEN
    RAISE EXCEPTION 'Invalid report status.';
  END IF;

  UPDATE public.reports
  SET status = new_status
  WHERE id = target_report_id;

  RETURN jsonb_build_object('success', true, 'report_id', target_report_id, 'new_status', new_status);
END;
$$;
GRANT EXECUTE ON FUNCTION public.update_report_status_admin(UUID, VARCHAR) TO authenticated;

-- 14.4 Soft delete story by Admin/Curator
CREATE OR REPLACE FUNCTION public.soft_delete_story_admin(target_story_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role TEXT;
BEGIN
  SELECT role INTO caller_role FROM public.profiles WHERE id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can delete tales.';
  END IF;

  UPDATE public.stories
  SET deleted_at = NOW(), 
      deleted_by_curator = TRUE,
      updated_at = NOW()
  WHERE id = target_story_id;

  RETURN jsonb_build_object('success', true, 'story_id', target_story_id);
END;
$$;
GRANT EXECUTE ON FUNCTION public.soft_delete_story_admin(UUID) TO authenticated;

-- 14.5 Restore story by Admin/Curator
CREATE OR REPLACE FUNCTION public.restore_story_admin(target_story_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role TEXT;
BEGIN
  SELECT role INTO caller_role FROM public.profiles WHERE id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can restore tales.';
  END IF;

  UPDATE public.stories
  SET deleted_at = NULL, 
      deleted_by_curator = FALSE,
      updated_at = NOW()
  WHERE id = target_story_id;

  RETURN jsonb_build_object('success', true, 'story_id', target_story_id);
END;
$$;
GRANT EXECUTE ON FUNCTION public.restore_story_admin(UUID) TO authenticated;

-- 14.6 Permanently purge story by Admin/Curator
CREATE OR REPLACE FUNCTION public.hard_delete_story_admin(target_story_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role TEXT;
BEGIN
  SELECT role INTO caller_role FROM public.profiles WHERE id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can permanently delete tales.';
  END IF;

  DELETE FROM public.likes WHERE story_id = target_story_id;
  DELETE FROM public.bookmarks WHERE story_id = target_story_id;
  DELETE FROM public.reports WHERE story_id = target_story_id;

  DELETE FROM public.stories
  WHERE id = target_story_id;

  RETURN jsonb_build_object('success', true, 'story_id', target_story_id);
END;
$$;
GRANT EXECUTE ON FUNCTION public.hard_delete_story_admin(UUID) TO authenticated;

-- 14.7 Permanently purge own story by Author from trash
CREATE OR REPLACE FUNCTION public.hard_delete_story_user(target_story_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  story_author_id UUID;
BEGIN
  SELECT user_id INTO story_author_id FROM public.stories WHERE id = target_story_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'message', 'Tale not found');
  END IF;

  IF auth.uid() IS NULL OR story_author_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'You are not authorized to permanently delete this tale.';
  END IF;

  -- Cascade delete dependent rows
  DELETE FROM public.likes WHERE story_id = target_story_id;
  DELETE FROM public.bookmarks WHERE story_id = target_story_id;
  DELETE FROM public.reports WHERE story_id = target_story_id;

  -- Permanently delete the story itself
  DELETE FROM public.stories WHERE id = target_story_id AND user_id = auth.uid();

  RETURN jsonb_build_object('success', true);
END;
$$;
GRANT EXECUTE ON FUNCTION public.hard_delete_story_user(UUID) TO authenticated;

-- 14.8 User self-restore soft-deleted story within 14-day window (Restores to 'draft' status)
CREATE OR REPLACE FUNCTION public.restore_soft_deleted_story(target_story_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  story_record RECORD;
BEGIN
  SELECT * INTO story_record FROM public.stories WHERE id = target_story_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tale not found.';
  END IF;

  -- Ensure caller is the author
  IF auth.uid() IS NULL OR story_record.user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'You are not the author of this tale.';
  END IF;

  -- CRITICAL SECURITY RULE: If deleted by curator/admin, author cannot self-restore!
  IF story_record.deleted_by_curator = TRUE THEN
    RAISE EXCEPTION 'This tale was quarantined by a sanctuary curator/admin and cannot be self-restored.';
  END IF;

  -- Ensure within 14-day grace period
  IF story_record.deleted_at < (NOW() - INTERVAL '14 days') THEN
    RAISE EXCEPTION 'The 14-day restoration window has expired.';
  END IF;

  -- Restoring sets deleted_at to NULL and status to 'draft'
  UPDATE public.stories
  SET deleted_at = NULL, status = 'draft', updated_at = NOW()
  WHERE id = target_story_id AND user_id = auth.uid();

  RETURN jsonb_build_object('success', true);
END;
$$;
GRANT EXECUTE ON FUNCTION public.restore_soft_deleted_story(UUID) TO authenticated;

-- 14.9 Clean up expired stories past 14-day retention period
CREATE OR REPLACE FUNCTION public.cleanup_expired_deleted_stories()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  deleted_count INTEGER;
  caller_role TEXT;
  purged_urls TEXT[];
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Only platform administrators can purge expired tales.' USING ERRCODE = '42501';
  END IF;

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

  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object(
    'success', true,
    'purged_count', deleted_count,
    'cover_urls', COALESCE(pg_catalog.to_jsonb(purged_urls), '[]'::pg_catalog.jsonb)
  );
END;
$$;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_deleted_stories() TO authenticated;

-- 14.9b List story_covers objects no story or profile references
CREATE OR REPLACE FUNCTION public.list_orphaned_story_storage()
RETURNS TEXT[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role  TEXT;
  orphan_names TEXT[];
BEGIN
  SELECT p.role
    INTO caller_role
    FROM public.profiles AS p
   WHERE p.id = auth.uid();

  IF caller_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Only platform administrators can audit storage.'
      USING ERRCODE = '42501';
  END IF;

  WITH referenced AS (
    SELECT pg_catalog.split_part(
      pg_catalog.split_part(s.cover_url, '/story_covers/', 2), '?', 1
    ) AS name
    FROM public.stories AS s
    WHERE s.cover_url LIKE '%/story_covers/%'
    UNION
    SELECT pg_catalog.split_part(
      pg_catalog.split_part(p.avatar_url, '/story_covers/', 2), '?', 1
    ) AS name
    FROM public.profiles AS p
    WHERE p.avatar_url LIKE '%/story_covers/%'
  )
  SELECT pg_catalog.array_agg(o.name)
    INTO orphan_names
    FROM storage.objects AS o
   WHERE o.bucket_id = 'story_covers'
     AND o.name <> ''
     AND o.name NOT IN (SELECT name FROM referenced WHERE name <> '');

  RETURN COALESCE(orphan_names, ARRAY[]::TEXT[]);
END;
$$;
REVOKE ALL ON FUNCTION public.list_orphaned_story_storage() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_orphaned_story_storage() TO authenticated;

-- 14.10 Record curator administrative audit log
CREATE OR REPLACE FUNCTION public.record_audit_log_admin(
  p_action VARCHAR,
  p_target_type VARCHAR,
  p_target_id TEXT DEFAULT NULL,
  p_target_title TEXT DEFAULT NULL,
  p_details TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  caller_role TEXT;
  caller_pen_name TEXT;
  new_log_id UUID;
BEGIN
  SELECT role, pen_name INTO caller_role, caller_pen_name
  FROM public.profiles
  WHERE id = auth.uid();

  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can record audit logs.';
  END IF;

  INSERT INTO public.curator_audit_logs (
    curator_id,
    curator_name,
    action,
    target_type,
    target_id,
    target_title,
    details
  ) VALUES (
    auth.uid(),
    COALESCE(caller_pen_name, 'Curator'),
    p_action,
    p_target_type,
    p_target_id,
    p_target_title,
    p_details
  ) RETURNING id INTO new_log_id;

  RETURN jsonb_build_object('success', true, 'id', new_log_id);
END;
$$;
GRANT EXECUTE ON FUNCTION public.record_audit_log_admin(VARCHAR, VARCHAR, TEXT, TEXT, TEXT) TO authenticated;

-- 14.11 Atomically increment story read/views counter
CREATE OR REPLACE FUNCTION public.increment_story_views(story_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  UPDATE public.stories
  SET views_count = COALESCE(views_count, 0) + 1
  WHERE id = story_id
    AND status = 'published'
    AND deleted_at IS NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.increment_story_views(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.increment_story_views(UUID) TO anon, authenticated;

-- 14.12 User account deletion (Google Play Store compliance)
CREATE OR REPLACE FUNCTION public.delete_user_account()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid UUID := auth.uid();
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Delete from auth.users (cascades to public.profiles, stories, follows, likes, bookmarks)
  DELETE FROM auth.users WHERE id = uid;

  RETURN jsonb_build_object('success', true);
END;
$$;
GRANT EXECUTE ON FUNCTION public.delete_user_account() TO authenticated;


-- ------------------------------------------------------------------------------
-- 15. STORAGE BUCKET: STORY COVERS & AVATARS
-- ------------------------------------------------------------------------------

INSERT INTO storage.buckets (id, name, public)
VALUES ('story_covers', 'story_covers', true)
ON CONFLICT (id) DO UPDATE SET public = true;

DROP POLICY IF EXISTS "Story covers are publicly viewable" ON storage.objects;
CREATE POLICY "Story covers are publicly viewable"
ON storage.objects FOR SELECT
USING (bucket_id = 'story_covers');

DROP POLICY IF EXISTS "Story covers insert policy" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can upload story covers" ON storage.objects;
DROP POLICY IF EXISTS "Story cover owners can upload" ON storage.objects;
CREATE POLICY "Story cover owners can upload"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'story_covers'
  AND owner_id = (SELECT auth.uid()::TEXT)
);

DROP POLICY IF EXISTS "Story covers update policy" ON storage.objects;
DROP POLICY IF EXISTS "Users can update their story covers" ON storage.objects;
DROP POLICY IF EXISTS "Story cover owners can update" ON storage.objects;
CREATE POLICY "Story cover owners can update"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'story_covers'
  AND owner_id = (SELECT auth.uid()::TEXT)
)
WITH CHECK (
  bucket_id = 'story_covers'
  AND owner_id = (SELECT auth.uid()::TEXT)
);

DROP POLICY IF EXISTS "Story covers delete policy" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete their story covers" ON storage.objects;
DROP POLICY IF EXISTS "Story cover owners can delete" ON storage.objects;
CREATE POLICY "Story cover owners can delete"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'story_covers'
  AND (
    owner_id = (SELECT auth.uid()::TEXT)
    OR public.is_admin()
  )
);


-- ------------------------------------------------------------------------------
-- 16. SUPABASE REALTIME REPLICATION (Synchronized across Sanctuary Chambers)
-- ------------------------------------------------------------------------------

-- Set replica identity to FULL so UPDATE and DELETE events emit complete rows
ALTER TABLE public.reports REPLICA IDENTITY FULL;
ALTER TABLE public.stories REPLICA IDENTITY FULL;
ALTER TABLE public.likes REPLICA IDENTITY FULL;
ALTER TABLE public.curator_audit_logs REPLICA IDENTITY FULL;
ALTER TABLE public.follows REPLICA IDENTITY FULL;
ALTER TABLE public.profiles REPLICA IDENTITY FULL;
ALTER TABLE public.categories REPLICA IDENTITY FULL;
ALTER TABLE public.bookmarks REPLICA IDENTITY FULL;

-- Add tables to supabase_realtime publication
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'reports'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.reports;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'stories'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.stories;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'likes'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.likes;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'curator_audit_logs'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.curator_audit_logs;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'follows'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.follows;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'profiles'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.profiles;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'categories'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.categories;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'bookmarks'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.bookmarks;
  END IF;
END $$;


-- ------------------------------------------------------------------------------
-- 17. SCHEMA ROLE GRANTS (Permissions for PostgREST & Mobile Clients)
-- ------------------------------------------------------------------------------

-- Owners may edit story content and publish their own work, but cannot alter
-- moderation state, moderator deletion flags, or view counters directly.
CREATE OR REPLACE FUNCTION public.guard_story_owner_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE caller_role TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required.' USING ERRCODE = '42501';
  END IF;
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IN ('admin', 'curator') THEN RETURN NEW; END IF;

  IF OLD.deleted_by_curator IS TRUE AND (
    NEW.deleted_at IS DISTINCT FROM OLD.deleted_at OR
    NEW.deleted_by_curator IS DISTINCT FROM OLD.deleted_by_curator OR
    NEW.status IS DISTINCT FROM OLD.status
  ) THEN
    RAISE EXCEPTION 'Moderator-removed stories can only be changed by moderators.' USING ERRCODE = '42501';
  END IF;
  IF OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL
     AND OLD.deleted_at < (pg_catalog.now() - INTERVAL '14 days') THEN
    RAISE EXCEPTION 'The 14-day story restoration window has expired.' USING ERRCODE = '42501';
  END IF;
  IF NEW.deleted_by_curator IS DISTINCT FROM OLD.deleted_by_curator
     OR NEW.views_count IS DISTINCT FROM OLD.views_count
     OR NEW.status IS NULL
     OR (NEW.status NOT IN ('draft', 'published') AND NOT (
       NEW.status = 'archived' AND NEW.deleted_at IS NOT NULL AND NEW.deleted_by_curator IS FALSE
     )) THEN
    RAISE EXCEPTION 'Protected story fields can only be changed by moderators.' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_story_owner_update ON public.stories;
CREATE TRIGGER guard_story_owner_update
BEFORE UPDATE ON public.stories
FOR EACH ROW
WHEN (OLD.user_id = auth.uid())
EXECUTE FUNCTION public.guard_story_owner_update();

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;
-- Avoid blanket execution grants; application RPCs are granted explicitly.
REVOKE INSERT ON public.curator_audit_logs FROM anon, authenticated;

REVOKE ALL ON FUNCTION public.set_user_role(UUID, VARCHAR) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.moderate_story_admin(UUID, VARCHAR) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_report_status_admin(UUID, VARCHAR) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.soft_delete_story_admin(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_story_admin(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.hard_delete_story_admin(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.hard_delete_story_user(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_soft_deleted_story(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cleanup_expired_deleted_stories() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_audit_log_admin(VARCHAR, VARCHAR, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_user_role(UUID, VARCHAR) TO authenticated;
GRANT EXECUTE ON FUNCTION public.moderate_story_admin(UUID, VARCHAR) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_report_status_admin(UUID, VARCHAR) TO authenticated;
GRANT EXECUTE ON FUNCTION public.soft_delete_story_admin(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_story_admin(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hard_delete_story_admin(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hard_delete_story_user(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_soft_deleted_story(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_deleted_stories() TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_audit_log_admin(VARCHAR, VARCHAR, TEXT, TEXT, TEXT) TO authenticated;

-- Prevent users from changing their own role through direct profile updates.
REVOKE UPDATE ON TABLE public.profiles FROM anon, authenticated;
GRANT UPDATE (pen_name, bio, avatar_url, updated_at)
ON TABLE public.profiles TO authenticated;

-- Keep counters, moderation fields, and publication time server-owned.
REVOKE INSERT, UPDATE ON TABLE public.stories FROM anon;
REVOKE INSERT, UPDATE ON TABLE public.stories FROM authenticated;
GRANT INSERT (
  user_id, category_id, title, content, is_anonymous, cover_url,
  status, published_at
) ON TABLE public.stories TO authenticated;
GRANT UPDATE (
  category_id, title, content, is_anonymous, cover_url,
  status, deleted_at, published_at, updated_at
) ON TABLE public.stories TO authenticated;

-- Report status and timestamps are assigned by the database.
REVOKE INSERT ON TABLE public.reports FROM anon, authenticated;
GRANT INSERT (story_id, reporter_id, reason, details)
ON TABLE public.reports TO authenticated;
-- story_comment_reports lives in 20261201_story_comments_notifications.sql.

-- Explicit permissions guaranteeing seamless offline sync & upsert operations
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.follows TO anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.likes TO anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.bookmarks TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.categories TO authenticated;
GRANT SELECT ON TABLE public.categories TO anon;
GRANT SELECT ON public.public_stories_view TO anon, authenticated;


-- ------------------------------------------------------------------------------
-- 18. POSTGREST SCHEMA CACHE RELOAD
-- ------------------------------------------------------------------------------
NOTIFY pgrst, 'reload schema';


-- ------------------------------------------------------------------------------
-- 18. USER NOTIFICATIONS (also maintained in user_notifications.sql)
-- ------------------------------------------------------------------------------
-- Supabase SQL Editor may inherit SET ROLE authenticated; reset to the session owner first.
RESET ROLE;

BEGIN;

CREATE TABLE IF NOT EXISTS public.user_notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  actor_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  notification_type TEXT NOT NULL CHECK (notification_type IN ('story_like', 'story_reported', 'story_comment', 'comment_reply', 'warning')),
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  story_id UUID REFERENCES public.stories(id) ON DELETE SET NULL,
  comment_id UUID REFERENCES public.story_comments(id) ON DELETE SET NULL,
  target_type TEXT CHECK (target_type IS NULL OR target_type IN ('profile', 'story')),
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS user_notifications_recipient_created_idx
  ON public.user_notifications (recipient_id, created_at DESC);
CREATE INDEX IF NOT EXISTS user_notifications_unread_idx
  ON public.user_notifications (recipient_id, created_at DESC) WHERE is_read = FALSE;
-- Keep only one unread like per actor/story and one unread report per story.
-- Marking one read allows a later independent event to notify again.
WITH ranked_unread_likes AS (
  SELECT id, row_number() OVER (
    PARTITION BY recipient_id, actor_id, story_id
    ORDER BY created_at DESC, id DESC
  ) AS row_number
  FROM public.user_notifications
  WHERE notification_type = 'story_like' AND is_read = FALSE
)
DELETE FROM public.user_notifications AS n
USING ranked_unread_likes AS d
WHERE n.id = d.id AND d.row_number > 1;

WITH ranked_unread_reports AS (
  SELECT id, row_number() OVER (
    PARTITION BY recipient_id, story_id
    ORDER BY created_at DESC, id DESC
  ) AS row_number
  FROM public.user_notifications
  WHERE notification_type = 'story_reported' AND is_read = FALSE
)
DELETE FROM public.user_notifications AS n
USING ranked_unread_reports AS d
WHERE n.id = d.id AND d.row_number > 1;

CREATE UNIQUE INDEX IF NOT EXISTS user_notifications_unread_like_dedupe_idx
  ON public.user_notifications (recipient_id, actor_id, story_id)
  WHERE notification_type = 'story_like' AND is_read = FALSE;
CREATE UNIQUE INDEX IF NOT EXISTS user_notifications_unread_report_dedupe_idx
  ON public.user_notifications (recipient_id, story_id)
  WHERE notification_type = 'story_reported' AND is_read = FALSE;
ALTER TABLE public.user_notifications ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Users can read own notifications" ON public.user_notifications;
CREATE POLICY "Users can read own notifications" ON public.user_notifications
  FOR SELECT TO authenticated USING (recipient_id = (SELECT auth.uid()));
DROP POLICY IF EXISTS "Users can mark own notifications read" ON public.user_notifications;
CREATE POLICY "Users can mark own notifications read" ON public.user_notifications
  FOR UPDATE TO authenticated USING (recipient_id = (SELECT auth.uid()))
  WITH CHECK (recipient_id = (SELECT auth.uid()));
REVOKE ALL ON TABLE public.user_notifications FROM anon, authenticated;
GRANT SELECT ON TABLE public.user_notifications TO authenticated;
GRANT UPDATE (is_read, read_at) ON TABLE public.user_notifications TO authenticated;

CREATE OR REPLACE FUNCTION public.notify_story_like()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE owner_id UUID; story_title TEXT;
BEGIN
  SELECT s.user_id, s.title INTO owner_id, story_title
  FROM public.stories AS s WHERE s.id = NEW.story_id;
  IF owner_id IS NOT NULL AND owner_id <> NEW.user_id THEN
    INSERT INTO public.user_notifications(recipient_id, actor_id, notification_type, title, body, story_id)
    VALUES (owner_id, NEW.user_id, 'story_like', 'Someone liked your story',
      'Someone liked “' || LEFT(COALESCE(story_title, 'your story'), 100) || '.”', NEW.story_id)
    ON CONFLICT (recipient_id, actor_id, story_id)
      WHERE notification_type = 'story_like' AND is_read = FALSE
      DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS notify_story_like_after_insert ON public.likes;
CREATE TRIGGER notify_story_like_after_insert AFTER INSERT ON public.likes
FOR EACH ROW EXECUTE FUNCTION public.notify_story_like();

CREATE OR REPLACE FUNCTION public.notify_story_report()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE owner_id UUID; story_title TEXT;
BEGIN
  SELECT s.user_id, s.title INTO owner_id, story_title
  FROM public.stories AS s WHERE s.id = NEW.story_id;
  IF owner_id IS NOT NULL AND owner_id <> NEW.reporter_id THEN
    INSERT INTO public.user_notifications(recipient_id, actor_id, notification_type, title, body, story_id)
    VALUES (owner_id, NULL, 'story_reported', 'Your story was reported',
      '“' || LEFT(COALESCE(story_title, 'Your story'), 100) || '” was reported and will be reviewed by our moderation team.', NEW.story_id)
    ON CONFLICT (recipient_id, story_id)
      WHERE notification_type = 'story_reported' AND is_read = FALSE
      DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS notify_story_report_after_insert ON public.reports;
CREATE TRIGGER notify_story_report_after_insert AFTER INSERT ON public.reports
FOR EACH ROW EXECUTE FUNCTION public.notify_story_report();

CREATE OR REPLACE FUNCTION public.send_user_warning(
  p_target_user_id UUID,
  p_target_type TEXT,
  p_story_id UUID,
  p_message TEXT
)
RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role TEXT; story_owner UUID; notification_id UUID; clean_message TEXT;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only administrators and curators can send warnings' USING ERRCODE = '42501';
  END IF;
  IF p_target_type IS NULL OR p_target_type NOT IN ('profile', 'story') THEN
    RAISE EXCEPTION 'Invalid warning target type';
  END IF;
  clean_message := NULLIF(pg_catalog.btrim(p_message), '');
  IF clean_message IS NULL OR pg_catalog.length(clean_message) > 1000 THEN
    RAISE EXCEPTION 'Warning message must contain 1 to 1000 characters';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.profiles AS p WHERE p.id = p_target_user_id) THEN
    RAISE EXCEPTION 'Target user not found';
  END IF;
  IF p_target_type = 'story' THEN
    SELECT s.user_id INTO story_owner FROM public.stories AS s WHERE s.id = p_story_id;
    IF story_owner IS NULL OR story_owner <> p_target_user_id THEN
      RAISE EXCEPTION 'Story does not belong to the target user';
    END IF;
  ELSIF p_story_id IS NOT NULL THEN
    RAISE EXCEPTION 'Profile warnings cannot reference a story';
  END IF;
  INSERT INTO public.user_notifications(recipient_id, actor_id, notification_type, title, body, story_id, target_type)
  VALUES (p_target_user_id, auth.uid(), 'warning',
    CASE WHEN p_target_type = 'story' THEN 'Story warning' ELSE 'Account warning' END,
    clean_message, p_story_id, p_target_type)
  RETURNING id INTO notification_id;
  RETURN notification_id;
END;
$$;
REVOKE ALL ON FUNCTION public.send_user_warning(UUID, TEXT, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_user_warning(UUID, TEXT, UUID, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.notify_story_like() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_story_report() FROM PUBLIC, anon, authenticated;

ALTER TABLE public.user_notifications REPLICA IDENTITY FULL;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
     AND NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'user_notifications') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.user_notifications;
  END IF;
END;
$$;
NOTIFY pgrst, 'reload schema';
COMMIT;

