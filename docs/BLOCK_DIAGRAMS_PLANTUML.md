# Block Diagrams — ClassTrack (PlantUML)

PlantUML versions of every block diagram for the project. Use these when you
need **printable / exportable** diagrams for reports, defense slides, or PDFs.

Each block below is a self-contained `@startuml ... @enduml` snippet you can
paste into:

- [plantuml.com/plantuml](https://www.plantuml.com/plantuml) (online)
- VS Code / Cursor extension `jebbs.plantuml`
- `plantuml <file>.puml` CLI (outputs PNG/SVG/PDF)

Contents:

1. System overview
2. Grade Prediction model (end-to-end)
3. Prediction API internal pipeline
4. Mode-3 realtime update (sequence)
5. Face Recognition model
6. Offline Face fallback
7. QR rotating token generation
8. QR scan & validation pipeline
9. QR slot validity window
10. Authentication & Session model
11. Offline & Sync model
12. Data / Storage layer
13. Security layers (defense-in-depth)

---

## 1. System overview

```plantuml
@startuml system_overview
skinparam componentStyle rectangle
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
skinparam rectangle {
  BackgroundColor #F8FAFC
  BorderColor #334155
}
title ClassTrack - System Overview

package "Flutter App (Android)" as Client {
  rectangle "UI Screens\n(Student / Teacher)" as UI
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

UI --> BLOC
BLOC --> REPO
REPO --> LOCAL : read/write
REPO --> SB    : HTTPS + Pinned
REPO --> PRED  : HTTPS + Pinned
REPO --> FACE  : HTTPS + Pinned
REPO --> EMAIL

SB ..> BLOC   : realtime broadcast
LOCAL ..> SB  : sync when online
@enduml
```

---

## 2. Grade Prediction model (end-to-end)

```plantuml
@startuml prediction_e2e
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Grade Prediction - End-to-End Pipeline

start
:Read evaluationsheet\nfrom Supabase;
if (finalexam or totalgrade exists?) then (yes)
  :Skip prediction\nshow actual grade;
  stop
else (no)
endif

:Build feature vector\n- attendance 0..10\n- assignments 0..5\n- quizzes 0..5\n- practical 0..10\n- midterm 0..20;

if (facultyId present?) then (yes)
  :Mode 3 - Doctor custom weights;
  :PredictionSettingsRepository
  .getConfigForFaculty(facultyId, hasLab);
  if (session cache?) then (yes)
    :use cached config;
  else (no)
    if (ephemeral mode?) then (yes)
      :GET /mode3-template
      from backend RAM;
    else (no)
      :use defaults
      (noLab / withLab);
    endif
  endif
else (no)
  if (hasLab?) then (yes)
    :Mode 1 - fixed with practical;
  else (no)
    :Mode 2 - fixed without practical;
  endif
endif

:PredictionService
.predictCourseFromEvaluation();
:POST /predict-mode\n(features + mode + config);
:Receive PredictionResult
(predicted_final,
predicted_course_total,
course_max);

:Clamp predicted >= current;
:Attach to course
- predicted_exam_score
- predicted_exam_max
- predicted_course_percentage;
:Render UI: current % + letter,
predicted % + letter;
stop
@enduml
```

---

## 3. Prediction API internal pipeline (server)

```plantuml
@startuml prediction_server
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Prediction API - Server Internal Pipeline

start
:POST /predict-mode
(JSON body);
:Validate + Bearer auth;
switch (mode?)
case (1)
  :Weights: with-lab fixed;
case (2)
  :Weights: no-lab fixed;
case (3)
  :Load doctor template
  (faculty_id, has_lab);
endswitch

:Normalize features;
:Run regression model
(grades_model_backup.pkl);
:Compute
- predicted_final_exam
- predicted_course_total
- letter grade / confidence;
:Return JSON response;
stop
@enduml
```

---

## 4. Mode-3 realtime update (sequence)

```plantuml
@startuml mode3_realtime
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Mode 3 - Doctor Saves Weights (Realtime)

actor Doctor
participant "Prediction\nSettings Screen" as TS
participant "PredictionSettings\nRepository" as Repo
participant "Prediction API" as API
participant "Supabase\nRealtime" as RT
participant "Student\nDashboardCubit" as Stu

Doctor -> TS : edit weights, Save
TS -> Repo : saveWeightsNoLab / WithLab(config)
Repo -> API : POST /mode3-template
API --> Repo : 200 OK (stored in backend RAM)
Repo -> RT : broadcast\nmode3_templates_broadcast:<facultyId>
RT --> Stu : event received
Stu -> Repo : getConfigForFaculty(facultyId, hasLab)
Repo --> Stu : new config
Stu -> API : POST /predict-mode (mode=3)
API --> Stu : updated prediction
Stu -> Stu : refresh dashboard UI
@enduml
```

---

## 5. Face Recognition model

```plantuml
@startuml face_model
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Face Recognition - Registration + Verification

partition "Registration (one-time)" {
  start
  :Camera preview;
  :ML Kit FaceDetector;
  if (pose = Front / L / R / Up / Down?) then (yes)
    :Capture 5 images;
    :FaceEmbeddingService
    (TFLite model);
    :Embedding vector
    float[128 or 192];
    :Save to SharedPreferences
    face_embedding_<id>;
    :Set student.face_registered_semester;
    stop
  else (no)
    :Retry pose;
    stop
  endif
}

partition "Verification (login / pre-scan)" {
  start
  :Camera stream;
  :Liveness challenge
  SMILE / BLINK / TURN;
  if (challenge passed?) then (yes)
    :Stop image stream;
    :takePicture;
    :Compute embedding;
    :Cosine similarity vs saved;
    if (sim >= threshold 0.55..0.85?) then (yes)
      :Local match OK;
      stop
    else (no)
      :Online Face API fallback;
      if (server match?) then (yes)
        :Verified;
        stop
      else (no)
        :Reject;
        stop
      endif
    endif
  else (no)
    :Reject;
    stop
  endif
}
@enduml
```

---

## 6. Offline Face fallback

```plantuml
@startuml face_offline
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Face - Offline Fallback Decision

start
:User opens
Verify-then-Scan;
if (online?) then (yes)
  :FaceVerificationScreen
  (local + server);
else (no)
  if (local embedding exists?) then (yes)
    :OfflineFaceAttendanceScreen;
  else (no)
    :Dialog: register first;
    stop
  endif
endif
:Success -> ScanQRScreen;
stop
@enduml
```

---

## 7. QR rotating token generation

```plantuml
@startuml qr_token_gen
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title QR Rotating Token - Teacher Side

rectangle "sessionId (UUID)" as S
rectangle "UTC unix_seconds" as CLK
rectangle "slotIndex = seconds / 10" as SLOT
rectangle "QrTokenService" as T
rectangle "token = sessionId | slotIndex" as TOK
rectangle "QrImageView\nErrorCorrection H\nlogo 16%" as QR
rectangle "1s UI timer" as TIMER

S -> T
CLK -> SLOT
SLOT -> T
T -> TOK
TOK -> QR
TIMER -> TOK : refresh
@enduml
```

---

## 8. QR scan & validation pipeline

```plantuml
@startuml qr_scan
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title QR Scan - Student Pipeline

start
:Open ScanQRScreen;
:Request camera permission;
if (granted?) then (no)
  :Guide to settings;
  stop
else (yes)
endif

:Start MobileScanner 1920x1080;
if (start OK?) then (no)
  :Fallback to default resolution;
endif

:BarcodeCapture stream;
:Pick best candidate
(contains "|" and passes extract);

if (QrTokenService.extractSessionId OK?) then (yes)
  :sessionId OK;
else (no)
  :Fallback: split on last "|",
  sessionId only
  (defer to server);
  :sessionId OK;
endif

:AttendanceRepository.markAttendance;
if (online?) then (yes)
  :Supabase RPC mark_attendance;
  if (server result?) then (success)
    :Show success;
    stop
  elseif (business error) then (nope)
    :Show user message
    - not enrolled
    - expired
    - duplicate;
    stop
  else (network error)
    :Queue in OfflineStorageService;
  endif
else (no)
  :Queue in OfflineStorageService;
endif

:Sync on reconnect
via ConnectivityService;
stop
@enduml
```

---

## 9. QR slot validity window

```plantuml
@startuml qr_slots
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title QR Token - Slot Validity Window (10s slots)

rectangle "... older than past-6\n==> REJECT" as OLD #FCA5A5
rectangle "past-6" as P6
rectangle "past-1" as P1
rectangle "current slot" as CUR #86EFAC
rectangle "future+1" as F1
rectangle "future+3" as F3
rectangle "... newer than future+3\n==> REJECT" as NEW #FCA5A5

OLD -> P6
P6 -> P1
P1 -> CUR
CUR -> F1
F1 -> F3
F3 -> NEW

note bottom of CUR
  Accepted: currentSlot - gracePastSlots (6)
            to currentSlot + graceFutureSlots (3)
end note
@enduml
```

---

## 10. Authentication & Session model

```plantuml
@startuml auth_flow
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Authentication & Session

start
:Login Screen;
if (input is email or ID?) then (email)
  :Query user_credentials by email;
else (ID)
  :Normalize digits,
  tolerant query over
  student / faculty / ta;
endif

:Fetch role row limit 2;
if (exactly 1 row?) then (no)
  :Reject: Invalid credentials;
  stop
else (yes)
endif

if (bcrypt hash?) then (yes)
  :BCrypt.checkpw;
else (no, plaintext)
  :Compare + upgrade to bcrypt;
endif

if (biometric available?) then (yes)
  :LocalAuth prompt;
endif

if (face registered?) then (yes)
  :FaceVerificationScreen;
endif

:AuthService.loginSuccess;
:SecureStorage: session + sliding 4h;
:AuthWrapper routes to
StudentView or TeacherView;

if (sensitive action?
e.g. grade submit) then (yes)
  if (within 15 min window?) then (yes)
    :Allow;
  else (no)
    :Re-prompt password / face;
  endif
endif
stop
@enduml
```

---

## 11. Offline & Sync model

```plantuml
@startuml offline_sync
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Offline Queue & Sync

package "On-device stores (per feature)" {
  database "pending_attendance\nSQLCipher" as A1
  database "pending_grades\nSQLCipher" as A2
  database "cached_sessions\ncached_attendance\nSQLCipher" as A3
  database "cached_students\ncached_courses" as A4
  database "Secure Storage\nembeddings / keys" as A5
}

rectangle "ConnectivityService\nStream<online>" as CS

rectangle "User action" as UI
UI --> CS : check
CS -> SRV : online
CS -> A1 : offline -> queue
CS -> A2 : offline -> queue

rectangle "Supabase call" as SRV
SRV --> UI : result

note right of SRV
  success       -> done
  business err  -> show msg (no queue)
  network err   -> queue
end note

rectangle "Sync Worker" as SYNC
CS ..> SYNC : online event
SYNC --> A1 : drain
SYNC --> A2 : drain
SYNC --> SRV : retry
@enduml
```

---

## 12. Data / Storage layer

```plantuml
@startuml storage_layer
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Data / Storage Layer

package "Flutter app" {
  rectangle "Repositories" as RC
  rectangle "SecureStorageService" as SSS
  database "Attendance DB\nSQLCipher" as DBA
  database "Grades DB\nSQLCipher" as DBG
  database "Sessions DB\nSQLCipher" as DBS
  database "General Local DB\nSQLCipher" as DBL
  rectangle "SharedPreferences\n(non-sensitive)" as PREFS
}

database "EncryptedSharedPreferences\n(Android Keystore)" as KSTORE
RC --> SSS
RC --> DBA
RC --> DBG
RC --> DBS
RC --> DBL
RC --> PREFS
SSS --> KSTORE

rectangle "db_key_attendance_offline" as K1
rectangle "db_key_grades_offline" as K2
rectangle "db_key_offline_session" as K3
rectangle "db_key_general_local" as K4
rectangle "session token, creds" as K5
KSTORE --> K1
KSTORE --> K2
KSTORE --> K3
KSTORE --> K4
KSTORE --> K5

rectangle "HTTP clients + cert pinning" as NET
database "Supabase" as SBN
rectangle "Prediction API" as PAPI
rectangle "Face API" as FAPI
RC --> NET
NET --> SBN
NET --> PAPI
NET --> FAPI
@enduml
```

---

## 13. Security layers (defense-in-depth)

```plantuml
@startuml security_layers
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
title Security - Defense in Depth

rectangle "Startup Hardening (SecurityGuard)" as L1 {
  rectangle "HTTPS only" as L1a
  rectangle "Host allowlist" as L1b
  rectangle "Cert pinning SHA-256" as L1c
  rectangle "Root / emulator / hook detect" as L1d
}

rectangle "Auth" as L2 {
  rectangle "bcrypt passwords" as L2a
  rectangle "single-row login\n_singleOrNullSecure" as L2b
  rectangle "Sliding 4h session" as L2c
  rectangle "15-min sensitive window" as L2d
  rectangle "Biometric + Face gate" as L2e
}

rectangle "At-rest encryption" as L3 {
  rectangle "SecureStorage\nEncryptedSharedPrefs" as L3a
  rectangle "SQLCipher per-DB keys" as L3b
  rectangle "Embeddings only local" as L3c
}

rectangle "In-transit" as L4 {
  rectangle "TLS + Pinning" as L4a
  rectangle "Bearer tokens for APIs" as L4b
}

rectangle "App logic defenses" as L5 {
  rectangle "QR rotating token +\nserver authority" as L5a
  rectangle "Face enrollment lock\nface_registered_semester" as L5b
  rectangle "Duplicate-mark\nprevention on server" as L5c
  rectangle "Role-gated screens" as L5d
}

rectangle "Observability hygiene" as L6 {
  rectangle "SecureLogger redaction\nemails / tokens / IDs" as L6a
  rectangle "ErrorMessages.toUserMessage\n(no raw errors)" as L6b
}

L1 -down-> L2
L2 -down-> L3
L3 -down-> L4
L4 -down-> L5
L5 -down-> L6
@enduml
```

---

## How to export to PNG / SVG / PDF

### Option 1 - Online

1. Copy any `@startuml ... @enduml` block.
2. Paste into <https://www.plantuml.com/plantuml/uml>.
3. Choose PNG / SVG / PDF from the toolbar.

### Option 2 - VS Code / Cursor extension

1. Install `jebbs.plantuml`.
2. Create a file ending in `.puml` with the diagram contents.
3. `Alt+D` to preview, `Ctrl+Shift+P -> PlantUML: Export Current Diagram`.

### Option 3 - CLI

```bash
# requires java + plantuml.jar
java -jar plantuml.jar -tpng diagram.puml
java -jar plantuml.jar -tsvg diagram.puml
java -jar plantuml.jar -tpdf diagram.puml
```

---

## Related diagrams

- Mermaid versions of the same diagrams (better for GitHub view):
  `BLOCK_DIAGRAMS.md`
- Source-code mapping: `FEATURES_AND_CODE_OVERVIEW.md` §14
- Security depth notes: `SECURITY_BASELINE.md`, `LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md`
- Prediction details: `PREDICTION.md`, `PREDICTION_OVERVIEW_AND_EXAMPLES.md`
