# Prediction System — Full Documentation

This document describes **all prediction-related behavior** in the ClassTrack / QR-based student performance monitoring project: modes, data flow, doctor weights, API, and UI.

---

## 1. Overview

- **Purpose:** Predict the student’s **Final Course Grade** (0–100%) from current coursework (attendance, assignments, quizzes, midterm, and optionally lab). The system also returns a predicted final-exam score for display.
- **Backend:** Python API (e.g. `bin/app.py`) exposes:
  - `POST /predict-mode` — main endpoint used by the app (Mode 1/2/3, doctor weights).
  - `GET/POST /mode3-template` — store/retrieve per-doctor weight templates (No lab / With lab).
- **Flutter:** Uses `PredictionService` + `PredictionSettingsRepository` + `DashboardCubit` to load evaluations, choose mode/config, call the API, and show current vs predicted (with letter grades) on the student dashboard and course details.

---

## 2. Prediction Modes

| Mode | Enum | Description | When used |
|------|------|-------------|-----------|
| **Mode 1** | `PredictionMode.mode1WithPractical` | Course has lab; fixed weights (e.g. attendance, assignments, quizzes, practical, midterm). | Fallback when course has lab and **no** `facultyId`. |
| **Mode 2** | `PredictionMode.mode2WithoutPractical` | No lab; fixed weights (attendance, assignments, quizzes, midterm). Final exam max 60. | Fallback when course has **no** lab and **no** `facultyId`. |
| **Mode 3** | `PredictionMode.mode3Custom` | **Doctor-defined weights** per faculty. Two templates: **No lab** and **With lab**. | When course has `facultysnn` (facultyId); weights come from `PredictionSettingsRepository.getConfigForFaculty(facultyId, hasLab)`. |

- **Decision in app:** In `DashboardCubit._enrichCoursesWithGradesAndPredictions`:
  - If `facultyId != null` → **Mode 3** with `config = await _settingsRepo.getConfigForFaculty(facultyId, hasLab)`.
  - Else → **Mode 1** (hasLab) or **Mode 2** (!hasLab).

---

## 3. Data: Evaluation Schema (Supabase → App)

The app reads evaluation data from Supabase (`evaluationsheet`). The **mapping** used for prediction is:

| DB / Concept | Range | Notes |
|--------------|--------|--------|
| `lecture_attendance` | 0–7 | Lecture attendance |
| `section_attendance` | 0–3 | Section/tutorial attendance |
| **Attendance (combined)** | 0–10 | Preserves 30% lecture + 10% section: `(lecture/7)*7.5 + (section/3)*2.5`. Sent to API as single `attendance` 0–10. See [STANDARD_WEIGHTS_AND_DEGREES.md](STANDARD_WEIGHTS_AND_DEGREES.md). |
| `assignments` | 0–5 | Assignments score |
| `quizzes` | 0–5 | Quizzes score |
| **Year work** | 0–10 | `assignments + quizzes` (for display). For API, assignments and quizzes sent separately. |
| `midterm` | 0–20 | Midterm exam |
| `labscore` | 0–10 | Lab/practical (optional) |
| `finalexam` | — | If present, prediction is **skipped** for that course. |
| `totalgrade` | — | If present, prediction is **skipped**. |

### 3.1 Standard Weights (Percent of Course)

We predict **Final Grade** using these standard weight percentages:

| Component | Weight |
|-----------|--------|
| Midterm | 40% |
| Assignments + Quizzes (year work) | 20% |
| Lecture attendance | 30% |
| Section attendance | 10% |

### 3.2 Degree Breakdown (Raw Points)

| Component | Max points | Notes |
|------------|-------------|--------|
| **Midterm** | 20 | Midterm exam |
| **Year work** | **10** total | |
| ↳ Assignments | 5 | |
| ↳ Quizzes | 5 | |
| **Attendance** | **10** total | |
| ↳ Lecture attendance | 7 | |
| ↳ Section attendance | 3 | |

These maxima are used in the DB (`evaluationsheet`), in `supabase_remote_data_source.dart` (yearwork = assignments + quizzes; attendance from `(lecture/7)*7.5 + (section/3)*2.5`), and in `prediction.dart` when building the request and computing weighted current %. **Final exam:** 60 (no lab) → course total 100. See [STANDARD_WEIGHTS_AND_DEGREES.md](STANDARD_WEIGHTS_AND_DEGREES.md).

