-- Learnverse Ecosystem — Migration 008: Parent Acknowledgment Receipts (Task 16)
-- Adds parent_acknowledged_at to private_notes & submissions, updates verify_parent_pin_rpc,
-- and provides a PIN-verified acknowledge_parent_item_rpc so only parents with the 4-digit PIN can acknowledge.

alter table public.private_notes
  add column if not exists parent_acknowledged_at timestamptz;

alter table public.submissions
  add column if not exists parent_acknowledged_at timestamptz;

create or replace function public.verify_parent_pin_rpc(p_pin text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
  v_secret public.parent_secrets%rowtype;
  v_ok boolean;
  v_hash text;
  v_notes jsonb;
  v_att jsonb;
  v_flags jsonb;
begin
  if v_uid is null then
    return jsonb_build_object('unlocked', false, 'error', 'Please sign in again.');
  end if;
  if p_pin is null or p_pin !~ '^\d{4}$' then
    return jsonb_build_object('unlocked', false, 'error', 'PIN must be exactly 4 digits.');
  end if;

  select public.use_pin_attempt(v_uid) into v_ok;
  if not coalesce(v_ok, false) then
    return jsonb_build_object('unlocked', false, 'error', 'Cannot verify now. Try again in 15 minutes or ask the school.');
  end if;

  select * into v_secret from public.parent_secrets where student_id = v_uid;
  if v_secret.student_id is null or v_secret.pin_hash is null then
    return jsonb_build_object('unlocked', false, 'error', 'Parent PIN is not set up yet.');
  end if;

  v_hash := encode(digest(convert_to(v_uid::text || ':' || p_pin, 'utf8'), 'sha256'), 'hex');
  if v_secret.pin_hash <> v_hash then
    return jsonb_build_object('unlocked', false, 'error', 'Incorrect 4-digit Parent PIN.');
  end if;

  update public.parent_secrets set tries = 0, locked_until = null where student_id = v_uid;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', pn.id,
    'note_text', pn.note_text,
    'created_at', pn.created_at,
    'parent_acknowledged_at', pn.parent_acknowledged_at,
    'teacher', jsonb_build_object('full_name', coalesce(t.full_name, 'Teacher'))
  ) order by pn.created_at desc), '[]'::jsonb)
  into v_notes
  from public.private_notes pn
  left join public.profiles t on t.id = pn.teacher_id
  where pn.student_id = v_uid and pn.audience = 'parent';

  select coalesce(jsonb_agg(jsonb_build_object(
    'attendance_date', a.attendance_date,
    'status', a.status,
    'class_name', a.class_name
  ) order by a.attendance_date desc), '[]'::jsonb)
  into v_att
  from (
    select attendance_date, status, class_name
    from public.attendance
    where student_id = v_uid
    order by attendance_date desc
    limit 30
  ) a;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', s.id,
    'flagged_at', s.flagged_at,
    'parent_acknowledged_at', s.parent_acknowledged_at,
    'assignment', jsonb_build_object('title', a.title, 'subject', a.subject, 'due_date', a.due_date)
  )), '[]'::jsonb)
  into v_flags
  from public.submissions s
  left join public.assignments a on a.id = s.assignment_id
  where s.student_id = v_uid and s.blank_copy_flagged = true;

  return jsonb_build_object(
    'unlocked', true,
    'notes', v_notes,
    'attendance', v_att,
    'blank_flags', v_flags
  );
end;
$$;

create or replace function public.acknowledge_parent_item_rpc(p_item_type text, p_item_id uuid, p_pin text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
  v_secret public.parent_secrets%rowtype;
  v_hash text;
  v_now timestamptz := now();
  v_updated integer := 0;
begin
  if v_uid is null then
    return jsonb_build_object('acknowledged', false, 'error', 'Please sign in again.');
  end if;
  if p_pin is null or p_pin !~ '^\d{4}$' then
    return jsonb_build_object('acknowledged', false, 'error', 'Valid 4-digit Parent PIN required.');
  end if;

  select * into v_secret from public.parent_secrets where student_id = v_uid;
  if v_secret.student_id is null or v_secret.pin_hash is null then
    return jsonb_build_object('acknowledged', false, 'error', 'Parent PIN is not set up.');
  end if;

  v_hash := encode(digest(convert_to(v_uid::text || ':' || p_pin, 'utf8'), 'sha256'), 'hex');
  if v_secret.pin_hash <> v_hash then
    return jsonb_build_object('acknowledged', false, 'error', 'Parent session expired. Re-enter PIN.');
  end if;

  if p_item_type = 'note' then
    update public.private_notes
    set parent_acknowledged_at = coalesce(parent_acknowledged_at, v_now)
    where id = p_item_id and student_id = v_uid and audience = 'parent';
    get diagnostics v_updated = row_count;
  elsif p_item_type = 'blank_flag' then
    update public.submissions
    set parent_acknowledged_at = coalesce(parent_acknowledged_at, v_now)
    where id = p_item_id and student_id = v_uid and blank_copy_flagged = true;
    get diagnostics v_updated = row_count;
  else
    return jsonb_build_object('acknowledged', false, 'error', 'Unknown item type.');
  end if;

  if v_updated = 0 then
    return jsonb_build_object('acknowledged', false, 'error', 'Item not found.');
  end if;

  return jsonb_build_object('acknowledged', true, 'acknowledged_at', v_now);
end;
$$;

grant execute on function public.verify_parent_pin_rpc(text) to authenticated;
grant execute on function public.acknowledge_parent_item_rpc(text, uuid, text) to authenticated;
