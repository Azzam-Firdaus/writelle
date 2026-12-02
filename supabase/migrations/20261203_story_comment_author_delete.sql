-- Authors can delete their own comments from the reader.
-- Replies are removed by story_comments.parent_id ON DELETE CASCADE.

DROP POLICY IF EXISTS "Authors can delete their own comments"
  ON public.story_comments;

CREATE POLICY "Authors can delete their own comments"
ON public.story_comments FOR DELETE TO authenticated
USING (auth.uid() = user_id);

GRANT DELETE ON TABLE public.story_comments TO authenticated;
