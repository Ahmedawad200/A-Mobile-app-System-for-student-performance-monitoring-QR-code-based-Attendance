# Complete Code, Features, and Mathematical Equations — For Discussion with Doctor

This document explains the **QR Attendance / Grade Prediction** system: all code components, features, and every mathematical equation used. It is written for discussion with your academic supervisor (doctor).

---

## 1. Project Purpose and Overview

The system **predicts a student’s final exam grade** (0–60 or 0–50 depending on course type) from five inputs:

- **Attendance** (0–10) — year-work attendance  
- **Assignments** (0–5) — year-work assignments  
- **Quizzes** (0–5) — year-work quizzes  
- **Practical** (0–10) — lab / practical work  
- **Midterm** (0–20) — midterm exam  

It supports:

1. **Offline prediction** (Flutter/Dart) — no network required  
2. **Online prediction** (Python API) — ML model or doctor-defined formula  
3. **Three grading modes** — with practical, without practical, custom weights  

---

## 2. High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        CLIENT (Flutter App)                       │
│  • Offline: dart/grade_predictor.dart (same linear formula)       │
│  • Online:  POST /predict-mode to Python API (ngrok or local)      │
└─────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────┐
│                     API (api/app.py + predictor.py)               │
│  • Validates inputs (api/validation.py)                           │
│  • Mode 1/2: ML model (models/grades_model.pkl)                  │
│  • Mode 3: Custom formula (intercept + weights × grades)          │
│  • Returns: predicted_final, predicted_course_total, course_max  │
└─────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────┐
│                     TRAINING (scripts/)                           │
│  • train_improved_model.py → LinearRegression → grades_model.pkl  │
│  • export_dart_coefficients.py → sync coefficients to Dart         │
│  • evaluate_model.py → R², RMSE, MAE, within ±1/2/3/5 points      │
└─────────────────────────────────────────────────────────────────┘
```

---

## 3. All Mathematical Equations

### 3.1 Grade Scales (Constants)

All components use fixed ranges (defined in `api/config.py` and `dart/grade_constants.dart`):

| Component   | Min | Max | Symbol / Note        |
|------------|-----|-----|----------------------|
| Attendance | 0   | 10  | \(A\)                |
| Assignments| 0   | 5   | \(Asg\)              |
| Quizzes    | 0   | 5   | \(Q\)                |
| Practical  | 0   | 10  | \(P\)                |
| Midterm    | 0   | 20  | \(M\)                |
| Final exam | 0   | 50 or 60 | See modes below |

---

### 3.2 Core Prediction Formula (ML Model — Linear Regression)

The trained model is **ordinary least-squares linear regression**. The predicted final exam score (out of 60) is:

\[
\boxed{
  \text{predicted\_final}_{60} = \beta_0 + \beta_1 A + \beta_2 Asg + \beta_3 Q + \beta_4 P + \beta_5 M
}
\]

Where:

- \(\beta_0\) = intercept (e.g. ≈ 0.92 in current model)  
- \(\beta_1, \ldots, \beta_5\) = coefficients for attendance, assignments, quizzes, practical, midterm  
- The output is **clamped** to \([0, 60]\):  
  \(\text{predicted\_final}_{60} = \min(60, \max(0, \text{raw}))\)

**In code:**  
- Python: `api/predictor.py` — `predict_ml()` builds feature vector `[A, Asg, Q, P, M]`, calls `model.predict()`, then clamps to \([0, 60]\).  
- Dart: `dart/grade_predictor.dart` — same formula with hardcoded `_coefficients` and `_intercept` (synced from Python via `scripts/export_dart_coefficients.py`).

---

### 3.3 Mode 1 — With Practical (Final out of 50)

For courses **with** lab/practical:

1. Compute \(\text{pred}_{60}\) with the formula above (using all five inputs including practical).  
2. **Scale** from 0–60 to 0–50:

\[
\boxed{
  \text{predicted\_final}_{50} = \frac{50}{60} \cdot \text{pred}_{60} = \frac{5}{6} \cdot \text{pred}_{60}
}
\]

3. Clamp to \([0, 50]\).

**Total course mark (out of 100):**

\[
\boxed{
  \text{course\_total} = A + Asg + Q + P + M + \text{predicted\_final}_{50}
}
\]

\[
\boxed{
  \text{course\_max} = 10 + 5 + 5 + 10 + 20 + 50 = 100
}
\]

**In code:**  
- Python: `api/predictor.py` — `predict_for_mode(mode=1)` → `pred_50 = pred_60 * (50.0 / 60.0)`.  
- `api/app.py` — `predict_mode()` sums components + predicted final and sets `course_max = 100`.

---

### 3.4 Mode 2 — Without Practical (Final out of 60)

For **theory-only** courses (no lab):

1. **Force** practical to 0: use \((A, Asg, Q, 0, M)\) in the same ML formula.  
2. Predict \(\text{pred}_{60}\) (no scaling).  
3. Clamp to \([0, 60]\).

**Total course mark (out of 100):**

\[
\boxed{
  \text{course\_total} = A + Asg + Q + M + \text{predicted\_final}_{60}
}
\]

\[
\boxed{
  \text{course\_max} = 10 + 5 + 5 + 20 + 60 = 100
}
\]

**In code:**  
- Python: `api/predictor.py` — `predict_for_mode(mode=2)` copies grades, sets `practical = 0`, then `predict_ml()`.  
- `api/app.py` — for mode 2, `current_components` excludes practical and `course_max = 100`.

---

### 3.5 Mode 3 — Custom (Doctor-Defined Weights)

The doctor defines:

- Weights: \(w_a, w_{asg}, w_q, w_p, w_m\) (for attendance, assignments, quizzes, practical, midterm)  
- Intercept: \(c\)  
- Maximum final: \(\text{max\_final}\) (e.g. 50 with lab, 60 without)  
- **has_practical** (default true): whether the course has lab/practical

**Custom formula:**

\[
\boxed{
  \text{raw} = c + w_a A + w_{asg} Asg + w_q Q + w_p P + w_m M
}
\]

\[
\boxed{
  \text{predicted\_final} = \min\bigl(\text{max\_final},\, \max(0,\, \text{raw})\bigr)
}
\]

**Course total and maximum:**

- **has_practical = true** (course has lab):  
  \(\text{course\_total} = A + Asg + Q + P + M + \text{predicted\_final}\),  
  \(\text{course\_max} = 10 + 5 + 5 + 10 + 20 + \text{max\_final}\) (use max_final=50 for total 100).

- **has_practical = false** (no lab):  
  \(\text{course\_total} = A + Asg + Q + M + \text{predicted\_final}\) (practical excluded),  
  \(\text{course\_max} = 10 + 5 + 5 + 20 + \text{max\_final}\) (use max_final=60 for total 100).

**In code:**  
- Python: `api/app.py` — when `has_practical=false`, passes `practical=0` to predictor and uses course_max = 40 + max_final. `predict_custom_formula()`: `total = intercept + sum(weights[k] * grades[k])`, then clamp to \([0, \text{max\_final}]`.  
- Dart: `GradePredictor.predictFinalGrade(hasPractical: false)` and `getGradeReport(hasPractical: false)` for no-lab courses.

