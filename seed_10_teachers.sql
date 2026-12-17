-- Learnverse Ecosystem — Provision 10 Verified Teacher Accounts
-- Run once in Supabase -> SQL Editor. All accounts use Email + Password (no Google OAuth required).

create extension if not exists "pgcrypto";

do $$
declare
  v_uid uuid;
  t record;
begin
  for t in
    select * from (values
      ('teacher01@learnverse.school', 'LvTeach#01!26', 'Teacher 01 (Grade 8-A Class Teacher)', array['7','8','9'], 'Grade 8-A'),
      ('teacher02@learnverse.school', 'LvTeach#02!26', 'Teacher 02 (Grade 8-B)',               array['8'],         'Grade 8-B'),
      ('teacher03@learnverse.school', 'LvTeach#03!26', 'Teacher 03 (Grade 8-C)',               array['8'],         'Grade 8-C'),
      ('teacher04@learnverse.school', 'LvTeach#04!26', 'Teacher 04 (Grade 8-D)',               array['8'],         'Grade 8-D'),
      ('teacher05@learnverse.school', 'LvTeach#05!26', 'Teacher 05 (Grade 7-A)',               array['7'],         'Grade 7-A'),
      ('teacher06@learnverse.school', 'LvTeach#06!26', 'Teacher 06 (Grade 7-B)',               array['7'],         'Grade 7-B'),
      ('teacher07@learnverse.school', 'LvTeach#07!26', 'Teacher 07 (Grade 9-A)',               array['9'],         'Grade 9-A'),
      ('teacher08@learnverse.school', 'LvTeach#08!26', 'Teacher 08 (Grade 9-B)',               array['9'],         'Grade 9-B'),
      ('teacher09@learnverse.school', 'LvTeach#09!26', 'Teacher 09 (Grade 6-A)',               array['6'],         'Grade 6-A'),
      ('teacher10@learnverse.school', 'LvTeach#10!26', 'Teacher 10 (Grade 6-B)',               array['6','7','8'], 'Grade 6-B')
    ) as v(email, pwd, full_name, grades, homeroom)
  loop
    select id into v_uid from auth.users where email = t.email limit 1;
    if v_uid is null then
      v_uid := gen_random_uuid();
      insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
        raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
        confirmation_token, email_change, email_change_token_new, recovery_token
      ) values (
        '00000000-0000-0000-0000-000000000000', v_uid, 'authenticated', 'authenticated',
        t.email, crypt(t.pwd, gen_salt('bf')), now(),
        '{"provider":"email","providers":["email"]}', jsonb_build_object('full_name', t.full_name), now(), now(),
        '', '', '', ''
      );

      insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
      values (
        gen_random_uuid(), v_uid,
        jsonb_build_object('sub', v_uid::text, 'email', t.email),
        'email', v_uid::text, now(), now(), now()
      ) on conflict do nothing;
    end if;

    insert into public.profiles (id, full_name, role, is_verified_teacher, assigned_grades, homeroom_class, class_name)
    values (v_uid, t.full_name, 'teacher', true, t.grades, t.homeroom, t.homeroom)
    on conflict (id) do update set
      role = 'teacher',
      is_verified_teacher = true,
      assigned_grades = excluded.assigned_grades,
      homeroom_class = excluded.homeroom_class,
      class_name = excluded.class_name;
  end loop;
end $$;
