# Modules Reference — Gap-Fill Documentation

This doc covers every module that is **not** already deeply documented
in the other files. Together with:

- `FEATURES_AND_CODE_OVERVIEW.md` (overall feature map)
- `PREDICTION.md` (grade prediction)
- `SECURITY_BASELINE.md` + `LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md` (security)
- `BLOCK_DIAGRAMS.md` / `FLOWCHARTS_PLANTUML.md` (diagrams)

the project is now fully documented.

---

## Table of Contents

1. Forgot Password / OTP flow
2. Email subsystem (templates, providers, senders)
3. Doctor Alerts (`DoctorAlertService`)
4. Notification service (`AppNotificationService`)
5. GPA Calculator (offline, encrypted)
6. Search (Faculty / Student / Course)
7. Statistics (Teacher)
8. PDF & Excel report generation
9. Excel grade bulk upload
10. Teacher Assistant (TA) subsystem
11. Theme management & Dark mode
12. Navigation (`AppRouter`)
13. Skeleton loaders & animation widgets
14. Miscellaneous utilities

---

## 1. Forgot Password / OTP flow

Related files:
- Screen: `lib/auth/screens/forgot_password_screen.dart`
- Steps: `lib/auth/widgets/password_reset_email_step.dart`,
  `password_reset_otp_step.dart`, `password_reset_new_password_step.dart`,
  `password_reset_step_indicator.dart`
- Handler: `lib/auth/handlers/password_reset_handler.dart`
- OTP utilities: `lib/auth/utils/otp_generator.dart`,
  `lib/auth/utils/email_validator.dart`
- Email sender: `lib/services/email/otp_email_sender.dart`,
  `lib/services/email/otp_email_config.dart`
- Template: `lib/services/email/email_template_generator.dart`

### Flow
1. User enters email and role → `password_reset_email_step.dart`.
2. Handler verifies the email exists in the correct role table
   (`student`, `faculty`, `ta`).
3. `OtpGenerator` produces a 6-digit OTP; `OTPEmailSender` sends it via:
   - SendGrid HTTP (if `sendGridApiKey` is configured in
     `otp_email_config.dart`), OR
   - Supabase Edge Function `send-otp-email` (if deployed), OR
   - Simulation mode (dev only).
4. OTP is stored temporarily with a TTL (default 10 minutes).
5. User enters OTP → validated; then new password step.
6. New password is hashed with bcrypt and written to the role table /
   `user_credentials`.

### Security
- OTP never stored in plain text on the client beyond the in-memory flow.
- Expiry enforced on the server side as well (if using Edge Function).
- Email validation via `email_validator.dart` (RFC-lite, normalized).
- Rate-limiting should be applied at the edge function.

See **`OTP_EMAIL_SETUP.md`** for the full configuration guide.

---

## 2. Email subsystem

```
lib/services/
├── email/
│   ├── email_service.dart             # high-level facade (send any email)
│   ├── email_sender.dart              # low-level sender (SendGrid / Supabase function)
│   ├── email_template_generator.dart  # HTML templates (OTP, alert, receipt)
│   ├── otp_email_sender.dart          # OTP-specialized sender
│   └── otp_email_config.dart          # SendGrid API key + from address
├── email_service.dart                 # legacy wrapper (deprecated, kept for callers)
```

### Providers (in priority order)
1. **SendGrid HTTP** — if `sendGridApiKey` is non-empty.
2. **Supabase Edge Function** — `send-email` / `send-otp-email`
   (see `supabase/functions/`).
3. **Simulation** — debug only, logs the email body and returns success.

### Public API
```dart
EmailService().sendNotificationEmail(
  email: 'doc@mti.edu.eg',
  subject: 'Alert: low attendance',
  body: '<html>...</html>',
  isHtml: true,
);

OTPEmailSender.sendOTP(email: email, otp: otp, userName: name);
```

### Templates
`EmailTemplateGenerator` builds responsive HTML for:
- `generateOTPEmail(otp, userName)`
- `generateAlertEmail(...)` (doctor alerts, low attendance, etc.)
- `generateReceiptEmail(...)` (grade submission receipts)

All templates use MTI ClassTrack branding, inline CSS, and a fallback
plain-text section for text-only clients.

---

## 3. Doctor Alerts (`DoctorAlertService`)

File: `lib/services/doctor_alert_service.dart`

Dual-channel alerts: local notification **+** email. Used when the
system wants to notify the instructor of something asynchronous.

```dart
await DoctorAlertService.instance.sendAlert(
  id: 1234,                       // notification id
  title: 'Attendance flag',       // shown on device
  shortBody: 'Course CSE101: 3 repeated absences',
  emailSubject: 'Attendance alert for CSE101',
  emailHtmlBody: htmlFromTemplateGenerator,
);
```

