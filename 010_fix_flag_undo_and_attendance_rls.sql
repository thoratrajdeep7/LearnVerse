-- Learnverse Ecosystem — Fix Incomplete Notebook Flag Undo & Attendance Save RLS (Migration 010)
-- Paste and run ONCE in Supabase -> SQL Editor

-- 1. Allow Verified Teachers to DELETE Incomplete Notebook alerts in private_notes
drop policy if exists "Verified teachers delete private notes" on public.private_notes;
create policy "Verified teachers delete private notes" on public.private_notes
  for delete
  using (
    exists (
      select 1 from public.profiles t
      where t.id = auth.uid()
        and t.role = 'teacher'
        and t.is_verified_teacher = true
    )
  );

-- 2. Allow Verified Teachers to UPDATE submissions (clear blank_copy_flagged on Undo)
drop policy if exists "Verified teachers update submissions" on public.submissions;
create policy "Verified teachers update submissions" on public.submissions
  for update
  using (
    exists (
      select 1 from public.profiles t
      where t.id = auth.uid()
        and t.role = 'teacher'
        and t.is_verified_teacher = true
    )
  )
  with check (
    exists (
      select 1 from public.profiles t
      where t.id = auth.uid()
        and t.role = 'teacher'
        and t.is_verified_teacher = true
    )
  );

-- 3. Allow Verified Teachers to SELECT/INSERT/UPDATE/DELETE attendance records
drop policy if exists "Verified teachers manage attendance" on public.attendance;
create policy "Verified teachers manage attendance" on public.attendance
  for all
  using (
    exists (
      select 1 from public.profiles t
      where t.id = auth.uid()
        and t.role = 'teacher'
        and t.is_verified_teacher = true
    )
  )
  with check (
    exists (
      select 1 from public.profiles t
      where t.id = auth.uid()
        and t.role = 'teacher'
        and t.is_verified_teacher = true
    )
  );

-- 4. Refresh PostgREST schema cache so changes take effect immediately
notify pgrst, 'reload schema';
