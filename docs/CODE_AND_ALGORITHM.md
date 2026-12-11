# Code and Algorithm — From This Project

This document lists the **algorithm** (steps + equations) and the **actual code** that implements it in this repo.

---

## 1. Grade Scales (Config)

| Component   | Range | Max |
|------------|-------|-----|
| attendance | 0–10  | 10  |
| assignments| 0–5   | 5   |
| quizzes    | 0–5   | 5   |
| practical  | 0–10  | 10  |
| midterm    | 0–20  | 20  |

**File:** `api/config.py`

```python
GRADE_RANGES = {
    "attendance": (0, 10),
    "assignments": (0, 5),
    "quizzes": (0, 5),
    "practical": (0, 10),
    "midterm": (0, 20),
}
FEATURE_NAMES = ["attendance", "assignments", "quizzes", "practical", "midterm"]
```

---

## 2. Algorithm: Overall Flow (POST /predict-mode)

**File:** `api/app.py` — route `predict_mode()`

1. **Validate** request body: all five grades present and in range.
2. **Read** `mode` (1, 2, or 3); for mode 3 read one of:
   - **Raw weights**: `custom_weights`, `custom_intercept`, `custom_max_final`, `has_practical` (legacy), or
   - **Doctor percentages**: `weights_percent` (per component), `custom_intercept`, `custom_max_final`, `has_practical`.
3. **Prepare grades for prediction:**  
   If mode 3 and `has_practical` is false, set `practical = 0` in the copy passed to the predictor.
4. **Call** `predictor.predict_for_mode(grades_for_pred, mode, ...)` → get `predicted_final`.
5. **Compute** `current_components` and `course_max`:
   - **Mode 1:** current = A+Asg+Q+P+M, course_max = 100 (10+5+5+10+20+50).
   - **Mode 2:** current = A+Asg+Q+M, course_max = 100 (10+5+5+20+60).
   - **Mode 3, has_practical true:** current = A+Asg+Q+P+M, course_max = 50 + custom_max_final.
   - **Mode 3, has_practical false:** current = A+Asg+Q+M, course_max = 40 + custom_max_final.
6. **Set** `predicted_course_total = clamp(current_components + predicted_final, 0, course_max)`.
7. **Return** JSON: `{ predicted_final, predicted_course_total, course_max, mode_used }`.

---

## 3. Mathematical Equations

### 3.1 ML model (Mode 1 & 2)

Linear regression (sklearn `LinearRegression`). Prediction for final exam **out of 60**:

\[
\text{pred}_{60} = \beta_0 + \beta_1 A + \beta_2 Asg + \beta_3 Q + \beta_4 P + \beta_5 M
\]

Clamped to \([0, 60]\). Current coefficients (from trained model, synced to Dart):

- \(\beta_0\) (intercept) = 0.919946  
- \(\beta_1\) (attendance) = 1.505747  
- \(\beta_2\) (assignments) = 0.522891  
- \(\beta_3\) (quizzes) = 0.481169  
- \(\beta_4\) (practical) = 0.966208  
- \(\beta_5\) (midterm) = 1.925012  

### 3.2 Mode 1 (with practical)

- Use ML above with all five inputs → \(\text{pred}_{60}\).
- Scale to final out of 50:
  \[
  \text{pred}_{50} = \frac{50}{60}\,\text{pred}_{60}
  \]
- Course total: \(A + Asg + Q + P + M + \text{pred}_{50}\), course_max = 100.

### 3.3 Mode 2 (without practical)

- Set \(P = 0\), use same ML → \(\text{pred}_{60}\) (no scaling).
- Course total: \(A + Asg + Q + M + \text{pred}_{60}\), course_max = 100.

### 3.4 Mode 3 (custom, raw weights)

- \(\text{raw} = c + w_a A + w_{asg} Asg + w_q Q + w_p P + w_m M\)
- \(\text{predicted\_final} = \min(\text{max\_final},\, \max(0,\, \text{raw}))\)
- Course total and course_max depend on `has_practical` (see step 5 above).

### 3.5 Mode 3 (custom, doctor percentage weights)

Instead of specifying raw slopes \(w_a, \dots, w_m\) directly, the doctor can
enter **percentage weights** per component that sum to 100. The API then
converts these percentages into internal slopes consistent with the chosen
final-exam maximum `custom_max_final`.

Let:

- \(p_a, p_{asg}, p_q, p_p, p_m\) be the doctor-entered percentages for
  attendance, assignments, quizzes, practical/section, and midterm (each in
  \([0, 100]\), total \(\approx 100\)).
- \(F_{\max}\) be `custom_max_final` (e.g., 60 for a final out of 60).
- \(G_a^{\max}, G_{asg}^{\max}, G_q^{\max}, G_p^{\max}, G_m^{\max}\) be the
  maximum grade for each component from `GRADE_RANGES` (10, 5, 5, 10, 20).

For each component:

\[
\text{max\_contrib}_a = \frac{p_a}{100} \cdot F_{\max},\quad
w_a = \frac{\text{max\_contrib}_a}{G_a^{\max}}
\]

