-- ==============================================================================
-- WRITTLE: TRASH RETENTION & USER PERMANENT DELETION FIX
-- Ensures user hard-delete works reliably without foreign key or RLS errors,
-- and restoring a tale sets its status to 'draft' instead of immediate public publishing.
-- ==============================================================================

-- 1. DEDICATED RPC: USER PERMANENTLY PURGE OWN STORY FROM TRASH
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

  -- Cascade delete dependent rows
  DELETE FROM public.likes WHERE story_id = target_story_id;
  DELETE FROM public.bookmarks WHERE story_id = target_story_id;
  DELETE FROM public.reports WHERE story_id = target_story_id;

  -- Permanently delete the story itself
  DELETE FROM public.stories WHERE id = target_story_id AND user_id = auth.uid();

  RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION public.hard_delete_story_user(UUID) TO authenticated;

-- 2. UPDATE RESTORE RPC: RESTORE TO 'draft' STATUS SAFELY
CREATE OR REPLACE FUNCTION public.restore_soft_deleted_story(target_story_id UUID)
RETURNS JSONB AS $$
DECLARE
  story_record RECORD;
BEGIN
  SELECT * INTO story_record FROM public.stories WHERE id = target_story_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tale not found.';
  END IF;

  -- Ensure caller is the author
  IF story_record.user_id != auth.uid() THEN
    RAISE EXCEPTION 'You are not the author of this tale.';
  END IF;

  -- CRITICAL SECURITY RULE: If deleted by curator/admin, author cannot self-restore!
  IF story_record.deleted_by_curator = TRUE THEN
    RAISE EXCEPTION 'This tale was quarantined by a sanctuary curator/admin and cannot be self-restored.';
  END IF;

  -- Ensure within 14-day grace period
  IF story_record.deleted_at < (NOW() - INTERVAL '14 days') THEN
    RAISE EXCEPTION 'The 14-day restoration window has expired.';
  END IF;

  -- Restoring sets deleted_at to NULL and status to 'draft'
  UPDATE public.stories
  SET deleted_at = NULL, status = 'draft', updated_at = NOW()
  WHERE id = target_story_id AND user_id = auth.uid();

  RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION public.restore_soft_deleted_story(UUID) TO authenticated;

-- 3. ENSURE RLS POLICIES PERMIT AUTHOR PERMANENT DELETION
DROP POLICY IF EXISTS "Users can delete their own stories" ON public.stories;
CREATE POLICY "Users can delete their own stories" 
ON public.stories FOR DELETE 
USING (auth.uid() = user_id);

-- 4. RELOAD POSTGREST SCHEMA CACHE
NOTIFY pgrst, 'reload schema';
