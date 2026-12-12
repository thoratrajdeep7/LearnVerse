-- Learnverse Ecosystem — Seed 10 Grade 8-A (8th Lilac) Students + 1 Verified Teacher + Sample Homework
-- Paste and run this once in Supabase -> SQL Editor

create extension if not exists "pgcrypto";

do $$
declare
  v_uid uuid;
  v_teacher_id uuid := gen_random_uuid();
  v_hw_id uuid := gen_random_uuid();
  v_res_id uuid := gen_random_uuid();
  s record;
begin
  -- 1. Seed 1 Verified Teacher (Class Teacher for Grade 8-A)
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, email_change, email_change_token_new, recovery_token
  ) values (
    '00000000-0000-0000-0000-000000000000', v_teacher_id, 'authenticated', 'authenticated',
    'teacher1@learnverse.school', crypt('Teacher@8L#01', gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', '{"full_name":"Mrs. Kulkarni"}', now(), now(),
    '', '', '', ''
  ) on conflict do nothing;

  insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
  values (
    gen_random_uuid(), v_teacher_id,
    jsonb_build_object('sub', v_teacher_id::text, 'email', 'teacher1@learnverse.school'),
    'email', v_teacher_id::text, now(), now(), now()
  ) on conflict do nothing;

  insert into public.profiles (id, full_name, role, is_verified_teacher, assigned_grades, homeroom_class, class_name)
  values (v_teacher_id, 'Mrs. Kulkarni', 'teacher', true, array['7','8','9'], 'Grade 8-A', 'Grade 8-A')
  on conflict (id) do nothing;

  -- 2. Seed 10 Grade 8-A (8th Lilac) Students
  for s in
    select * from (values
      (1,  'Rajdeep Thorat',     'rajdeepthorat0001',     'parent0001', 'Rajdeep@8L#01'),
      (2,  'Parv Oswal',         'parvoswal0002',         'parent0002', 'Parv@8L#02'),
      (3,  'Aayush Thigale',     'aayushthigale0003',     'parent0003', 'Aayush@8L#03'),
      (4,  'Swaraj Patil',       'swarajpatil0004',       'parent0004', 'Swaraj@8L#04'),
      (5,  'Rajwardhan Kadam',   'rajwardhankadam0005',   'parent0005', 'Rajwardhan@8L#05'),
      (6,  'Piyush Kumar',       'piyushkumar0006',       'parent0006', 'Piyush@8L#06'),
      (7,  'Harshwardhan Mane',  'harshwardhanmane0007',  'parent0007', 'Harshwardhan@8L#07'),
      (8,  'Shouryajeet Kadam',  'shouryajeetkadam0008',  'parent0008', 'Shouryajeet@8L#08'),
      (9,  'Aditya Wankhede',    'adityawankhede0009',    'parent0009', 'Aditya@8L#09'),
      (10, 'Harshwardhan Patil', 'harshwardhanpatil0010', 'parent0010', 'Harshwardhan@8L#10')
    ) as t(roll_no, full_name, stu_code, par_code, pwd)
  loop
    v_uid := gen_random_uuid();

    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, email_change, email_change_token_new, recovery_token
    ) values (
      '00000000-0000-0000-0000-000000000000', v_uid, 'authenticated', 'authenticated',
      s.stu_code || '@learnverse.school', crypt(s.pwd, gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', jsonb_build_object('full_name', s.full_name), now(), now(),
      '', '', '', ''
    ) on conflict do nothing;

    insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
    values (
      gen_random_uuid(), v_uid,
      jsonb_build_object('sub', v_uid::text, 'email', s.stu_code || '@learnverse.school'),
      'email', v_uid::text, now(), now(), now()
    ) on conflict do nothing;

    insert into public.profiles (
      id, full_name, student_code, parent_code, role, class_name, roll_number, has_parent_pin, xp, streak_count
    ) values (
      v_uid, s.full_name, s.stu_code, s.par_code, 'student', 'Grade 8-A', s.roll_no, false, 100, 1
    ) on conflict (id) do nothing;
  end loop;

  -- 3. Seed 1 Sample Study Hub Resource & Assignment + MCQs for Grade 8
  insert into public.study_resources (id, grade, subject, chapter, note_title, note_url, youtube_url)
  values (v_res_id, '8', 'Mathematics', 'Ch 2: Linear Equations', 'Step-by-Step Word Problem Notes', 'https://ncert.nic.in', 'https://www.youtube.com')
  on conflict do nothing;

  insert into public.assignments (id, teacher_id, grade, class_name, subject, title, tasks_text, resource_id, due_date)
  values (v_hw_id, v_teacher_id, '8', 'Grade 8-A', 'Mathematics', 'Linear Equations in One Variable', 'Solve Ex 2.2 Q1-Q6 in your physical notebook.', v_res_id, current_date)
  on conflict do nothing;

  insert into public.mcq_questions (assignment_id, question_text, options_json, correct_index)
  values
    (v_hw_id, 'If 3x - 7 = 11, what is x?', '["4","6","5","9"]'::jsonb, 1),
    (v_hw_id, 'Sum of two consecutive integers is 25. The smaller integer is:', '["11","12","13","10"]'::jsonb, 1);
end $$;
