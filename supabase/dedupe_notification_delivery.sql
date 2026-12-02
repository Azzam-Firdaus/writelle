-- Prevent duplicate unread like/report notifications and ensure warning
-- notifications open the correct in-app destination.
-- Run in Supabase SQL Editor as the database/table owner.
RESET ROLE;

BEGIN;

-- Remove redundant existing unread rows while retaining the newest entry.
WITH ranked AS (
  SELECT id, row_number() OVER (
    PARTITION BY recipient_id, actor_id, story_id
    ORDER BY created_at DESC, id DESC
  ) AS position
  FROM public.user_notifications
  WHERE notification_type = 'story_like' AND is_read = FALSE
)
DELETE FROM public.user_notifications AS n
USING ranked AS d
WHERE n.id = d.id AND d.position > 1;

WITH ranked AS (
  SELECT id, row_number() OVER (
    PARTITION BY recipient_id, story_id
    ORDER BY created_at DESC, id DESC
  ) AS position
  FROM public.user_notifications
  WHERE notification_type = 'story_reported' AND is_read = FALSE
)
DELETE FROM public.user_notifications AS n
USING ranked AS d
WHERE n.id = d.id AND d.position > 1;

CREATE UNIQUE INDEX IF NOT EXISTS user_notifications_unread_like_dedupe_idx
  ON public.user_notifications (recipient_id, actor_id, story_id)
  WHERE notification_type = 'story_like' AND is_read = FALSE;
CREATE UNIQUE INDEX IF NOT EXISTS user_notifications_unread_report_dedupe_idx
  ON public.user_notifications (recipient_id, story_id)
  WHERE notification_type = 'story_reported' AND is_read = FALSE;

CREATE OR REPLACE FUNCTION public.notify_story_like()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  owner_id UUID;
  story_title TEXT;
BEGIN
  SELECT s.user_id, s.title INTO owner_id, story_title
  FROM public.stories AS s
  WHERE s.id = NEW.story_id;

  IF owner_id IS NOT NULL AND owner_id <> NEW.user_id THEN
    INSERT INTO public.user_notifications(
      recipient_id, actor_id, notification_type, title, body, story_id
    )
    VALUES (
      owner_id,
      NEW.user_id,
      'story_like',
      'Someone liked your story',
      'Someone liked “' || LEFT(COALESCE(story_title, 'your story'), 100) || '.”',
      NEW.story_id
    )
    ON CONFLICT (recipient_id, actor_id, story_id)
      WHERE notification_type = 'story_like' AND is_read = FALSE
      DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_story_report()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  owner_id UUID;
  story_title TEXT;
BEGIN
  SELECT s.user_id, s.title INTO owner_id, story_title
  FROM public.stories AS s
  WHERE s.id = NEW.story_id;

  IF owner_id IS NOT NULL AND owner_id <> NEW.reporter_id THEN
    INSERT INTO public.user_notifications(
      recipient_id, actor_id, notification_type, title, body, story_id
    )
    VALUES (
      owner_id,
      NULL,
      'story_reported',
      'Your story was reported',
      '“' || LEFT(COALESCE(story_title, 'Your story'), 100)
        || '” was reported and will be reviewed by our moderation team.',
      NEW.story_id
    )
    ON CONFLICT (recipient_id, story_id)
      WHERE notification_type = 'story_reported' AND is_read = FALSE
      DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS notify_story_like_after_insert ON public.likes;
CREATE TRIGGER notify_story_like_after_insert
AFTER INSERT ON public.likes
FOR EACH ROW EXECUTE FUNCTION public.notify_story_like();

DROP TRIGGER IF EXISTS notify_story_report_after_insert ON public.reports;
CREATE TRIGGER notify_story_report_after_insert
AFTER INSERT ON public.reports
FOR EACH ROW EXECUTE FUNCTION public.notify_story_report();

NOTIFY pgrst, 'reload schema';
COMMIT;
