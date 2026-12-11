# System Flow & Integrations — ClassTrack

This single document gives you:

1. A **text walkthrough** of the full system flow (end-to-end).
2. A **dedicated block diagram for every AI / ML model** used in the app.
3. **One comprehensive figure** for the whole system (big-picture block
   diagram).
4. An explicit **integrations catalogue** (every external service, SDK,
   and internal bridge).

All diagrams are PlantUML so you can export them to PNG / SVG / PDF.

---

## 1. Full end-to-end system flow (narrative)

### 1.1 App boot
1. `lib/main.dart` initializes:
   - `AppStorageService` (SharedPreferences)
   - `SecureStorageService` (`FlutterSecureStorage` + Android Keystore)
   - `SupabaseManager` (Postgres + Auth + Realtime + Storage)
   - `AppNotificationService` (Android/iOS local notifications)
2. `SecurityGuard.runStartupChecks`:
   - HTTPS-only, allowlist hosts, cert pinning (SHA-256).
   - Root/emulator/hook detection in release builds.
3. `SecureLogger.installGlobalDebugPrint` — redacts emails / tokens / IDs.

### 1.2 Authentication
4. `AuthWrapper` reads sliding 4h session from SecureStorage → routes to
   `WelcomeScreen`, `StudentView`, or `TeacherView`.
5. Login supports **email or ID** (with tolerant digit matching).
   `_singleOrNullSecure` blocks ambiguous duplicates.
6. BCrypt verifies the password; legacy plaintext is upgraded on the fly.
7. Biometric + Face gate (if enrolled) → session written → navigation.

### 1.3 Student path
8. Student dashboard loads profile + courses + evaluations from Supabase.
9. For every course:
   - If `totalgrade`/`finalexam` set → show actual.
   - Otherwise: call **Prediction AI** (Mode 1/2/3) via `/predict-mode`.
10. Student can open Scan QR → Face Verification (liveness + TFLite
    embedding match, with online fallback) → Scan.
11. On scan, `QrTokenService` validates slot (grace window), or defers
    validation to the server via `supabase_remote_data_source.markAttendance`.
12. If offline, attendance enters `pending_attendance` (SQLCipher DB) and
    syncs when the device goes back online.

### 1.4 Teacher path
13. Teacher dashboard shows today's courses, active sessions, at-risk
    students (cached for 1h via `InsightsCache`).
14. Manual Attendance / Manual Grades write directly to Supabase or
    queue locally (SQLCipher) when offline.
15. Live Attendance renders a rotating QR (10s slots, `sessionId|slot`,
    error-correction H, logo 16%) and polls live attendance records.
16. Excel bulk grade upload validates rows against
    `lectureenrollment` + grade ranges before upsert to `evaluationsheet`.
17. Prediction Settings screen (Mode 3) saves doctor weights to backend
    RAM and broadcasts via Supabase Realtime so student dashboards
    immediately re-predict.

### 1.5 Alerts, PDFs, Email
18. `DoctorAlertService` triggers a local notification and a branded HTML
    email (via SendGrid / Supabase Edge / simulation).
19. `PdfGenerationService` generates PDF/Excel reports; `printing` +
    native share handle distribution.

### 1.6 Background
20. `ConnectivityService` listens to network changes → triggers
    `syncPendingAttendance` / `syncPendingGrades` drains.
21. All inter-device events (Mode-3 weight changes, new sessions) flow
    through **Supabase Realtime broadcast channels**.

---

## 2. AI / ML Models — Block Diagrams

The app uses **two AI systems**:

- **A) Grade Prediction Model** (tabular regression, server-side).
- **B) Face Recognition Model** (deep embedding, runs on-device + backup
  server model).

### 2.1 Grade Prediction — Block Diagram

