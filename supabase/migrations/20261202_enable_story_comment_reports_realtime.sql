-- Make new comment reports appear in the CMS moderation tab without a manual refresh.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
  ) AND NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'story_comment_reports'
  ) THEN
    ALTER PUBLICATION supabase_realtime
      ADD TABLE public.story_comment_reports;
  END IF;
END;
$$;
