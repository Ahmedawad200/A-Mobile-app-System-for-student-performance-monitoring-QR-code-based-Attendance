# Changelog & Documented Changes

This document records all significant changes to the ClassTrack / QR-based student performance monitoring application in a single, auditable reference. It is intended for developers, maintainers, and stakeholders.

**Scope:** Data layer, prediction modes and weights, student dashboard (stats, course cards, progress bars, averages), course details, profile card (Level/Semester), teacher prediction weights UI, cache and template-refresh logic when the doctor changes or resets weights, and shared helpers (grade constants, letter scale). All changes are documented for consistency and maintainability.

---

## 1. Data Layer & Evaluation Schema

### 1.1 Supabase `evaluationsheet` Integration

| Change | Description |
|--------|-------------|
| **Column usage** | Queries no longer reference deprecated columns `yearwork` or `attendance`. The app now selects: `assignments`, `quizzes`, `lecture_attendance`, `section_attendance` (and other existing columns as needed). |
| **Derived fields** | For backward compatibility with existing app logic, the data source computes: **Year work** = `(assignments + quizzes).clamp(0.0, 10.0)` (sum out of 10). **Attendance** = `lecture_attendance + section_attendance` (0–10: 7 lecture + 3 section). |
| **Files** | `lib/helpers/supabase_remote_data_source.dart`: `_getEvaluationsForOfferings`, `getEvaluationForCourse`. |

