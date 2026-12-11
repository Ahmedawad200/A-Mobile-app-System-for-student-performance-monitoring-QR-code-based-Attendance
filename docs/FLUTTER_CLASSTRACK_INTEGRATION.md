# Flutter ClassTrack: UI and API Connection Guide

This document explains **how to connect your ClassTrack Flutter app to the Grade Prediction API** and **how to show the results in the UI**. Use it as the single reference for integration.

---

## 1. What You Need From the API

- **Use this endpoint:** `POST /predict-mode` (unified; supports all grading modes). Do **not** use `POST /predict` if you send mode/custom weights or need `predicted_course_total` / `course_max` — `/predict` returns only `predicted_final`. In the app set e.g. `predictionApiPath = '/predict-mode'`.
- **Input:** Student grades (attendance, assignments, quizzes, practical, midterm) + mode (1, 2, or 3) + optional custom weights for mode 3.
- **Output:** Predicted final exam mark, predicted course total, and course max so you can show a “Predicted %” in the UI.

**Prediction settings sync:** This project can run in an **ephemeral mode** where doctor weight changes are broadcast in realtime and **not stored** (students see updated predictions immediately while online). See `PREDICTION_SETTINGS_EPHEMERAL_MODE.md`.

---

## 2. Base URL and Connection

### Where the API Runs

| Environment | Base URL example | When to use |
|-------------|------------------|-------------|
| **Local (dev)** | `http://localhost:5000` or `http://10.0.2.2:5000` (Android emulator) | Development on your PC |
| **Lab / same Wi‑Fi** | `http://192.168.x.x:5000` (your PC’s IP) | Stable URL for lab devices; set once in app settings |
| **ngrok (temporary)** | `https://xxxx.ngrok-free.app` | Quick test from phone; URL changes when ngrok restarts |
| **Production / Docker** | `https://your-api.example.com` | Deployed server |

### Where to Store the Base URL in ClassTrack

- **Do not** hardcode the URL in source code for production.
- Store it in one of:
  - **SharedPreferences** or **flutter_secure_storage** (e.g. key `prediction_api_base_url`).
  - A **config/settings screen** where the teacher or admin enters the URL.
  - A **remote config** or **Firebase/Supabase** config table, if you use it.
- For **development**, you can use a constant or `.env` (e.g. `lib/config/api_config.dart` with a dev default).

Example (concept only):

```dart
// Example: load once at app start or from settings
String get baseUrl => sharedPrefs.getString('prediction_api_base_url') ?? 'http://10.0.2.2:5000';
```

---

## 3. The Endpoint: `POST /predict-mode`

### URL

```
POST {baseUrl}/predict-mode
```

Example: `POST http://192.168.1.5:5000/predict-mode`

### Headers

```dart
headers: {
  'Content-Type': 'application/json',
  // If you use ngrok and get an HTML warning page, add:
  // 'ngrok-skip-browser-warning': 'true',
}
```

### Request Body (JSON)

All **grade fields are required**. Ranges must match the API (see table below).

| Field | Type | Range | Notes |
|-------|------|--------|--------|
| `attendance` | number | 0–10 | Combined attendance: `(lecture/7)*7.5 + (section/3)*2.5` (see STANDARD_WEIGHTS_AND_DEGREES.md) |
| `assignments` | number | 0–5 | Assignments |
| `quizzes` | number | 0–5 | Quizzes |
| `practical` | number | 0–10 | Lab / section (use 0 if course has no lab) |
| `midterm` | number | 0–20 | Midterm exam |
| `mode` | number | 1, 2, or 3 | 1 = with lab, 2 = no lab, 3 = custom weights |

**Minimal body (mode 1 or 2):**

```json
{
  "attendance": 8,
  "assignments": 4,
  "quizzes": 4,
  "practical": 7,
  "midterm": 15,
  "mode": 1
}
```

**With custom weights (mode 3)** – when the doctor has set weights in Prediction Settings:

```json
{
  "attendance": 8,
  "assignments": 4,
  "quizzes": 4,
  "practical": 7,
  "midterm": 15,
  "mode": 3,
  "weights_percent": {
    "attendance": 30,
    "assignments": 10,
    "quizzes": 10,
    "practical": 10,
    "midterm": 40
  },
  "custom_max_final": 60,
  "has_practical": true
}
```

- `weights_percent`: must sum to 100. **No lab:** app sends `attendance` = Lecture + Section (combined). **With lab:** `attendance` = lecture only, `practical` = lab. Defaults: midterm 40%, assign+quiz 20%, lecture 30%, section (or section+practical) 10%.
- `custom_max_final`: usually 60 (no lab) or 50 (with lab) so course total = 100.
- `has_practical`: `true` if the course has a lab component.