```plantuml
@startuml ai_prediction_block
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
skinparam rectangle {
  BackgroundColor #F8FAFC
  BorderColor #334155
}
skinparam database {
  BackgroundColor #FEF3C7
  BorderColor #B45309
}
title AI 1 — Grade Prediction Model

package "Data Source" {
  database "evaluationsheet\n(Supabase)" as EV
}

package "Flutter Client" {
  rectangle "DashboardCubit" as DC
  rectangle "Feature Builder\n- attendance 0..10\n- assignments 0..5\n- quizzes 0..5\n- practical 0..10\n- midterm 0..20" as FB
  rectangle "PredictionSettingsRepository\n(Mode 3 weights)" as PSR
  rectangle "PredictionService\n(HTTP client)" as PS
}

package "Prediction API (Python, Render)" {
  rectangle "Auth + Validate\n(Bearer)" as AU
  rectangle "Mode Selector\n1 | 2 | 3" as MS
  rectangle "Feature Normalizer" as FN
  rectangle "Trained Regression Model\n(grades_model_backup.pkl)" as ML
  rectangle "Scoring\n- predicted_final\n- predicted_course_total\n- letter + confidence" as SC
  database  "Doctor templates\n(RAM, keyed by\nfaculty_id + has_lab)" as TPL
}

package "Output to UI" {
  rectangle "PredictionResult\nclamped >= current" as PR
  rectangle "Dashboard / Course Card\ncurrent % + letter\npredicted % + letter" as UI
}

EV --> DC : read per course
DC --> FB : compose features
DC --> PSR : config (Mode 3)
PSR --> TPL : GET /mode3-template
FB --> PS
PSR --> PS
PS --> AU : POST /predict-mode
AU --> MS
MS --> FN
MS --> TPL : mode=3 -> load template
FN --> ML
ML --> SC
SC --> PS : JSON response
PS --> PR
PR --> UI
@enduml
```

**Model characteristics**

| Aspect | Value |
|--------|-------|
| Family | Regression (gradient boosting / tree ensemble) |
| Artifact | `backups/grades_model_backup.pkl` (pickled scikit-learn) |
| Input features | 5 numeric (attendance, assignments, quizzes, practical, midterm) |
| Output | `predicted_final`, `predicted_course_total`, `course_max` |
| Modes | 1 (with lab fixed) / 2 (no lab fixed) / 3 (doctor custom weights) |
| Runtime | Python API on Render (HTTPS, cert-pinned) |
| Client cache | Session cache + Supabase Realtime broadcast for updates |
| Metrics | See `model_accuracy_report.txt`, `training_report.txt` |

### 2.2 Face Recognition — Block Diagram

```plantuml
@startuml ai_face_block
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
skinparam rectangle {
  BackgroundColor #F8FAFC
  BorderColor #334155
}
skinparam database {
  BackgroundColor #FEF3C7
  BorderColor #B45309
}
title AI 2 — Face Recognition Model

package "Capture Pipeline (on-device)" {
  rectangle "Camera Controller\n(camera plugin)" as CAM
  rectangle "ML Kit FaceDetector\n(pose + landmarks)" as MLK
  rectangle "Liveness Challenge\nSMILE / BLINK / TURN" as LIV
  rectangle "Image Preprocess\n(crop, align, resize 160x160)" as PP
}

package "Embedding Model (on-device)" {
  rectangle "TFLite FaceNet-like\n(float32 or int8)" as TF
  rectangle "Embedding vector\nfloat[128 or 192]" as EMB
}

package "Matcher (on-device)" {
  rectangle "Cosine Similarity\nthreshold 0.55..0.85" as COS
  database  "SharedPreferences\nface_embedding_<studentId>" as SP
}

package "Online Fallback" {
  rectangle "FaceRecognitionAPI\n(Render, Bearer)" as FAPI
}

package "Server flag" {
  database "student\nface_registered_semester" as T_STU
}

CAM --> MLK
MLK --> LIV : pose/blink/smile cues
LIV --> PP : approved frame
PP  --> TF
TF  --> EMB

' Registration path
EMB ..> SP : save once (enrollment)
EMB ..> T_STU : set lock flag

' Verification path
EMB --> COS
SP  --> COS
COS --> FAPI : if local fails
FAPI --> COS : match / reject
@enduml
```

**Model characteristics**

