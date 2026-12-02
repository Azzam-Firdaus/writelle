-- Keep anonymous story owners hidden from direct public table reads.
-- Public story content remains available through public_stories_view; its
-- user_id is NULL for anonymous stories and retained for public author pages.
-- Owners and moderators retain raw-table access through their RLS policies.
RESET ROLE;

BEGIN;

ALTER TABLE public.stories ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Published stories are viewable by everyone" ON public.stories;

-- Recreate the privacy view to normalize installations where the older cover
-- migration omitted user_id. The column stays NULL for anonymous stories.
DROP VIEW IF EXISTS public.public_stories_view CASCADE;
CREATE VIEW public.public_stories_view AS
SELECT
  s.id,
  CASE WHEN s.is_anonymous THEN NULL ELSE s.user_id END AS user_id,
  s.category_id,
  COALESCE(c.name, 'Reflections') AS category_name,
  COALESCE(c.slug, 'reflections') AS category_slug,
  s.title,
  s.content,
  s.cover_url,
  s.is_anonymous,
  CASE WHEN s.is_anonymous THEN 'Anonymous' ELSE COALESCE(p.pen_name, 'Author') END AS author_name,
  CASE WHEN s.is_anonymous THEN NULL ELSE p.avatar_url END AS author_avatar_url,
  COALESCE(s.published_at, s.created_at) AS published_at,
  s.created_at,
  s.views_count,
  COALESCE(s.likes_count, 0)::INTEGER AS likes_count
FROM public.stories AS s
LEFT JOIN public.categories AS c ON c.id = s.category_id
LEFT JOIN public.profiles AS p ON p.id = s.user_id
WHERE s.status = 'published' AND s.deleted_at IS NULL;

GRANT SELECT ON public.public_stories_view TO anon, authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