---

## 4. Response: What to Use in the UI

### Success (HTTP 200)

```json
{
  "success": true,
  "data": {
    "predicted_final": 43.5,
    "mode_used": 1,
    "predicted_course_total": 81.5,
    "course_max": 100
  }
}
```

| Field | Meaning | How to use in ClassTrack UI |
|-------|---------|-----------------------------|
| `predicted_final` | Predicted **final exam** mark (out of 50 or 60 depending on mode) | Show as “Predicted final exam: 43.5 / 50” (or “/ 60”) |
| `predicted_course_total` | Predicted **total course marks** (current + predicted final, clamped) | Sum of what the student has so far + predicted final |
| `course_max` | Maximum total course marks (usually 100) | Use to compute **Predicted %** |
| `mode_used` | 1, 2, or 3 | Optional: show which mode was used |

### Predicted % in the UI

Use the same formula everywhere so labels are consistent:

```dart
double predictedPercent = (data['predicted_course_total'] as num).toDouble() /
    (data['course_max'] as num).toDouble() * 100;
// Show: "Predicted: ${predictedPercent.toStringAsFixed(1)}%"
```

So:
- **Card 1:** “Predicted final exam: **43.5** / 50” (from `predicted_final` and mode).
- **Card 2:** “Predicted course: **81.5%**” (from `predicted_course_total / course_max * 100`).

### Error (HTTP 4xx / 5xx)

```json
{
  "success": false,
  "error": "'attendance' must be between 0 and 10",
  "code": "INVALID_GRADE"
}
```

- Show `error` to the user (or a short message like “Invalid grades”).
- Use `code` (e.g. `INVALID_GRADE`, `MISSING_FIELD`, `MODEL_UNAVAILABLE`) if you want to show different messages or retry logic.

---

## 5. Mapping From Your Database (Supabase / ClassTrack) to the API

Often your DB stores something different from the API’s five numbers. You must **map your fields to the API’s ranges** before calling `/predict-mode`. For **Lecture 7, Section 3, Assignments & Quizzes 5 each, Midterm 20** and standard weights (Midterm 40%, Assignments & Quizzes 20%, Lecture 30%, Section 10%), see [GRADE_SCALES_AND_WEIGHTS.md](GRADE_SCALES_AND_WEIGHTS.md).

### Example: One Row Per Student/Course (e.g. “evaluation”)

Assume you have something like:

- `attendance` or `lecture_attendance` (maybe 0–10 or 0–100)
- `yearwork` (0–5) – sometimes one value for “assignments + quizzes”
- `labscore` or `practical` (0–10)
- `midterm` (0–20 or 0–100)

**Mapping rules (adjust to your DB):**

| Your DB field | API field | How to convert |
|---------------|-----------|-----------------|
| Lecture attendance (0–10) | `attendance` | Use as is, clamp 0–10 |
| Lecture attendance (0–100) | `attendance` | `value / 10` then clamp 0–10 |
| Yearwork (0–5) | `assignments` + `quizzes` | If you don’t split: use `yearwork` for both, or e.g. `assignments = yearwork`, `quizzes = yearwork` (same total effect) |
| Assignments (0–5) | `assignments` | Clamp 0–5 |
| Quizzes (0–5) | `quizzes` | Clamp 0–5 |
| Lab score (0–10) | `practical` | Clamp 0–10 |
| Midterm (0–20) | `midterm` | Use as is |
| Midterm (0–100) | `midterm` | `value / 5` then clamp 0–20 |

**Dart example: build body from evaluation map**

```dart
Map<String, dynamic> evaluation = ...; // from Supabase / your DB

double attendance = ((evaluation['attendance'] ?? evaluation['lecture_attendance']) as num?)?.toDouble() ?? 0.0;
attendance = attendance.clamp(0.0, 10.0);
// If DB stores 0-100: attendance = (attendance / 10.0).clamp(0.0, 10.0);

double yearwork = (evaluation['yearwork'] as num?)?.toDouble() ?? 0.0;
yearwork = yearwork.clamp(0.0, 5.0);
double assignments = yearwork; // or split if you have separate fields
double quizzes = yearwork;

double practical = ((evaluation['labscore'] ?? evaluation['practical']) as num?)?.toDouble() ?? 0.0;
practical = practical.clamp(0.0, 10.0);

double midterm = (evaluation['midterm'] as num?)?.toDouble() ?? 0.0;
midterm = midterm.clamp(0.0, 20.0);
// If DB stores 0-100: midterm = (midterm / 5.0).clamp(0.0, 20.0);

int mode = evaluation['has_lab'] == true ? 1 : 2;
// Or use doctor’s choice: mode = 3 with weights_percent from settings
```