| Aspect | Value |
|--------|-------|
| Detector | Google ML Kit `FaceDetector` (pose/contours) |
| Embedder | TFLite model (`FaceEmbeddingService`), FaceNet-style |
| Embedding dim | 128 or 192 (float) |
| Matcher | Cosine similarity, threshold tunable (0.55–0.85) |
| Liveness | Active: SMILE / BLINK / TURN-LEFT / TURN-RIGHT |
| Storage | `SharedPreferences: face_embedding_<studentId>` |
| Lock | Server column `student.face_registered_semester` prevents re-enroll |
| Fallback | `FaceRecognitionAPI /verify` (cert-pinned, bearer) |

---

## 3. One Figure — Full System Block Diagram

> This is the "big picture" block diagram of the entire application —
> client components, AI models, backend services, databases, and all
> integrations, in a single figure.

```plantuml
@startuml full_system_block
skinparam shadowing false
skinparam defaultFontName "Segoe UI"
skinparam rectangle {
  BackgroundColor #F8FAFC
  BorderColor #334155
  RoundCorner 8
}
skinparam database {
  BackgroundColor #FEF3C7
  BorderColor #B45309
}
skinparam cloud {
  BackgroundColor #E0F2FE
  BorderColor #0369A1
}
skinparam package {
  BackgroundColor #F1F5F9
  BorderColor #475569
}
title ClassTrack — Full System Block Diagram (one figure)

actor Student
actor Doctor
actor TA

package "Flutter App (Android)" as APP {

  package "Presentation (UI)" as P_UI {
    rectangle "Student Screens\nDashboard / Scan / Profile / GPA" as S_UI
    rectangle "Teacher Screens\nDashboard / Attendance / Grades /\nLive QR / Past / Statistics / Students" as T_UI
    rectangle "Auth Screens\nLogin / Onboarding / Welcome /\nForgot Password" as A_UI
    rectangle "Shared Widgets\nSkeletons / Offline banner /\nAnimations" as W_UI
  }

  package "State Management\n(Cubits / BLoCs)" as P_STATE {
    rectangle "DashboardCubit\nGpaCubit\nAttendanceCubit\nProfileCubit\nSearchCubit" as C_STU
    rectangle "TeacherDashboardCubit\nLiveAttendanceCubit\nAttendanceBloc\nGradeEntryCubit\nStudentsBloc\nTACubit\nStatisticsCubit" as C_T
    rectangle "AuthService\nLoginHandler\nPasswordResetHandler" as C_A
  }

  package "Repositories / Services" as P_REPO {
    rectangle "AttendanceRepositoryImpl\nStudentRepositoryImpl\nLiveAttendanceRepository\nGradeRepository\nFacultyRepository\nStudentRepository\nPredictionSettingsRepository" as R1
    rectangle "PredictionService\nFaceEmbeddingService\nQrTokenService\nQrInstanceService\nPdfGenerationService\nEmailService / OTPEmailSender\nDoctorAlertService\nAppNotificationService\nStatisticsService" as R2
  }

  package "Security / Core" as P_SEC {
    rectangle "SecurityGuard\nSecureLogger\nSecureStorageService\nErrorMessages" as SEC
    rectangle "SupabaseManager\nHttpOverrides (pinning)\nThemeManager\nAppRouter" as CORE
  }

  package "Local Storage (SQLCipher + Keystore)" as P_DB {
    database "pending_attendance" as LDB1
    database "pending_grades"     as LDB2
    database "cached_sessions /\ncached_attendance_records" as LDB3
    database "cached_students /\ncached_courses / cached_insights" as LDB4
    database "local GPA\n(semester, course)" as LDB5
    database "SecureStorage\n(Android Keystore)\n- db_key_*\n- session, creds\n- face_embedding_<id>" as KS
  }

  package "AI On-Device" as P_AI {
    rectangle "TFLite Face Embedder" as AIFE
    rectangle "ML Kit FaceDetector"  as AIMLK
  }
}

cloud "Supabase\n(Postgres + Auth + Realtime + Storage)" as SB {
  database "student / faculty / ta /\nuser_credentials" as T_ID
  database "course / lecturecourseoffering /\nsectionta" as T_CRS
  database "lectureenrollment /\nsectionenrollment" as T_ENR
  database "lectureinstance /\nsectioninstance" as T_INST
  database "lectureattendance /\nsectionattendance" as T_ATT
  database "evaluationsheet" as T_EVAL
  rectangle "Edge Functions\nsend-otp-email / send-email" as EDGE
  rectangle "Realtime channels\nmode3_templates_broadcast:<facultyId>\nlive attendance updates" as RT
}

cloud "Prediction API\n(Python, Render)" as PAPI {
  rectangle "/predict-mode" as P1
  rectangle "/mode3-template (RAM)" as P2
  database "grades_model_backup.pkl" as PMODEL
}

cloud "Face Recognition API\n(Render)" as FAPI {
  rectangle "/verify (fallback)" as F1
}

cloud "Email Providers" as MAIL {
  rectangle "SendGrid HTTP" as MG1
  rectangle "Resend / Mailgun / SMTP\nvia Supabase Edge" as MG2
}

cloud "Platform services" as PLAT {
  rectangle "Camera / Permissions" as PL1
  rectangle "Local Notifications" as PL2
  rectangle "Printing / Share sheet" as PL3
  rectangle "Biometric (LocalAuth)" as PL4
  rectangle "File Picker / Excel" as PL5
}

' ---------- USERS ----------
Student -down-> S_UI
Doctor  -down-> T_UI
TA      -down-> T_UI
Student -down-> A_UI
Doctor  -down-> A_UI
TA      -down-> A_UI

' ---------- UI to State ----------
S_UI --> C_STU
T_UI --> C_T
A_UI --> C_A

' ---------- State to Repos / Services ----------
C_STU --> R1
C_STU --> R2
C_T   --> R1
C_T   --> R2
C_A   --> R2
C_A   --> SEC

' ---------- Repos to external ----------
R1 -[#0369A1]-> SB  : HTTPS + Pinned
R2 -[#0369A1]-> PAPI : POST /predict-mode\nGET /mode3-template
R2 -[#0369A1]-> FAPI : POST /verify
R2 -[#B45309]-> MAIL : via config or Edge
R2 --> PLAT : notif / print / share / pick

' ---------- Repos to Local DB ----------
R1 --> LDB1
R1 --> LDB2
R1 --> LDB3
R1 --> LDB4
R1 --> LDB5
R2 --> KS
SEC --> KS

' ---------- Security wrappers ----------
CORE --> SB     : SupabaseManager
CORE --> PAPI   : pinned HTTP
CORE --> FAPI   : pinned HTTP
SEC  --> CORE

' ---------- On-device AI wired to services ----------
R2 --> AIFE : embed()
R2 --> AIMLK : detect faces
AIFE ..> KS : save/load embedding
AIFE ..> FAPI : fallback

' ---------- Supabase internals ----------
T_ID  -[hidden]- T_CRS
T_CRS -[hidden]- T_ENR
T_ENR -[hidden]- T_INST
T_INST -[hidden]- T_ATT
T_ATT -[hidden]- T_EVAL

' ---------- Realtime flows ----------
RT ..> C_STU : Mode-3 weights changed
RT ..> C_T   : live attendance tick
EDGE --> MAIL : send via Resend/SMTP

' ---------- Prediction internals ----------
P1 --> PMODEL
P2 --> PMODEL

' ---------- Sync ----------
LDB1 ..> SB : sync when online
LDB2 ..> SB : sync when online
@enduml
```

