DROP POLICY IF EXISTS "Authenticated users can view likes" ON public.experiment_likes;
CREATE POLICY "Users can view own likes" ON public.experiment_likes
  FOR SELECT TO authenticated
  USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "Authenticated can view comments" ON public.experiment_comments;
CREATE POLICY "Users can view own comments" ON public.experiment_comments
  FOR SELECT TO authenticated
  USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "User badges viewable by authenticated" ON public.user_badges;
CREATE POLICY "Users can view own earned badges" ON public.user_badges
  FOR SELECT TO authenticated
  USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "Quizzes viewable by authenticated" ON public.quizzes;
REVOKE SELECT ON public.quizzes FROM authenticated;

CREATE INDEX IF NOT EXISTS experiment_comments_user_id_idx
  ON public.experiment_comments (user_id);
CREATE INDEX IF NOT EXISTS experiment_comments_experiment_id_idx
  ON public.experiment_comments (experiment_id);
CREATE INDEX IF NOT EXISTS experiment_likes_experiment_id_idx
  ON public.experiment_likes (experiment_id);

CREATE OR REPLACE FUNCTION public.get_public_experiment_engagement_counts(_experiment_ids uuid[])
RETURNS TABLE (experiment_id uuid, likes_count bigint, comments_count bigint)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF _experiment_ids IS NULL OR cardinality(_experiment_ids) > 100 THEN
    RAISE EXCEPTION 'Invalid experiment list';
  END IF;

  RETURN QUERY
  WITH requested AS (
    SELECT DISTINCT ce.id
    FROM public.custom_experiments AS ce
    WHERE ce.id = ANY (_experiment_ids)
      AND ce.is_public = true
  ),
  like_totals AS (
    SELECT el.experiment_id, count(*) AS total
    FROM public.experiment_likes AS el
    JOIN requested AS r ON r.id = el.experiment_id
    GROUP BY el.experiment_id
  ),
  comment_totals AS (
    SELECT ec.experiment_id, count(*) AS total
    FROM public.experiment_comments AS ec
    JOIN requested AS r ON r.id = ec.experiment_id
    GROUP BY ec.experiment_id
  )
  SELECT r.id,
         COALESCE(lt.total, 0),
         COALESCE(ct.total, 0)
  FROM requested AS r
  LEFT JOIN like_totals AS lt ON lt.experiment_id = r.id
  LEFT JOIN comment_totals AS ct ON ct.experiment_id = r.id
  ORDER BY r.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_public_experiment_engagement_counts(uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_experiment_engagement_counts(uuid[]) TO authenticated;