Then send `{ "attendance": attendance, "assignments": assignments, "quizzes": quizzes, "practical": practical, "midterm": midterm, "mode": mode }`.

---

## 6. Choosing the Mode (1, 2, or 3)

- **Mode 1** – Course **has** lab/practical. Final is out of 50, course total 100.
- **Mode 2** – Course **has no** lab. `practical` is ignored (send 0). Final is out of 60, course total 100.
- **Mode 3** – Doctor chose **custom weights** in app settings. Send `weights_percent`, `custom_max_final`, and `has_practical` from the saved settings.

In ClassTrack you typically:
- Store per course whether it has a lab (`has_lab` or similar).
- If no custom weights: use `mode = has_lab ? 1 : 2`.
- If the doctor configured custom weights for that course: use `mode = 3` and send the saved `weights_percent`, `custom_max_final`, and `has_practical`.

---

## 7. Flutter: Service and Model Classes

### Result model

```dart
class PredictionResult {
  final double predictedFinal;       // Exam mark (out of 50 or 60)
  final double predictedCourseTotal; // Total course marks
  final double courseMax;            // Usually 100

  const PredictionResult({
    required this.predictedFinal,
    required this.predictedCourseTotal,
    required this.courseMax,
  });

  double get predictedPercent => courseMax > 0
      ? (predictedCourseTotal / courseMax) * 100
      : 0.0;
}
```