### Email resolution
`_resolveDoctorEmail()` resolves the recipient in this order:
1. Email stored in the current login data (`AuthService.getLoginData`).
2. `faculty.email` by `facultysnn` if role is `faculty`.
3. `ta.email` by `tasnn` if role is `teacher_assistant`.
4. Returns `null` → mobile notification still fires, email skipped.

### Typical callers
- Attendance screen when a student falls below threshold.
- Grade submission service on bulk-upload success/failure.
- Prediction settings when a faculty-broadcast fails.

---

## 4. Notification service

File: `lib/services/notification_service.dart`
Class: `AppNotificationService`

- Uses `flutter_local_notifications` for on-device Android/iOS.
- Singleton via `AppNotificationService.instance`.
- Channels are created at startup (`main.dart` calls `initialize()`).

### Main methods
```dart
AppNotificationService.instance.showSimple(id: 1, title: 't', body: 'b');
AppNotificationService.instance.scheduleReminder(
  id: 2, title: 't', body: 'b', at: dateTime,
);
AppNotificationService.instance.cancel(id);
```

### Permissions
- Android 13+: `POST_NOTIFICATIONS` requested at startup.
- iOS: `requestPermissions(alert/badge/sound)` at init.

---

## 5. GPA Calculator (offline, encrypted)

Related files:
- Screen: `lib/Student/presentaion/screens/GpaCalcViewBody.dart`,
  `GpaCalcView.dart`
- Cubit: `lib/Student/presentaion/blocs/gpa cubit.dart`
- Local DB: `lib/helpers/LocalDatabase GPA calculator.dart` (class `LocalDb`)
- Models: `lib/Student/data/models/Semester.dart`,
  `lib/Student/data/models/Course.dart`

### Storage
- SQLite encrypted with SQLCipher.
- DB key stored in `SecureStorage` under `StorageKeys.dbKeyGeneralLocal`.
- DB path: application documents dir; can be reset via
  `LocalDb.resetDatabase()`.

### Schema
- `semester(id, name, gpa)`
- `course(id, semesterId, name, credits, grade, points)`

### Main API
```dart
await LocalDb.insertSemester(Semester(...));
await LocalDb.updateSemester(s);
await LocalDb.deleteSemester(id);
final semesters = await LocalDb.loadAllSemestersWithCourses();

await LocalDb.insertCourse(c);
await LocalDb.updateCourse(c);
await LocalDb.deleteCourse(id);
```

### GPA computation
Done in the cubit:
```
gpa = sum(credits * points) / sum(credits)
```
Points are derived from a letter grade using the configured grade scale
(see `docs/GRADE_SCALES_AND_WEIGHTS.md`).

### Migration
If a legacy non-encrypted DB is detected, `LocalDb` deletes it and
reopens as encrypted (data is re-entered by the user — GPA data is
always local and user-controlled).

---

## 6. Search (Faculty / Student / Course)

### Student side
- `lib/Student/presentaion/screens/faculty_search_page.dart` — search for
  faculty by name/department, tap to see details.
- `lib/Student/presentaion/screens/faculty_details_page.dart` — shows
  courses taught + office hours + contact.
- `lib/Student/presentaion/screens/StudentSearchPage.dart` — full-text
  search for other students by ID or name (used in course/section views).
- Cubit: `lib/Student/presentaion/blocs/SearchCuit.dart`.

### Teacher side
- `lib/Teacher/views/students_list/students_list_screen.dart` —
  responsive grid (1/2/3 columns), filter by level, sort, inline email +
  clipboard actions.
- `lib/Teacher/services/datasources/supabase/student_datasource.dart` —
  server-side paged queries with `ilike`.

### Performance
- Search repositories use debounced input (350 ms) to avoid hammering
  Supabase.
- Result lists are cached per query for the session.

---

## 7. Statistics (Teacher)

Files:
- Screen: `lib/Teacher/screens/statistics screen/statistics page.dart`
- Cubit: `lib/Teacher/screens/statistics screen/StatisticsCubit.dart`
- Datasource: `lib/Teacher/screens/statistics screen/Statistics datasource.dart`
- Service: `lib/Teacher/services/statistics_service.dart`

### Metrics
- Attendance rate per course / section / lecture.
- Grade distribution (bar/pie) per course.
- Trend charts over time (weekly attendance %, quizzes average).
- "At-risk" students list (low attendance + low midterm).

### Caching
- First-paint uses `InsightsCache` (shared with the dashboard) so the
  screen renders offline.
- TTL = 1 hour; banner shows "Showing cached data" when offline.

### Export
From the statistics page:
- PDF report (`PdfGenerationService.generateAttendanceReport`).
- Excel (`generateExcelReport`).

---

## 8. PDF & Excel report generation

