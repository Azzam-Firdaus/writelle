-- Writtle security hardening for the live Supabase project.
-- Run as the database owner after the existing schema/setup scripts.
-- Idempotent for repeated deployments.

-- The SQL Editor can retain a previously selected application role.
-- Return to the connection's privileged role before changing schema objects.
RESET ROLE;

BEGIN;

-- Never allow an owner update to override moderation, deletion retention, or
-- view-counter state. Authors may still edit content and choose draft/published.
CREATE OR REPLACE FUNCTION public.guard_story_owner_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  caller_role text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required.' USING ERRCODE = '42501';
  END IF;

  SELECT p.role INTO caller_role
  FROM public.profiles AS p
  WHERE p.id = auth.uid();

  -- Admin and curator actions use their guarded RPCs and may update these fields.
  IF caller_role IN ('admin', 'curator') THEN
    RETURN NEW;
  END IF;

  IF OLD.deleted_by_curator IS TRUE AND (
    NEW.deleted_at IS DISTINCT FROM OLD.deleted_at OR
    NEW.deleted_by_curator IS DISTINCT FROM OLD.deleted_by_curator OR
    NEW.status IS DISTINCT FROM OLD.status
  ) THEN
    RAISE EXCEPTION 'Moderator-removed stories can only be changed by moderators.'
      USING ERRCODE = '42501';
  END IF;

  IF OLD.deleted_at IS NOT NULL
     AND NEW.deleted_at IS NULL
     AND OLD.deleted_at < (pg_catalog.now() - INTERVAL '14 days') THEN
    RAISE EXCEPTION 'The 14-day story restoration window has expired.' USING ERRCODE = '42501';
  END IF;

  IF NEW.deleted_by_curator IS DISTINCT FROM OLD.deleted_by_curator
     OR NEW.views_count IS DISTINCT FROM OLD.views_count
     OR NEW.status IS NULL
     OR (
       NEW.status NOT IN ('draft', 'published')
       AND NOT (NEW.status = 'archived' AND NEW.deleted_at IS NOT NULL AND NEW.deleted_by_curator IS FALSE)
     ) THEN
    RAISE EXCEPTION 'Protected story fields can only be changed by moderators.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_story_owner_update ON public.stories;
CREATE TRIGGER guard_story_owner_update
BEFORE UPDATE ON public.stories
FOR EACH ROW
WHEN (OLD.user_id = auth.uid())
EXECUTE FUNCTION public.guard_story_owner_update();

-- A curator must not be able to forge audit actor fields through a direct table
-- insert. The SECURITY DEFINER RPC below writes the identity from auth.uid().
DROP POLICY IF EXISTS "Admins and Curators can insert audit logs" ON public.curator_audit_logs;
DROP POLICY IF EXISTS "Admins and curators can insert audit logs" ON public.curator_audit_logs;
REVOKE INSERT ON public.curator_audit_logs FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.set_user_role(target_user_id uuid, target_role varchar)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Only platform administrators can alter user roles.' USING ERRCODE = '42501';
  END IF;
  IF target_role NOT IN ('user', 'curator', 'admin') THEN
    RAISE EXCEPTION 'Invalid role.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.profiles SET role = target_role, updated_at = pg_catalog.now() WHERE id = target_user_id;
  RETURN pg_catalog.jsonb_build_object('success', true, 'user_id', target_user_id, 'new_role', target_role);
END;
$$;

CREATE OR REPLACE FUNCTION public.moderate_story_admin(target_story_id uuid, new_status varchar)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can moderate tales.' USING ERRCODE = '42501';
  END IF;
  IF new_status NOT IN ('published', 'moderated', 'archived', 'draft') THEN
    RAISE EXCEPTION 'Invalid story status.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.stories SET status = new_status, updated_at = pg_catalog.now() WHERE id = target_story_id;
  RETURN pg_catalog.jsonb_build_object('success', true, 'story_id', target_story_id, 'new_status', new_status);
END;
$$;

CREATE OR REPLACE FUNCTION public.update_report_status_admin(target_report_id uuid, new_status varchar)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can review reports.' USING ERRCODE = '42501';
  END IF;
  IF new_status IS NULL OR new_status NOT IN ('pending', 'reviewed', 'dismissed') THEN
    RAISE EXCEPTION 'Invalid report status.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.reports SET status = new_status WHERE id = target_report_id;
  RETURN pg_catalog.jsonb_build_object('success', true, 'report_id', target_report_id, 'new_status', new_status);
END;
$$;

