# Testing Chapter — Structure & Content Guide

A ready-to-use structure for the **Testing chapter** in your graduation
book / thesis, tailored to ClassTrack. Each section lists:

- What must appear in the chapter
- How it maps to the current project
- Tables / figures to include

You can copy this as the chapter skeleton and fill in numbers from your
test runs.

---

## Recommended chapter outline

```
Chapter X — System Testing
  X.1  Introduction
  X.2  Testing Objectives
  X.3  Testing Strategy & Levels
        X.3.1  Unit Testing
        X.3.2  Integration Testing
        X.3.3  System Testing
        X.3.4  User Acceptance Testing (UAT)
  X.4  Test Environment
        X.4.1  Hardware
        X.4.2  Software & Tools
        X.4.3  Network Conditions
        X.4.4  Test Accounts & Seeded Data
  X.5  Functional Testing
        X.5.1  Authentication
        X.5.2  Face Recognition (Registration + Verification)
        X.5.3  QR Attendance (Generation + Scanning)
        X.5.4  Manual Attendance & Grades
        X.5.5  Grade Prediction (AI)
        X.5.6  Reports (PDF / Excel)
        X.5.7  Notifications / OTP Email
  X.6  Non-Functional Testing
        X.6.1  Security Testing
        X.6.2  Performance Testing
        X.6.3  Usability Testing
        X.6.4  Compatibility Testing
        X.6.5  Reliability / Offline Testing
  X.7  AI Model Evaluation
        X.7.1  Grade Prediction — Metrics
        X.7.2  Face Recognition — Metrics
  X.8  Defect Tracking & Bug Log
  X.9  Test Results Summary
  X.10 Conclusion
```

---

## X.1 Introduction

Say what testing means in software engineering, and state that this
chapter documents how ClassTrack was validated against its functional
and non-functional requirements before release.

Mention the 4 standard testing levels (V-model):
Unit → Integration → System → Acceptance.

One short paragraph is enough.

---

## X.2 Testing Objectives

List clear, measurable goals. Example bullets:

- Verify every user story from Chapter 3 works end-to-end.
- Confirm that sensitive actions (face enrollment, grade submission,
  QR scanning) behave securely.
- Ensure the app works **offline** and syncs reliably.
- Validate the two AI components (grade prediction and face
  recognition) against quality metrics.
- Detect and document defects before production release.

---

## X.3 Testing Strategy & Levels

### X.3.1 Unit Testing

- **Scope:** Pure Dart logic (services, helpers, cubits).
- **Tool:** `flutter test` + `test` package.
- **Examples in this project:**
  - `QrTokenService.currentToken / extractSessionId` — slot arithmetic
    and grace window.
  - `ErrorMessages.toUserMessage` — server error sanitization.
  - `PredictionService.predictCourseFromEvaluation` — request builder
    and response parsing (mocked HTTP).
  - `FaceEmbeddingService.cosineSimilarity` — threshold logic.
  - `LocalDb` (GPA) — insert/update/delete semantics.

Include a short sample test in the chapter:

```dart
test('cosine similarity returns ~1 for identical vectors', () {
  final a = List<double>.filled(128, 0.1);
  final b = List<double>.filled(128, 0.1);
  expect(FaceEmbeddingService.cosineSimilarity(a, b), closeTo(1.0, 1e-6));
});
```

### X.3.2 Integration Testing

- **Scope:** Cubit + repository + (mocked or real) data source.
- **Examples:**
  - `AttendanceCubit` + `AttendanceRepositoryImpl` + fake
    `SupabaseRemoteDataSource` — ensures offline queueing on network
    errors and cleanup on business errors.
  - `DashboardCubit` + `PredictionService` with a fake HTTP client —
    verifies Mode 1 / 2 / 3 routing.
  - `LoginHandler` + fake Supabase — verifies
    `_singleOrNullSecure` hardening against duplicates.

### X.3.3 System Testing

End-to-end scenarios on a real device with a seeded Supabase backend.
These are the scenarios already defined in
`docs/SYSTEM_TEST_CASES.md` (ST-001 … ST-024). Include that table in
the chapter.

