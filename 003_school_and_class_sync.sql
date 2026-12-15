-- 003_school_and_class_sync.sql
-- Run once in Supabase SQL Editor after supabase_schema.sql and 002_fix.sql.
-- Adds school_name to profiles & assignments and indexes class/school lookups.

begin;

alter table public.profiles
  add column if not exists school_name text not null default '';

alter table public.assignments
  add column if not exists school_name text not null default '';

create index if not exists idx_profiles_role_class_school
  on public.profiles (role, class_name, school_name);

create index if not exists idx_assignments_grade_class_school
  on public.assignments (grade, class_name, school_name);

-- Ensure authenticated users can read study_resources for their grade
drop policy if exists "Authenticated read study resources" on public.study_resources;
create policy "Authenticated read study resources" on public.study_resources
  for select using (auth.role() = 'authenticated');

commit;
