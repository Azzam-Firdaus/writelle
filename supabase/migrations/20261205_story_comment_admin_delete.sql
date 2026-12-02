-- Moderated comments are now deleted instead of hidden.
--
-- Admin/curator moderation uses a hard delete, so the comment disappears from
-- every reader and the comment total drops immediately. Replies are removed by
-- story_comments.parent_id ON DELETE CASCADE and the related reports by
-- story_comment_reports.comment_id ON DELETE CASCADE.
--
-- Run in the Supabase SQL Editor as the database administrator.

RESET ROLE;

BEGIN;

DROP POLICY IF EXISTS "Moderators can delete comments" ON public.story_comments;
CREATE POLICY "Moderators can delete comments"
ON public.story_comments FOR DELETE TO authenticated
USING (public.is_admin());

GRANT DELETE ON TABLE public.story_comments TO authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Optional one-time cleanup for comments that were previously hidden instead
-- of deleted. Uncomment to remove them (and their replies/reports):
-- DELETE FROM public.story_comments WHERE status = 'hidden';
