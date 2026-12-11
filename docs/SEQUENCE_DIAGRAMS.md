# Sequence Diagrams — ClassTrack (Doctor Style)

Every sequence diagram follows the **Boundary – Control – Entity** pattern
used in class (Robustness Analysis / UML 2.0):

- **Actor** — the user (Student / Doctor / TA / Guest).
- **:Screen** *(boundary)* — the Flutter screen / widget.
- **:Controller** *(control)* — the Cubit / BLoC / Service / Repository.
- **:Table** *(entity)* — a **real table** in the Supabase / local DB.

Real tables used across the diagrams (from the actual codebase):

| Category | Tables |
|----------|--------|
| Identity | `student`, `faculty`, `ta`, `user_credentials` |
| Courses & offerings | `course`, `lecturecourseoffering`, `sectionta` |
| Enrollments | `lectureenrollment`, `sectionenrollment` |
| Session instances | `lectureinstance`, `sectioninstance` |
| Attendance | `lectureattendance`, `sectionattendance` |
| Grades | `evaluationsheet` |
| Local (SQLCipher) | `pending_attendance`, `pending_grades`, `cached_*`, `semester`, `course` (local GPA) |
| Secure storage | key store (`db_key_*`, session, face embeddings) |

Render any block with PlantUML (plantuml.com, VS Code `jebbs.plantuml`,
or CLI). All diagrams are self-contained.

---

## Contents

1. Login (Student / Faculty / TA)
2. Forgot Password → OTP → New Password
3. Face Registration (first time, one-shot lock)
4. Face Verification → QR Scan (student attend flow)
5. Mark Attendance via QR (online + offline path)
6. Live QR Session (teacher)
7. Manual Attendance (teacher / TA)
8. Manual Grade Entry (teacher)
9. Excel Grade Bulk Upload
10. Doctor Custom Weights (Mode-3) + Realtime Broadcast
11. Student Dashboard load with Prediction
12. Past Sessions list + Export PDF / Excel
13. GPA Calculator (local, encrypted)
14. Teacher Statistics dashboard
15. Doctor Alert (notification + email)

---

## 1. Login (Student / Faculty / TA)

```plantuml
@startuml seq_01_login
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 1 — Login (Student / Faculty / TA)

actor User
boundary ":LoginScreen"            as UI
control  ":LoginHandler"           as CTRL
control  ":AuthService"            as AUTH
entity   "student"                 as T_STU
entity   "faculty"                 as T_FAC
entity   "ta"                      as T_TA
entity   "user_credentials"        as T_CRED
database ":SecureStorage"          as SS

User -> UI          : enter email/ID + password
UI   -> CTRL        : submit(role, login, pw)

alt role = student
  CTRL -> T_STU     : select * where studentid / email  limit 2
  T_STU --> CTRL    : row(s)
else role = faculty
  CTRL -> T_FAC     : select * where facultysnn / email limit 2
  T_FAC --> CTRL    : row(s)
else role = ta
  CTRL -> T_TA      : select * where tasnn / email limit 2
  T_TA --> CTRL     : row(s)
end

CTRL -> CTRL        : _singleOrNullSecure(rows)
alt more than 1 row
  CTRL --> UI       : error "Invalid credentials"
  UI --> User       : show error
else exactly 1 row
  CTRL -> T_CRED    : fetch hashed password
  T_CRED --> CTRL   : pwhash
  CTRL -> CTRL      : BCrypt.checkpw(pw, pwhash)
  alt plaintext legacy
    CTRL -> T_CRED  : upgrade to bcrypt
  end
  CTRL -> AUTH      : loginSuccess(role, profile)
  AUTH -> SS        : write session + 4h sliding expiry
  AUTH --> CTRL     : ok
  CTRL --> UI       : navigate(Student/TeacherView)
  UI --> User       : home
end
@enduml
```

---

## 2. Forgot Password → OTP → New Password

