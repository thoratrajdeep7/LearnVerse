-- ============================================================================
-- Learnverse Ecosystem — Migration 009
-- Student Private Note Acknowledgment Receipts & Verified Teacher Roster RPC
-- Safe to run multiple times (idempotent).
-- ============================================================================

-- 1) Add student_acknowledged_at to private_notes
ALTER TABLE public.private_notes
  ADD COLUMN IF NOT EXISTS student_acknowledged_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_private_notes_student_ack
  ON public.private_notes (student_id, audience, student_acknowledged_at);

-- 2) Student-only RPC to acknowledge a Teacher-to-Student private note
CREATE OR REPLACE FUNCTION public.acknowledge_student_note_rpc(p_note_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_ack TIMESTAMPTZ;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'Authentication required');
  END IF;

  UPDATE public.private_notes
     SET student_acknowledged_at = COALESCE(student_acknowledged_at, NOW())
   WHERE id = p_note_id
     AND student_id = v_uid
     AND audience = 'student'
   RETURNING student_acknowledged_at INTO v_ack;

  IF v_ack IS NULL THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'Note not found or access denied');
  END IF;

  RETURN jsonb_build_object('ok', TRUE, 'acknowledged_at', v_ack);
END;
$$;

GRANT EXECUTE ON FUNCTION public.acknowledge_student_note_rpc(UUID) TO authenticated;

-- 3) Verified Teacher RPC to fetch student roster by class/division (+ optional school)
CREATE OR REPLACE FUNCTION public.get_class_roster_rpc(
  p_class_name TEXT,
  p_school_name TEXT DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  full_name TEXT,
  roll_number INT,
  class_name TEXT,
  school_name TEXT,
  student_code TEXT,
  parent_code TEXT,
  xp INT,
  streak_count INT,
  last_active_date DATE,
  has_parent_pin BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_is_teacher BOOLEAN := FALSE;
  v_norm_class TEXT := regexp_replace(lower(coalesce(p_class_name, '')), '[^a-z0-9]+', '', 'g');
BEGIN
  SELECT COALESCE(p.is_verified_teacher, FALSE)
    INTO v_is_teacher
    FROM public.profiles p
   WHERE p.id = v_uid;

  IF NOT COALESCE(v_is_teacher, FALSE) THEN
    RAISE EXCEPTION 'Only verified teachers can query class rosters.';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.full_name,
    p.roll_number,
    p.class_name,
    p.school_name,
    p.student_code,
    p.parent_code,
    COALESCE(p.xp, 0),
    COALESCE(p.streak_count, 0),
    p.last_active_date,
    COALESCE(p.has_parent_pin, FALSE)
  FROM public.profiles p
  WHERE p.role = 'student'
    AND (
      p_class_name IS NULL
      OR btrim(p_class_name) = ''
      OR regexp_replace(lower(coalesce(p.class_name, '')), '[^a-z0-9]+', '', 'g') = v_norm_class
    )
    AND (
      p_school_name IS NULL
      OR btrim(p_school_name) = ''
      OR lower(btrim(coalesce(p.school_name, ''))) = lower(btrim(p_school_name))
    )
  ORDER BY COALESCE(p.roll_number, 9999), lower(coalesce(p.full_name, ''));
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_class_roster_rpc(TEXT, TEXT) TO authenticated;
