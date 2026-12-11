# Flowcharts — ClassTrack (PlantUML)

One-to-one PlantUML conversion of every flowchart in `BLOCK_DIAGRAMS.md`.
Section numbering matches the Mermaid original so you can open both files
side by side and compare.

Render with any of:

- <https://www.plantuml.com/plantuml> (paste a single `@startuml … @enduml`)
- VS Code / Cursor extension `jebbs.plantuml` (Alt+D preview, export PNG/SVG/PDF)
- CLI: `java -jar plantuml.jar -tpng file.puml`

Contents:

1. System overview
2. Grade Prediction model
   - 2.1 High-level flow
   - 2.2 Prediction API server pipeline
   - 2.3 Mode-3 realtime update (sequence)
3. Face Recognition model
   - 3.1 Registration + verification
   - 3.2 Offline fallback
4. QR Attendance model
   - 4.1 Rotating token generation (Teacher)
   - 4.2 Scan and validation pipeline (Student)
   - 4.3 Token slot validity window
5. Authentication & Session model
6. Offline & Sync model
7. Data / Storage layer
8. Security layers

---

## 1. System overview

```plantuml
@startuml 01_system_overview
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
skinparam rectangle {
  BackgroundColor #F8FAFC
  BorderColor #334155
}
title 1. System Overview

package "Flutter App (Android)" as Client {
  rectangle "UI Screens\nStudent / Teacher" as UI
  rectangle "Cubits & BLoCs" as BLOC
  rectangle "Repositories" as REPO
  database "Local Cache\nSQLCipher + SecureStorage" as LOCAL
}

package "Backend Services" as Backend {
  database "Supabase\nPostgres + Auth + Storage" as SB
  rectangle "Prediction API\n/predict-mode\n/mode3-template" as PRED
  rectangle "Face Recognition API\n(Render)" as FACE
  rectangle "Email / OTP" as EMAIL
}

UI   --> BLOC
BLOC --> REPO
REPO --> LOCAL : read / write
REPO --> SB    : HTTPS + Pinned
REPO --> PRED  : HTTPS + Pinned
REPO --> FACE  : HTTPS + Pinned
REPO --> EMAIL

SB    ..> BLOC : realtime broadcast
LOCAL ..> SB   : sync when online
@enduml
```

---

## 2. Grade Prediction model

### 2.1 High-level flow

```plantuml
@startuml 02_1_prediction_highlevel
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 2.1 Grade Prediction - High-Level Flow

start
:Supabase evaluationsheet\n(read per course);
:DashboardCubit;

if (finalexam or totalgrade exists?) then (Yes)
  :Skip prediction\nshow actual grade;
  stop
else (No)
endif

:Build feature vector
- attendance 0..10
- assignments 0..5
- quizzes 0..5
- practical 0..10
- midterm 0..20;

if (facultyId present?) then (Yes)
  :Mode 3 - Doctor custom weights;
  :PredictionSettingsRepository;
  split
    :Session cache;
  split again
    :GET /mode3-template\n(backend RAM);
  split again
    :Defaults (noLab / withLab);
  end split
else (No)
  if (hasLab?) then (Yes)
    :Mode 1 - with practical (fixed);
  else (No)
    :Mode 2 - without practical (fixed);
  endif
endif

:PredictionService;
:POST /predict-mode;
:Prediction API;
:Model inference;
:Response
- predicted_final
- predicted_course_total
- course_max;

:PredictionResult;
:Clamp: predicted >= current;
:Attach to course
- predicted_exam_score
- predicted_exam_max
- predicted_course_percentage;
:UI: current % + letter\npredicted % + letter;
stop
@enduml
```

### 2.2 Prediction API server pipeline

```plantuml
@startuml 02_2_prediction_server
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 2.2 Prediction API - Server Pipeline

start
:POST /predict-mode\n(JSON body);
:Validate + Bearer auth;

switch (mode?)
case (1)
  :Weights: with-lab fixed;
case (2)
  :Weights: no-lab fixed;
case (3)
  :Load doctor template\n(faculty_id, has_lab);
endswitch

:Normalize features;
:Trained Regression Model\n(grades_model_backup.pkl);
:Compute
- predicted_final_exam
- predicted_course_total
- letter + confidence;
:JSON response;
stop
@enduml
```