```plantuml
@startuml seq_02_forgot
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 2 — Forgot Password / OTP

actor User
boundary ":ForgotPasswordScreen"    as UI
control  ":PasswordResetHandler"    as CTRL
control  ":OTPEmailSender"          as OTP
entity   "student / faculty / ta"   as T_ROLE
entity   "user_credentials"         as T_CRED

User -> UI          : email + role
UI   -> CTRL        : requestOtp(email, role)
CTRL -> T_ROLE      : select 1 where email = ?
T_ROLE --> CTRL     : row
alt no row
  CTRL --> UI       : error "Email not found"
else found
  CTRL -> CTRL      : generateOTP()  (6-digit, TTL 10m)
  CTRL -> OTP       : sendOTP(email, otp, userName)
  OTP --> CTRL      : ok (SendGrid / Edge fn / simulation)
  CTRL --> UI       : show OTP step
  User -> UI        : enter OTP
  UI   -> CTRL      : verifyOtp(otp)
  alt wrong / expired
    CTRL --> UI     : error
  else OK
    User -> UI      : new password
    UI   -> CTRL    : setNewPassword(pw)
    CTRL -> CTRL    : BCrypt.hashpw(pw)
    CTRL -> T_CRED  : update password_hash where email = ?
    T_CRED --> CTRL : ok
    CTRL --> UI     : success — return to Login
  end
end
@enduml
```

---

## 3. Face Registration (one-time, enrollment lock)

```plantuml
@startuml seq_03_face_register
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 3 — Face Registration (AddFace)

actor Student
boundary ":AddFaceScreen"              as UI
control  ":FaceEmbeddingService"       as FE
control  ":SupabaseRemoteDataSource"   as REPO
entity   "student"                     as T_STU
database ":SecureStorage / SharedPrefs" as SS

Student -> UI       : open "Register Face"
UI -> REPO          : getStudent(studentId)
REPO -> T_STU       : select face_registered_semester
T_STU --> REPO      : value
REPO --> UI         : flag

alt face_registered_semester not empty
  UI --> Student    : locked — show "Back" only
else empty
  loop 5 poses (Front, L, R, Up, Down)
    Student -> UI   : hold pose
    UI -> UI        : MLKit FaceDetector auto-capture
  end
  UI -> FE          : computeEmbedding(images)
  FE --> UI         : embedding vector
  UI -> SS          : save face_embedding_<studentId>
  UI -> REPO        : update student.face_registered_semester
  REPO -> T_STU     : update where studentid = ?
  T_STU --> REPO    : ok
  REPO --> UI       : ok
  UI --> Student    : "Registered successfully"
end
@enduml
```

---

## 4. Face Verification → QR Scan (Student entry flow)

```plantuml
@startuml seq_04_verify_then_scan
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 4 — Verify-then-Scan

actor Student
boundary ":VerifyThenScanScreen"        as UI1
boundary ":FaceVerificationScreen"      as UI2
boundary ":ScanQRScreen"                as UI3
control  ":FaceEmbeddingService"        as FE
control  ":FaceRecognitionAPI"          as FAPI
database ":SecureStorage / SharedPrefs" as SS

Student -> UI1        : FAB "Scan QR"
UI1 -> SS             : has face_embedding?
SS --> UI1            : yes / no
alt no embedding & offline
  UI1 --> Student     : "Register face first" dialog
else
  UI1 -> UI2          : push FaceVerificationScreen
  loop liveness challenge (SMILE / BLINK / TURN)
    Student -> UI2    : perform gesture
  end
  UI2 -> UI2          : stopImageStream + takePicture
  UI2 -> FE           : cosineSimilarity(capture, saved)
  FE --> UI2          : sim
  alt sim >= threshold
    UI2 --> UI3       : pushReplacement ScanQRScreen
  else
    UI2 -> FAPI       : POST /verify (fallback)
    FAPI --> UI2      : matched / rejected
    alt matched
      UI2 --> UI3     : pushReplacement ScanQRScreen
    else
      UI2 --> Student : "Not recognized"
    end
  end
end
@enduml
```

