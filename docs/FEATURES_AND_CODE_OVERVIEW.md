# ClassTrack — Complete Features & Code Overview

This document is a single source of truth for the ClassTrack mobile app: every
major feature, where it lives in the code, how it works, and the security /
offline guarantees around it. It complements the existing documents in
`docs/` (architecture, security, prediction, etc.) and focuses on **what the
current app actually does** and **where to read the source**.

Paths are relative to the project root.

---

## 1. High-level modules

| Module | Purpose | Key entry points |
|--------|---------|-------------------|
| Auth | Login, remember-me, biometric, face, session | `lib/auth/screens/login_screen.dart`, `lib/auth/screens/auth_wrapper.dart`, `lib/services/auth_service.dart` |
| Student | Dashboard, attendance, GPA, profile, QR scan | `lib/Student/presentaion/screens/*` |
| Teacher | Dashboard, attendance, grades, sessions, students | `lib/Teacher/screens/*`, `lib/Teacher/views/*` |
| QR Attendance | Rotating QR tokens, live session, scanning | `lib/Teacher/Qr token service.dart`, `lib/Teacher/views/live_attendance/live_attendance_screen.dart`, `lib/Student/presentaion/screens/QR_scan_page.dart` |
| Face Recognition | Register face, verify, liveness, offline embedding | `lib/face recognition_  my version/*`, `lib/face_recognition/*` |
| Offline & Sync | Pending queue, cache, SQLCipher DBs | `lib/offlline scan QR/OfflineStorageService.dart`, per-screen DB classes |
| Security | Key management, pinning, tamper checks, redaction | `lib/services/secure_storage_service.dart`, `lib/shared/security/*` |
| Prediction | Grade prediction settings + client | `lib/prediction/*`, `lib/Teacher/screens/prediction_settings_screen.dart` |

---

## 2. Startup flow

`lib/main.dart`:

- Initializes:
  - `AppStorageService` (SharedPreferences wrapper)
  - `SecureStorageService` (FlutterSecureStorage)
  - `NotificationService`
  - `SupabaseManager`
- Runs `SecurityGuard.runStartupChecks(...)` to:
  - Enforce HTTPS + host allowlist
  - In release mode, detect root/emulator/hooking artifacts
- Redacts logs globally via `SecureLogger.debugPrintRedacted`.
- Wires BLoCs/Cubits (auth, attendance, GPA, dashboards, teacher flows).
- Enters `ClassTrackApp` → `AuthWrapper`.

`AuthWrapper` (`lib/auth/screens/auth_wrapper.dart`):

- Checks `AuthService.isLoggedIn()` (+ sliding expiry).
- Routes to `StudentView`, `TeacherView`, onboarding, or `WelcomeScreen`.

---

## 3. Authentication

File: `lib/auth/screens/login_screen.dart`
Service: `lib/services/auth_service.dart`

- Supports login via **email or ID** for students (legacy ID formats also
  supported through digit-token matching).
- Role-specific lookups against `student`, `faculty`, `ta`, `user_credentials`.
- `_singleOrNullSecure(...)` enforces uniqueness:
  - `limit(2)` and throws a generic "Invalid credentials" if duplicates found.
- Password verification:
  - bcrypt preferred (`BCrypt.checkpw`)
  - Legacy plain text is accepted once then transparently upgraded to bcrypt
- Steps: `credentials → biometric (if available) → face (if embedding exists)`.
- Session:
  - 4-hour sliding expiry
  - 15-minute sensitive action window (`canRunSensitiveAction`)
- All user-facing error strings pass through `ErrorMessages.toUserMessage(...)`
  to avoid leaking Postgrest / DB internals.

Remember-me:
- Saved per role using SecureStorage.
- Offline credential fallback stored under keys like
  `offlinePassword_student/faculty/ta`.

---

## 4. Student app

File: `lib/Student/presentaion/screens/StudentView.dart`
- Tabs: Dashboard, Attendance, GPA, Profile
- FAB opens QR scan via `VerifyBeforeScanScreen` (face-verify → scan).

Key screens:
- `dashboard_page.dart` — overview with courses / stats
- `view_attendance.dart` — attendance history (reads cached attendance)
- `GpaCalcViewBody.dart` + `gpa cubit.dart` — offline GPA calculator
- `ProfilePage.dart` — profile, face registration button

