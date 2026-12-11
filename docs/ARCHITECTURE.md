## Architecture Overview

This document describes how the grade‑prediction components fit together.

### Code layout (project root)

```
api/           # Backend package: app, config, predictor, validation
bin/           # Entry point: bin/app.py
models/        # Trained model: grades_model.pkl
scripts/       # Training, evaluation, export, verification scripts
tests/         # API tests (run: python tests/test_api.py or pytest tests/)
docs/          # Architecture, API reference, algorithm, deployment
dart/          # Offline predictor (Dart) and constants
```

**Components:** Python Prediction API (Flask), trained Linear Regression model, Dart offline predictor, Flutter mobile app (teacher + student flows).  
**Why Linear Regression and Flask?** See `docs/TECHNOLOGY_CHOICES.md`.

### High‑Level Components
- **Backend API (`api/`)**
  - `app.py`: Flask app exposing `/health`, `/predict`, `/predict-custom`, `/predict-mode`.
  - `predictor.py`: loads the trained model, implements:
    - `predict_ml` (0–60 final exam)
    - `predict_custom_formula` (doctor‑defined weights)
    - `predict_for_mode` (Mode 1, 2, 3 logic)
  - `validation.py`: validates grades, weights, and `max_final`.
  - `config.py`: defines grade ranges and feature names shared by all components.
- **Model (`models/`)**
  - `grades_model.pkl`: sklearn `LinearRegression` trained on synthetic / sampled data.
  - Training code in `scripts/train_improved_model.py`.
- **Dart Offline Predictor (`dart/`)**
  - `grade_constants.dart`: grade modes, component keys, max scores.
  - `grade_predictor.dart`: pure Dart implementation of the same math as the Python model.
  - Coefficients and intercept are exported from Python using
    `scripts/export_dart_coefficients.py`.
- **Tests & Analysis (`scripts/`, `tests/`)**
  - `scripts/verify_app_predictions.py`: compare API math against a real app screenshot.
  - `scripts/check_predictions.py`: quick sanity‑check of predictions for sample inputs.
  - `scripts/verify_custom_mode_weights.py`: verify custom (Mode 3) weights mapping.
  - `tests/`: automated tests around the API and helpers.
---
### Data Flow: Student Dashboard Prediction
1. **Supabase / DB evaluation row**  
   For a given student and course, the DB stores:
   - `attendance` (0–10)
   - `yearwork` (0–5) → represents assignments + quizzes
   - `labscore` (0–10)
   - `midterm` (0–20)
2. **Flutter app – prediction mapping**  
   In the mobile app, `PredictionService.predictCourseFromEvaluation`:
   - Maps `yearwork` 0–5 to assignments (0–5) and quizzes (0–5).
   - Determines `hasPractical` from course metadata.
   - Chooses a prediction mode:
     - Mode 1 (with practical) if course has lab.
     - Mode 2 (without practical) otherwise.
     - Mode 3 (custom) if explicitly configured by the doctor (for tools / experiments).
3. **API call (`POST /predict-mode`)**  
   The app sends:
   - `attendance`, `assignments`, `quizzes`, `practical`, `midterm` (clamped to ranges).
   - `mode`: 1, 2, or 3.
   - For Mode 3: optional `weights_percent`, `custom_max_final`, `has_practical`.
4. **Backend processing**
   - `validation.validate_grades` ensures all inputs are numeric and in range.
   - For Mode 3:
     - If `weights_percent` is provided:
       - Sum must be ~100%.
       - Each percentage is mapped to an internal slope using the grade ranges and
         `custom_max_final` as documented in `docs/CODE_AND_ALGORITHM.md`.
     - Otherwise, raw `custom_weights` are validated.
   - `predictor.predict_for_mode` computes `predicted_final`:
     - Mode 1/2: uses the ML model (with or without practical, scaled as needed).
     - Mode 3: uses the custom linear formula.
   - `app.py` then computes:
     - `current_components` (sum of year‑work + midterm).
     - `course_max` (depends on mode and `custom_max_final`).
     - `predicted_course_total = clamp(current_components + predicted_final, 0, course_max)`.
5. **Response to app**
   - JSON:
     - `predicted_final`
     - `predicted_course_total`
     - `course_max`
     - `mode_used`
   - The Flutter app uses:
     - `predicted_final` for “Final exam prediction”.
     - `predicted_course_total` / `course_max` to show “Predicted %”.
---
### Data Flow: Doctor Custom Weights (Mode 3)
1. **Doctor configures weights in the mobile app**
   - On `PredictionSettingsScreen`, a doctor selects per‑course:
     - Percentages for:
       - Lecture attendance
       - Assignments
       - Quizzes
       - Practical/section
       - Midterm
     - `finalMax` (e.g. 60 for a 60‑mark final).
   - The app validates that percentages sum to 100 and stores the config via
     `PredictionSettingsRepository`.
2. **App → API for Mode 3**
   - When Mode 3 is active, the app sends:
     - `mode: 3`
     - `weights_percent`: component → percentage (sum = 100)
     - `custom_max_final`: same `finalMax` the doctor configured
     - `has_practical`: true/false based on course metadata
3. **Backend conversion & prediction**
   - `validation.validate_weight_percentages`:
     - Checks percentages sum to ~100.
     - Converts each percentage into a slope using the component’s max value and
       `custom_max_final`.
   - `predictor.predict_custom_formula` uses these slopes to compute a final exam prediction.
4. **Parity with Dart**
   - For offline use (or future tooling), Dart can apply the same mapping:
     - Normalize doctor‑entered weights to 100%.
     - Produce the same slopes as the backend for a given `customMaxFinal`.
   - This keeps predictions consistent whether they come from Python or Dart.
---
### Where to Look Next
- **Contributing (run, test, modify):** `CONTRIBUTING.md`
- **Why Linear Regression and Flask?** `docs/TECHNOLOGY_CHOICES.md`
- **Math & equations:** `docs/CODE_AND_ALGORITHM.md`
- **API details & example requests:** `README.md` and `docs/API_REFERENCE.md`
- **Deployment (local, Docker, lab):** `docs/DEPLOYMENT.md`
- **Model training:** `scripts/train_improved_model.py` and `docs/MODEL_TRAINING.md`
- **Offline predictor usage (Dart):** `dart/README.md`
- **Flutter ClassTrack UI & connection:** `docs/FLUTTER_CLASSTRACK_INTEGRATION.md`