---

## 5. Mark Attendance via QR (online + offline)

```plantuml
@startuml seq_05_mark_attendance
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 5 — Mark Attendance via QR

actor Student
boundary ":ScanQRScreen"              as UI
control  ":AttendanceCubit"           as CB
control  ":AttendanceRepositoryImpl"  as REPO
control  ":QrTokenService"            as TOK
control  ":SupabaseRemoteDataSource"  as SRC
entity   "lectureinstance"            as T_LI
entity   "sectioninstance"            as T_SI
entity   "lectureenrollment"          as T_LE
entity   "sectionenrollment"          as T_SE
entity   "lectureattendance"          as T_LA
entity   "sectionattendance"          as T_SA
database ":pending_attendance\n(SQLCipher)" as PQ

Student -> UI         : scan QR
UI -> TOK             : extractSessionId(token)
alt valid slot
  TOK --> UI          : sessionId
else client clock skew
  UI -> UI            : fallback: split on last "|"
  UI --> UI           : sessionId (server will validate)
end

UI -> CB              : markAttendance(studentId, sessionId)
CB -> REPO            : markAttendance(studentId, sessionId)

alt online
  REPO -> SRC         : rpc mark_attendance(studentId, sessionId)
  SRC -> T_LI         : select instance type
  T_LI --> SRC        : lecture/section
  alt lecture
    SRC -> T_LE       : check enrollment
    T_LE --> SRC      : ok / not enrolled
    SRC -> T_LA       : upsert (lectureinstanceid, studentid, timestamp)
    T_LA --> SRC      : ok / duplicate
  else section
    SRC -> T_SE       : check enrollment
    T_SE --> SRC      : ok
    SRC -> T_SA       : upsert (sectioninstanceid, studentid, timestamp)
    T_SA --> SRC      : ok
  end
  SRC --> REPO        : result
  alt success
    REPO --> UI       : success
    UI --> Student    : "Attendance recorded"
  else business error (expired / duplicate / not enrolled)
    REPO --> UI       : user-friendly message
  else network error
    REPO -> PQ        : enqueue pending
    PQ --> REPO       : ok
    REPO --> UI       : "Saved offline — will sync"
  end
else offline
  REPO -> PQ          : enqueue pending
  PQ --> REPO         : ok
  REPO --> UI         : "Saved offline — will sync"
end
@enduml
```

---

## 6. Live QR Session (Teacher generates rotating QR)

```plantuml
@startuml seq_06_live_qr
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 6 — Live QR Session (Teacher)

actor Doctor
boundary ":LiveAttendanceScreen"      as UI
control  ":LiveAttendanceCubit"       as CB
control  ":QrInstanceService"         as QIS
control  ":QrTokenService"            as TOK
control  ":SupabaseRemoteDataSource"  as SRC
entity   "lecturecourseoffering"      as T_LCO
entity   "lectureinstance"            as T_LI
entity   "lectureattendance"          as T_LA

Doctor -> UI           : open course → Start session
UI -> CB               : start(courseOfferingId)
CB -> SRC              : check today instance exists
SRC -> T_LI            : select where offeringId + date = today
T_LI --> SRC           : row or none
alt none
  SRC -> T_LI          : insert new lectureinstance
  T_LI --> SRC         : instanceId
end
SRC --> CB             : instanceId
CB -> QIS              : make sessionId = instanceId
CB --> UI              : show QR area

loop every 1s
  UI -> TOK            : currentToken(sessionId)
  TOK --> UI           : "sessionId|slotIndex"
  UI -> UI             : render QrImageView (H, logo 16%)
end

loop polling 5s
  CB -> T_LA           : select attendance where lectureinstanceid = ?
  T_LA --> CB          : rows
  CB --> UI            : live list
end

Doctor -> UI           : End session / Export
UI -> CB               : finalize()
CB -> SRC              : update instance status
SRC -> T_LI            : update ended_at
@enduml
```