CREATE OR REPLACE FUNCTION public.soft_delete_story_admin(target_story_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can delete tales.' USING ERRCODE = '42501';
  END IF;
  UPDATE public.stories SET deleted_at = pg_catalog.now(), deleted_by_curator = true, updated_at = pg_catalog.now()
  WHERE id = target_story_id;
  RETURN pg_catalog.jsonb_build_object('success', true, 'story_id', target_story_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_story_admin(target_story_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can restore tales.' USING ERRCODE = '42501';
  END IF;
  UPDATE public.stories SET deleted_at = NULL, deleted_by_curator = false, updated_at = pg_catalog.now()
  WHERE id = target_story_id;
  RETURN pg_catalog.jsonb_build_object('success', true, 'story_id', target_story_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.hard_delete_story_admin(target_story_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can permanently delete tales.' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.likes WHERE story_id = target_story_id;
  DELETE FROM public.bookmarks WHERE story_id = target_story_id;
  DELETE FROM public.reports WHERE story_id = target_story_id;
  DELETE FROM public.stories WHERE id = target_story_id;
  RETURN pg_catalog.jsonb_build_object('success', true, 'story_id', target_story_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.hard_delete_story_user(target_story_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE story_author_id uuid;
BEGIN
  SELECT s.user_id INTO story_author_id FROM public.stories AS s WHERE s.id = target_story_id;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('success', false, 'message', 'Tale not found'); END IF;
  IF auth.uid() IS NULL OR story_author_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'You are not authorized to permanently delete this tale.' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.likes WHERE story_id = target_story_id;
  DELETE FROM public.bookmarks WHERE story_id = target_story_id;
  DELETE FROM public.reports WHERE story_id = target_story_id;
  DELETE FROM public.stories WHERE id = target_story_id AND user_id = auth.uid();
  RETURN pg_catalog.jsonb_build_object('success', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_soft_deleted_story(target_story_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE story_record public.stories%ROWTYPE;
BEGIN
  SELECT s.* INTO story_record FROM public.stories AS s WHERE s.id = target_story_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tale not found.' USING ERRCODE = 'P0002'; END IF;
  IF auth.uid() IS NULL OR story_record.user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'You are not the author of this tale.' USING ERRCODE = '42501';
  END IF;
  IF story_record.deleted_by_curator IS TRUE THEN
    RAISE EXCEPTION 'Moderator-removed stories cannot be restored by their author.' USING ERRCODE = '42501';
  END IF;
  IF story_record.deleted_at IS NULL OR story_record.deleted_at < (pg_catalog.now() - INTERVAL '14 days') THEN
    RAISE EXCEPTION 'The 14-day restoration window has expired.' USING ERRCODE = '42501';
  END IF;
  UPDATE public.stories SET deleted_at = NULL, status = 'draft', updated_at = pg_catalog.now()
  WHERE id = target_story_id AND user_id = auth.uid();
  RETURN pg_catalog.jsonb_build_object('success', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.cleanup_expired_deleted_stories()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text; deleted_count integer;
BEGIN
  SELECT p.role INTO caller_role FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Only platform administrators can purge expired tales.' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.likes WHERE story_id IN (
    SELECT s.id FROM public.stories AS s
    WHERE s.deleted_at IS NOT NULL AND s.deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );
  DELETE FROM public.bookmarks WHERE story_id IN (
    SELECT s.id FROM public.stories AS s
    WHERE s.deleted_at IS NOT NULL AND s.deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );
  DELETE FROM public.reports WHERE story_id IN (
    SELECT s.id FROM public.stories AS s
    WHERE s.deleted_at IS NOT NULL AND s.deleted_at < (pg_catalog.now() - INTERVAL '14 days')
  );
  DELETE FROM public.stories
  WHERE deleted_at IS NOT NULL AND deleted_at < (pg_catalog.now() - INTERVAL '14 days');
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object('success', true, 'purged_count', deleted_count);
END;
$$;

CREATE OR REPLACE FUNCTION public.record_audit_log_admin(
  p_action varchar, p_target_type varchar, p_target_id text DEFAULT NULL,
  p_target_title text DEFAULT NULL, p_details text DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE caller_role text; caller_pen_name text; new_log_id uuid;
BEGIN
  SELECT p.role, p.pen_name INTO caller_role, caller_pen_name
  FROM public.profiles AS p WHERE p.id = auth.uid();
  IF caller_role IS NULL OR caller_role NOT IN ('admin', 'curator') THEN
    RAISE EXCEPTION 'Only curators and administrators can record audit logs.' USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.curator_audit_logs(curator_id, curator_name, action, target_type, target_id, target_title, details)
  VALUES (auth.uid(), COALESCE(caller_pen_name, 'Curator'), p_action, p_target_type, p_target_id, p_target_title, p_details)
  RETURNING id INTO new_log_id;
  RETURN pg_catalog.jsonb_build_object('success', true, 'id', new_log_id);
END;
$$;

-- A SECURITY DEFINER function is executable by PUBLIC by default in Postgres.
-- Explicitly remove that default; only signed-in users can reach gated RPCs.
REVOKE ALL ON FUNCTION public.set_user_role(uuid, varchar) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.moderate_story_admin(uuid, varchar) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_report_status_admin(uuid, varchar) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.soft_delete_story_admin(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_story_admin(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.hard_delete_story_admin(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.hard_delete_story_user(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restore_soft_deleted_story(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cleanup_expired_deleted_stories() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_audit_log_admin(varchar, varchar, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_user_role(uuid, varchar) TO authenticated;
GRANT EXECUTE ON FUNCTION public.moderate_story_admin(uuid, varchar) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_report_status_admin(uuid, varchar) TO authenticated;
GRANT EXECUTE ON FUNCTION public.soft_delete_story_admin(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_story_admin(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hard_delete_story_admin(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hard_delete_story_user(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_soft_deleted_story(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_deleted_stories() TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_audit_log_admin(varchar, varchar, text, text, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;

-- Post-deploy checks (run separately):
-- SELECT has_function_privilege('anon','public.set_user_role(uuid,character varying)','EXECUTE'); -- false
-- SELECT has_function_privilege('authenticated','public.set_user_role(uuid,character varying)','EXECUTE'); -- true
-- SELECT pg_get_functiondef('public.set_user_role(uuid,character varying)'::regprocedure);