Face registration state (Profile):
- `_checkFaceRegistrationStatus()` reads `student.face_registered_semester`
- If any value is stored → `_canRegisterFace = false` (one-time enrollment).
- UI shows “Face registered” and hides the register button.

---

## 5. Teacher app

Root shell: `lib/Teacher/screens/teacher_main_screen.dart`
- 6 tabs: Dashboard, Attendance, Grades, Students, Records, Profile.
- Per-tab widgets are **cached** in a `Map<int, Widget>` so switching tabs
  does not reload data.

### 5.1 Teacher dashboard
`lib/Teacher/views/dashboard/teacher_dashboard_screen.dart`
- Reads today’s courses, active sessions, student count.
- Uses `InsightsCache` for offline “cached insights” with TTL = 1h.
- Cache writes (`cacheProfileImage`, `cacheStatistics`) run via `unawaited`
  so the UI is not blocked.
- Offline banner + cached-insights banner with cache timestamp.

### 5.2 Manual Attendance
`lib/Teacher/views/manual_attendance/manual_attendance_screen.dart`
- Loads:
  - Courses from `lecturecourseoffering` (faculty) or `sectionta` join
  - Students per enrollment (lecture or section)
- `_submitAttendance` creates or reuses a `lectureinstance` /
  `sectioninstance`, then upserts `lectureattendance` / `sectionattendance`.
- Offline path: saves a `PendingAttendanceRecord` into an encrypted SQLite
  DB (`OfflineAttendanceService` at bottom of file) and syncs later.
- Quick-submit FAB appears when students are selected.
- Cache writes run in background.

### 5.3 Manual Grade Entry
`lib/Teacher/views/manual_grades/manual_grade_entry_screen.dart`
- Grade types: Midterm, Quizzes, Assignments, Final, Lab, MiniProject.
- Quizzes/Assignments have configurable counts per course.
- `_buildGradeUpdates` sums per-slot grades into DB columns
  (`quizzes`, `assignments`, `labscore`, `finalexam`, `midterm`).
- All numeric values are rounded to integers (fixes `22P02` Postgrest error).
- Offline path uses `OfflineGradeService` (SQLCipher).
- Includes Excel bulk upload (`excel_grade_upload_screen.dart`).
- Quick-submit FAB and per-student inline submit.

### 5.4 Live Attendance (QR)
`lib/Teacher/views/live_attendance/live_attendance_screen.dart`
- Shows a rotating QR generated from `QrTokenService.currentToken(sessionId)`.
- Timer rotates the displayed token every second based on
  `QrTokenService.slotDurationSeconds` (10s).
- Live polling of attendance records (online or offline cubit).
- End session / export / print PDF options.

### 5.5 Past Sessions
`lib/Teacher/views/past session screen.dart`
- Lists previous lecture/section sessions (limit 60, date < today).
- Optimized fetch: a single `inFilter` over all session IDs to count
  attendees (no N+1 query).
- Caches sessions and records via `OfflinePastSessionsService` (SQLCipher).

### 5.6 Students List
`lib/Teacher/views/students_list/students_list_screen.dart`
- Responsive grid (1/2/3 columns).
- Connectivity banner.
- Filters by level + sort (`name_asc` etc.).
- Email + clipboard actions.

---

## 6. QR system

### 6.1 Token design
File: `lib/Teacher/Qr token service.dart`

- Token format: `sessionId|slotIndex`
- `slotIndex = unix_seconds ~/ slotDurationSeconds` (10s slots).
- Validation accepts:
  - `currentSlot − gracePastSlots`
  - up to `currentSlot + graceFutureSlots`
- Grace is tuned to tolerate clock skew between teacher & student devices.
- Parsing uses the **last `|`** to handle session IDs that themselves contain
  `|` (defensive), and `trim()` both parts.

### 6.2 Student scanner
File: `lib/Student/presentaion/screens/QR_scan_page.dart`

- Uses `mobile_scanner` (+ `permission_handler`).
- Scanner init:
  - Requests camera permission at runtime; guides user to settings if denied.
  - Tries `MobileScannerController` with preferred 1920×1080.
  - If that fails, retries with default resolution (fallback path).
- Detection:
  - Picks the **best barcode candidate** from `BarcodeCapture`:
    1. The first one that contains `|` and passes `extractSessionId`
    2. Otherwise, the longest decoded value
  - If local slot validation fails, a safe fallback extracts the
    `sessionId` portion and lets the backend make the final decision
    (`supabase_remote_data_source.markAttendance`).