---

## 7. Manual Attendance (Teacher / TA)

```plantuml
@startuml seq_07_manual_attendance
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 7 — Manual Attendance

actor Doctor
boundary ":ManualAttendanceScreen"   as UI
control  ":AttendanceBloc"           as CB
control  ":OfflineAttendanceService" as OAS
control  ":SupabaseRemoteDataSource" as SRC
entity   "lecturecourseoffering"     as T_LCO
entity   "sectionta"                 as T_STA
entity   "lectureenrollment"         as T_LE
entity   "sectionenrollment"         as T_SE
entity   "lectureinstance"           as T_LI
entity   "sectioninstance"           as T_SI
entity   "lectureattendance"         as T_LA
entity   "sectionattendance"         as T_SA
database ":cached_students /\ncached_courses (SQLCipher)" as C1
database ":pending_attendance\n(SQLCipher)" as PQ

Doctor -> UI           : open screen
UI -> CB               : loadCourses()
alt role = faculty
  CB -> T_LCO          : select where facultysnn = ?
else role = ta
  CB -> T_STA          : select join courses
end
CB --> UI              : courses list
UI --> Doctor          : pick course / date / section

Doctor -> UI           : pick enrollment set
UI -> CB               : loadStudents(offeringId)
alt lecture
  CB -> T_LE           : select students where offeringId
else section
  CB -> T_SE           : select students where sectionId
end
CB --> UI              : students
note right of OAS
  unawaited: cache students
  + courses in SQLCipher
end note
CB ->> OAS             : cacheStudents / cacheCourses (async)
OAS ->> C1             : write

Doctor -> UI           : tick present / absent → Submit
UI -> CB               : submit(list)
alt online
  CB -> T_LI           : get/create today instance
  T_LI --> CB          : instanceId
  CB -> T_LA           : upsert attendance rows
  T_LA --> CB          : ok
  CB --> UI            : "Saved"
else offline
  CB -> OAS            : enqueue pending
  OAS -> PQ            : insert rows
  CB --> UI            : "Saved offline"
end
@enduml
```

---

## 8. Manual Grade Entry (Teacher)

```plantuml
@startuml seq_08_manual_grades
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 8 — Manual Grade Entry

actor Doctor
boundary ":ManualGradeEntryScreen" as UI
control  ":GradeEntryCubit"        as CB
control  ":OfflineGradeService"    as OGS
control  ":SupabaseRemoteDataSource" as SRC
control  ":AuthService"            as AUTH
entity   "lecturecourseoffering"   as T_LCO
entity   "lectureenrollment"       as T_LE
entity   "evaluationsheet"         as T_EVAL
database ":pending_grades\n(SQLCipher)" as PQ

Doctor -> UI       : open → pick course + type (quiz/assign/mid/final/lab)
UI -> CB           : loadRoster + existingGrades
CB -> T_LCO        : validate faculty owns course
T_LCO --> CB       : ok
CB -> T_LE         : list enrolled students
T_LE --> CB        : students
CB -> T_EVAL       : select existing grades
T_EVAL --> CB      : rows
CB --> UI          : pre-filled form

Doctor -> UI       : enter/edit → Submit
UI -> CB           : submit(updates)
CB -> AUTH         : canRunSensitiveAction() (15-min window)
alt needs re-auth
  AUTH --> UI      : prompt re-auth
  UI --> Doctor    : enter password / face
  Doctor -> UI     : confirm
end

CB -> CB           : round to int (fix Postgrest 22P02)
alt online
  CB -> T_EVAL     : upsert (studentid, courseofferingid, columns)
  T_EVAL --> CB    : ok
  CB --> UI        : "Grades saved"
else offline
  CB -> OGS        : enqueue
  OGS -> PQ        : insert pending rows
  CB --> UI        : "Saved offline — will sync"
end
@enduml
```