### 2.3 Mode-3 realtime update (sequence)

```plantuml
@startuml 02_3_mode3_realtime
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 2.3 Mode 3 - Doctor Saves Weights (Realtime)

actor Doctor
participant "Prediction\nSettings Screen" as TS
participant "PredictionSettings\nRepository"   as Repo
participant "Prediction API"                   as API
participant "Supabase\nRealtime"               as RT
participant "Student\nDashboardCubit"          as Stu

Doctor -> TS   : Edit weights, Save
TS     -> Repo : saveWeightsNoLab / WithLab(config)
Repo   -> API  : POST /mode3-template
API    --> Repo: 200 OK (stored in backend RAM)
Repo   -> RT   : broadcast\nmode3_templates_broadcast:<facultyId>
RT     --> Stu : event received
Stu    -> Repo : getConfigForFaculty(facultyId, hasLab)
Repo   --> Stu : new config
Stu    -> API  : POST /predict-mode (mode=3)
API    --> Stu : updated prediction
Stu    -> Stu  : refresh dashboard UI
@enduml
```

---

## 3. Face Recognition model

### 3.1 Registration + verification

```plantuml
@startuml 03_1_face_reg_verify
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 3.1 Face Recognition - Registration + Verification

partition "Registration (one-time - AddFace)" {
  start
  :Camera preview;
  :ML Kit FaceDetector;
  if (pose = Front / L / R / Up / Down ?) then (Yes)
    :Capture 5 images;
    :FaceEmbeddingService\n(TFLite model);
    :Embedding vector\nfloat[128 or 192];
    fork
      :Save to SharedPreferences\nface_embedding_<id>;
    fork again
      :Set student.face_registered_semester;
    end fork
    stop
  else (No)
    :Retry pose;
    stop
  endif
}

partition "Enrollment Lock Check" {
  start
  if (face_registered_semester set?) then (Yes)
    :Lock AddFace screen\nshow Back only;
    stop
  else (No)
    :Allow verification flow;
  endif
}

partition "Verification (login / pre-scan)" {
  :Camera stream;
  :Liveness challenge\nSMILE / BLINK / TURN;
  if (challenge passed?) then (Yes)
    :Stop image stream;
    :takePicture;
    :Compute embedding;
    :Cosine similarity vs saved;
    if (sim >= threshold 0.55..0.85 ?) then (Yes)
      :Local match OK;
      stop
    else (No)
      :Online Face API fallback;
      if (server match?) then (Yes)
        :Verified;
        stop
      else (No)
        :Reject;
        stop
      endif
    endif
  else (No)
    :Reject;
    stop
  endif
}
@enduml
```

### 3.2 Offline fallback

```plantuml
@startuml 03_2_face_offline
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 3.2 Face - Offline Fallback Decision

start
:User opens\nVerify-then-Scan;
if (online?) then (Yes)
  :FaceVerificationScreen\n(local + server);
  :Success -> ScanQRScreen;
  stop
else (No)
  if (local embedding exists?) then (Yes)
    :OfflineFaceAttendanceScreen;
    :Success -> ScanQRScreen;
    stop
  else (No)
    :Dialog: register first;
    stop
  endif
endif
@enduml
```

---

## 4. QR Attendance model

### 4.1 Rotating token generation (Teacher)

```plantuml
@startuml 04_1_qr_token_gen
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
skinparam rectangle {
  BackgroundColor #F8FAFC
  BorderColor #334155
}
title 4.1 QR Rotating Token - Teacher Side

rectangle "sessionId (UUID)"                as S
rectangle "UTC unix_seconds"                as CLK
rectangle "slotIndex = seconds / 10"        as SLOT
rectangle "QrTokenService"                  as T
rectangle "token = sessionId | slotIndex"   as TOK
rectangle "QrImageView\nErrorCorrection H\nlogo 16%" as QR
rectangle "1s UI timer"                     as TIMER

S     --> T
CLK   --> SLOT
SLOT  --> T
T     --> TOK
TOK   --> QR
TIMER --> TOK : refresh
@enduml
```

### 4.2 Scan and validation pipeline (Student)

