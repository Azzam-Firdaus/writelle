-- Replace legacy Author_xxxxxx names with the user's Google display name
-- or email prefix. Only profiles still using the generated placeholder are
-- changed; custom pen names are left untouched.
--
-- Run in the Supabase SQL Editor as a database administrator. Review the
-- preview query first if you want to inspect affected rows before updating.

-- Preview the candidate values that will be used.
SELECT
  p.id,
  p.pen_name AS current_pen_name,
  COALESCE(
    NULLIF(BTRIM(u.raw_user_meta_data->>'full_name'), ''),
    NULLIF(BTRIM(u.raw_user_meta_data->>'name'), ''),
    NULLIF(BTRIM(u.raw_user_meta_data->>'user_name'), ''),
    NULLIF(BTRIM(u.raw_user_meta_data->>'pen_name'), ''),
    NULLIF(BTRIM(SPLIT_PART(u.email, '@', 1)), '')
  ) AS proposed_pen_name
FROM public.profiles AS p
JOIN auth.users AS u ON u.id = p.id
WHERE p.pen_name ~ '^Author_[A-Za-z0-9]{6}$'
ORDER BY p.created_at, p.id;

BEGIN;

DO $$
DECLARE
  profile_row RECORD;
  proposed_name TEXT;
  candidate_name TEXT;
  name_base TEXT;
  suffix_number INTEGER;
BEGIN
  FOR profile_row IN
    SELECT p.id, p.pen_name, u.email, u.raw_user_meta_data
    FROM public.profiles AS p
    JOIN auth.users AS u ON u.id = p.id
    WHERE p.pen_name ~ '^Author_[A-Za-z0-9]{6}$'
    ORDER BY p.created_at, p.id
  LOOP
    proposed_name := COALESCE(
      NULLIF(BTRIM(profile_row.raw_user_meta_data->>'full_name'), ''),
      NULLIF(BTRIM(profile_row.raw_user_meta_data->>'name'), ''),
      NULLIF(BTRIM(profile_row.raw_user_meta_data->>'user_name'), ''),
      NULLIF(BTRIM(profile_row.raw_user_meta_data->>'pen_name'), ''),
      NULLIF(BTRIM(SPLIT_PART(profile_row.email, '@', 1)), '')
    );

    -- Leave the placeholder unchanged when the account has no usable name.
    IF proposed_name IS NULL THEN
      CONTINUE;
    END IF;

    candidate_name := LEFT(proposed_name, 24);

    -- Keep pen_name unique. The UUID fragment makes the common collision
    -- case recognizable; the counter handles even an existing matching name.
    IF EXISTS (
      SELECT 1 FROM public.profiles
      WHERE pen_name = candidate_name AND id <> profile_row.id
    ) THEN
      name_base := LEFT(candidate_name, 20);
      candidate_name := name_base || '_' || LEFT(profile_row.id::TEXT, 6);
      suffix_number := 1;

      WHILE EXISTS (
        SELECT 1 FROM public.profiles
        WHERE pen_name = candidate_name AND id <> profile_row.id
      ) LOOP
        candidate_name := LEFT(name_base, 16) || '_' || LEFT(profile_row.id::TEXT, 6)
          || '_' || suffix_number::TEXT;
        suffix_number := suffix_number + 1;
      END LOOP;
    END IF;

    UPDATE public.profiles
    SET pen_name = candidate_name,
        updated_at = NOW()
    WHERE id = profile_row.id;
  END LOOP;
END;
$$;

COMMIT;
