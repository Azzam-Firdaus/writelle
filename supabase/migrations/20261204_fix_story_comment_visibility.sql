-- Writtle — make story comments visible to every reader, not only the author.
--
-- Root cause: the story_comments policies checked public.stories directly.
-- public.stories is owner-only under RLS (public reads use public_stories_view),
-- so the "story is published" EXISTS check only passed for the caller's own
-- stories. Comments therefore appeared only inside the author's account and
-- comments on other authors' stories were rejected on insert.
--
-- Run in the Supabase SQL Editor as the database administrator.

RESET ROLE;

BEGIN;

-- SECURITY DEFINER bypasses the owner-only RLS on public.stories while still
-- answering only "is this story published and not deleted?".
CREATE OR REPLACE FUNCTION private.is_published_story(target_story_id UUID)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.stories AS story
    WHERE story.id = target_story_id
      AND story.status = 'published'
      AND story.deleted_at IS NULL
  );
$$;

-- Guests read comments too, so anon needs USAGE on the private schema in
-- addition to EXECUTE on the helper.
GRANT USAGE ON SCHEMA private TO anon, authenticated;
REVOKE ALL ON FUNCTION private.is_published_story(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.is_published_story(UUID)
  TO anon, authenticated;

DROP POLICY IF EXISTS "Visible comments on published stories are readable"
  ON public.story_comments;
CREATE POLICY "Visible comments on published stories are readable"
ON public.story_comments FOR SELECT TO anon, authenticated
USING (
  status = 'visible'
  AND (SELECT private.is_published_story(story_comments.story_id))
);

DROP POLICY IF EXISTS "Authenticated users can comment on published stories"
  ON public.story_comments;
CREATE POLICY "Authenticated users can comment on published stories"
ON public.story_comments FOR INSERT TO authenticated
WITH CHECK (
  (SELECT auth.uid()) = user_id
  AND status = 'visible'
  AND (SELECT private.is_published_story(story_comments.story_id))
  AND (
    parent_id IS NULL
    OR (SELECT private.is_valid_story_comment_parent(
      story_comments.parent_id,
      story_comments.story_id
    ))
  )
);

-- Idempotent grants in case an older deployment missed them.
GRANT SELECT ON TABLE public.story_comments TO anon, authenticated;
GRANT INSERT ON TABLE public.story_comments TO authenticated;

-- Realtime so new comments reach every open reader without reopening the sheet.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
  ) AND NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'story_comments'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.story_comments;
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Post-deploy checks (run separately):
-- Verify policies now use the helper.
-- SELECT policyname, cmd, qual, with_check
-- FROM pg_policies
-- WHERE schemaname = 'public' AND tablename = 'story_comments'
-- ORDER BY policyname;
--
-- Verify realtime is enabled for comments.
-- SELECT * FROM pg_publication_tables
-- WHERE pubname = 'supabase_realtime' AND tablename = 'story_comments';
