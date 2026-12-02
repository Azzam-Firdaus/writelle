-- Apply this hotfix after the story comments migration.
BEGIN;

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

DROP POLICY IF EXISTS "Authenticated users can comment on published stories"
  ON public.story_comments;
CREATE POLICY "Authenticated users can comment on published stories"
ON public.story_comments FOR INSERT TO authenticated
WITH CHECK (
  (SELECT auth.uid()) = user_id
  AND status = 'visible'
  AND EXISTS (
    SELECT 1 FROM public.stories AS story
    WHERE story.id = story_comments.story_id
      AND story.status = 'published'
      AND story.deleted_at IS NULL
  )
  AND (
    parent_id IS NULL
    OR (SELECT private.is_valid_story_comment_parent(
      story_comments.parent_id,
      story_comments.story_id
    ))
  )
);

NOTIFY pgrst, 'reload schema';
COMMIT;
