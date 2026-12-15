-- Task 11: Student Streak & XP Persistence + Duplicate Submission Guard
-- Run in Supabase SQL Editor once.

alter table public.profiles
  add column if not exists last_active_date date;

create or replace function public.handle_submission_xp_streak()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_today date := current_date;
  v_last date;
  v_streak integer;
  v_xp integer;
  v_bonus integer;
begin
  -- Award XP & update daily streak only on first marked_done transition
  if (new.marked_done = true and coalesce(new.blank_copy_flagged, false) = false)
     and (tg_op = 'INSERT' or coalesce(old.marked_done, false) = false) then

    select xp, streak_count, last_active_date
      into v_xp, v_streak, v_last
      from public.profiles
      where id = new.student_id
      for update;

    v_bonus := 50 + (greatest(coalesce(new.mcq_score, 0), 0) * 10);

    if v_last = v_today then
      v_streak := greatest(coalesce(v_streak, 1), 1);
    elsif v_last = (v_today - 1) then
      v_streak := coalesce(v_streak, 0) + 1;
    else
      v_streak := 1;
    end if;

    update public.profiles
      set xp = coalesce(v_xp, 0) + v_bonus,
          streak_count = v_streak,
          last_active_date = v_today
      where id = new.student_id;

  -- Deduct 50 XP (floored at 0) when newly flagged as Blank Copy
  elsif (coalesce(new.blank_copy_flagged, false) = true)
     and (tg_op = 'INSERT' or coalesce(old.blank_copy_flagged, false) = false) then

    update public.profiles
      set xp = greatest(coalesce(xp, 0) - 50, 0)
      where id = new.student_id;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_submissions_xp_streak on public.submissions;
create trigger trg_submissions_xp_streak
  after insert or update on public.submissions
  for each row execute function public.handle_submission_xp_streak();
