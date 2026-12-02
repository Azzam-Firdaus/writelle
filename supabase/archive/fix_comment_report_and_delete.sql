-- ============================================================================
-- Writtle — fix "Report comment" and "Delete comment"
-- Run the whole script in Supabase Dashboard → SQL Editor.
-- Safe to run more than once (idempotent).
-- ============================================================================
RESET ROLE;
BEGIN;

-- ---------------------------------------------------------------------------
-- 1 of 3 — Authors may delete their own comments
-- ---------------------------------------------------------------------------
ALTER TABLE public.story_comments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authors can delete their own comments"
  ON public.story_comments;

CREATE POLICY "Authors can delete their own comments"
  ON public.story_comments
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

GRANT DELETE ON TABLE public.story_comments TO authenticated;

-- ---------------------------------------------------------------------------
-- 2 of 3 — Comment reports: table, indexes, policies and grants
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.story_comment_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  comment_id UUID NOT NULL
    REFERENCES public.story_comments(id) ON DELETE CASCADE,
  reporter_id UUID NOT NULL
    REFERENCES auth.users(id) ON DELETE CASCADE,
  reason VARCHAR(50) NOT NULL,
  details VARCHAR(500),
  status VARCHAR(16) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'reviewed', 'dismissed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.story_comment_reports
  ADD COLUMN IF NOT EXISTS details VARCHAR(500),
  ADD COLUMN IF NOT EXISTS status VARCHAR(16) NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS story_comment_reports_status_created_idx
  ON public.story_comment_reports (status, created_at DESC);
CREATE INDEX IF NOT EXISTS story_comment_reports_comment_idx
  ON public.story_comment_reports (comment_id);
CREATE INDEX IF NOT EXISTS story_comment_reports_reporter_idx
  ON public.story_comment_reports (reporter_id, created_at DESC);

-- Keep one report per (comment, reporter) before enforcing uniqueness.
DELETE FROM public.story_comment_reports a
USING public.story_comment_reports b
WHERE a.ctid < b.ctid
  AND a.comment_id = b.comment_id
  AND a.reporter_id = b.reporter_id;

CREATE UNIQUE INDEX IF NOT EXISTS story_comment_reports_unique_pair
  ON public.story_comment_reports (comment_id, reporter_id);

ALTER TABLE public.story_comment_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can report visible comments"
  ON public.story_comment_reports;

CREATE POLICY "Authenticated users can report visible comments"
  ON public.story_comment_reports
  FOR INSERT
  TO authenticated
  WITH CHECK (
    auth.uid() = reporter_id
    AND EXISTS (
      SELECT 1
      FROM public.story_comments AS c
      WHERE c.id = story_comment_reports.comment_id
        AND c.status = 'visible'
        AND c.user_id <> auth.uid()
    )
  );

DROP POLICY IF EXISTS "Moderators can read comment reports"
  ON public.story_comment_reports;

CREATE POLICY "Moderators can read comment reports"
  ON public.story_comment_reports
  FOR SELECT
  TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS "Moderators can resolve comment reports"
  ON public.story_comment_reports;

CREATE POLICY "Moderators can resolve comment reports"
  ON public.story_comment_reports
  FOR UPDATE
  TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

REVOKE ALL ON TABLE public.story_comment_reports FROM anon, authenticated;
GRANT INSERT, SELECT ON TABLE public.story_comment_reports TO authenticated;
GRANT UPDATE (status) ON TABLE public.story_comment_reports TO authenticated;

-- ---------------------------------------------------------------------------
-- 3 of 3 — Live moderation feed + PostgREST schema cache
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
     AND NOT EXISTS (
       SELECT 1
       FROM pg_publication_tables
       WHERE pubname = 'supabase_realtime'
         AND schemaname = 'public'
         AND tablename = 'story_comment_reports'
     )
  THEN
    ALTER PUBLICATION supabase_realtime
      ADD TABLE public.story_comment_reports;
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Verification: should list the delete + report policies.
SELECT tablename, policyname, cmd
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('story_comments', 'story_comment_reports')
ORDER BY tablename, cmd;
