-- Let curators remove cover files when they permanently delete a tale.
--
-- The app now deletes the storage object after a hard delete. The existing
-- delete policy only allows the uploader, so a curator deleting someone else's
-- tale would leave the cover behind. This extends the policy to curators and
-- administrators without changing upload or update rules.
--
-- Safe to run more than once. Run in the Supabase SQL Editor.

RESET ROLE;

BEGIN;

DROP POLICY IF EXISTS "Story cover owners can delete" ON storage.objects;
CREATE POLICY "Story cover owners can delete"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'story_covers'
  AND (
    owner_id = (SELECT auth.uid()::TEXT)
    OR public.is_admin()
  )
);

NOTIFY pgrst, 'reload schema';

COMMIT;