### X.3.4 User Acceptance Testing (UAT)

- Test users: 2 students, 1 faculty, 1 TA.
- They execute a scripted checklist (see `SYSTEM_TESTING_SCENARIOS_STYLE.md`)
  covering: login, face enrollment, QR scan, review dashboard, view
  prediction, change password, receive OTP email.
- Acceptance: ≥ 90% of Critical/High cases pass without workaround.

---

## X.4 Test Environment

### X.4.1 Hardware
| Device | Role | OS |
|--------|------|----|
| Physical Android phone | Student scanner + UI | Android 12+ |
| Physical Android phone | Teacher live QR | Android 11+ |
| Android emulator Pixel 5 | Regression / screenshots | Android 13 |
| Windows laptop | Build / emulator host | Windows 10/11 |

### X.4.2 Software & Tools
- Flutter SDK (version used in build).
- Android Studio / VS Code / Cursor.
- Supabase project (free tier) with seeded tables.
- Prediction API deployed on Render (`/predict-mode`, `/mode3-template`).
- Face Recognition API deployed on Render (`/verify`).
- `flutter_test`, `mocktail` / `mockito`, `integration_test`.
- `flutter analyze`, `dart format`.

### X.4.3 Network Conditions
- Stable 4G/WiFi
- Airplane mode (offline queue tests)
- Intermittent connectivity via Android developer options "Throttle /
  Slow 3G".

### X.4.4 Test Accounts & Seeded Data
- 2 Students (1 enrolled, 1 not enrolled).
- 1 Faculty + 1 TA.
- 1 active lecture instance + 1 section instance.
- 1 expired QR token / session (for negative tests).
- Predefined evaluation rows with/without `finalexam` (for prediction
  skip path).

---

## X.5 Functional Testing

For each subsection: describe WHAT is being tested, then include a test
case table with columns: **ID, Scenario, Steps, Expected, Actual, Status**.

### X.5.1 Authentication

- Email login, ID login with digit tolerance.
- Duplicate-row hardening (`_singleOrNullSecure`).
- Bcrypt + legacy plaintext upgrade.
- Biometric + face gate.
- Session sliding 4h.
- Forgot password / OTP flow.

Map to: `ST-001, ST-002, ST-003, ST-021`.

### X.5.2 Face Recognition

- One-time registration with 5 poses.
- Server lock `face_registered_semester` prevents re-enroll on a
  second device.
- Liveness: SMILE / BLINK / TURN.
- Local cosine match ≥ threshold → success.
- Online fallback on local fail.

Map to: `ST-004, ST-005, ST-006, ST-007`.

### X.5.3 QR Attendance

- Rotating token (10s), grace window acceptance.
- Valid enrolled student → marks attendance.
- Not enrolled → blocked with friendly message.
- Duplicate scan → blocked.
- Expired token → server rejects, user sees "Invalid/Expired".
- Camera permission handling.

Map to: `ST-008 … ST-011, ST-020`.

### X.5.4 Manual Attendance & Grades

- Teacher chooses course, date, section.
- Mark present/absent → writes `lectureattendance` /
  `sectionattendance`.
- Grade integer normalization (no `22P02` error).
- Quick submit button.
- Offline queue `pending_attendance` / `pending_grades` + auto sync.

Map to: `ST-016, ST-022, ST-023, ST-024, ST-012, ST-014, ST-018, ST-019`.

### X.5.5 Grade Prediction (AI)

- Mode 1 (fixed with lab) and Mode 2 (fixed no lab) default paths.
- Mode 3 with a doctor template (saved → broadcast → student refresh).
- Skip path when `finalexam` or `totalgrade` already present.
- Clamp predicted ≥ current.

Include the *prediction card* screenshot and a sample request/response:

```json
// Request
POST /predict-mode
{
  "attendance": 8.5,
  "assignments": 4,
  "quizzes": 4,
  "practical": 0,
  "midterm": 15,
  "mode": 2
}
// Response
{
  "success": true,
  "data": {
    "predicted_final": 48,
    "predicted_course_total": 79.5,
    "course_max": 100
  }
}
```

