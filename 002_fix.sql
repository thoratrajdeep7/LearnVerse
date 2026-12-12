-- Run once in Supabase SQL Editor, after supabase_schema.sql (and the seed, if used)
begin;
create or replace function public.is_verified_teacher() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from profiles where id = auth.uid() and role='teacher' and is_verified_teacher) $$;

-- Parent secrets: no policies, so only the server can read them
create table if not exists public.parent_secrets(
  student_id uuid primary key references public.profiles(id) on delete cascade,
  parent_code text, pin_hash text, tries int not null default 0, window_start timestamptz);
alter table public.parent_secrets enable row level security;
insert into public.parent_secrets(student_id,parent_code,pin_hash)
  select id,parent_code,parent_pin_hash from public.profiles where role='student'
  on conflict (student_id) do nothing;
update public.profiles set parent_code=null, parent_pin_hash=null;

create or replace function public.use_pin_attempt(sid uuid) returns boolean
language sql security definer set search_path = public as $$
  with u as (update parent_secrets set
    tries = case when window_start > now()-interval '15 minutes' then tries+1 else 1 end,
    window_start = case when window_start > now()-interval '15 minutes' then window_start else now() end
    where student_id=sid returning tries)
  select coalesce((select tries<=5 from u), false) $$;
revoke execute on function public.use_pin_attempt(uuid) from public, anon, authenticated;
grant execute on function public.use_pin_attempt(uuid) to service_role;

drop policy if exists "Verified teachers read students" on public.profiles;
create policy "Verified teachers read students" on public.profiles for select
  using (role='student' and public.is_verified_teacher());

drop policy if exists "Verified teachers create assignments" on public.assignments;
create policy "Verified teachers create assignments" on public.assignments for insert
  with check (teacher_id=auth.uid() and public.is_verified_teacher());

create policy "Teachers add MCQs" on public.mcq_questions for insert
  with check (public.is_verified_teacher() and exists(
    select 1 from public.assignments a where a.id=assignment_id and a.teacher_id=auth.uid()));

drop policy if exists "Students insert own submissions" on public.submissions;
create policy "Students insert own submissions" on public.submissions for insert
  with check (auth.uid()=student_id and not blank_copy_flagged);
create policy "Students update own submissions" on public.submissions for update
  using (auth.uid()=student_id and not blank_copy_flagged)
  with check (auth.uid()=student_id and not blank_copy_flagged);

create policy "Teachers read own notes" on public.private_notes for select
  using (teacher_id=auth.uid() and public.is_verified_teacher());
drop policy if exists "Verified teachers insert private notes" on public.private_notes;
create policy "Verified teachers insert private notes" on public.private_notes for insert
  with check (teacher_id=auth.uid() and public.is_verified_teacher());

-- XP and streak are calculated in the database (India time)
create or replace function public.apply_rewards() returns trigger
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Kolkata')::date;
        was_done boolean := false; was_flag boolean := false;
begin
  if tg_op='UPDATE' then was_done := old.marked_done; was_flag := old.blank_copy_flagged; end if;
  if new.blank_copy_flagged and not was_flag then
    update profiles set xp=greatest(xp - case when was_done then 50 else 0 end,0), streak_count=0 where id=new.student_id;
  elsif new.marked_done and not was_done and not was_flag then
    update profiles set xp=xp+50,
      streak_count = case when last_active_date=d then greatest(streak_count,1)
                          when last_active_date=d-1 then streak_count+1 else 1 end,
      last_active_date=d where id=new.student_id;
  end if;
  return new;
end $$;
drop trigger if exists submission_rewards on public.submissions;
create trigger submission_rewards after insert or update on public.submissions
  for each row execute function public.apply_rewards();
commit;