---

## 4. Integrations Catalogue

### 4.1 External cloud services

| Integration | Purpose | Where in code | Protocol / Auth |
|-------------|---------|----------------|-----------------|
| **Supabase** | Postgres, Auth, Realtime, Storage | `SupabaseManager`, all datasources | HTTPS + JWT + anon key (pinned) |
| **Prediction API** (Render) | Grade prediction, doctor weight templates | `PredictionService`, `PredictionSettingsRepository` | HTTPS POST + Bearer token (pinned) |
| **Face Recognition API** (Render) | Fallback face verification | `face_recognition_service.dart` | HTTPS POST + Bearer token (pinned) |
| **SendGrid HTTP** | Send OTP / alert emails (client direct) | `OTPEmailSender`, `EmailSender` | HTTPS POST + API key |
| **Supabase Edge Functions** | Server-side email via Resend/Mailgun/SMTP | `send-otp-email`, `send-email` | HTTPS POST + anon JWT |

### 4.2 On-device SDKs / engines

| Integration | Purpose | Package |
|-------------|---------|---------|
| **Google ML Kit FaceDetector** | Face pose, contours, liveness cues | `google_mlkit_face_detection` |
| **TFLite** | FaceNet-style embedding | `tflite_flutter` |
| **MobileScanner** | QR scanning | `mobile_scanner` |
| **QR Image View** | QR generation with logo & error-correction H | `qr_flutter` |
| **Local Notifications** | Device notifications | `flutter_local_notifications` |
| **LocalAuth** | Biometric gate | `local_auth` |
| **Camera / Permissions** | Camera access | `camera`, `permission_handler` |
| **Printing** | Print PDF reports | `printing` |
| **File Picker + Excel** | Excel bulk upload + export | `file_picker`, `excel` |
| **Connectivity Plus** | Network state | `connectivity_plus` |
| **Path Provider** | DB paths | `path_provider` |