### X.5.6 Reports (PDF / Excel)

- PDF attendance report (single session + combined semester).
- Excel export + Excel bulk grade upload round-trip.
- Native print + share sheet.

### X.5.7 Notifications / OTP Email

- Password reset email via SendGrid (or Edge Function).
- Doctor alert: device notification + branded HTML email.

---

## X.6 Non-Functional Testing

### X.6.1 Security Testing
Describe the attack surface you validated. Use these bullets:

- HTTPS only + host allowlist (`SecurityGuard`).
- TLS cert pinning (SHA-256) on every external call.
- Root / emulator / Frida / Xposed detection in release builds.
- Bcrypt password hashes, never plaintext stored on client.
- SQLCipher on every offline DB (`db_key_*` in Android Keystore).
- SecureStorage for session + face embeddings.
- Redacted logs (`SecureLogger`).
- Sanitized user errors (`ErrorMessages.toUserMessage`) — no
  Postgrest / SQL leakage.
- Rotating QR tokens + server-authoritative validation.
- Face enrollment lock `face_registered_semester`.
- Duplicate-identity login guard `_singleOrNullSecure`.

Include a table mapping each threat to the mitigation:

| Threat | Mitigation | Evidence |
|--------|------------|----------|
| Stolen credentials | bcrypt + biometric + face | ST-001..003 |
| Proxy MITM | Cert pinning | `SecurityGuard.verifyPinnedHost` |
| QR screenshot shared in group | 10s rotating token | `QrTokenService` |
| Offline DB theft | SQLCipher | `storage_keys.dart` |
| Secrets in logs | `SecureLogger` redaction | `main.dart` install |
| ... | ... | ... |

### X.6.2 Performance Testing
Measure and report:

- **Cold start** time on a mid-range device (target < 3s to Welcome).
- **Dashboard first paint** (student) with cached data vs fresh load.
- **Live QR polling** overhead (should not spike CPU > 10%).
- **Scan latency** (from barcode read to "marked" confirmation).
- **Prediction API latency** (p50 / p95 over 50 requests).

Tools: DevTools, flutter `timeline`, Postman runs for the API.

### X.6.3 Usability Testing
Small user study (5 students + 2 instructors). Measure:

- Task success rate.
- Mean time per task (login, register face, scan QR, view prediction).
- SUS (System Usability Scale) score.

Include screenshots showing skeleton loaders, offline banner, friendly
error messages.