File: `lib/Teacher/services/pdf_generation_service.dart`
Class: `PdfGenerationService` (static methods).

### PDF
- `generateAttendanceReport(...)` — single-course or single-session
  report with logo, header, student table, summary row.
- `generateCombinedAttendancePdf(...)` — multi-session / whole-semester
  summary.
- `printReport(pdfData)` — native print dialog via `printing` package.
- `sharePdf(data, filename)` — share sheet.

### Excel
- `generateExcelReport(...)` — returns a file path; uses `excel` package.
- `shareExcel(...)` — share a saved `.xlsx`.
- `shareCombinedAttendanceCsv(...)` — CSV variant for mass export.

### Theming
- PDF uses `pw.Theme` with the app's brand color (#1565C0) and the
  MTI logo from `assets/`.
- Arabic text is rendered with a bundled Arabic-capable font
  (see `PDF_REPORT_FIX.md`).

---

## 9. Excel grade bulk upload

File: `lib/Teacher/views/manual_grades/excel_grade_upload_screen.dart`

### Flow
1. Teacher picks a `.xlsx` file.
2. Parser reads rows with columns:
   `student_id, assignment1..N, quiz1..N, midterm, lab, finalexam`.
3. Each row is validated:
   - student exists in enrollment
   - numeric ranges match configured max points
4. Invalid rows shown in a preview list with inline errors.
5. Teacher confirms → same `OfflineGradeService` + Supabase write path
   used by manual grade entry.

### Offline
If the device is offline at submit time, rows are queued in
`pending_grades` (SQLCipher) and synced on reconnect.

### Template
A sample template is generated at any time via a button in the screen
(downloads an empty `.xlsx` with the correct headers).

---

## 10. Teacher Assistant (TA) subsystem

Files:
- Model: `lib/Teacher/models/...` + `teacher_assistant_*` cubit/state.
- Cubit: `lib/Teacher/viewmodels/teacher_assistant/teacher_assistant_cubit.dart`
- State: `teacher_assistant_state.dart`
- Screen: `lib/Teacher/views/teacher_assistants/teacher_assistant_list_screen.dart`
- Datasource: `lib/Teacher/services/datasources/supabase/teacher_assistant_datasource.dart`

### Loaders (exposed on the cubit)
```dart
loadAllTeacherAssistants();
loadTeacherAssistantsByDepartment(depCode);
loadTeacherAssistantsByCourse(courseCode);
searchTeacherAssistants(query);
```

### Caching
Each loader caches its result in `SharedPreferences` keyed by the query
type so lists survive restarts and appear instantly next time.

### TA permissions
A TA logs in via `role=ta` and goes through the same `TeacherView`
wrapper, but certain actions are gated server-side (RLS) — e.g. they can
take section attendance for their section(s) but cannot edit course
metadata.

---

## 11. Theme management & Dark mode

Files:
- `lib/shared/theme/app_theme.dart` — light theme
- `lib/shared/theme/app_theme_dark.dart` — dark theme
- `lib/shared/theme/theme_manager.dart` — toggle + persistence
- `lib/shared/widgets/theme_toggle_button.dart` — UI toggle

### Persistence
Choice stored in `SharedPreferences` under key `app_theme_mode` with
values `system`, `light`, `dark`.

### Usage
```dart
ThemeManager.instance.setMode(ThemeMode.dark);
final mode = ThemeManager.instance.mode;         // current
Stream<ThemeMode> s = ThemeManager.instance.modeStream; // listen
```

All brand colors live in `lib/shared/utils/app_colors.dart` and
`lib/Teacher/shared/constants/app_color.dart`. Both themes pick colors
from the same tokens (primary, surface, onPrimary, ...).

---

## 12. Navigation (`AppRouter`)

File: `lib/shared/navigation/app_router.dart`

### Named routes
```dart
AppRouter.routeHome            // '/'
AppRouter.routeWelcome         // '/welcome'
AppRouter.routeLogin           // '/login'
AppRouter.routeForgotPassword  // '/forgot-password'
AppRouter.routeOnboarding      // '/onboarding'
```

### Usage
```dart
Navigator.pushNamed(
  context,
  AppRouter.routeLogin,
  arguments: {'role': 'faculty', 'roleName': 'Faculty'},
);
```

`onGenerateRoute` wraps every page in a `SlidePageRoute` (right slide
transition) from `shared/utils/page_transitions.dart`.

Deep routes (student/teacher internal flows) are **not** in the router;
they are pushed directly via `MaterialPageRoute` from their feature
screens, because they carry complex BLoC-scoped arguments.

---

## 13. Skeleton loaders & animation widgets

Folder: `lib/shared/widgets/skeleton/`

