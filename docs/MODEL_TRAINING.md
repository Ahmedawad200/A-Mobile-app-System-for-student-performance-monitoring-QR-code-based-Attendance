## Model Training & Evaluation

This project uses a **Linear Regression** model (via scikit‑learn) to predict
final exam grades out of 60 based on:

- attendance
- assignments
- quizzes
- practical
- midterm

The Python API and Dart offline predictor share the same coefficients.

---

### 1. Training Script: `scripts/train_improved_model.py`

The training script:

1. Generates a synthetic dataset of student records.
2. Fits a `LinearRegression` model.
3. Evaluates it on a held‑out test set.
4. Saves the model to `models/grades_model.pkl`.

Run from the project root:

```bash
python scripts/train_improved_model.py
```

**Sample sizes (university-scale):**

- **Training:** 12,000 synthetic student records (e.g. many courses × many students, or several years of data).
- **Test split:** 20% of training (2,400) used for in-training validation.
- **Evaluation script** (`scripts/evaluate_model.py`) uses a separate 3,000-sample test set for accuracy reporting.

Key steps (see `docs/CODE_AND_ALGORITHM.md` §7 for the exact code):

- Data generation:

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
      df["attendance"] * 1.5
      + df["assignments"] * 0.5
      + df["quizzes"] * 0.5
      + df["practical"] * 1.0
      + df["midterm"] * 2.0
      + np.random.normal(0, 2, N_SAMPLES)
  ).clip(0, 60)
  ```

- Train and save:

  ```python
  X = df[FEATURE_NAMES]
  y = df["final"]
  X_train, X_test, y_train, y_test = train_test_split(
      X, y, test_size=TEST_SIZE, random_state=RANDOM_SEED
  )
  model = LinearRegression()
  model.fit(X_train, y_train)
  with open(MODEL_PATH, "wb") as f:
      pickle.dump(model, f)
  ```

After running this script, the API will use the new `grades_model.pkl` the next
time it starts.

---

### 2. Exporting Coefficients to Dart

To keep the Dart offline predictor (`dart/grade_predictor.dart`) in sync with
the trained Python model, run:

```bash
python scripts/export_dart_coefficients.py
```

This script:

- Loads `models/grades_model.pkl`.
- Extracts:
  - The intercept.
  - The coefficient for each feature (in the order of `FEATURE_NAMES`).
- Writes them to a small JSON / snippet that can be pasted into Dart.

After running the export script, update in `dart/grade_predictor.dart`:

- `_coefficients`
- `_intercept`

This ensures offline predictions match API predictions.

---

### 3. Evaluating the Model

Use `scripts/evaluate_model.py` to print metrics and plots (if implemented):

```bash
python scripts/evaluate_model.py
```

Typical checks include:

- Mean Absolute Error (MAE)
- Root Mean Squared Error (RMSE)
- R² score
- Distribution of residuals

These help you verify that the model behaves sensibly before deploying changes.

---

### 4. Sanity‑Check Scripts

Several helper scripts exist to verify end‑to‑end behaviour:

- `scripts/check_predictions.py`
  - Sends a few hard‑coded cases through the Python predictor.
  - Prints predicted finals and course totals for quick inspection.

- `scripts/verify_app_predictions.py`
  - Replays real evaluation rows from the app / DB.
  - Compares predictions to what the app shows on the student dashboard.

- `scripts/verify_custom_mode_weights.py`
  - Ensures that the mapping from doctor percentage weights to internal
    slopes is consistent:
    - Computes slopes using the same logic as the API.
    - Compares `predict_custom_formula` vs `predict_for_mode(mode=3)`.

Run these whenever you change:

- The feature mapping from DB values to model inputs.
- The custom weights logic (Mode 3).
- The training script or data generation process.

