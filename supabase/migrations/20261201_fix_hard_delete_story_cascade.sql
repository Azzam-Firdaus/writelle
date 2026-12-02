-- ==============================================================================
-- WRITTLE: HARD DELETE STORY CASCADE FIX
-- Ensures hard_delete_story_user and hard_delete_story_admin cleanly remove all
-- dependent records (likes, bookmarks, reports, story_comments, user_notifications)
-- before deleting the row from public.stories.
-- ==============================================================================

CREATE OR REPLACE FUNCTION public.hard_delete_story_user(target_story_id UUID)
RETURNS JSONB AS $$
DECLARE
  story_author_id UUID;
BEGIN
  SELECT user_id INTO story_author_id FROM public.stories WHERE id = target_story_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'message', 'Tale not found');
  END IF;

  IF story_author_id != auth.uid() THEN
    RAISE EXCEPTION 'You are not authorized to permanently delete this tale.';
  END IF;

  -- Cascade delete dependent rows safely
  DELETE FROM public.likes WHERE story_id = target_story_id;
  DELETE FROM public.bookmarks WHERE story_id = target_story_id;
  DELETE FROM public.reports WHERE story_id = target_story_id;
  DELETE FROM public.story_comments WHERE story_id = target_story_id;
  DELETE FROM public.user_notifications WHERE story_id = target_story_id;

  -- Permanently delete the story itself
  DELETE FROM public.stories WHERE id = target_story_id AND user_id = auth.uid();

  RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION public.hard_delete_story_user(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.hard_delete_story_admin(target_story_id UUID)
RETURNS JSONB AS $$
DECLARE
  caller_role TEXT;
BEGIN
  SELECT role INTO caller_role FROM public.profiles WHERE id = auth.uid();
  IF caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can permanently delete tales.';
  END IF;

  -- Cascade delete dependent rows safely
  DELETE FROM public.likes WHERE story_id = target_story_id;
  DELETE FROM public.bookmarks WHERE story_id = target_story_id;
  DELETE FROM public.reports WHERE story_id = target_story_id;
  DELETE FROM public.story_comments WHERE story_id = target_story_id;
  DELETE FROM public.user_notifications WHERE story_id = target_story_id;

  -- Permanently delete the story itself
  DELETE FROM public.stories WHERE id = target_story_id;

  RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION public.hard_delete_story_admin(UUID) TO authenticated;

NOTIFY pgrst, 'reload schema';