- QR widget with logo: `lib/Teacher/views/widgets/qr_with_logo.dart`
  - `errorCorrectionLevel: QrErrorCorrectLevel.H`
  - Logo sized at ~16% of the QR, centered with white backing.

---

## 7. Face recognition

### 7.1 Registration (one-time per account)
File: `lib/face recognition_  my version/addFace.dart`

- 5-step capture: Front, Left, Right, Up, Down.
- Uses ML Kit `FaceDetector` for pose/auto-capture heuristics.
- On success, writes a server flag `student.face_registered_semester`.
- On next open, `_checkServerEnrollmentLock` reads that field. If set:
  - `_isEnrollmentLocked = true`
  - Camera & image stream are NOT started
  - UI shows “Face already registered … contact instructor to reset” with a
    Back button only (no capture).
- Faculty equivalent: `Faculty_add_face_screen.dart`.

### 7.2 Verify-then-scan flow (Student)
File: `lib/face recognition_  my version/verify_then_scan_screen.dart`

- Entry point for the Student FAB: "Scan QR".
- Checks connectivity, shows offline note if needed.
- Navigates to `FaceVerificationScreen`, and on success to `ScanQRScreen`
  with a 600ms buffer so the front camera is fully released before the
  back camera is opened by `mobile_scanner`.

### 7.3 Face verification with liveness
File: `lib/face recognition_  my version/face_verification_screen.dart`

- Liveness challenges: SMILE / BLINK / TURN LEFT / TURN RIGHT.
- Order of operations when the gesture is detected:
  1. `stopImageStream` first (prevents CameraX pipeline conflicts)
  2. `takePicture`
  3. Run embedding locally → compare to `_savedEmbedding`
  4. If no local match → fall back to server recognition API
- If the server is down or free-tier-limited:
  - Switches to `OfflineFaceAttendanceScreen` ONLY if a local embedding
    exists. Otherwise shows a dialog prompting the user to register first.

### 7.4 Offline face attendance
File: `lib/face recognition_  my version/Offline_face_attendance_screen.dart`

- Loads a stored embedding via multiple known keys (studentId, normalized,
  userId, email, userName) — this robustness prevents "not registered"
  false positives across login formats.
- If no embedding is found, a "register now" CTA takes the user to
  `AddFaceScreen`.
- On successful local match, routes to `ScanQRScreen`.

### 7.5 Embedding service
File: `lib/face recognition_  my version/FaceEmbeddingService.dart`
- Loads a TFLite model.
- Cosine similarity with an adjustable threshold via `FACE_MATCH_THRESHOLD`
  (clamped 0.55–0.85).
- Persists embeddings to `SharedPreferences` under
  `face_embedding_<studentId>` (one per account key variant).

---

## 8. Offline & Synchronization

### 8.1 Student attendance queue
File: `lib/offlline scan QR/OfflineStorageService.dart`
- Stores `pending_attendance` as encrypted JSON in SecureStorage.
- Deduplicates by `(studentId, instanceId)`.
- `cacheAttendanceHistory` normalizes to snake_case so repository + screen
  writers produce the same shape.

Sync policy (student):
- `AttendanceRepositoryImpl.markAttendance`:
  - Online → try server; if it succeeds, done.
  - If server returns a business-logic error (not enrolled, already marked,
    invalid qr, expired, instance not found, invalid qr signature) → throw
    directly (no queueing).
  - Other errors or offline → queue to pending.
- `syncPendingAttendance`:
  - Sends each record; on business-logic error, removes from the queue so
    it cannot be re-tried forever.

### 8.2 Teacher offline DBs (SQLCipher)
- `manual_attendance_screen.dart` → `OfflineAttendanceService`
  - Table: `pending_attendance`
  - Caches `cached_students`, `cached_courses`
- `manual_grade_entry_screen.dart` → `OfflineGradeService`
  - Tables: `pending_grades`, `cached_grade_students`, `cached_grade_courses`
- `past session screen.dart` → `OfflinePastSessionsService`
  - Tables: `cached_sessions`, `cached_attendance_records`
- Legacy plain-SQLite detection + deletion before reopening as encrypted.