and similarly for assignments, quizzes, practical/section, and midterm. The
final exam prediction is still:

\[
\text{raw} = c + w_a A + w_{asg} Asg + w_q Q + w_p P + w_m M,
\quad
\text{predicted\_final} = \min(F_{\max}, \max(0, \text{raw})).
\]

This guarantees that, when a student is perfect in a component, its maximum
contribution to the final equals the doctor’s percentage of \(F_{\max}\).

**Example (standard scheme)**  
Standard weights: midterm 40%, assign+quiz 20%, lecture 30%, section 10%. Doctor chooses:

- Midterm: 40%  
- Assignments & Quizzes: 20% total (10% assignments, 10% quizzes)  
- Lecture Attendance: 30%  
- Section/Practical: 10%  

With \(F_{\max} = 60\) (no lab) or 50 (with lab); here \(F_{\max} = 60\):

- Midterm: \(p_m = 40\%\), \(G_m^{\max} = 20\)
  \[
  \text{max\_contrib}_m = 0.40 \cdot 60 = 24,\quad
  w_m = 24 / 20 = 1.2
  \]
- Attendance (lecture): \(p_a = 30\%\), \(G_a^{\max} = 10\)
  \[
  \text{max\_contrib}_a = 0.30 \cdot 60 = 18,\quad
  w_a = 18 / 10 = 1.8
  \]
- Assignments: \(p_{asg} = 10\%\), \(G_{asg}^{\max} = 5\)
  \[
  \text{max\_contrib}_{asg} = 0.10 \cdot 60 = 6,\quad
  w_{asg} = 6 / 5 = 1.2
  \]
- Quizzes: \(p_q = 10\%\), \(G_q^{\max} = 5\)
  \[
  \text{max\_contrib}_q = 6,\quad
  w_q = 6 / 5 = 1.2
  \]
- Section/Practical: \(p_p = 10\%\), \(G_p^{\max} = 10\)
  \[
  \text{max\_contrib}_p = 6,\quad
  w_p = 6 / 10 = 0.6
  \]

If the student is full marks on all components:

\[
\text{predicted\_final} \approx
0 + 1.8 \cdot 10 + 1.2 \cdot 5 + 1.2 \cdot 5 + 0.6 \cdot 10 + 1.2 \cdot 20
= 60 = F_{\max}.
\]

---

## 4. Code: Python Predictor

**File:** `api/predictor.py`

### 4.1 Load model

```python
def load_ml_model():
    """Load the trained model once. Returns the model or None if missing/invalid."""
    global _ml_model
    if _ml_model is not None:
        return _ml_model
    if not os.path.isfile(_MODEL_PATH):
        return None
    try:
        with open(_MODEL_PATH, "rb") as f:
            _ml_model = pickle.load(f)
        return _ml_model
    except Exception:
        return None
```

### 4.2 ML prediction (0–60)

```python
def predict_ml(grades):
    model = load_ml_model()
    if model is None:
        return None
    features = np.array([[
        grades["attendance"],
        grades["assignments"],
        grades["quizzes"],
        grades["practical"],
        grades["midterm"],
    ]])
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", UserWarning)
        value = float(model.predict(features)[0])
    value = max(0.0, min(value, _MAX_FINAL_EXAM))
    return round(value, PREDICTION_DECIMALS)
```

### 4.3 Custom formula (Mode 3)

```python
def predict_custom_formula(grades, weights, intercept, max_final):
    total = intercept
    for key in FEATURE_NAMES:
        total += weights.get(key, 0.0) * grades[key]
    total = max(0.0, min(total, max_final))
    return round(total, PREDICTION_DECIMALS)
```

### 4.4 Unified by mode

```python
def predict_for_mode(grades, mode=1, custom_weights=None, custom_intercept=0.0, custom_max_final=60.0):
    model = load_ml_model()

    if mode == 1:
        if model is None:
            return None
        pred_60 = predict_ml(grades)
        if pred_60 is None:
            return None
        pred_50 = pred_60 * (50.0 / _MAX_FINAL_EXAM)
        return round(max(0.0, min(50.0, pred_50)), PREDICTION_DECIMALS)

    if mode == 2:
        if model is None:
            return None
        grades_no_practical = grades.copy()
        grades_no_practical["practical"] = 0.0
        return predict_ml(grades_no_practical)

    if mode == 3:
        weights = custom_weights if custom_weights is not None else {}
        return predict_custom_formula(grades, weights, custom_intercept, custom_max_final)

    return None
```

---

## 5. Code: API route (predict-mode)

**File:** `api/app.py` — excerpt for course total and max

