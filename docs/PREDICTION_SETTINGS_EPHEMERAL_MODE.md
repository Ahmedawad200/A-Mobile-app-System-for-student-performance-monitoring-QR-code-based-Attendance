# Ephemeral Prediction Settings (No DB Storage)

This document describes the **ephemeral (no DB storage)** Mode 3 weight flow:

- The **doctor** changes prediction weights.
- **Students immediately see** the updated final prediction on the dashboard chart.
- **Nothing is stored in Supabase tables / DB** and **no templates are stored on the phone**.

In this flow the **backend API process holds the latest template in RAM** (in-memory).

---

## 1. Goals and non-goals

### Goals

- Doctor changes weights → student dashboard prediction updates **automatically**.
- **No DB persistence**: no Supabase table is used.
- **No phone persistence**: no SharedPreferences templates are used.
- No need to create a `prediction_mode3_templates` table or RLS policies.

### Non-goals

- Permanent storage (templates survive server restart).
- Offline behavior (no network).

---

## 2. Where this is implemented

### Configuration flag

**File:** `lib/prediction/prediction_settings_repository.dart`

- `PredictionSettingsRepository.ephemeralTemplates = true`

When true:

- No writes to Supabase tables.
- No writes to SharedPreferences templates.
- Templates are stored in the **prediction backend** (Flask API) **in RAM**.

### Doctor: save template to backend + broadcast refresh notification

**File:** `lib/prediction/prediction_settings_repository.dart`

When the doctor presses **Save** in `PredictionSettingsScreen`, the app calls:

- `saveWeightsNoLab(facultyId, config)`
- `saveWeightsWithLab(facultyId, config)`

In ephemeral mode these methods:

1. Send the template to the backend API (in-memory) using `POST /mode3-template`.
2. Send a **Supabase Realtime broadcast** (notification only) so online students refresh immediately:

- Channel: `mode3_templates_broadcast:{facultyId}`
- Event: `mode3_template_updated`
- Payload:
  - `faculty_id`
  - `has_lab`

### Student: listen to broadcast and refresh dashboard

**File:** `lib/Student/presentaion/blocs/DashboardCubit/DashboardCubit.dart`

The dashboard subscribes to the same broadcast channel:

- Channel: `mode3_templates_broadcast:{facultyId}`
- Event: `mode3_template_updated`

On receive:

1. Reload dashboard silently: `loadDashboard(studentId, showLoading: false)`
2. New prediction requests use Mode 3 **template lookup** (backend reads by `faculty_id` + `has_lab`).

---

## 3. Requirements

- Both devices must be **online**.
- Both devices must be connected to the same Supabase project (auth configured).
- Realtime must be enabled (Supabase Realtime / websockets).
- The prediction backend must be reachable from both devices (same base URL).

---

## 4. What the student sees

In the student dashboard:

- `predicted_exam_score` updates
- `predicted_course_percentage` updates

If the student was offline when the doctor saved:

- They won’t get the broadcast immediately.
- But **when they open the app later**, predictions will use the latest template because the backend keeps it in memory (until the backend restarts).