### X.6.4 Compatibility Testing
Run the same regression across:
- Android 10 / 12 / 13 / 14.
- Screen sizes: small (5.0"), medium (6.1"), tablet (10").
- Dark mode + light mode.
- RTL (Arabic) + LTR.

### X.6.5 Reliability / Offline Testing
- Kill Wi-Fi mid-scan → attendance queued, syncs on reconnect.
- Queue persists across app restart.
- Business errors (not enrolled / already marked) remove item from
  queue (no infinite retry).

Map to: `ST-012 … ST-015, ST-019`.

---

## X.7 AI Model Evaluation

This is usually a distinct subsection the examiners expect.

### X.7.1 Grade Prediction Metrics
Run the Prediction API on a **held-out test set** (from your training
data) and report:

| Metric | Value |
|--------|-------|
| MAE (final exam points) | ... |
| RMSE | ... |
| R² | ... |
| Mean absolute error on full course total (%) | ... |
| Letter-grade top-1 accuracy | ... |

Add a **scatter plot** of predicted vs actual final exam scores (one
figure). Source: `model_accuracy_report.txt`.

### X.7.2 Face Recognition Metrics
On a labeled test set of students (min 10 identities × 10 images each):

| Metric | Value |
|--------|-------|
| True Accept Rate (TAR) @ FAR=1% | ... |
| Equal Error Rate (EER) | ... |
| Mean cosine similarity same-identity | ... |
| Mean cosine similarity cross-identity | ... |
| Liveness pass rate (genuine) | ... |
| Liveness reject rate (photo attack) | ... |

Add an **ROC curve** figure.

---

## X.8 Defect Tracking & Bug Log

Refer to `docs/SYSTEM_BUG_LOG.md` and include a small summary table:

| Defect ID | Severity | Status | Area |
|-----------|----------|--------|------|
| BUG-001 | High | Fixed | QR scan "invalid or expired" reliability |
| BUG-002 | High | Fixed | `22P02` grade integer error on save |
| BUG-003 | Medium | Fixed | Slow first paint on Manual Grades / Attendance |
| BUG-004 | Medium | Fixed | Camera conflict during face→QR transition |
| BUG-005 | Medium | Fixed | Login ambiguous ID (`100308` vs `ST-100308`) |
| BUG-006 | Medium | Fixed | PDF Arabic rendering |
| BUG-007 | Low | Open | ... |

Severity scale: Critical / High / Medium / Low.

---

## X.9 Test Results Summary

### X.9.1 Execution coverage
| Level | Planned | Executed | Pass | Fail |
|-------|---------|----------|------|------|
| Unit | N | N | N | 0 |
| Integration | N | N | N | 0 |
| System | 24 | 24 | 24 | 0 |
| UAT | N | N | N | 0 |

### X.9.2 Highlights
- Automated: `flutter analyze` ✓, `flutter test` ✓, debug APK build ✓.
- All Critical security cases passed.
- Offline queue verified end-to-end.
- Known limitations: live camera behavior only validated on 2 physical
  devices.

### X.9.3 Release recommendation
Same phrasing as `docs/SYSTEM_TEST_REPORT.md` §5 — "Go for internal
UAT; production go-live after remaining manual Critical cases pass".

---

## X.10 Conclusion

Wrap up with:
1. Testing fully covered the functional + non-functional requirements.
2. Security posture is production-grade (list the 6 defense layers
   shortly).
3. Both AI models met their target metrics.
4. Any limitations and future work (load testing at scale, multi-device
   camera farm, automated UI regression with `integration_test`).

---

## Figures to include in the chapter

1. **Testing pyramid** (Unit → Integration → System → UAT) — simple
   triangle figure.
2. **Test coverage matrix** (X.9.1 table as a chart).
3. **Prediction scatter plot** (predicted vs actual final exam).
4. **Face recognition ROC curve**.
5. **Offline sync sequence** — reuse `SEQUENCE_DIAGRAMS.md` §5.
6. **Security-threat to mitigation table** (X.6.1).
7. **Screenshots**:
   - Login with biometric prompt
   - Face registration progress
   - QR scan success banner
   - Dashboard showing current + predicted letter
   - Offline banner after airplane mode
   - Friendly error ("Attendance already recorded")
   - PDF report preview

---

## Ready-to-use artifacts in this repo

| Need | Existing file |
|------|---------------|
| Test plan | `docs/SYSTEM_TEST_PLAN.md` |
| Test cases | `docs/SYSTEM_TEST_CASES.md` |
| Test data sheet | `docs/SYSTEM_TEST_DATA_SHEET.md` |
| Bug log | `docs/SYSTEM_BUG_LOG.md` |
| Test report | `docs/SYSTEM_TEST_REPORT.md` |
| Testing style / scripts | `docs/SYSTEM_TESTING_SCENARIOS_STYLE.md` |
| Model reports | `docs/model_accuracy_report.txt`, `docs/training_report.txt`, `docs/MODEL_TRAINING.md` |
| Security mappings | `docs/SECURITY_BASELINE.md`, `docs/GO_LIVE_SECURITY_CHECKLIST.md`, `docs/LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md` |
| Sequence diagrams (for figures) | `docs/SEQUENCE_DIAGRAMS.md` |
| Flow diagrams (for figures) | `docs/BLOCK_DIAGRAMS.md`, `docs/FLOWCHARTS_PLANTUML.md` |

Copy what you need into the book; the outline above is just the
skeleton.