---

### 3.6 Predicted Course Percentage (for UI)

For display as “Predicted %”:

\[
\boxed{
  \text{percent} = \frac{\text{predicted\_course\_total}}{\text{course\_max}} \times 100
}
\]

When `course_max = 100`, `predicted_course_total` is already the percentage value (0–100).

---

### 3.7 Letter Grade (Dart Only)

In `dart/grade_predictor.dart`, letter grade is based on **percentage of the final exam max** (e.g. 50 or 60):

\[
\text{pct} = \frac{\text{predicted\_final}}{\text{max\_final\_for\_mode}} \times 100
\]

- \(\text{pct} \geq 90\) → **A**  
- \(\text{pct} \geq 80\) → **B**  
- \(\text{pct} \geq 70\) → **C**  
- \(\text{pct} \geq 60\) → **D**  
- else → **F**

---

### 3.8 Passing Threshold (Dart Only)

\[
\boxed{
  \text{isPassing} = \bigl(\text{predicted\_final} \geq 0.6 \times \text{max\_final\_for\_mode}\bigr)
}
\]

So passing = at least 60% of the final exam maximum.

---

### 3.9 Required Final to Reach a Target Total (Dart Only)

If the doctor wants “what final exam score is needed to get total = target?”:

\[
\text{currentTotal} = A + Asg + Q + (+ P \text{ if with practical}) + M
\]

\[
\boxed{
  \text{required\_final} = \text{targetTotal} - \text{currentTotal}
}
\]

If \(\text{required\_final} \leq 0\) → return 0; if \(\text{required\_final} > \text{cap}\) (max final) → return `null` (impossible).

**In code:** `dart/grade_predictor.dart` — `calculateRequiredFinal()`.

---

