-- Hardens the policies that currently allow authenticated users to edit
-- categories and potentially promote their own profile role.
-- Run in the Supabase SQL Editor as a database administrator.

-- The SQL Editor may execute a query with a selected application role.
-- Reset to the connection role (postgres for this project) before DDL.
RESET ROLE;

BEGIN;

ALTER TABLE IF EXISTS public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.stories ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.bookmarks ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.follows ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.curator_audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.platform_config ENABLE ROW LEVEL SECURITY;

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

-- The published policy already excludes soft-deleted stories. Keep this
-- additional SELECT policy limited to administrators and curators.
DROP POLICY IF EXISTS "Admins can view all stories" ON public.stories;
CREATE POLICY "Admins can view all stories"
ON public.stories FOR SELECT
USING (public.is_admin());

-- Story and avatar files remain publicly readable, but only their owner may
-- upload, overwrite, or delete them.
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
  AND owner_id = (SELECT auth.uid()::TEXT)
);

-- Direct profile updates remain available for editable profile fields, but
-- role changes must go through the guarded set_user_role RPC.
REVOKE UPDATE ON TABLE public.profiles FROM anon, authenticated;
GRANT UPDATE (pen_name, bio, avatar_url, updated_at)
ON TABLE public.profiles TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;

-- Verify RLS and policy coverage across every public table in the live project.
SELECT
  c.relname AS table_name,
  c.relrowsecurity AS rls_enabled,
  COUNT(p.policyname)::INTEGER AS policy_count
FROM pg_class AS c
JOIN pg_namespace AS n ON n.oid = c.relnamespace
LEFT JOIN pg_policies AS p
  ON p.schemaname = n.nspname
  AND p.tablename = c.relname
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'p')
GROUP BY c.relname, c.relrowsecurity
ORDER BY c.relname;

-- Verify the owner-scoped Storage write policies were installed.
SELECT policyname, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'storage'
  AND tablename = 'objects'
  AND policyname IN (
    'Story cover owners can upload',
    'Story cover owners can update',
    'Story cover owners can delete'
  )
ORDER BY policyname;
