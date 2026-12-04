-- Writtle — schema cleanup and storage-aware retention purge.
--
-- 1. Realtime comment deletes need REPLICA IDENTITY FULL so the client filter
--    on `story_id` also matches DELETE payloads.
-- 2. Comments are moderated with a hard delete since 20261205. Remove the old
--    `status = 'hidden'` rows that were left behind by the previous flow.
-- 3. `stories` and `follows` carry duplicate foreign keys to auth.users *and*
--    profiles. The profiles FK cascades from auth.users already, so the direct
--    auth.users FK is redundant. It is only dropped when the profiles FK exists.
-- 4. The 14-day retention purge cannot remove storage objects from SQL. It now
--    returns the cover URLs it purged so the admin client can delete the files.
--
-- Safe to run more than once. Run in the Supabase SQL Editor as the owner.

RESET ROLE;

BEGIN;

-- 1. Realtime deletes --------------------------------------------------------

ALTER TABLE public.story_comments REPLICA IDENTITY FULL;

-- 2. Legacy hidden comments --------------------------------------------------

DELETE FROM public.story_comments WHERE status = 'hidden';

-- 3. Duplicate foreign keys --------------------------------------------------

DO $$
DECLARE
  r RECORD;
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'fk_stories_user_profiles'
      AND conrelid = 'public.stories'::regclass
  ) THEN
    FOR r IN
      SELECT conname FROM pg_constraint
      WHERE conrelid = 'public.stories'::regclass
        AND confrelid = 'auth.users'::regclass
        AND contype = 'f'
    LOOP
      EXECUTE format(
        'ALTER TABLE public.stories DROP CONSTRAINT IF EXISTS %I', r.conname
      );
    END LOOP;
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'fk_follows_follower_profiles'
      AND conrelid = 'public.follows'::regclass
  ) AND EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'fk_follows_following_profiles'
      AND conrelid = 'public.follows'::regclass
  ) THEN
    FOR r IN
      SELECT conname FROM pg_constraint
      WHERE conrelid = 'public.follows'::regclass
        AND confrelid = 'auth.users'::regclass
        AND contype = 'f'
    LOOP
      EXECUTE format(
        'ALTER TABLE public.follows DROP CONSTRAINT IF EXISTS %I', r.conname
      );
    END LOOP;
  END IF;
END
$$;

-- 4. Storage-aware retention purge ------------------------------------------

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
  SELECT p.role
    INTO caller_role
    FROM public.profiles AS p
   WHERE p.id = auth.uid();

  IF caller_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Only platform administrators can purge expired tales.'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.array_agg(s.cover_url)
    INTO purged_urls
    FROM public.stories AS s
   WHERE s.deleted_at IS NOT NULL
     AND s.deleted_at < (pg_catalog.now() - INTERVAL '14 days')
     AND s.cover_url IS NOT NULL;

  DELETE FROM public.likes
  WHERE story_id IN (
    SELECT id FROM public.stories
    WHERE deleted_at IS NOT NULL
      AND deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );

  DELETE FROM public.bookmarks
  WHERE story_id IN (
    SELECT id FROM public.stories
    WHERE deleted_at IS NOT NULL
      AND deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );

  DELETE FROM public.reports
  WHERE story_id IN (
    SELECT id FROM public.stories
    WHERE deleted_at IS NOT NULL
      AND deleted_at < (pg_catalog.now() - INTERVAL '14 days')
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

REVOKE ALL ON FUNCTION public.cleanup_expired_deleted_stories() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_deleted_stories() TO authenticated;

-- 5. One-time orphan audit ---------------------------------------------------
-- Lists bucket objects that no story cover or profile avatar references. The
-- admin client deletes the returned paths through the Storage API, because
-- deleting storage.objects rows from SQL would leave the actual files behind.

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

NOTIFY pgrst, 'reload schema';

COMMIT;
