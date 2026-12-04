-- Notify the author of a comment when someone replies to it.
--
-- `notify_story_comment` previously notified only the story author. A reader
-- who received a reply saw nothing unless they happened to reopen the thread.
--
-- This migration:
--   1. Adds the `comment_reply` notification type.
--   2. Keeps the existing story-author notification for top-level comments.
--   3. Notifies the parent comment author on a reply, without double-notifying
--      the story author or the person who wrote the reply.
--
-- Safe to run more than once. Run in the Supabase SQL Editor.

RESET ROLE;

BEGIN;

ALTER TABLE public.user_notifications
  DROP CONSTRAINT IF EXISTS user_notifications_notification_type_check;
ALTER TABLE public.user_notifications
  ADD CONSTRAINT user_notifications_notification_type_check
  CHECK (notification_type IN (
    'story_like', 'story_reported', 'story_comment', 'comment_reply', 'warning'
  ));

CREATE OR REPLACE FUNCTION public.notify_story_comment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  story_author UUID;
  story_title TEXT;
  parent_author UUID;
BEGIN
  SELECT s.user_id, s.title
  INTO story_author, story_title
  FROM public.stories AS s
  WHERE s.id = NEW.story_id
    AND s.status = 'published'
    AND s.deleted_at IS NULL;

  IF story_author IS NULL THEN
    RETURN NEW;
  END IF;

  -- The story author hears about every new comment, including replies.
  IF story_author <> NEW.user_id THEN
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
  END IF;

  -- The parent comment author hears about the reply.
  IF NEW.parent_id IS NOT NULL THEN
    SELECT c.user_id
    INTO parent_author
    FROM public.story_comments AS c
    WHERE c.id = NEW.parent_id;

    IF parent_author IS NOT NULL
       AND parent_author <> NEW.user_id
       AND parent_author <> story_author THEN
      INSERT INTO public.user_notifications (
        recipient_id, actor_id, notification_type, title, body, story_id,
        target_type, comment_id
      )
      VALUES (
        parent_author, NEW.user_id, 'comment_reply',
        'New reply to your comment',
        left(COALESCE(story_title, 'Your story'), 120),
        NEW.story_id, 'story', NEW.id
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_story_comment() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS notify_story_author_of_comment ON public.story_comments;
CREATE TRIGGER notify_story_author_of_comment
AFTER INSERT ON public.story_comments
FOR EACH ROW EXECUTE FUNCTION public.notify_story_comment();

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Verify the new type is accepted:
-- SELECT conname, pg_get_constraintdef(oid)
-- FROM pg_constraint
-- WHERE conname = 'user_notifications_notification_type_check';
