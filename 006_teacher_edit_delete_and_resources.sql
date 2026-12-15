-- Learnverse Ecosystem — Migration 006: Verified Teacher Edit/Delete Assignments & Study Resource Publisher (Task 12)
-- Run in Supabase SQL Editor to enable live Task 12 features in index.html.

alter table public.study_resources
  add column if not exists school_name text,
  add column if not exists created_by uuid references public.profiles(id) on delete set null;

-- 1. Allow verified teachers to update their own posted assignments
drop policy if exists "Verified teachers update own assignments" on public.assignments;
create policy "Verified teachers update own assignments" on public.assignments
  for update using (
    auth.uid() = teacher_id
    and exists (
      select 1 from public.profiles t
      where t.id = auth.uid() and t.role = 'teacher' and t.is_verified_teacher = true
    )
  )
  with check (
    auth.uid() = teacher_id
    and exists (
      select 1 from public.profiles t
      where t.id = auth.uid() and t.role = 'teacher' and t.is_verified_teacher = true
    )
  );

-- 2. Allow verified teachers to delete their own posted assignments
drop policy if exists "Verified teachers delete own assignments" on public.assignments;
create policy "Verified teachers delete own assignments" on public.assignments
  for delete using (
    auth.uid() = teacher_id
    and exists (
      select 1 from public.profiles t
      where t.id = auth.uid() and t.role = 'teacher' and t.is_verified_teacher = true
    )
  );

-- 3. Allow verified teachers to publish new Study Hub resources
drop policy if exists "Verified teachers publish study resources" on public.study_resources;
create policy "Verified teachers publish study resources" on public.study_resources
  for insert with check (
    exists (
      select 1 from public.profiles t
      where t.id = auth.uid() and t.role = 'teacher' and t.is_verified_teacher = true
    )
  );

-- 4. Allow verified teachers to delete study resources they created
drop policy if exists "Verified teachers delete own study resources" on public.study_resources;
create policy "Verified teachers delete own study resources" on public.study_resources
  for delete using (
    auth.uid() = created_by
    and exists (
      select 1 from public.profiles t
      where t.id = auth.uid() and t.role = 'teacher' and t.is_verified_teacher = true
    )
  );