- **Current % (display):** In the app, “Current” can be:
  - From DB: `totalgrade` when available; or
  - **Computed** from components (e.g. midterm, yearwork, attendance, lab, final) with fixed maxima, then normalized to 0–100.
- **Predicted %:** Comes only from the backend response (`predicted_course_total` or fallback from current + predicted exam), and is **never shown lower than current** (clamped in `prediction.dart`).

---

## 4. Doctor Weights (Mode 3) — Per Faculty, Per Lab Type

- **Templates:** One set of weights for **No lab** (theory-only) and one for **With lab**.
- **Key:** `(faculty_id, has_lab)`.
- **Storage (current project):**
  - **Ephemeral:** `PredictionSettingsRepository.ephemeralTemplates == true` → templates are **not** stored in SharedPreferences or Supabase; they are sent to the **backend API** (`POST /mode3-template`) and kept in **backend RAM**. A Supabase **realtime broadcast** (`mode3_templates_broadcast:<facultyId>`) notifies the app when the doctor saves, so students can refresh and see new predictions.
  - **Optional stored mode:** If `ephemeralTemplates == false`, templates can be stored in SharedPreferences and/or Supabase table `prediction_mode3_templates` (columns: `faculty_id`, `has_lab`, `config`, `updated_at`).

### 4.1 Default Weights (Fallback When No Template Saved)

- **With lab:**  
  Midterm 40%, Assignments 10%, Quizzes 10%, Lecture attendance 30%, Practical 10%, Section 0%. `finalMax`: 50.
- **No lab:**  
  Midterm 40%, Assignments 10%, Quizzes 10%, Lecture attendance 30%, Section attendance 10%, Practical 0%. `finalMax`: 60.

Defined in `prediction_settings_repository.dart` as `defaultWeightsWithLab` and `defaultWeightsNoLab`.

### 4.2 Doctor UI: Prediction Settings Screen

- **Location:** Teacher flow — Prediction Settings (e.g. `lib/Teacher/screens/prediction_settings_screen.dart`).
- **Behavior:**
  - Doctor sets **% weights** for: Lecture attendance, Section attendance, Assignments, Quizzes, Midterm (and Practical for “With lab”). Total must equal 100%.
  - Two cards: **No lab** and **With lab**.
  - On **Save**:
    - `PredictionSettingsRepository.saveWeightsNoLab(facultyId, config)` or `saveWeightsWithLab(facultyId, config)`.
    - In ephemeral mode: `_setBackendTemplate(...)` → `POST /mode3-template` with `faculty_id`, `has_lab`, `weights_percent`, `custom_max_final`, `ui_config`.
    - Session cache updated: `applyTemplateFromBroadcast(...)`.
    - Broadcast sent on `mode3_templates_broadcast:<facultyId>` so student dashboards can reload.

### 4.3 Student Dashboard: How Mode 3 Is Used

- For each course, `DashboardCubit` has `facultyId` (e.g. `facultysnn` from `lecturecourseoffering`) and `hasLab`.
- If `facultyId != null`:
  - Subscribes to `mode3_templates_broadcast:<facultyId>` so that when the doctor saves, dashboard reloads.
  - Uses **Mode 3** and `config = await _settingsRepo.getConfigForFaculty(facultyId, hasLab)`.
  - `getConfigForFaculty`:
    1. Returns session cache if present.
    2. Else in ephemeral mode fetches from backend `GET /mode3-template?faculty_id=...&has_lab=...`.
    3. Else returns default (No lab or With lab).
  - Calls `predictionService.predictCourseFromEvaluation(evaluation, mode: mode3Custom, config: config, facultyId: facultyId, hasLab: hasLab)`.
- So: **any change in the doctor’s weights affects only the courses that this doctor teaches** (and only the matching lab type). Another doctor’s template does not affect this doctor’s courses.

---

## 5. API Used by the App

### 5.1 Prediction Request: `POST /predict-mode`

- **Base URL:** From `predictionApiBaseUrl` in `prediction.dart` or from `PredictionApiConfigRepository.getBaseUrl()` (e.g. saved ngrok URL).
- **Path:** `predictionApiPath` = `/predict-mode`.
- **Body (JSON):**
  - `attendance` (0–10)
  - `assignments` (0–5)
  - `quizzes` (0–5)
  - `practical` (0–10, 0 if no lab)
  - `midterm` (0–20)
  - `mode`: 1 | 2 | 3
  - For **Mode 3** (optional): `weights_percent` (attendance, assignments, quizzes, practical, midterm), `custom_max_final`, `has_practical`; or `faculty_id` + `has_lab` so backend loads its stored template.