These mappings align with the documented [Standard Weights and Degree Breakdown](PREDICTION.md#31-standard-weights-percent-of-course) (e.g. Year work 10 pts, Attendance 10 pts).

---

## 2. Prediction System

### 2.1 Prediction Modes & Configuration

| Item | Detail |
|------|--------|
| **Modes** | **Mode 1** (with lab, fixed weights), **Mode 2** (no lab, fixed weights), **Mode 3** (doctor-defined weights per faculty × lab type). |
| **Mode selection** | In `DashboardCubit._enrichCoursesWithGradesAndPredictions`: if `facultyId != null`, use `PredictionSettingsRepository.getCustomTemplateIfSet(facultyId, hasLab)`. If it returns a config → **Mode 3** with that config; otherwise **Mode 1** (with lab) or **Mode 2** (no lab). This ensures standard weights are used unless the doctor has explicitly set custom weights. |
| **Doctor weights (Mode 3)** | Stored per `(facultyId, hasLab)`. Ephemeral mode: templates in backend RAM via `POST/GET /mode3-template`; Supabase Realtime broadcast `mode3_templates_broadcast:<facultyId>` notifies students when the doctor saves or resets. |
| **Template refresh when doctor changes weights** | When the student app receives the broadcast `mode3_template_updated`, it calls `PredictionSettingsRepository.clearSessionTemplateForFaculty(facultyId)` before reloading the dashboard. This clears the in-memory session cache for that doctor so the next prediction request fetches the updated template from the backend. Without this, the UI would keep showing old predictions after the doctor resets or changes attendance (or other) weights. |

See [PREDICTION.md](PREDICTION.md) and [DOCTOR_CHANGE_WEIGHTS.md](DOCTOR_CHANGE_WEIGHTS.md) for full behavior.

### 2.2 Standard Weights & Degree Breakdown

- **Standard weights (percent of course):** Midterm 40%, Assignments+Quizzes 20%, Lecture attendance 30%, Section attendance 10%.
- **Degree breakdown (raw points):** Midterm 20; Year work 10 (Assignments 5, Quizzes 5); Attendance 10 (Lecture 7, Section 3).

Documented in `lib/prediction/prediction_settings_repository.dart` (header comment) and [PREDICTION.md](PREDICTION.md) §§3.1–3.2.

### 2.3 Prediction Service (`lib/prediction/prediction.dart`)

| Change | Description |
|--------|-------------|
| **Current grade calculation** | “Current” percentage uses the standard weights above (midterm 40%, A+Q 20%, lecture 30%, section 10%) with `maxCurrent = 100.0`. |
| **API inputs** | Request to backend uses explicit `lecture_att`, `section_att`, `assignments`, `quizzes` (and other fields) as defined in the API contract. |
| **Prediction clamping** | `predicted_course_total` (or derived predicted %) is never shown lower than the computed current-only percentage; clamping is applied after the API response. |
| **Base URL resolution** | Stale or unreachable ngrok URLs from stored config are detected and ignored; fallback is to the default `predictionApiBaseUrl`. |

### 2.4 When Prediction Is Skipped

Prediction is run only when **final exam** is not yet entered (`evaluation['finalexam'] == null`). The dashboard does not overwrite actual final grades with predictions. Total/letter grades are computed client-side only when the course has a final exam (see `_fillTotalAndLetterIfNull` in the data source).

---

## 3. Student Dashboard UI

### 3.1 Dashboard Stats Row

| Change | Description |
|--------|-------------|
| **Widget** | `DashboardStatsRow` (`lib/Student/presentaion/widgets/dashboard_buildStatsRow.dart`) accepts: `coursesCount` (required), `averageCurrent` (optional), `averagePredicted` (optional). The “Avg” card is implemented as `_AvgCard` and shows both **Current** and **Predicted** averages when available. |
| **Averages** | `_computeAverageCurrent(filteredCourses)` = mean of current (or total) % over all courses with evaluation. `_computeAveragePredicted(filteredCourses)` = mean of `predicted_course_percentage` over courses that have a prediction. |
| **Display** | Two cards: **Courses** (count) and **Avg**. The Avg card shows “Current X.X%” and “Predicted X.X%” in a compact, FittedBox-scaled layout with label “Avg”. Both cards use consistent min height (76), padding (14/16), border radius (16), and icon size (22) for a professional look aligned with the Level/Semester row. |
| **Layout** | `IntrinsicHeight` + `CrossAxisAlignment.stretch` so both cards share the same height; FittedBox used for value and label text to avoid overflow. |

### 3.2 Course Overview & Course Details

| Change | Description |
|--------|-------------|
| **Current vs Predicted scale** | “Current” is always expressed as a percentage of the **full course** (0–100 scale), i.e. earned points so far / 100. “Predicted Total” is the predicted course percentage (0–100). This keeps the two comparable and avoids Current appearing higher than Predicted. |
| **Letter grades** | Letter grade is derived from **Predicted Total** when a prediction exists; otherwise from DB. **Current** is shown without a letter grade. A shared scale is used: `lib/helpers/grade_letter_scale.dart` → `totalToLetter(percent)` (A+ down to F), referenced by dashboard, course details, and the data source. |
| **Card color** | Course overview and course-detail “Current vs Predicted” card use the **predicted total** (when available) to determine gradient/shadow color, not the current grade, so the card reflects the expected outcome. |
| **Progress bar** | Dashboard cards and course-detail card use the same visual: a track with a “predicted” segment (lighter) and a “current” segment (darker). Height 8px, rounded. |
| **Grade breakdown** | Course details show Midterm, Year Work, Attendance, Predicted Final Exam (and AI prediction summary) with “X out of Y” and progress bars. No redundant “Predicted Final Exam: X / Y” line on the dashboard list cards. |
| **Predicted badge** | In `dashbourd_buildScoreChart.dart`, the predicted badge shows icon + percentage + letter grade; label “Predicted Total” is kept on one line (FittedBox). Current badge shows percentage only. Layout uses Flexible + FittedBox so badges do not overflow; when there is no prediction, the Current badge aligns left (no empty gap). |

### 3.3 Responsive & Theming

- Layout and spacing account for mobile, tablet, and desktop (e.g. `ResponsiveHelper`, `StaggeredAnimationList`). Responsive content uses a single `Column` with computed `topPadding`, `bottomPadding`, and `staggerMs` per breakpoint to avoid duplicated branches.
- Dark/light theme and app blue (no red) for current/predicted progress; existing app colors for cards and text.

### 3.4 Profile Card (Level & Semester)

| Change | Description |
|--------|-------------|
| **Chips** | Level and Semester chips use `FittedBox` for the label so full text (e.g. “Semester SPRING 2025/2026”) is visible without truncation. Semester chip uses `Expanded(flex: 2)` so it gets more width than Level. |
| **Session cache** | `PredictionSettingsRepository.clearSessionTemplateForFaculty(facultyId)` clears in-memory templates for that doctor (both has_lab true and false). Used when the Realtime “template updated” event is received so the next prediction uses the backend template. |

---

## 4. Teacher Dashboard & Lifecycle

| Change | Description |
|--------|-------------|
| **setState after dispose** | In `lib/Teacher/views/dashboard/teacher_dashboard_screen.dart`, all `setState` calls inside `_loadDashboardData` and `_loadOnlineData` are guarded with `if (!mounted) return;` so that state is not updated after the widget has been disposed. |

This removes “setState() called after dispose()” errors when navigating away or when async work completes after the screen is closed.

---

## 5. Configuration & API

| Item | Description |
|------|-------------|
| **Prediction API URL** | Optional base URL (e.g. ngrok) is persisted via `PredictionApiConfigRepository` (e.g. SharedPreferences). The app resolves the effective base URL and skips unreachable/stale URLs. |
| **Endpoints** | **POST /predict-mode**: main prediction endpoint (modes 1/2/3). **GET/POST /mode3-template**: get/set doctor weight templates (ephemeral in backend RAM when ephemeral mode is on). |

---

## 6. Dashboard Page Logic

| Change | Description |
|--------|-------------|
| **Cache load order** | `_loadCachedData()` is invoked from inside `_loadStudentData()` **after** `_studentId` (and `_studentName`) are set, so cached profile and courses are read with the correct student key. It is no longer called from `initState()` in parallel, which had caused cache to be read with `_studentId == null`. |
| **Search filter** | Filtering uses `hasSearch = _searchQuery?.isNotEmpty ?? false` and `query = (_searchQuery ?? '').toLowerCase()` once; no redundant null checks or `!` in the closure. |
| **Responsive content** | A single `Column` with `topPadding`, `bottomPadding`, and `staggerMs` derived from desktop/tablet/mobile so the same structure is reused and only spacing varies. |

## 7. Shared Helpers & Data Source

| Change | Description |
|--------|-------------|
| **Grade constants** | `lib/helpers/course_grade_constants.dart`: `courseTotalDegrees = 100`, `currentPartMaxNoLab`, `finalMaxNoLab`, etc., for consistent scaling. |
| **Letter scale** | `lib/helpers/grade_letter_scale.dart`: `totalToLetter(percent)` is the single source for percentage → letter (A+ … F). Used by dashboard, course details, and `supabase_remote_data_source.dart`. |
| **Total/letter only when final exists** | In `supabase_remote_data_source.dart`, `_fillTotalAndLetterIfNull` runs only when `finalexam` is present; it does not set `totalgrade`/`lettergrade` for incomplete courses, so prediction is not blocked. |

## 8. Teacher App

| Change | Description |
|--------|-------------|
| **Prediction weights** | Profile menu and prediction screen title use “Prediction weights” with subtitle “Customize weights for your courses”. See [DOCTOR_CHANGE_WEIGHTS.md](DOCTOR_CHANGE_WEIGHTS.md) for how a doctor (e.g. Hanafy) changes or resets weights. |

## 9. Files Touched (Summary)

| Area | Files |
|------|--------|
| **Data** | `lib/helpers/supabase_remote_data_source.dart` |
| **Helpers** | `lib/helpers/course_grade_constants.dart`, `lib/helpers/grade_letter_scale.dart` |
| **Prediction** | `lib/prediction/prediction.dart`, `lib/prediction/prediction_settings_repository.dart` (incl. `getCustomTemplateIfSet`, `clearSessionTemplateForFaculty`) |
| **Student UI** | `lib/Student/presentaion/screens/dashboard_page.dart`, `lib/Student/presentaion/widgets/dashboard_buildStatsRow.dart`, `lib/Student/presentaion/widgets/dashbourd_buildScoreChart.dart`, `lib/Student/presentaion/widgets/dashboard_buildProfileCard.dart` |
| **Student logic** | `lib/Student/presentaion/blocs/DashboardCubit/DashboardCubit.dart` (broadcast callback clears session template before reload) |
| **Teacher UI** | `lib/Teacher/views/dashboard/teacher_dashboard_screen.dart`, `lib/Teacher/screens/prediction_settings_screen.dart`, `lib/Teacher/screens/teacher_profile_screen.dart` |
| **Docs** | `docs/PREDICTION.md`, `docs/CHANGELOG_AND_CHANGES.md`, `docs/STANDARD_WEIGHTS_AND_DEGREES.md`, `docs/DOCTOR_CHANGE_WEIGHTS.md` |

---

## 10. References

- **Prediction behavior:** [PREDICTION.md](PREDICTION.md)
- **Grade scales and weights:** [GRADE_SCALES_AND_WEIGHTS.md](GRADE_SCALES_AND_WEIGHTS.md) / [STANDARD_WEIGHTS_AND_DEGREES.md](STANDARD_WEIGHTS_AND_DEGREES.md)
- **Architecture:** [ARCHITECTURE.md](ARCHITECTURE.md)
- **API:** [API_REFERENCE.md](API_REFERENCE.md)

---

*This changelog is maintained as the single place for a high-level, professional summary of changes to the application.*