```plantuml
@startuml 04_2_qr_scan
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 4.2 QR Scan & Validation (Student)

start
:Open ScanQRScreen;
:Request camera permission;

if (granted?) then (No)
  :Guide to settings;
  stop
else (Yes)
endif

:Start MobileScanner 1920x1080;
if (start OK?) then (No)
  :Fallback to default resolution;
endif

:BarcodeCapture stream;
:Pick best candidate\n(contains "|" and passes extract);

if (QrTokenService.extractSessionId OK?) then (Yes)
  :sessionId OK;
else (No)
  :Fallback: split on last "|"\n(defer time check to server);
  :sessionId OK;
endif

:AttendanceRepository.markAttendance;
if (online?) then (Yes)
  :Supabase RPC mark_attendance;
  switch (server result?)
  case (success)
    :Show success;
    stop
  case (business error)
    :Show user message\n(not enrolled / expired / dup);
    stop
  case (network error)
    :Queue in OfflineStorageService;
  endswitch
else (No)
  :Queue in OfflineStorageService;
endif

:Sync on reconnect\nvia ConnectivityService;
:Retry Supabase RPC;
stop
@enduml
```

### 4.3 Token slot validity window

```plantuml
@startuml 04_3_qr_slots
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 4.3 QR Token - Slot Validity Window (10s slots)

rectangle "... older than past-6\nREJECT" as OLD #FCA5A5
rectangle "past-6"         as P6
rectangle "past-1"         as P1
rectangle "current slot"   as CUR #86EFAC
rectangle "future+1"       as F1
rectangle "future+3"       as F3
rectangle "... newer than future+3\nREJECT" as NEW #FCA5A5

OLD -> P6
P6  -> P1
P1  -> CUR : accept (past grace)
CUR -> F1  : always accept
F1  -> F3  : accept (future grace)
F3  -> NEW

note bottom of CUR
  Accepted window:
  currentSlot - gracePastSlots (6)
  .. currentSlot + graceFutureSlots (3)
end note
@enduml
```

---

## 5. Authentication & Session model

```plantuml
@startuml 05_auth_flow
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 5. Authentication & Session

start
:Login Screen;
if (input is email or ID?) then (Email)
  :Query user_credentials by email;
else (ID)
  :Normalize digits,\ntolerant query over\nstudent / faculty / ta;
endif

:Fetch role row (limit 2);

if (exactly 1 row?) then (No)
  :Reject: Invalid credentials;
  stop
else (Yes)
endif

if (bcrypt hash?) then (Yes)
  :BCrypt.checkpw;
else (No - plaintext)
  :Compare + upgrade to bcrypt;
endif

if (biometric available?) then (Yes)
  :LocalAuth prompt;
endif

if (face registered?) then (Yes)
  :FaceVerificationScreen;
else (No)
  :Skip face gate;
endif

:AuthService.loginSuccess;
:SecureStorage: session + sliding 4h;
:AuthWrapper routes to\nStudentView or TeacherView;

if (sensitive action?\n(e.g. grade submit)) then (Yes)
  if (within 15 min window?) then (Yes)
    :Allow;
    stop
  else (No)
    :Re-prompt password / face;
    stop
  endif
else (No)
  stop
endif
@enduml
```

---

## 6. Offline & Sync model

```plantuml
@startuml 06_offline_sync
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 6. Offline & Sync

package "On-device stores (per feature)" {
  database "pending_attendance\nSQLCipher"           as A1
  database "pending_grades\nSQLCipher"               as A2
  database "cached_sessions\ncached_attendance\nSQLCipher" as A3
  database "cached_students\ncached_courses"         as A4
  database "Secure Storage\nembeddings / keys"       as A5
}

rectangle "ConnectivityService\nStream<online>" as CS
rectangle "User action"     as UI
rectangle "Supabase call"   as SRV
rectangle "Sync Worker"     as SYNC

UI  --> CS  : check
CS  --> SRV : online
CS  --> A1  : offline -> queue
CS  --> A2  : offline -> queue
SRV --> UI  : result

note right of SRV
  success      -> done
  business err -> show msg (no queue)
  network err  -> queue
end note

CS   ..> SYNC : online event
SYNC --> A1   : drain
SYNC --> A2   : drain
SYNC --> SRV  : retry
@enduml
```

---

## 7. Data / Storage layer

