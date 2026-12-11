-- Deprecated manual script.
-- Use versioned migrations under `supabase/migrations/` first:
--   20260409_0001_security_passwords_and_rls.sql
--   20260409_0002_storage_and_config_hardening.sql
--
-- Run this only for legacy environments that cannot use migration files.

-- 1. Enable RLS on all tables
ALTER TABLE student ENABLE ROW LEVEL SECURITY;
ALTER TABLE faculty ENABLE ROW LEVEL SECURITY;
ALTER TABLE evaluationsheet ENABLE ROW LEVEL SECURITY;
ALTER TABLE lectureattendance ENABLE ROW LEVEL SECURITY;
ALTER TABLE sectionattendance ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE lecturecourseoffering ENABLE ROW LEVEL SECURITY;
ALTER TABLE sectioncourseoffering ENABLE ROW LEVEL SECURITY;
ALTER TABLE lectureinstance ENABLE ROW LEVEL SECURITY;
ALTER TABLE sectioninstance ENABLE ROW LEVEL SECURITY;
ALTER TABLE lectureenrollment ENABLE ROW LEVEL SECURITY;
ALTER TABLE sectionenrollment ENABLE ROW LEVEL SECURITY;
ALTER TABLE course ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE system_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE ta ENABLE ROW LEVEL SECURITY;

-- 2. Helper function
CREATE OR REPLACE FUNCTION auth_user_id()
RETURNS TEXT AS $$
  SELECT current_setting('app.user_id', true)
$$ LANGUAGE SQL;

-- 3. Student policies
CREATE POLICY eval_student_read ON evaluationsheet
  FOR SELECT USING (studentid = auth_user_id());

CREATE POLICY attendance_student_read ON lectureattendance
  FOR SELECT USING (studentid = auth_user_id());

CREATE POLICY section_attendance_student_read ON sectionattendance
  FOR SELECT USING (studentid = auth_user_id());

CREATE POLICY creds_self_read ON user_credentials
  FOR SELECT USING (user_id = auth_user_id());

-- 4. Faculty policies
CREATE POLICY eval_faculty ON evaluationsheet
  FOR ALL USING (
    lectureofferingid IN (
      SELECT lectureofferingid FROM lecturecourseoffering
      WHERE facultysnn = auth_user_id()
    )
  );

-- 5. Log insert policy
CREATE POLICY log_insert ON system_log
  FOR INSERT WITH CHECK (actor_id = auth_user_id());

-- 6. Hash existing plain-text passwords (run ONCE)
UPDATE user_credentials
SET hashed_password = crypt(hashed_password, gen_salt('bf', 12))
WHERE hashed_password NOT LIKE '$2%';
