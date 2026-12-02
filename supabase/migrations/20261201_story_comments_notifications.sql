-- Run after schema.sql and user_notifications.sql.
RESET ROLE;
BEGIN;

CREATE TABLE IF NOT EXISTS public.story_comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  story_id UUID NOT NULL REFERENCES public.stories(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  parent_id UUID REFERENCES public.story_comments(id) ON DELETE CASCADE,
  content VARCHAR(2000) NOT NULL
    CHECK (char_length(btrim(content)) BETWEEN 1 AND 2000),
  status VARCHAR(16) NOT NULL DEFAULT 'visible'
    CHECK (status IN ('visible', 'hidden')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS story_comments_story_created_idx
  ON public.story_comments (story_id, created_at);
CREATE INDEX IF NOT EXISTS story_comments_user_created_idx
  ON public.story_comments (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS story_comments_parent_idx
  ON public.story_comments (parent_id) WHERE parent_id IS NOT NULL;

ALTER TABLE public.story_comments ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Visible comments on published stories are readable" ON public.story_comments;
CREATE POLICY "Visible comments on published stories are readable"
ON public.story_comments FOR SELECT TO anon, authenticated
USING (
  status = 'visible'
  AND EXISTS (
    SELECT 1 FROM public.stories AS s
    WHERE s.id = story_comments.story_id
      AND s.status = 'published'
      AND s.deleted_at IS NULL
  )
);

DROP POLICY IF EXISTS "Authenticated users can comment on published stories" ON public.story_comments;
CREATE SCHEMA IF NOT EXISTS private;
GRANT USAGE ON SCHEMA private TO authenticated;

CREATE OR REPLACE FUNCTION private.is_valid_story_comment_parent(
  comment_parent_id UUID,
  comment_story_id UUID
)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT (SELECT auth.uid()) IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.story_comments AS parent
      JOIN public.stories AS story ON story.id = parent.story_id
      WHERE parent.id = comment_parent_id
        AND parent.story_id = comment_story_id
        AND parent.status = 'visible'
        AND story.status = 'published'
        AND story.deleted_at IS NULL
    );
$$;
REVOKE ALL ON FUNCTION private.is_valid_story_comment_parent(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.is_valid_story_comment_parent(UUID, UUID)
  TO authenticated;

CREATE POLICY "Authenticated users can comment on published stories"
ON public.story_comments FOR INSERT TO authenticated
WITH CHECK (
  auth.uid() = user_id
  AND status = 'visible'
  AND EXISTS (
    SELECT 1 FROM public.stories AS s
    WHERE s.id = story_comments.story_id
      AND s.status = 'published'
      AND s.deleted_at IS NULL
  )
  AND (
    parent_id IS NULL
    OR (SELECT private.is_valid_story_comment_parent(
      story_comments.parent_id,
      story_comments.story_id
    ))
  )
);

DROP POLICY IF EXISTS "Authors can delete their own comments" ON public.story_comments;
DROP POLICY IF EXISTS "Moderators can manage comments" ON public.story_comments;
DROP POLICY IF EXISTS "Moderators can read all comments" ON public.story_comments;
CREATE POLICY "Moderators can read all comments"
ON public.story_comments FOR SELECT TO authenticated
USING (public.is_admin());
DROP POLICY IF EXISTS "Moderators can hide comments" ON public.story_comments;
CREATE POLICY "Moderators can hide comments"
ON public.story_comments FOR UPDATE TO authenticated
USING (public.is_admin()) WITH CHECK (public.is_admin());

REVOKE ALL ON TABLE public.story_comments FROM anon, authenticated;
GRANT SELECT ON TABLE public.story_comments TO anon, authenticated;
GRANT INSERT ON TABLE public.story_comments TO authenticated;
GRANT UPDATE (status) ON TABLE public.story_comments TO authenticated;

CREATE TABLE IF NOT EXISTS public.story_comment_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  comment_id UUID NOT NULL REFERENCES public.story_comments(id) ON DELETE CASCADE,
  reporter_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reason VARCHAR(50) NOT NULL,
  details VARCHAR(500),
  status VARCHAR(16) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'reviewed', 'dismissed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT unique_comment_report UNIQUE (comment_id, reporter_id)
);

CREATE INDEX IF NOT EXISTS story_comment_reports_status_created_idx
  ON public.story_comment_reports (status, created_at DESC);
CREATE INDEX IF NOT EXISTS story_comment_reports_comment_idx
  ON public.story_comment_reports (comment_id);
CREATE INDEX IF NOT EXISTS story_comment_reports_reporter_idx
  ON public.story_comment_reports (reporter_id, created_at DESC);

ALTER TABLE public.story_comment_reports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Authenticated users can report visible comments" ON public.story_comment_reports;
CREATE POLICY "Authenticated users can report visible comments"
ON public.story_comment_reports FOR INSERT TO authenticated
WITH CHECK (
  auth.uid() = reporter_id
  AND EXISTS (
    SELECT 1 FROM public.story_comments AS c
    WHERE c.id = story_comment_reports.comment_id
      AND c.status = 'visible'
      AND c.user_id <> auth.uid()
  )
);

DROP POLICY IF EXISTS "Moderators can manage comment reports" ON public.story_comment_reports;
DROP POLICY IF EXISTS "Moderators can read comment reports" ON public.story_comment_reports;
CREATE POLICY "Moderators can read comment reports"
ON public.story_comment_reports FOR SELECT TO authenticated
USING (public.is_admin());
DROP POLICY IF EXISTS "Moderators can resolve comment reports" ON public.story_comment_reports;
CREATE POLICY "Moderators can resolve comment reports"
ON public.story_comment_reports FOR UPDATE TO authenticated
USING (public.is_admin()) WITH CHECK (public.is_admin());

REVOKE ALL ON TABLE public.story_comment_reports FROM anon, authenticated;
GRANT INSERT ON TABLE public.story_comment_reports TO authenticated;
GRANT SELECT ON TABLE public.story_comment_reports TO authenticated;
GRANT UPDATE (status) ON TABLE public.story_comment_reports TO authenticated;

-- Extend the existing notification system used by the bell and notification inbox.
ALTER TABLE public.user_notifications
  ADD COLUMN IF NOT EXISTS comment_id UUID
  REFERENCES public.story_comments(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS user_notifications_comment_idx
  ON public.user_notifications (comment_id) WHERE comment_id IS NOT NULL;

ALTER TABLE public.user_notifications
  DROP CONSTRAINT IF EXISTS user_notifications_notification_type_check;
ALTER TABLE public.user_notifications
  ADD CONSTRAINT user_notifications_notification_type_check
  CHECK (notification_type IN ('story_like', 'story_reported', 'story_comment', 'warning'));

CREATE OR REPLACE FUNCTION public.notify_story_comment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  story_author UUID;
  story_title TEXT;
BEGIN
  SELECT s.user_id, s.title
  INTO story_author, story_title
  FROM public.stories AS s
  WHERE s.id = NEW.story_id
    AND s.status = 'published'
    AND s.deleted_at IS NULL;

  IF story_author IS NULL OR story_author = NEW.user_id THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.user_notifications (
    recipient_id, actor_id, notification_type, title, body, story_id,
    target_type, comment_id
  )
  VALUES (
    story_author, NEW.user_id, 'story_comment',
    'New comment on your story',
    left(COALESCE(story_title, 'Your story'), 120),
    NEW.story_id, 'story', NEW.id
  );

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_story_comment() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS notify_story_author_of_comment ON public.story_comments;
CREATE TRIGGER notify_story_author_of_comment
AFTER INSERT ON public.story_comments
FOR EACH ROW EXECUTE FUNCTION public.notify_story_comment();

ALTER TABLE public.user_notifications REPLICA IDENTITY FULL;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
     AND NOT EXISTS (
       SELECT 1 FROM pg_publication_tables
       WHERE pubname = 'supabase_realtime'
         AND schemaname = 'public'
         AND tablename = 'user_notifications'
     ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.user_notifications;
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
COMMIT;