## 4. Training (How the ML Model Gets Its Coefficients)

**Script:** `scripts/train_improved_model.py`

### 4.1 Data Generation (Synthetic)

- \(N = 500\) samples (configurable).  
- A “base” performance is drawn from Beta: \(\text{base} \sim \text{Beta}(5, 2)\).  
- Each component is generated from base + Gaussian noise and clipped to its range:

\[
\begin{aligned}
  A     &\sim \text{clip}(\text{base} \cdot 9 + \mathcal{N}(0, 1.2^2),\; 0,\; 10) \\
  Asg   &\sim \text{clip}(\text{base} \cdot 4.5 + \mathcal{N}(0, 0.6^2),\; 0,\; 5) \\
  Q     &\sim \text{clip}(\text{base} \cdot 4.5 + \mathcal{N}(0, 0.6^2),\; 0,\; 5) \\
  P     &\sim \text{clip}(\text{base} \cdot 9 + \mathcal{N}(0, 1.2^2),\; 0,\; 10) \\
  M     &\sim \text{clip}(\text{base} \cdot 18 + \mathcal{N}(0, 2^2),\; 0,\; 20)
\end{aligned}
\]

\[
\boxed{
  \text{final} = \text{clip}\Bigl(1.5 A + 0.5 Asg + 0.5 Q + 1.0 P + 2.0 M + \mathcal{N}(0, 2^2),\; 0,\; 60\Bigr)
}
\]

So the **true** relationship in the synthetic data is linear with added noise; the model learns this relationship.

### 4.2 Model and Loss

- **Model:** `sklearn.linear_model.LinearRegression` (ordinary least squares).  
- **Loss:** Minimizes **residual sum of squares (RSS)**:

\[
\boxed{
  \min_{\beta_0,\ldots,\beta_5} \sum_{i=1}^{n} \bigl( y_i - (\beta_0 + \beta_1 x_{i1} + \cdots + \beta_5 x_{i5}) \bigr)^2
}
\]

- **Train/test split:** 80% train, 20% test, `random_state=42`.

### 4.3 Evaluation Metrics (in Scripts)

- **R² (coefficient of determination):**  
  \[
  R^2 = 1 - \frac{\sum_i (y_i - \hat{y}_i)^2}{\sum_i (y_i - \bar{y})^2}
  \]
- **RMSE (root mean squared error):**  
  \[
  \text{RMSE} = \sqrt{\frac{1}{n}\sum_i (y_i - \hat{y}_i)^2}
  \]
- **MAE (mean absolute error):**  
  \[
  \text{MAE} = \frac{1}{n}\sum_i |y_i - \hat{y}_i|
  \]
- **Within ±1 / ±2 / ±3 / ±5 points:** proportion of predictions with \(|\hat{y}_i - y_i| \leq 1, 2, 3, 5\).

**In code:** `scripts/train_improved_model.py` (training + metrics), `scripts/evaluate_model.py` (evaluation on synthetic test data).

---

## 5. Feature Summary (What the System Can Do)

| Feature | Where | Description |
|--------|--------|-------------|
| **Offline prediction** | Dart | Same linear formula as API; works without network. |
| **Online ML prediction** | API | Uses `grades_model.pkl` (LinearRegression). |
| **Mode 1 (with practical)** | API + Dart | Final out of 50; scale pred from 0–60 to 0–50; course total out of 100. |
| **Mode 2 (no practical)** | API + Dart | Practical forced to 0; final out of 60; course total out of 100. |
| **Mode 3 (custom)** | API + Dart | Doctor-defined intercept, weights, max_final; linear formula then clamp. |
| **Unified endpoint** | API | `POST /predict-mode` with `mode: 1|2|3` and optional `custom_weights`, `custom_intercept`, `custom_max_final`. |
| **Predicted course total** | API | Sum of current components + predicted final; returned with `course_max` for percentage. |
| **Input validation** | API | All grades in configured ranges; weights non-negative; max_final &gt; 0. |
| **Letter grade** | Dart | A/B/C/D/F from final exam percentage (90/80/70/60 thresholds). |
| **Passing check** | Dart | Final ≥ 60% of max final. |
| **Required final** | Dart | Final needed to reach a target course total. |
| **Batch prediction** | Dart | `predictBatch(List<Map>)` for many students. |
| **Grade report** | Dart | predictedFinal, letter, passing, current/projected total and percentage. |
| **Health check** | API | `GET /health` + whether ML model is loaded. |
| **ngrok / ClassTrack** | bin/ | Expose API; use `POST /predict` or `POST /predict-mode` from app. |

