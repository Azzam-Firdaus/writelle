-- Remove the legacy like counter.
--
-- `tr_on_story_like` calls `handle_story_like_count()` on every like insert and
-- delete, updating `stories.likes_count`. `trigger_sync_story_likes_count`
-- already recomputes the same column from `COUNT(*)` and runs after it, so the
-- legacy trigger only doubles the write on every like. Neither object is
-- referenced by the app or by `supabase/schema.sql`.
--
-- Likes still stay in sync through `trigger_sync_story_likes_count`.
-- Safe to run more than once. Run in the Supabase SQL Editor.

RESET ROLE;

BEGIN;

DROP TRIGGER IF EXISTS tr_on_story_like ON public.likes;
DROP FUNCTION IF EXISTS public.handle_story_like_count();

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Verify the cleanup (both should return no rows):
-- SELECT tgname FROM pg_trigger WHERE tgname = 'tr_on_story_like';
-- SELECT p.proname
-- FROM pg_proc p
-- JOIN pg_namespace n ON n.oid = p.pronamespace
-- WHERE n.nspname = 'public' AND p.proname = 'handle_story_like_count';
