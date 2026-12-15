-- 004_fix_profiles_and_parent_pin.sql
-- Run once in Supabase SQL Editor to permanently fix:
-- 1) submissions_student_id_fkey foreign key error for Google/Email OTP users
-- 2) Missing profiles & parent_secrets rows for new or seeded users

begin;

-- 1. Allow authenticated users to insert & update their own profile row
drop policy if exists "Insert own profile" on public.profiles;
create policy "Insert own profile" on public.profiles
  for insert with check (auth.uid() = id);

drop policy if exists "Update own profile" on public.profiles;
create policy "Update own profile" on public.profiles
  for update using (auth.uid() = id)
  with check (auth.uid() = id);

-- 2. Backfill missing public.profiles rows for all existing auth.users
insert into public.profiles (id, full_name, student_code, role, class_name, roll_number, has_parent_pin, xp, streak_count)
select
  u.id,
  coalesce(nullif(u.raw_user_meta_data->>'full_name', ''), split_part(u.email, '@', 1), 'Student'),
  regexp_replace(lower(split_part(coalesce(u.email, u.id::text), '@', 1)), '[^a-z0-9]', '', 'g'),
  'student',
  'Grade 8-A',
  1,
  false,
  0,
  0
from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id)
on conflict (id) do nothing;

-- 3. Backfill missing parent_secrets rows for all students
insert into public.parent_secrets (student_id, parent_code, pin_hash)
select
  p.id,
  coalesce(nullif(p.parent_code, ''), 'parent' || lpad(coalesce(p.roll_number, 1)::text, 4, '0')),
  p.parent_pin_hash
from public.profiles p
where p.role = 'student'
  and not exists (select 1 from public.parent_secrets ps where ps.student_id = p.id)
on conflict (student_id) do nothing;

-- 4. Auto-create profile + parent_secrets whenever a new user signs up via Google or Email OTP
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, student_code, role, class_name, roll_number, has_parent_pin, xp, streak_count)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'full_name', ''), split_part(new.email, '@', 1), 'Student'),
    regexp_replace(lower(split_part(coalesce(new.email, new.id::text), '@', 1)), '[^a-z0-9]', '', 'g'),
    'student',
    'Grade 8-A',
    1,
    false,
    0,
    0
  )
  on conflict (id) do nothing;

  insert into public.parent_secrets (student_id, parent_code)
  values (new.id, null)
  on conflict (student_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_auth_user();

commit;