---

## 9. Excel Grade Bulk Upload

```plantuml
@startuml seq_09_excel_upload
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 9 — Excel Grade Bulk Upload

actor Doctor
boundary ":ExcelGradeUploadScreen"   as UI
control  ":ExcelParser"              as EP
control  ":GradeEntryCubit"          as CB
control  ":OfflineGradeService"      as OGS
entity   "lectureenrollment"         as T_LE
entity   "evaluationsheet"           as T_EVAL
database ":pending_grades"           as PQ

Doctor -> UI      : pick course → pick .xlsx
UI -> EP          : parse(file)
EP --> UI         : rows [{studentId, grades…}]

UI -> CB          : validate(rows)
CB -> T_LE        : whoIsEnrolled(courseId)
T_LE --> CB       : valid IDs
CB -> CB          : check ranges per column max
CB --> UI         : preview (invalid rows highlighted)

Doctor -> UI      : Confirm upload
UI -> CB          : upload(validRows)
alt online
  CB -> T_EVAL    : upsert bulk
  T_EVAL --> CB   : ok
  CB --> UI       : "N rows uploaded"
else offline
  CB -> OGS       : enqueue all
  OGS -> PQ       : insert
  CB --> UI       : "Queued — will sync"
end
@enduml
```

---

## 10. Doctor Custom Weights (Mode-3) with Realtime Broadcast

```plantuml
@startuml seq_10_mode3
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 10 — Mode-3 Doctor Weights (ephemeral + realtime)

actor Doctor
boundary ":PredictionSettingsScreen"  as UIdoc
control  ":PredictionSettingsRepository" as Repo
control  ":PredictionAPI /mode3-template" as API
control  ":Supabase Realtime"         as RT
actor Student
boundary ":StudentDashboard"          as UIstu
control  ":DashboardCubit"            as Dash

Doctor -> UIdoc       : edit weights (No lab / With lab)
UIdoc -> UIdoc        : validate total = 100%
Doctor -> UIdoc       : Save
UIdoc -> Repo         : saveWeightsNoLab/WithLab(facultyId, config)
Repo -> API           : POST /mode3-template (faculty_id, has_lab, weights)
API --> Repo          : 200 OK
Repo -> RT            : broadcast mode3_templates_broadcast:<facultyId>
RT -->> Dash          : event
Dash -> Repo          : getConfigForFaculty(facultyId, hasLab)
Repo -> API           : GET /mode3-template?...
API --> Repo          : config
Repo --> Dash         : config
Dash -> Dash          : re-run prediction per course
Dash --> UIstu        : refreshed UI
@enduml
```

---

## 11. Student Dashboard Load with Prediction

```plantuml
@startuml seq_11_dashboard_predict
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 11 — Student Dashboard Load + Prediction

actor Student
boundary ":DashboardPage"              as UI
control  ":DashboardCubit"             as CB
control  ":SupabaseRemoteDataSource"   as SRC
control  ":PredictionSettingsRepository" as PSR
control  ":PredictionService"          as PS
entity   "student"                     as T_STU
entity   "lecturecourseoffering"       as T_LCO
entity   "evaluationsheet"             as T_EVAL
control  ":PredictionAPI /predict-mode" as API

Student -> UI         : open dashboard
UI -> CB              : load()
CB -> T_STU           : get profile
T_STU --> CB          : profile
CB -> T_LCO           : list enrolled courses
T_LCO --> CB          : courses[]
CB -> T_EVAL          : evaluations for studentId
T_EVAL --> CB         : rows

loop for each course
  alt finalexam / totalgrade present
    CB -> CB          : use actual — skip prediction
  else
    alt facultyId present
      CB -> PSR       : getConfigForFaculty(facultyId, hasLab)
      PSR --> CB      : config (Mode 3)
    else
      CB -> CB        : choose Mode 1 (lab) / 2 (no lab)
    end
    CB -> PS          : predictCourseFromEvaluation(eval, mode, config)
    PS -> API         : POST /predict-mode
    API --> PS        : {predicted_final, predicted_course_total, course_max}
    PS --> CB         : PredictionResult (clamped >= current)
    CB -> CB          : attach predicted_* to course
  end
end

CB --> UI             : Dashboard state
UI --> Student        : courses, current %, predicted %, letters
@enduml
```

