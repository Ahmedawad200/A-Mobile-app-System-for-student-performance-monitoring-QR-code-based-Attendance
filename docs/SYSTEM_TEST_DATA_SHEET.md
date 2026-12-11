# System Test Data Sheet - ClassTrack

Replace placeholders with your actual seeded data before execution.

## 1) Accounts
- Student Enrolled:
  - Email/ID: `<student_enrolled_login>`
  - Password: `<password>`
  - Student ID: `<student_enrolled_id>`
- Student Not Enrolled:
  - Email/ID: `<student_not_enrolled_login>`
  - Password: `<password>`
  - Student ID: `<student_not_enrolled_id>`
- Faculty:
  - Email/ID: `<faculty_login>`
  - Password: `<password>`
  - Faculty ID: `<faculty_id>`
- TA:
  - Email/ID: `<ta_login>`
  - Password: `<password>`
  - TA ID: `<ta_id>`

## 2) Session/QR Data
- Active lecture instance ID: `<active_lecture_instance_id>`
- Active section instance ID: `<active_section_instance_id>`
- Expired instance/token: `<expired_instance_or_token>`
- Duplicate attendance candidate:
  - Student: `<student_enrolled_id>`
  - Instance: `<instance_already_marked>`

## 3) Enrollment Matrix
- Enrolled mapping:
  - `<student_enrolled_id>` in `<offering_id>`
- Not enrolled mapping:
  - `<student_not_enrolled_id>` not in `<offering_id>`

## 4) Face State Matrix
- Student face not registered:
  - `face_registered_semester` = null
- Student face registered:
  - `face_registered_semester` = `<current_semester>`

## 5) Offline/Sync Setup
- Device local pending queue starts empty.
- Connectivity toggles:
  - Online -> Offline -> Online.

## 6) Evidence to Capture
- Screenshots for each critical case:
  - ST-004, ST-005, ST-008, ST-009, ST-012, ST-014
- Logs:
  - App logs around scan/mark/sync events
  - Supabase rows before/after sync

## 7) Execution Status Tracker
- Automated checks:
  - `flutter analyze`: Pass
  - `flutter test`: Pass
  - `flutter build apk --debug --dart-define-from-file=dart_defines.json`: Pass
- Code-verified scenarios:
  - ST-005, ST-009, ST-010, ST-011, ST-012, ST-013, ST-014, ST-015, ST-018, ST-019, ST-020, ST-021, ST-022, ST-023, ST-024
- Manual-required scenarios (execute on real devices):
  - ST-001, ST-002, ST-003, ST-004, ST-006, ST-007, ST-008, ST-016, ST-017