### 8.3 Connectivity
File: `lib/offlline scan QR/ConnectivityService.dart`
- Stream of online/offline status.
- Triggers background `syncPendingAttendance` in `AttendanceCubit` when
  the device comes back online.

---

## 9. Security model (current implementation)

### 9.1 Startup hardening
File: `lib/shared/security/security_guard.dart`
- Host allowlist:
  - `student-grade-prediction-api.onrender.com`
  - `face-recognition-system-qr-code-4.onrender.com`
- HTTPS enforcement.
- Certificate pinning via `http_certificate_pinning` (`verifyPinnedHost`).
- Root / emulator / hooking detection (Frida, Xposed, Magisk, etc.).
- `redact(...)` for emails and long IDs in logs.

### 9.2 Secure storage & DB encryption
File: `lib/services/secure_storage_service.dart`
- Android: `EncryptedSharedPreferences` backed `FlutterSecureStorage`.
- `getOrCreateDbKey(key, bytes: 32)` generates a random key per DB and
  stores it in secure storage. Keys used:
  - `db_key_grades_offline`
  - `db_key_attendance_offline`
  - `db_key_offline_session`
  - `db_key_general_local`
- DBs opened via `sqflite_sqlcipher` with `password: dbKey`.

### 9.3 Password handling
File: `lib/auth/screens/login_screen.dart`
- bcrypt primary, plain-text only accepted once with auto-upgrade.
- Duplicate-row login defense via `_singleOrNullSecure`.
- User-visible login errors mapped through `_userFriendlyErrorMessage`.

### 9.4 Logging hygiene
File: `lib/shared/security/secure_logger.dart`
- Redacts:
  - Emails → `a***@domain`
  - Bearer tokens
  - Long numeric IDs
- Installed as the global `debugPrint` in `main.dart`.

### 9.5 Session & sensitive actions
File: `lib/services/auth_service.dart`
- Sliding 4-hour session.
- 15-minute sensitive-action window (used before grade submit).

### 9.6 Face re-registration lock
- `student.face_registered_semester` on the server acts as an
  enrollment lock; client honors it and disables capture entirely.

### 9.7 QR scan security
- Rotating token every 10s (`QrTokenService.slotDurationSeconds`).
- Client-side grace window + server-authoritative check via
  `supabase_remote_data_source.markAttendance`.
- Backend verifies enrollment, instance existence, and duplicate marks.

---

## 10. Error-message policy

File: `lib/shared/utils/error_messages.dart`
- `toUserMessage(raw)`:
  - Maps socket/network patterns → "No internet connection..."
  - Maps timeouts, 5xx, not-found, unauthorized → friendly messages
  - Never returns the raw message (no paths, IDs, SQL leakage).
- `isNetworkError(raw)` for conditional UI.
- Reusable offline banners / labels:
  - `offlineTitle`, `offlineBannerTitle`, `showingCachedData`,
    `offlineSessionSyncNote`, etc.

Applied in:
- `attendance_cubit.dart`
- `manual_attendance_screen.dart`
- `manual_grade_entry_screen.dart`
- `past session screen.dart`
- `live_attendance_screen.dart`
- `statistics page.dart`

---

## 11. Prediction module (summary)

Entry: `lib/prediction/prediction.dart`
- Settings repo: `lib/prediction/prediction_settings_repository.dart`
- Grade settings manager: `lib/prediction/grade_settings_manager.dart`
- API config repo: `lib/prediction/prediction_api_config_repository.dart`
- Bearer token and base URL from dart defines
  (`PREDICTION_API_BASE_URL`, `PREDICTION_API_BEARER_TOKEN`).
- Used by Teacher dashboard to show insights and by the Teacher
  `prediction_settings_screen.dart` to tune weights.

More detail is already documented under:
- `docs/PREDICTION.md`
- `docs/PREDICTION_OVERVIEW_AND_EXAMPLES.md`
- `docs/PREDICTION_SETTINGS_EPHEMERAL_MODE.md`

---

## 12. UX performance optimizations (recent)

- `TeacherMainScreen` caches tab widgets by index → no rebuild on navigation.
- `teacher_dashboard_screen.dart` — cache writes backgrounded.
- `manual_attendance_screen.dart` / `manual_grade_entry_screen.dart` —
  cache writes via `unawaited`, grade list shows before prefill finishes.
- `past session screen.dart` — single `inFilter` replaces N+1 attendance
  count queries.
