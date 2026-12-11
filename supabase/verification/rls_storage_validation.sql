-- RLS + Storage validation script (run in Supabase SQL Editor)
-- Replace placeholder IDs before running.

-- ---------- Student self-read should succeed ----------
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', 'STUDENT_ID_1', true);

select 'student self profile' as check_name, count(*) as row_count
from student
where studentid = 'STUDENT_ID_1';

select 'student self eval' as check_name, count(*) as row_count
from evaluationsheet
where studentid = 'STUDENT_ID_1';

-- ---------- Student cross-read should fail (0 rows) ----------
select 'student cross profile' as check_name, count(*) as row_count
from student
where studentid = 'STUDENT_ID_2';

select 'student cross eval' as check_name, count(*) as row_count
from evaluationsheet
where studentid = 'STUDENT_ID_2';

-- ---------- Faculty scoped reads ----------
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', 'FACULTY_ID_1', true);

select 'faculty scoped eval rows' as check_name, count(*) as row_count
from evaluationsheet;

-- ---------- TA scoped reads ----------
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', 'TA_ID_1', true);

select 'ta scoped section attendance rows' as check_name, count(*) as row_count
from sectionattendance;

-- ---------- Storage bucket checks ----------
select id, name, public
from storage.buckets
where id = 'app-media';

-- Should not expose broad object listings for other users.
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', 'USER_A', true);

select bucket_id, name
from storage.objects
where bucket_id = 'app-media'
  and name like 'profile_images/%'
limit 20;