---

## 12. Past Sessions list + Export PDF / Excel

```plantuml
@startuml seq_12_past_sessions
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 12 — Past Sessions + Export

actor Doctor
boundary ":PastSessionScreen"          as UI
control  ":PastSessionsDataSource"     as DS
control  ":OfflinePastSessionsService" as OPS
control  ":PdfGenerationService"       as PDF
entity   "lectureinstance"             as T_LI
entity   "sectioninstance"             as T_SI
entity   "lectureattendance"           as T_LA
entity   "sectionattendance"           as T_SA
database ":cached_sessions\ncached_attendance_records\n(SQLCipher)" as C

Doctor -> UI         : open past sessions
UI -> DS             : fetchSessions(limit 60, date<today)
alt online
  DS -> T_LI         : select instances
  T_LI --> DS        : rows
  DS -> T_SI         : select section instances
  T_SI --> DS        : rows
  DS -> T_LA         : select in (instanceIds) — one call, no N+1
  T_LA --> DS        : counts map
  DS -> T_SA         : select in (instanceIds)
  T_SA --> DS        : counts map
  DS -> OPS          : cache
  OPS -> C           : write
else offline
  DS -> OPS          : read cache
  OPS -> C           : select
  C --> OPS          : rows
  OPS --> DS         : rows
end
DS --> UI            : session list + attendee counts
UI --> Doctor        : list

Doctor -> UI         : pick session → Export PDF
UI -> PDF            : generateAttendanceReport(session)
PDF --> UI           : Uint8List bytes
UI -> PDF            : sharePdf(bytes, filename)
PDF --> Doctor       : share sheet
@enduml
```

---

## 13. GPA Calculator (local encrypted DB)

```plantuml
@startuml seq_13_gpa
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 13 — GPA Calculator (offline)

actor Student
boundary ":GpaCalcView"      as UI
control  ":GpaCubit"         as CB
control  ":LocalDb"          as DB
entity   "semester (local)"  as T_SEM
entity   "course (local)"    as T_CRS
database ":SecureStorage\ndb_key_general_local" as SS

Student -> UI      : open GPA calculator
UI -> CB           : loadAll()
CB -> DB           : loadAllSemestersWithCourses()
DB -> SS           : getOrCreateDbKey(general_local)
SS --> DB          : key
DB -> T_SEM        : select all
T_SEM --> DB       : rows
DB -> T_CRS        : select by semesterId
T_CRS --> DB       : rows
DB --> CB          : List<Semester with courses>
CB --> UI          : state

Student -> UI      : add semester / add course / edit grade
UI -> CB           : save(...)
alt new
  CB -> DB         : insertSemester / insertCourse
else existing
  CB -> DB         : updateSemester / updateCourse
end
DB -> T_SEM        : insert/update
DB -> T_CRS        : insert/update
DB --> CB          : ok
CB -> CB           : gpa = Σ(credits*points)/Σ(credits)
CB --> UI          : new GPA
@enduml
```

---

## 14. Teacher Statistics Dashboard