---

## 6. File-by-File Role (Quick Reference)

| File | Role |
|------|------|
| `bin/app.py` | Entry point; adds project root to path; starts Flask (or Waitress) on port 5000. |
| `api/app.py` | Routes: `/`, `/health`, `/predict`, `/predict-mode`, `/predict-custom`; builds `predicted_course_total` and `course_max`. |
| `api/predictor.py` | Loads ML model; `predict_ml()`, `predict_custom_formula()`, `predict_for_mode()`. |
| `api/validation.py` | Validates grades (ranges), weights (non-negative), max_final (positive). |
| `api/config.py` | `GRADE_RANGES`, `DEFAULT_MAX_FINAL`, `PREDICTION_DECIMALS`, `FEATURE_NAMES`. |
| `dart/grade_predictor.dart` | Offline prediction; modes; letter grade; passing; required final; batch; report. |
| `dart/grade_constants.dart` | Scales, `GradeMode`, mode ↔ API int. |
| `scripts/train_improved_model.py` | Synthetic data generation; LinearRegression fit; save `.pkl`; training metrics. |
| `scripts/export_dart_coefficients.py` | Reads model; writes `docs/dart_coefficients.json`; prints Dart snippet for `_coefficients` and `_intercept`. |
| `scripts/evaluate_model.py` | Loads model; synthetic test data; R², RMSE, MAE, within ±1/2/3/5. |
| `scripts/inspect_model.py` | Prints model type, coefficients, intercept, formula, sample prediction. |

---

## 7. Important Notes for the Doctor

1. **Interpretability:** The ML model is a **linear** equation; every coefficient has a direct meaning (e.g. “each extra midterm point adds ~1.9 points to predicted final”).  
2. **Modes 1 and 2** use the **same** underlying model; only scaling (mode 1) and practical=0 (mode 2) differ.  
3. **Mode 3** does **not** use the ML model; it uses the doctor’s formula only.  
4. **Synthetic data:** The model is trained on data generated by a linear formula + noise, so high R² on synthetic data is expected. **Real student data** may give lower accuracy and is recommended for validation (see `docs/CONS_AND_RECOMMENDATIONS.md`).  
5. **Dart sync:** After any retrain, run `python scripts/export_dart_coefficients.py` and update `dart/grade_predictor.dart` (or load from `docs/dart_coefficients.json`) so offline and API stay aligned.

---

## 8. Summary of All Equations in One Place

| Name | Equation |
|------|----------|
| ML prediction (raw) | \(\text{pred}_{60} = \beta_0 + \beta_1 A + \beta_2 Asg + \beta_3 Q + \beta_4 P + \beta_5 M\) |
| Clamp to [0, 60] | \(\text{pred}_{60} = \min(60, \max(0, \text{raw}))\) |
| Mode 1 scale to 50 | \(\text{pred}_{50} = \frac{50}{60} \cdot \text{pred}_{60}\) |
| Mode 3 custom | \(\text{pred} = \min(\text{max\_final}, \max(0, c + w_a A + w_{asg} Asg + w_q Q + w_p P + w_m M))\) |
| Course total (mode 1) | \(A + Asg + Q + P + M + \text{pred}_{50}\) |
| Course total (mode 2) | \(A + Asg + Q + M + \text{pred}_{60}\) |
| Course total (mode 3) | \(A + Asg + Q + P + M + \text{pred}\) |
| Course max (mode 1) | \(10+5+5+10+20+50 = 100\) |
| Course max (mode 2) | \(10+5+5+20+60 = 100\) |
| Course max (mode 3) | \(10+5+5+10+20+\text{max\_final}\) |
| Percentage | \(\text{percent} = \frac{\text{predicted\_course\_total}}{\text{course\_max}} \times 100\) |
| Letter (Dart) | A if pct≥90, B if ≥80, C if ≥70, D if ≥60, else F |
| Passing (Dart) | \(\text{predicted\_final} \geq 0.6 \times \text{max\_final}\) |
| Required final (Dart) | \(\text{targetTotal} - \text{currentTotal}\) |
| Training loss (OLS) | \(\min \sum_i (y_i - \hat{y}_i)^2\) |
| Synthetic final | \(1.5 A + 0.5 Asg + 0.5 Q + 1.0 P + 2.0 M + \mathcal{N}(0,4)\), clipped to [0,60] |

This document, together with the README and `docs/CONS_AND_RECOMMENDATIONS.md`, gives a complete basis for discussing the system with your doctor.
