## API Reference

This document summarizes the public endpoints exposed by the grade‑prediction
API. All routes live under the same base URL, for example:

- Local development: `http://localhost:5000`
- Lab / LAN: `http://YOUR_PC_IP:5000`
- Cloud / Docker: `https://your-domain.example.com`

All responses are JSON.

---

### 1. `GET /health`

**Purpose:** Simple health check for monitoring and debugging.

**Request:**

```http
GET /health
```

**Response:**

```json
{
  "success": true,
  "data": {
    "status": "ok",
    "version": "1.0.0",
    "ml_model_loaded": true
  }
}
```

- `version`: API version (from `api.__version__`).
- `ml_model_loaded`: `true` if `models/grades_model.pkl` was loaded successfully.

---

### 2. `POST /predict`

**Purpose:** Predict final exam grade **out of 60** using the trained ML model
directly (no modes).

**Body:**

Either `attendance` (0–10) or `lecture_attendance` (0–7) + `section_attendance` (0–3):

```json
{
  "attendance": 8.0,
  "assignments": 4.0,
  "quizzes": 4.0,
  "practical": 7.0,
  "midterm": 15.0
}
```

All fields are required. Ranges:

- `attendance`: 0–10 (or use `lecture_attendance` 0–7 + `section_attendance` 0–3)
- `assignments`: 0–5
- `quizzes`: 0–5
- `practical`: 0–10
- `midterm`: 0–20

**Success response:**

```json
{
  "success": true,
  "data": {
    "predicted_final": 42.35
  }
}
```

**Error response:**

```json
{
  "success": false,
  "error": "'assignments' must be between 0 and 5",
  "code": "INVALID_GRADE"
}
```

---

### 3. `POST /predict-custom`

**Purpose:** Predict final exam using a **custom linear formula**:

\[
  \text{final} = \text{intercept} + \sum w_i \cdot \text{grade}_i
\]

clamped to \([0, \text{max\_final}]\).

**Body:**

```json
{
  "attendance": 8.0,
  "assignments": 4.0,
  "quizzes": 4.0,
  "practical": 7.0,
  "midterm": 15.0,

  "weights": {
    "attendance": 1.5,
    "assignments": 0.5,
    "quizzes": 0.5,
    "practical": 1.0,
    "midterm": 2.0
  },
  "intercept": 0.9,
  "max_final": 60.0
}
```

All grade fields must be in their usual ranges (see `/predict`).

- `weights`: non‑negative numbers for each feature (missing keys default to 0).
- `intercept`: number (default 0).
- `max_final`: positive number (default 60).

**Success response:**

```json
{
  "success": true,
  "data": {
    "predicted_final": 45.12
  }
}
```

---

### 4. `POST /predict-mode`

**Purpose:** Unified endpoint used by the mobile app. Supports:

- Mode 1 – with practical (final out of 50, total 100)
- Mode 2 – without practical (final out of 60, total 100)
- Mode 3 – custom (doctor‑defined weights and max final)

**Base body (all modes):**

Either combined attendance or institution-native format:

**Option A – Combined attendance (0–10):**

```json
{
  "attendance": 8.0,
  "assignments": 4.0,
  "quizzes": 4.2,
  "practical": 7.0,
  "midterm": 16.0,
  "mode": 1
}
```

**Option B – Institution-native (Lecture 7, Section 3):**

```json
{
  "lecture_attendance": 7.0,
  "section_attendance": 3.0,
  "assignments": 4.0,
  "quizzes": 4.2,
  "practical": 7.0,
  "midterm": 16.0,
  "mode": 1
}
```

- `lecture_attendance`: 0–7 (Lecture attendance)
- `section_attendance`: 0–3 (Section attendance)
- Combined internally: `attendance = (lecture/7)*7.5 + (section/3)*2.5` (0–10)
- Other fields: assignments 0–5, quizzes 0–5, practical 0–10, midterm 0–20

#### 4.1 Modes

- `mode = 1` – **with practical**
  - Uses ML model with all 5 inputs.
  - Final is scaled from 0–60 to 0–50.
  - Course total: 10 + 5 + 5 + 10 + 20 + 50 = 100.

- `mode = 2` – **without practical**
  - Forces `practical = 0`.
  - Final is out of 60.
  - Course total: 10 + 5 + 5 + 20 + 60 = 100.

- `mode = 3` – **custom**
  - Uses custom linear formula with either:
    - Raw slopes (`custom_weights`), or
    - Doctor percentage weights (`weights_percent`) – preferred.

#### 4.2 Custom mode (Mode 3) – raw weights (legacy)

```json
{
  "attendance": 8.0,
  "assignments": 4.0,
  "quizzes": 4.0,
  "practical": 7.0,
  "midterm": 16.0,

  "mode": 3,
  "custom_weights": {
    "attendance": 1.5,
    "assignments": 0.5,
    "quizzes": 0.5,
    "practical": 1.0,
    "midterm": 2.0
  },
  "custom_intercept": 0.9,
  "custom_max_final": 60.0,
  "has_practical": true
}
```

#### 4.3 Custom mode (Mode 3) – doctor percentage weights (recommended)

Standard weights: midterm 40%, assign+quiz 20%, lecture 30%, section 10%.

```json
{
  "attendance": 8.0,
  "assignments": 4.0,
  "quizzes": 4.0,
  "practical": 7.0,
  "midterm": 16.0,

  "mode": 3,
  "weights_percent": {
    "attendance": 30.0,
    "assignments": 10.0,
    "quizzes": 10.0,
    "practical": 10.0,
    "midterm": 40.0
  },
  "custom_intercept": 0.0,
  "custom_max_final": 60.0,
  "has_practical": true
}
```

Rules:

- Percentages must be non‑negative and sum to **~100** (±0.5 tolerance).
- `custom_max_final` is the final‑exam cap (e.g. 50 or 60).
- `has_practical`:
  - `true` → course has lab: course_max = 10 + 5 + 5 + 10 + 20 + custom_max_final.
  - `false` → no lab: course_max = 10 + 5 + 5 + 20 + custom_max_final.

#### 4.4 Response

On success:

```json
{
  "success": true,
  "data": {
    "predicted_final": 42.35,
    "mode_used": 1,
    "predicted_course_total": 88.2,
    "course_max": 100.0
  }
}
```

On validation error:

```json
{
  "success": false,
  "error": "Weight percentages must sum to 100 (got 92.50)",
  "code": "INVALID_WEIGHTS"
}
```

---

### 5. Error Codes (Common)

- `INVALID_JSON` – request body is not valid JSON.
- `MISSING_FIELD` – one of the required grade fields is missing.
- `INVALID_GRADE` – a grade is outside its allowed range.
- `INVALID_WEIGHTS` – weights or percentages invalid (wrong type, negative, or sum mismatch).
- `INVALID_INTERCEPT` – `custom_intercept` is not numeric.
- `INVALID_MAX_FINAL` – `max_final` / `custom_max_final` is not numeric or ≤ 0.
- `INVALID_MODE` – `mode` is not 1, 2, or 3.
- `MODEL_UNAVAILABLE` – ML model file missing or failed to load.
- `PREDICTION_FAILED` – generic failure (e.g., model unavailable for modes 1/2).