### 4.3 Storage integrations

| Integration | Purpose | Key / Path |
|-------------|---------|-----------|
| **FlutterSecureStorage (Android Keystore)** | Session, bcrypt-upgrade cache, DB keys, face embeddings | `StorageKeys.*` |
| **SQLCipher (per-feature DBs)** | Pending attendance/grades, cached sessions/courses, local GPA | `db_key_*` |
| **SharedPreferences** | Non-sensitive user preferences, search cache, theme mode | `app_theme_mode`, cache keys |

### 4.4 Real-time & event integrations

| Channel | Direction | Use |
|---------|-----------|-----|
| `mode3_templates_broadcast:<facultyId>` | Doctor → Students | New Mode-3 weights trigger dashboard recompute |
| Live attendance channel | Students → Teacher | Live QR attendance updates |
| Connectivity stream | OS → App | Trigger sync worker on reconnect |

### 4.5 Security integrations

| Integration | Purpose |
|-------------|---------|
| `http_certificate_pinning` | TLS SHA-256 pin for Supabase / Prediction / Face APIs |
| `SecurityGuard` | Host allowlist, HTTPS enforcement, root/emulator/hook detection |
| `SecureLogger` | Redaction of emails, tokens, long IDs in debug output |
| `ErrorMessages` | Server-error sanitation for UI |
| `bcrypt` | Password hashing (with legacy plaintext upgrade path) |

### 4.6 Export / share integrations

| Integration | Format | Where |
|-------------|--------|-------|
| Printing plugin | PDF print dialog | `PdfGenerationService.printReport` |
| Share sheet | PDF / Excel / CSV | `PdfGenerationService.sharePdf / shareExcel` |
| Excel bulk | `.xlsx` in / `.xlsx` out | `ExcelGradeUploadScreen` + `PdfGenerationService.generateExcelReport` |

---

## 5. Single-figure export tips

The **"Full System Block Diagram"** in §3 is designed to be one
printable page. To get it production-ready:

1. Copy the `@startuml full_system_block … @enduml` block.
2. Paste into <https://www.plantuml.com/plantuml/uml>.
3. Export **SVG** (keeps vectors crisp at any size) or **A3 PDF**.
4. For defense slides, scale the SVG in PowerPoint / Keynote — no
   quality loss.

Alternative: set `skinparam dpi 200` in the diagram if you only need
PNG output and want higher DPI.

---

## 6. Related documents

- System features & source file map: `FEATURES_AND_CODE_OVERVIEW.md`
- Per-module deep dives: `MODULES_REFERENCE.md`
- Sequence diagrams (BCE / doctor style): `SEQUENCE_DIAGRAMS.md`
- Flowcharts (Mermaid / PlantUML): `BLOCK_DIAGRAMS.md`, `FLOWCHARTS_PLANTUML.md`
- Prediction deep dive: `PREDICTION.md`
- Security deep dive: `SECURITY_BASELINE.md`, `LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md`
- Database: `DATABASE_SCHEMA_ANALYSIS.md`