```plantuml
@startuml seq_14_statistics
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 14 — Teacher Statistics

actor Doctor
boundary ":StatisticsPage"           as UI
control  ":StatisticsCubit"          as CB
control  ":StatisticsDatasource"     as DS
control  ":InsightsCache"            as IC
entity   "lectureattendance"         as T_LA
entity   "sectionattendance"         as T_SA
entity   "evaluationsheet"           as T_EVAL
database ":cached_insights\n(SQLCipher)" as C

Doctor -> UI       : open Statistics
UI -> CB           : load(courseId or all)
CB -> IC           : read cache (TTL 1h)
alt cache valid
  IC -> C          : select
  C --> IC         : rows
  IC --> CB        : cached metrics
  CB --> UI        : show "cached" banner + data
end
alt online
  CB -> DS         : fetchMetrics()
  DS -> T_LA       : attendance aggregates
  T_LA --> DS      : rows
  DS -> T_SA       : attendance aggregates
  T_SA --> DS      : rows
  DS -> T_EVAL     : grade distribution
  T_EVAL --> DS    : rows
  DS --> CB        : metrics
  CB -> IC         : write cache
  IC -> C          : upsert
  CB --> UI        : charts + at-risk list
else offline
  CB --> UI        : "Showing cached data"
end
@enduml
```

---

## 15. Doctor Alert (Notification + Email)

```plantuml
@startuml seq_15_doctor_alert
skinparam shadowing false
skinparam sequenceArrowThickness 1.2
skinparam defaultFontName "Segoe UI"
title Sequence 15 — Doctor Alert (mobile + email)

participant ":CallerService"         as SRC
control  ":DoctorAlertService"       as DAS
control  ":AppNotificationService"   as NS
control  ":EmailService"             as ES
control  ":AuthService"               as AUTH
entity   "faculty"                   as T_FAC
entity   "ta"                        as T_TA
actor Doctor

SRC -> DAS       : sendAlert(id, title, body, subject, html)
DAS -> NS        : showSimple(id, title, body)
NS --> Doctor    : device notification

DAS -> AUTH      : getLoginData()
AUTH --> DAS     : {email?, role, facultyId, taId}

alt login has email
  DAS -> DAS     : use that email
else role=faculty
  DAS -> T_FAC   : select email where facultysnn=?
  T_FAC --> DAS  : email
else role=ta
  DAS -> T_TA    : select email where tasnn=?
  T_TA --> DAS   : email
else
  DAS --> SRC    : mobile only (no email resolved)
end

DAS -> ES        : sendNotificationEmail(email, subject, html)
ES --> Doctor    : email delivered
@enduml
```

---

## How to render

### One-click online
1. Copy any `@startuml … @enduml` block.
2. Paste at <https://www.plantuml.com/plantuml/uml>.
3. Export PNG / SVG / PDF.

### VS Code / Cursor
- Install extension `jebbs.plantuml`.
- Save block as `seq_XX.puml` → `Alt+D` preview → export menu.

### CLI

```bash
java -jar plantuml.jar -tpng  seq_XX.puml
java -jar plantuml.jar -tsvg  seq_XX.puml
java -jar plantuml.jar -tpdf  seq_XX.puml
```

---

## Tables coverage matrix

| Table | Used in sequences |
|-------|--------------------|
| `student` | 1, 3, 11 |
| `faculty` | 1, 15 |
| `ta` | 1, 15 |
| `user_credentials` | 1, 2 |
| `lecturecourseoffering` | 7, 8, 11 |
| `sectionta` | 7 |
| `lectureenrollment` | 5, 7, 8, 9 |
| `sectionenrollment` | 5, 7 |
| `lectureinstance` | 5, 6, 7, 12 |
| `sectioninstance` | 5, 7, 12 |
| `lectureattendance` | 5, 6, 7, 12, 14 |
| `sectionattendance` | 5, 7, 12, 14 |
| `evaluationsheet` | 8, 9, 11, 14 |
| Local SQLCipher (`pending_*`, `cached_*`, GPA) | 5, 7, 8, 9, 12, 13, 14 |
| Secure Storage | 1, 3, 4, 13 |

Every screen + controller + database table touched by the app now has a
sequence diagram documenting its interaction.