- `QR_scan_page.dart` — safer camera start with resolution fallback.

---

## 13. Keys / Configuration

File: `lib/Keys constants.dart`
- All external configs come from `--dart-define`:
  - `SUPABASE_URL`, `SUPABASE_ANON_KEY` / `SUPABASE_PUBLISHABLE_KEY`
  - `FACE_RECOGNITION_BASE_URL`
  - `PREDICTION_API_BASE_URL`, `PREDICTION_API_BEARER_TOKEN`
  - `FACE_API_BEARER_TOKEN`
  - `PREDICTION_API_SHA256_PIN`, `FACE_API_SHA256_PIN`
  - `QR_SIGNING_SECRET`
  - `FREE_MODE`, `FACE_MATCH_THRESHOLD`

> Only **non-secrets** are safe to ship with `--dart-define` in a public
> build. Real secrets must live on the server.

---

## 14. Directory map (quick)

```
lib/
 ├── main.dart
 ├── Keys constants.dart
 ├── auth/
 │    ├── screens/
 │    │    ├── login_screen.dart
 │    │    ├── auth_wrapper.dart
 │    │    └── ...
 │    └── state/app_auth_state.dart
 ├── services/
 │    ├── auth_service.dart
 │    ├── secure_storage_service.dart
 │    ├── app_storage_service.dart
 │    ├── notification_service.dart
 │    └── email/*
 ├── shared/
 │    ├── security/ (security_guard.dart, secure_logger.dart, ...)
 │    ├── utils/error_messages.dart
 │    └── widgets/*
 ├── Student/
 │    ├── domain/repo/
 │    ├── data/repo_imp/attendance_repository_impl.dart
 │    └── presentaion/
 │         ├── screens/
 │         │    ├── StudentView.dart
 │         │    ├── QR_scan_page.dart
 │         │    ├── dashboard_page.dart
 │         │    ├── ProfilePage.dart
 │         │    └── ...
 │         └── blocs/
 │              ├── attendace_bloc/attendance_cubit.dart
 │              └── ...
 ├── Teacher/
 │    ├── Qr token service.dart
 │    ├── screens/teacher_main_screen.dart
 │    ├── views/
 │    │    ├── dashboard/teacher_dashboard_screen.dart
 │    │    ├── manual_attendance/manual_attendance_screen.dart
 │    │    ├── manual_grades/manual_grade_entry_screen.dart
 │    │    ├── manual_grades/excel_grade_upload_screen.dart
 │    │    ├── live_attendance/live_attendance_screen.dart
 │    │    ├── past session screen.dart
 │    │    ├── students_list/students_list_screen.dart
 │    │    └── widgets/ (qr_with_logo.dart, custom_app_bar.dart)
 │    └── services/ (data sources, repositories, usecases)
 ├── face recognition_  my version/
 │    ├── addFace.dart
 │    ├── face_verification_screen.dart
 │    ├── verify_then_scan_screen.dart
 │    ├── Offline_face_attendance_screen.dart
 │    ├── FaceEmbeddingService.dart
 │    └── face_recognition_service.dart
 ├── offlline scan QR/
 │    ├── ConnectivityService.dart
 │    └── OfflineStorageService.dart
 ├── prediction/
 │    ├── prediction.dart
 │    ├── prediction_settings_repository.dart
 │    └── ...
 └── helpers/
      ├── supabase_remote_data_source.dart
      ├── attendance_model.dart
      └── ...
```

---

## 15. Related documents in `docs/`

Already in this repo and still relevant:
- `ARCHITECTURE.md`, `ARCHITECTURE_DIAGRAM.md`
- `PROJECT_INDEX.md`, `PROJECT_STRUCTURE.md`
- `LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md`
- `SECURITY_BASELINE.md`, `GO_LIVE_SECURITY_CHECKLIST.md`
- `PREDICTION.md`, `PREDICTION_OVERVIEW_AND_EXAMPLES.md`
- `SYSTEM_TEST_PLAN.md`, `SYSTEM_TEST_CASES.md`,
  `SYSTEM_TEST_DATA_SHEET.md`, `SYSTEM_BUG_LOG.md`,
  `SYSTEM_TEST_REPORT.md`, `SYSTEM_TESTING_SCENARIOS_STYLE.md`

This overview links all of them together; start here, then jump into the
deeper docs when needed.
