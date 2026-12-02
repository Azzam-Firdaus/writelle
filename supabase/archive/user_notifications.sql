-- Supabase SQL Editor may inherit SET ROLE authenticated; reset to the session owner first.
RESET ROLE;

BEGIN;

CREATE TABLE IF NOT EXISTS public.user_notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  actor_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  notification_type TEXT NOT NULL CHECK (notification_type IN ('story_like', 'story_reported', 'warning')),
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  story_id UUID REFERENCES public.stories(id) ON DELETE SET NULL,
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

