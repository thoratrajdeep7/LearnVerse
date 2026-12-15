-- Learnverse Ecosystem — Migration 007: Resilient Parent PIN RPC Fallback (Task 13)
-- Mirrors parent_pin_edge_function.ts SHA-256 hashing & rate-limiting in PostgreSQL
-- so Parent PIN setup, unlock, and Teacher PIN reset always succeed even if the Edge Function is unreachable.

create extension if not exists "pgcrypto";

create or replace function public.setup_parent_pin_rpc(p_parent_code text, p_pin text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
  v_code text := lower(trim(coalesce(p_parent_code, '')));
  v_secret public.parent_secrets%rowtype;
  v_ok boolean;
  v_hash text;
begin
  if v_uid is null then
    return jsonb_build_object('activated', false, 'error', 'Please sign in again.');
  end if;
  if p_pin is null or p_pin !~ '^\d{4}$' then
    return jsonb_build_object('activated', false, 'error', 'PIN must be exactly 4 digits.');
  end if;
  if v_code = '' then
    return jsonb_build_object('activated', false, 'error', 'Please enter a Parent ID (e.g., parent0001).');
  end if;

  insert into public.profiles (id, full_name, role)
  values (v_uid, 'Student', 'student')
  on conflict (id) do nothing;

  insert into public.parent_secrets (student_id)
  values (v_uid)
  on conflict (student_id) do nothing;

  select public.use_pin_attempt(v_uid) into v_ok;
  if not coalesce(v_ok, false) then
    return jsonb_build_object('activated', false, 'error', 'Cannot verify now. Try again in 15 minutes or ask the school.');
  end if;

  select * into v_secret from public.parent_secrets where student_id = v_uid;
  if v_secret.pin_hash is not null then
    return jsonb_build_object('activated', false, 'error', 'Parent PIN is already set.');
  end if;
  if v_secret.parent_code is not null and lower(trim(v_secret.parent_code)) <> v_code then
    return jsonb_build_object('activated', false, 'error', 'Parent ID does not match.');
  end if;

  v_hash := encode(digest(convert_to(v_uid::text || ':' || p_pin, 'utf8'), 'sha256'), 'hex');

  update public.parent_secrets
  set parent_code = v_code, pin_hash = v_hash, tries = 0, locked_until = null
  where student_id = v_uid;

  update public.profiles
  set has_parent_pin = true
  where id = v_uid;

  return jsonb_build_object('activated', true);
end;
$$;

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

create or replace function public.teacher_reset_parent_pin_rpc(p_student_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
  v_is_verified boolean := false;
begin
  if v_uid is null then
    return jsonb_build_object('reset', false, 'error', 'Please sign in again.');
  end if;

  select (role = 'teacher' and is_verified_teacher = true)
  into v_is_verified
  from public.profiles
  where id = v_uid;

  if not coalesce(v_is_verified, false) then
    return jsonb_build_object('reset', false, 'error', 'Only verified teachers can reset a Parent PIN.');
  end if;

  if p_student_id is null then
    return jsonb_build_object('reset', false, 'error', 'Student ID is required.');
  end if;

  insert into public.parent_secrets (student_id) values (p_student_id)
  on conflict (student_id) do nothing;

  update public.parent_secrets
  set pin_hash = null, tries = 0, locked_until = null
  where student_id = p_student_id;

  update public.profiles
  set has_parent_pin = false
  where id = p_student_id;

  return jsonb_build_object('reset', true, 'student_id', p_student_id);
end;
$$;

grant execute on function public.setup_parent_pin_rpc(text, text) to authenticated;
grant execute on function public.verify_parent_pin_rpc(text) to authenticated;
grant execute on function public.teacher_reset_parent_pin_rpc(uuid) to authenticated;
