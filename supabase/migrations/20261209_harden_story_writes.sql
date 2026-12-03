-- Harden story writes and read counting.
--
-- Live audit (2026-12-09) showed that `anon` and `authenticated` held
-- INSERT/UPDATE on every column of `public.stories`, including counters and
-- moderation fields. RLS limits rows, not columns, so any signed-in author
-- could rewrite `likes_count`, `views_count`, `published_at`, or
-- `deleted_by_curator` on their own tale.
--
-- This migration:
--   1. Adds a row guard that keeps `published_at` stable when an already
--      published tale is edited, and keeps a curator-quarantined tale frozen
--      until a curator restores it.
--   2. Replaces the table-wide INSERT/UPDATE grants on `stories` with a
--      column-scoped grant for the fields the app actually writes.
--   3. Stops readers from choosing the `status`/`created_at` of a report at
--      insert time.
--   4. Makes `increment_story_views` count only published, non-deleted tales.
--
-- `published_at` stays insertable/writable for older app builds, but the
-- trigger above always overrides it, so clients cannot choose the timestamp.
-- `deleted_by_curator` is revoked; older builds fall back to the RPC or the
-- reduced update payload, so their delete/restore paths keep working.
--
-- Safe to run more than once. Run in the Supabase SQL Editor.

RESET ROLE;

BEGIN;

-- 1. Row guard ---------------------------------------------------------------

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

  -- Ownership and creation time are immutable.
  NEW.user_id := OLD.user_id;
  NEW.created_at := OLD.created_at;

  IF NOT public.is_admin() THEN
    NEW.deleted_by_curator := OLD.deleted_by_curator;

    -- A quarantined tale stays quarantined until a curator restores it.
    IF OLD.deleted_by_curator THEN
      NEW.deleted_at := OLD.deleted_at;
      NEW.status := OLD.status;
    END IF;
  END IF;

  -- Editing a published tale must not push it back to the top of the feed.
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

-- 2. Column-scoped grants on stories ----------------------------------------

-- `anon` never writes stories (RLS requires auth.uid() = user_id).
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

-- 3. Reporter-controlled report columns -------------------------------------

REVOKE INSERT ON TABLE public.reports FROM anon, authenticated;
GRANT INSERT (story_id, reporter_id, reason, details)
ON TABLE public.reports TO authenticated;

REVOKE INSERT ON TABLE public.story_comment_reports FROM anon, authenticated;
GRANT INSERT (comment_id, reporter_id, reason, details)
ON TABLE public.story_comment_reports TO authenticated;

-- 4. Read counter ------------------------------------------------------------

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

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Verify the grants (only the listed columns should appear):
-- SELECT grantee, privilege_type, array_agg(column_name ORDER BY column_name)
-- FROM information_schema.column_privileges
-- WHERE table_schema = 'public'
--   AND table_name = 'stories'
--   AND grantee IN ('anon', 'authenticated')
--   AND privilege_type IN ('INSERT', 'UPDATE')
-- GROUP BY grantee, privilege_type;
--
-- Verify the trigger:
-- SELECT tgname FROM pg_trigger WHERE tgname = 'tr_guard_story_writes';