```plantuml
@startuml 07_storage_layer
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 7. Data / Storage Layer

package "Flutter app" {
  rectangle "Repositories"             as RC
  rectangle "SecureStorageService"     as SSS
  database  "Attendance DB\nSQLCipher" as DBA
  database  "Grades DB\nSQLCipher"     as DBG
  database  "Sessions DB\nSQLCipher"   as DBS
  database  "General Local DB\nSQLCipher" as DBL
  rectangle "SharedPreferences\n(non-sensitive)" as PREFS
}

database "EncryptedSharedPreferences\n(Android Keystore)" as KSTORE

RC  --> SSS
RC  --> DBA
RC  --> DBG
RC  --> DBS
RC  --> DBL
RC  --> PREFS
SSS --> KSTORE

rectangle "db_key_attendance_offline" as K1
rectangle "db_key_grades_offline"     as K2
rectangle "db_key_offline_session"    as K3
rectangle "db_key_general_local"      as K4
rectangle "session token, creds"      as K5
KSTORE --> K1
KSTORE --> K2
KSTORE --> K3
KSTORE --> K4
KSTORE --> K5

rectangle "HTTP clients + cert pinning" as NET
database  "Supabase"        as SBN
rectangle "Prediction API"  as PAPI
rectangle "Face API"        as FAPI
RC  --> NET
NET --> SBN
NET --> PAPI
NET --> FAPI
@enduml
```

---

## 8. Security layers (defense-in-depth)

```plantuml
@startuml 08_security_layers
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title 8. Security - Defense in Depth

rectangle "Startup Hardening (SecurityGuard)" as L1 {
  rectangle "HTTPS only"                 as L1a
  rectangle "Host allowlist"             as L1b
  rectangle "Cert pinning SHA-256"       as L1c
  rectangle "Root / emulator / hook detect" as L1d
}

rectangle "Auth" as L2 {
  rectangle "bcrypt passwords"                         as L2a
  rectangle "single-row login\n_singleOrNullSecure"    as L2b
  rectangle "Sliding 4h session"                       as L2c
  rectangle "15-min sensitive window"                  as L2d
  rectangle "Biometric + Face gate"                    as L2e
}

rectangle "At-rest encryption" as L3 {
  rectangle "SecureStorage\nEncryptedSharedPrefs" as L3a
  rectangle "SQLCipher per-DB keys"               as L3b
  rectangle "Embeddings only local"               as L3c
}

rectangle "In-transit" as L4 {
  rectangle "TLS + Pinning"              as L4a
  rectangle "Bearer tokens for APIs"     as L4b
}

rectangle "App logic defenses" as L5 {
  rectangle "QR rotating token +\nserver authority"        as L5a
  rectangle "Face enrollment lock\nface_registered_semester" as L5b
  rectangle "Duplicate-mark\nprevention on server"         as L5c
  rectangle "Role-gated screens"                           as L5d
}

rectangle "Observability hygiene" as L6 {
  rectangle "SecureLogger redaction\nemails / tokens / IDs" as L6a
  rectangle "ErrorMessages.toUserMessage\n(no raw errors)"  as L6b
}

L1 -down-> L2
L2 -down-> L3
L3 -down-> L4
L4 -down-> L5
L5 -down-> L6
@enduml
```

---

## 9. Export cheatsheet

### Online

1. Copy any `@startuml … @enduml` block above.
2. Paste at <https://www.plantuml.com/plantuml/uml>.
3. Download PNG / SVG / PDF.

### VS Code / Cursor

1. Install `jebbs.plantuml`.
2. Save a block into `diagram.puml`.
3. `Alt+D` to preview, command palette → `PlantUML: Export Current Diagram`.

### CLI

```bash
java -jar plantuml.jar -tpng  diagram.puml
java -jar plantuml.jar -tsvg  diagram.puml
java -jar plantuml.jar -tpdf  diagram.puml
```

---

## 10. Sibling documents

- Mermaid originals: `BLOCK_DIAGRAMS.md`
- Alt PlantUML set (shorter, reorganized): `BLOCK_DIAGRAMS_PLANTUML.md`
- Feature-to-file map: `FEATURES_AND_CODE_OVERVIEW.md`
- Prediction deep dive: `PREDICTION.md`
- Security deep dive: `SECURITY_BASELINE.md`, `LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md`
