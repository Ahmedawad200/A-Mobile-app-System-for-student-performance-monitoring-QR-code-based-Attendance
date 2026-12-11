-- ClassTrack security remediation migration
-- 2026-04-09

create extension if not exists pgcrypto;

-- 1) Hash any legacy plain-text password in user_credentials.
update user_credentials
set hashed_password = crypt(hashed_password, gen_salt('bf', 12))
where hashed_password is not null
  and hashed_password not like '$2%';

-- 2) Enable RLS on core tables.
alter table if exists student enable row level security;
alter table if exists faculty enable row level security;
alter table if exists ta enable row level security;
alter table if exists user_credentials enable row level security;
alter table if exists evaluationsheet enable row level security;
alter table if exists lectureattendance enable row level security;
alter table if exists sectionattendance enable row level security;
alter table if exists lectureenrollment enable row level security;
alter table if exists sectionenrollment enable row level security;
alter table if exists lecturecourseoffering enable row level security;
alter table if exists sectioncourseoffering enable row level security;
alter table if exists lectureinstance enable row level security;
alter table if exists sectioninstance enable row level security;
alter table if exists app_config enable row level security;
alter table if exists system_log enable row level security;

-- 3) Policies: students can only read their own records.
drop policy if exists student_self_select on student;
create policy student_self_select
on student for select
using (studentid = auth.uid()::text);

drop policy if exists eval_student_self_select on evaluationsheet;
create policy eval_student_self_select
on evaluationsheet for select
using (studentid = auth.uid()::text);

drop policy if exists lecture_att_student_self_select on lectureattendance;
create policy lecture_att_student_self_select
on lectureattendance for select
using (studentid = auth.uid()::text);

drop policy if exists section_att_student_self_select on sectionattendance;
create policy section_att_student_self_select
on sectionattendance for select
using (studentid = auth.uid()::text);

drop policy if exists creds_self_select on user_credentials;
create policy creds_self_select
on user_credentials for select
using (user_id = auth.uid()::text);

-- 4) Faculty scoped access by offered courses.
drop policy if exists eval_faculty_scoped on evaluationsheet;
create policy eval_faculty_scoped
on evaluationsheet for all
using (
  lectureofferingid in (
    select lectureofferingid
    from lecturecourseoffering
    where facultysnn = auth.uid()::text
  )
);

-- 5) TA scoped access by mapped sections.
drop policy if exists section_att_ta_scoped on sectionattendance;
create policy section_att_ta_scoped
on sectionattendance for all
using (
  sinstanceid in (
    select si.sinstanceid
    from sectioninstance si
    join sectionta st on st.sectionofferingid = si.sectionofferingid
    where st.tasnn = auth.uid()::text
  )
);

-- 6) Audit log insert policy.
drop policy if exists system_log_insert_self on system_log;
create policy system_log_insert_self
on system_log for insert
with check (
  actor_id is null or actor_id = auth.uid()::text
);