### Service (single method for ClassTrack)

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class PredictionService {
  PredictionService({required this.baseUrl});
  final String baseUrl;

  Future<PredictionResult?> predict({
    required double attendance,
    required double assignments,
    required double quizzes,
    required double practical,
    required double midterm,
    int mode = 1,
    Map<String, double>? weightsPercent,
    double? customMaxFinal,
    bool? hasPractical,
  }) async {
    try {
      final body = <String, dynamic>{
        'attendance': attendance.clamp(0.0, 10.0),
        'assignments': assignments.clamp(0.0, 5.0),
        'quizzes': quizzes.clamp(0.0, 5.0),
        'practical': practical.clamp(0.0, 10.0),
        'midterm': midterm.clamp(0.0, 20.0),
        'mode': mode,
      };
      if (mode == 3 && weightsPercent != null) {
        body['weights_percent'] = weightsPercent;
        body['custom_max_final'] = customMaxFinal ?? 60;
        body['has_practical'] = hasPractical ?? true;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/predict-mode'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && json['success'] == true) {
        final data = json['data'] as Map<String, dynamic>;
        return PredictionResult(
          predictedFinal: (data['predicted_final'] as num).toDouble(),
          predictedCourseTotal: (data['predicted_course_total'] as num).toDouble(),
          courseMax: (data['course_max'] as num).toDouble(),
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
```

- Use `PredictionService(baseUrl: yourStoredBaseUrl)`.
- On error or non-200, you can parse `json['error']` and `json['code']` to show a message.

---

## 8. UI: What to Show and Where

### Suggested layout (e.g. student course / dashboard)

1. **Loading**  
   While `predict()` is in progress, show a small loader or skeleton where the prediction cards will be.

2. **Predicted final exam**  
   - Text like: “Predicted final exam: **43.5** / 50” (or “/ 60” for mode 2).  
   - Use `result.predictedFinal` and the max (50 or 60) from the mode or from doctor settings.

3. **Predicted course %**  
   - Text like: “Predicted course: **81.5%**”.  
   - Use `result.predictedPercent` (or `predictedCourseTotal / courseMax * 100`).

4. **Error**  
   - If `result == null`, show a short message: “Could not load prediction” or “Check grades and try again”, and optionally the API `error` string.

### Where to call the API

- **Student view:** When the student opens a course or the “grades / prediction” screen, load evaluation data (from Supabase or your backend), map to the five grades + mode, then call `PredictionService.predict(...)` and set the result in state (e.g. `PredictionResult?`).
- **Teacher view:** Same idea: when viewing a student’s grades for a course, call the API with that student’s grades and the course’s mode/settings, then show the same two numbers (predicted final, predicted %).

---

## 9. Checklist for ClassTrack

- [ ] Set API base URL (in code or via settings/repository) and pass it into `PredictionService`.
- [ ] Map your DB fields (attendance, yearwork, lab, midterm) to API ranges and build the JSON body.
- [ ] Call `POST {baseUrl}/predict-mode` with the correct `mode` (1, 2, or 3) and optional `weights_percent` for mode 3.
- [ ] Parse `predicted_final`, `predicted_course_total`, `course_max` and show:
  - “Predicted final exam: X / 50 (or 60)”
  - “Predicted course: Y%” using `predicted_course_total / course_max * 100`
- [ ] Handle loading (show spinner/skeleton) and errors (show message; optional: show `error` from API).
- [ ] If the app runs in a browser and the API is on another origin, enable CORS on the API (`ALLOW_CORS=1`) and retest.

---

## 10. ClassTrack Implementation Summary (App ↔ API)

This section documents how ClassTrack is wired to the Prediction API (QR attendance 1): where the URL is stored, how the doctor configures weights, and how predictions use that config.

### 10.1 Linking the app to the API

- **Base URL**  
  The app uses a default base URL defined in `lib/prediction/prediction.dart` (`predictionApiBaseUrl`). Optionally, `PredictionService` can be given a `PredictionApiConfigRepository` so the URL is read from storage on each request (e.g. if a settings screen for the API URL is re-enabled).

- **Wiring in the app**  
  In `main.dart`, `PredictionService` is created with `PredictionApiConfigRepository()` so it can use a stored URL when set; otherwise it uses the default.

### 10.2 Doctor settings: Prediction Settings page

- **Two global weight templates (no per-course editing)**  
  The doctor sets weights once per **type** of course:
  - **All courses WITH lab**  
    Lecture attendance (%), Assignments (%), Quizzes (%), Practical / Lab (%), Midterm (%). Total must be 100%. Stored as the “with lab” template and applied to every course that has a lab.
  - **All courses WITHOUT lab**  
    Lecture attendance (%), **Section attendance** (%), Assignments (%), Quizzes (%), Midterm (%). Total must be 100%. Stored as the “no lab” template and applied to every course that has no lab.

- **How weights are sent to the API**  
  For **no lab**, the app combines Lecture + Section into a single `weights_percent['attendance']` so the API still receives five keys: `attendance`, `assignments`, `quizzes`, `practical` (0), `midterm`. For **with lab**, `attendance` is lecture only; `practical` is the lab weight.

- **Using doctor settings in prediction**  
  In `DashboardCubit`, the app uses `getConfigForFaculty(facultyId, hasLab)` to get the stored template (with lab or no lab). It always uses **Mode 3** with that template’s `weights_percent`, `custom_max_final`, and `has_practical`, and sends them to `POST /predict-mode`.

### 10.3 How to use (step by step)

1. **Run the API (QR attendance 1)**  
   In a terminal:
   ```powershell
   cd "C:\Users\Dell\Downloads\QR attendance 1"
   .\venv\Scripts\Activate.ps1
   python bin/app.py
   ```

2. **Run ngrok (optional)**  
   In a second terminal:
   ```powershell
   ngrok http 5000
   ```
   Copy the HTTPS URL. If the app supports an API URL setting, set it there; otherwise ensure the default in code points to your server (e.g. ngrok or `http://IP:5000`).

3. **In the Flutter app**  
   - Log in as **Doctor** → **Profile** → **Prediction Settings**.
   - Set weights for **All courses WITH lab** (Lecture, Assignments, Quizzes, Practical, Midterm; sum 100%) and tap **Save**.
   - Set weights for **All courses WITHOUT lab** (Lecture, Section attendance, Assignments, Quizzes, Midterm; sum 100%) and tap **Save**.

4. **When the student opens the dashboard**  
   The app calls the API using the **base URL** and the **template** that matches each course (with lab or no lab). Predictions use the doctor’s weights without per-course configuration.

---

## 11. Quick Reference

| Item | Value |
|------|--------|
| Endpoint | `POST {baseUrl}/predict-mode` |
| Health check | `GET {baseUrl}/health` |
| Request | JSON: `attendance`, `assignments`, `quizzes`, `practical`, `midterm` (0–10, 0–5, 0–5, 0–10, 0–20), `mode` (1, 2, or 3), and for mode 3: `weights_percent`, `custom_max_final`, `has_practical` |
| Success | `data.predicted_final`, `data.predicted_course_total`, `data.course_max` |
| Predicted % | `predicted_course_total / course_max * 100` |
| Default weights (mode 3) | **No lab:** midterm 40%, assign+quiz 20%, lecture 30%, section 10% (API receives `attendance` = lecture+section). **With lab:** midterm 40%, assign+quiz 20%, lecture 30%, practical 10%. |

For full API details (all endpoints, error codes), see `docs/API_REFERENCE.md`. For deployment (local, Docker, lab URL), see `docs/DEPLOYMENT.md`.
