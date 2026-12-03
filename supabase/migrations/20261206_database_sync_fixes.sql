-- Align the live database with the app code.
--
-- Three gaps were found while auditing the deployed schema:
--
-- 1. `public.platform_config` was missing. `EthosNotifier` reads and upserts
--    the editorial ethos there, so admin edits were silently discarded.
-- 2. `public.increment_story_views` was missing. The reader calls it through
--    RPC; without it the fallback update is blocked by RLS for other authors'
--    stories, so the read counter never moved.
-- 3. `story_comment_reports` lost its unique (comment_id, reporter_id) guard
--    after duplicate index cleanup. Without it a reader can report the same
--    comment repeatedly and the `23505` branch in `reportComment` never fires.
--
-- Safe to run more than once. Run in the Supabase SQL Editor.

RESET ROLE;

BEGIN;

-- 1. Editorial ethos storage ------------------------------------------------

CREATE TABLE IF NOT EXISTS public.platform_config (
  key VARCHAR(64) PRIMARY KEY,
  value JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.platform_config ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public can view platform_config" ON public.platform_config;
CREATE POLICY "Public can view platform_config"
ON public.platform_config FOR SELECT
USING (true);

DROP POLICY IF EXISTS "Admins can update platform_config" ON public.platform_config;
CREATE POLICY "Admins can update platform_config"
ON public.platform_config FOR ALL
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

GRANT SELECT ON public.platform_config TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.platform_config TO authenticated;

-- 2. Atomic read counter -----------------------------------------------------

CREATE OR REPLACE FUNCTION public.increment_story_views(story_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.stories
  SET views_count = COALESCE(views_count, 0) + 1
  WHERE id = story_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.increment_story_views(UUID) TO anon, authenticated;

-- 3. One report per reader per comment ---------------------------------------

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'unique_comment_report'
      AND connamespace = 'public'::regnamespace
  ) THEN
    -- Keep the earliest report when historical duplicates exist.
    DELETE FROM public.story_comment_reports a
    USING public.story_comment_reports b
    WHERE a.ctid < b.ctid
      AND a.comment_id = b.comment_id
      AND a.reporter_id = b.reporter_id;

    ALTER TABLE public.story_comment_reports
      ADD CONSTRAINT unique_comment_report UNIQUE (comment_id, reporter_id);
  END IF;
END
$$;

NOTIFY pgrst, 'reload schema';

COMMIT;