```python
if mode == 2:
    current_components = (
        grades["attendance"]
        + grades["assignments"]
        + grades["quizzes"]
        + grades["midterm"]
    )
    course_max = 10.0 + 5.0 + 5.0 + 20.0 + 60.0
elif mode == 1:
    current_components = (
        grades["attendance"]
        + grades["assignments"]
        + grades["quizzes"]
        + grades["practical"]
        + grades["midterm"]
    )
    course_max = 10.0 + 5.0 + 5.0 + 10.0 + 20.0 + 50.0
else:
    if has_practical:
        current_components = (
            grades["attendance"]
            + grades["assignments"]
            + grades["quizzes"]
            + grades["practical"]
            + grades["midterm"]
        )
        course_max = 10.0 + 5.0 + 5.0 + 10.0 + 20.0 + float(custom_max_final)
    else:
        current_components = (
            grades["attendance"]
            + grades["assignments"]
            + grades["quizzes"]
            + grades["midterm"]
        )
        course_max = 10.0 + 5.0 + 5.0 + 20.0 + float(custom_max_final)

predicted_course_total = current_components + prediction
if predicted_course_total < 0.0:
    predicted_course_total = 0.0
if predicted_course_total > course_max:
    predicted_course_total = course_max
```

---

## 6. Code: Dart offline predictor

**File:** `dart/grade_predictor.dart`

### 6.1 Coefficients (same as Python model)

```dart
static const List<double> _coefficients = [
  1.505747,
  0.522891,
  0.481169,
  0.966208,
  1.925012,
];
static const double _intercept = 0.919946;
```

### 6.2 Prediction by mode

```dart
static double predictFinalGrade({
  required double attendance,
  required double assignments,
  required double quizzes,
  required double practical,
  required double midterm,
  GradeMode mode = GradeMode.withPractical,
  Map<String, double>? customWeights,
  double? customMaxFinal,
  double? customIntercept,
  bool hasPractical = true,
}) {
  _validate('attendance', attendance, 0, maxAttendance);
  _validate('assignments', assignments, 0, maxAssignments);
  _validate('quizzes', quizzes, 0, maxQuizzes);
  _validate('practical', practical, 0, maxPractical);
  _validate('midterm', midterm, 0, maxMidterm);

  final cap = _maxFinalForMode(mode, customMaxFinal);
  final pract = (mode == GradeMode.withoutPractical ||
          (mode == GradeMode.custom && !hasPractical))
      ? 0.0
      : practical;
  final values = [attendance, assignments, quizzes, pract, midterm];

  double p;
  if (mode == GradeMode.custom) {
    final w = customWeights ?? {};
    final intercept = customIntercept ?? _intercept;
    p = intercept +
        values[0] * (w['attendance'] ?? 0) +
        values[1] * (w['assignments'] ?? 0) +
        values[2] * (w['quizzes'] ?? 0) +
        values[3] * (w['practical'] ?? 0) +
        values[4] * (w['midterm'] ?? 0);
  } else {
    p = _intercept;
    for (int i = 0; i < _coefficients.length; i++) {
      p += _coefficients[i] * values[i];
    }
    if (mode == GradeMode.withPractical && maxFinal > 0) {
      p = p / maxFinal * maxFinalMode1;
    }
  }
  p = p.clamp(0.0, cap);
  return double.parse(p.toStringAsFixed(2));
}
```

---

## 7. Code: Training algorithm

**File:** `scripts/train_improved_model.py`

### 7.1 Data generation

```python
base = np.random.beta(5, 2, N_SAMPLES)
df = pd.DataFrame({
    "attendance": (base * 9 + np.random.normal(0, 1.2, N_SAMPLES)).clip(0, 10),
    "assignments": (base * 4.5 + np.random.normal(0, 0.6, N_SAMPLES)).clip(0, 5),
    "quizzes": (base * 4.5 + np.random.normal(0, 0.6, N_SAMPLES)).clip(0, 5),
    "practical": (base * 9 + np.random.normal(0, 1.2, N_SAMPLES)).clip(0, 10),
    "midterm": (base * 18 + np.random.normal(0, 2, N_SAMPLES)).clip(0, 20),
})
df["final"] = (
    df["attendance"] * 1.5 + df["assignments"] * 0.5 + df["quizzes"] * 0.5
    + df["practical"] * 1.0 + df["midterm"] * 2.0 + np.random.normal(0, 2, N_SAMPLES)
).clip(0, 60)
```

### 7.2 Train and save

```python
X = df[FEATURE_NAMES]
y = df["final"]
X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=TEST_SIZE, random_state=RANDOM_SEED)
model = LinearRegression()
model.fit(X_train, y_train)
# ... metrics ...
with open(MODEL_PATH, "wb") as f:
    pickle.dump(model, f)
```

---

## 8. File reference

| Purpose | File |
|--------|------|
| Config (ranges, feature names) | `api/config.py` |
| Validation (grades, weights, max_final) | `api/validation.py` |
| ML + custom formula + predict_for_mode | `api/predictor.py` |
| Routes: /health, /predict, /predict-mode, /predict-custom | `api/app.py` |
| Offline prediction (same math as API) | `dart/grade_predictor.dart` |
| Constants (max per component, mode enums) | `dart/grade_constants.dart` |
| Train LinearRegression, save .pkl | `scripts/train_improved_model.py` |
| Export coefficients for Dart | `scripts/export_dart_coefficients.py` |
| Entry point (start API) | `bin/app.py` |

---

*Generated from the project code. After retraining, run `python scripts/export_dart_coefficients.py` and update `dart/grade_predictor.dart` coefficients.*
