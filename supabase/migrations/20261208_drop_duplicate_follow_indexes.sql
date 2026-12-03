-- Drop duplicate indexes on public.follows.
--
-- Two index pairs covered exactly the same column:
--   idx_follows_follower      (follower_id)   == idx_follows_follower_id
--   idx_follows_following     (following_id)  == idx_follows_following_id
--
-- `schema.sql` creates the `_id` variants, so the older names are the copies.
-- The unique constraint (follower_id, following_id) is untouched.
--
-- Safe to run more than once. Run in the Supabase SQL Editor.

RESET ROLE;

BEGIN;

DROP INDEX IF EXISTS public.idx_follows_follower;
DROP INDEX IF EXISTS public.idx_follows_following;

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Verify: this should return no rows.
-- SELECT tablename, count(*) AS copies, array_agg(indexname) AS indexes
-- FROM (
--   SELECT tablename, indexname,
--          regexp_replace(indexdef, '^CREATE (UNIQUE )?INDEX \S+ ON ', '') AS shape
--   FROM pg_indexes
--   WHERE schemaname = 'public'
-- ) t
-- GROUP BY tablename, shape
-- HAVING count(*) > 1;