- `skeleton_loader.dart` — base shimmer box (used everywhere).
- `skeleton_list.dart` — list-of-skeleton widget with configurable count.
- `skeleton_screens.dart` — full-screen templates (dashboard, grades,
  students).
- `teacher_dashboard_skeleton.dart` — tailored for the teacher dashboard.

### Animations
`lib/shared/widgets/`:
- `animated_card.dart`, `animated_button.dart`, `animated_text_field.dart`
- `animated_gradient_background.dart` — used on welcome / login.
- `staggered_animation_list.dart` — list stagger entrance.
- `hover_scale_widget.dart`, `modern_hover_button.dart` — subtle micro-
  interactions.
- `loading_animation.dart` — centralized spinner (brand-themed).

### Offline banner
`offline_cached_banner.dart` — shows when data is served from cache,
with a timestamp and a "retry" button. Used in every data-bound screen.

---

## 14. Miscellaneous utilities

| File | Purpose |
|------|---------|
| `lib/ustils/db_helper.dart` | Generic SQLite helper, used by legacy modules. |
| `lib/ustils/supabase_manager.dart` | Singleton wrapping `Supabase.instance` (auto-init, retry). |
| `lib/ustils/generation.dart` | Misc id/uuid generators used across QR + email flows. |
| `lib/shared/utils/http_overrides.dart` | Installs certificate-pinning aware HTTP client. |
| `lib/shared/utils/page_transitions.dart` | `SlidePageRoute`, `FadePageRoute`. |
| `lib/shared/utils/student_utils.dart` | ID normalization, digit tolerance (used in login + search). |
| `lib/logger.dart` | Thin wrapper around `SecureLogger` for app-wide debug logging. |
| `lib/auth/utils/email_validator.dart` | `isValidEmail(str)`. |
| `lib/auth/utils/user_info_extractor.dart` | Pulls role fields out of Supabase rows into a uniform map. |
| `lib/Teacher/shared/utils/validators.dart` | Non-empty / numeric / range validators for forms. |
| `lib/Teacher/shared/utils/snack_bar_helper.dart` | Branded snackbars. |
| `lib/Teacher/shared/utils/date_formatter.dart` | Formats dates for session titles / reports. |

---

## 15. Doc coverage checklist

| Area | Primary doc |
|------|-------------|
| Features / file map | `FEATURES_AND_CODE_OVERVIEW.md` |
| Architecture | `ARCHITECTURE.md`, `ARCHITECTURE_DIAGRAM.md` |
| Block diagrams (Mermaid) | `BLOCK_DIAGRAMS.md` |
| Block diagrams (PlantUML) | `BLOCK_DIAGRAMS_PLANTUML.md`, `FLOWCHARTS_PLANTUML.md` |
| Prediction | `PREDICTION.md`, `PREDICTION_OVERVIEW_AND_EXAMPLES.md`, `PREDICTION_SETTINGS_EPHEMERAL_MODE.md` |
| Security baseline | `SECURITY_BASELINE.md` |
| Go-live security | `GO_LIVE_SECURITY_CHECKLIST.md` |
| Local encryption | `LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md` |
| OTP / Email setup | `OTP_EMAIL_SETUP.md` + §1–§2 here |
| Database schema | `DATABASE_SCHEMA_ANALYSIS.md` |
| API surface | `API_REFERENCE.md` |
| PDF reports | `PDF_REPORT_FIX.md` + §8 here |
| Grade scales | `GRADE_SCALES_AND_WEIGHTS.md`, `STANDARD_WEIGHTS_AND_DEGREES.md` |
| Dashboard constants / optimization | `DASHBOARD_CONSTANTS_REFERENCE.md`, `DASHBOARD_OPTIMIZATION_REPORT.md` |
| Student profile UI | `STUDENT_PROFILE_UI_REDESIGN.md`, `STUDENT_PROFILE_VISUAL_GUIDE.md`, `STUDENT_PROFILE_QUICK_REFERENCE.md` |
| Search UI | `SEARCH_UI_*.md` + §6 here |
| Localization | `ARABIC_*.md`, `CHANGE_LANGUAGE_*.md`, `WHERE_TO_CHANGE_LANGUAGE.md` |
| Testing | `SYSTEM_TEST_PLAN.md`, `SYSTEM_TEST_CASES.md`, `SYSTEM_TEST_REPORT.md`, `SYSTEM_BUG_LOG.md` |
| Setup / deploy | `STEP_BY_STEP_SETUP.md`, `QUICK_START.md`, `DEPLOYMENT.md` |
| GPA calculator | §5 here |
| Notifications / Doctor alerts | §3–§4 here |
| TA subsystem | §10 here |
| Theme / Dark mode | §11 here |
| Navigation | §12 here |
| Skeletons / animations | §13 here |
| Misc utilities | §14 here |

Everything in the `lib/` tree is now mapped to at least one document.