- **Response:**  
  `success`, `data`: `predicted_final`, `predicted_course_total`, `course_max` (and any other fields the backend returns).

### 5.2 Template Storage (Mode 3): `GET/POST /mode3-template`

- **GET** `?faculty_id=...&has_lab=true|false` — returns stored template for that (faculty_id, has_lab).
- **POST** — body: `faculty_id`, `has_lab`, `weights_percent`, `custom_max_final`, `ui_config`, etc. Stores template in backend (e.g. in-memory map keyed by (faculty_id, has_lab)).

Used by `PredictionSettingsRepository._getBackendTemplate` and `_setBackendTemplate`.

---

## 6. Main Flutter Components

| Component | Role |
|-----------|------|
| `lib/prediction/prediction.dart` | `PredictionService`: builds request from evaluation, calls `POST /predict-mode`, parses result; `PredictionMode`, `PredictionModeConfig`, `PredictionResult`. |
| `lib/prediction/prediction_settings_repository.dart` | Templates per (facultyId, hasLab): get/save, backend GET/POST `/mode3-template`, session cache, broadcast. |
| `lib/prediction/prediction_api_config_repository.dart` | Persists optional Prediction API base URL (e.g. ngrok) in SharedPreferences. |
| `lib/Student/presentaion/blocs/DashboardCubit/DashboardCubit.dart` | Loads courses + evaluations; for each course chooses mode and config (Mode 3 with `getConfigForFaculty` when facultyId present); calls `predictCourseFromEvaluation`; attaches `predicted_exam_score`, `predicted_exam_max`, `predicted_course_percentage` to course; subscribes to template broadcast. |
| `lib/Student/presentaion/screens/dashboard_page.dart` | Student dashboard UI: course list, course details sheet. Shows **Current** and **Predicted** with **letter grades** (from DB or from `_letterFromScore(percent)`). |
| `lib/Student/presentaion/widgets/dashbourd_buildScoreChart.dart` | Course overview cards: current %, predicted %, letter under each, progress bar, “On track for ~X% final”. |
| `lib/Teacher/screens/prediction_settings_screen.dart` | Doctor UI: set weights for No lab / With lab, validate total 100%, Save → `saveWeightsNoLab` / `saveWeightsWithLab`. |
| `lib/main.dart` | Provides `PredictionService(apiConfigRepository: PredictionApiConfigRepository())` and `DashboardCubit(remote, predictionService)`. |

---

## 7. Letter Grades

- **Source:** Either from DB (`evaluation['lettergrade']`) or computed from percentage using the same scale everywhere (e.g. A+ ≥97, A ≥93, …, D ≥60, F &lt;60). Implemented in:
  - `dashboard_page.dart`: `_letterFromScore` in `_buildOverallGradeCard` (course details).
  - `dashbourd_buildScoreChart.dart`: `_letterFromScore` in `_ScoreChartCard` (overview cards); letter shown under current % and under predicted % (no “Current”/“Predicted” label for a cleaner look).
- **Usage:** Display only; not sent to the prediction API.

---

## 8. When Prediction Is Skipped

- If the course already has **final exam** or **total grade** in the evaluation, the dashboard **does not** call the prediction API for that course (no overwriting of actual final grade). So `predicted_exam_score`, `predicted_exam_max`, `predicted_course_percentage` are only set when `finalexam` and `totalgrade` are null.

---

## 9. Summary Table

| Item | Description |
|------|-------------|
| **Modes** | 1 (with lab, fixed), 2 (no lab, fixed), 3 (doctor custom per faculty × has_lab). |
| **Doctor weights** | Per (facultyId, hasLab). Stored in backend RAM (ephemeral); optional Supabase table if ephemeral off. |
| **Student view** | Current % + letter, Predicted % + letter; predicted only when final/total not yet set. |
| **API** | `POST /predict-mode` for prediction; `GET/POST /mode3-template` for doctor templates. |
| **Realtime** | Broadcast on `mode3_templates_broadcast:<facultyId>` so students see new weights after doctor saves. |

This is the full picture of **all prediction behavior** in the project as implemented in the codebase above.
