# Why Linear Regression and Flask?

This document explains the main technology choices for the grade-prediction backend: **Linear Regression** for the model and **Flask** for the API.

---

## Why Linear Regression?

### 1. **Interpretability and transparency**

- The formula is **explicit**:  
  `final ≈ intercept + w₁·attendance + w₂·assignments + w₃·quizzes + w₄·practical + w₅·midterm`
- Doctors and admins can see **how much each component** (attendance, midterm, etc.) contributes to the predicted final.
- No “black box”: weights and intercept can be inspected, documented, and adjusted to match policy (e.g. “40% midterm, 30% lecture”).

### 2. **Alignment with grading policy**

- Many courses use a **linear** combination of components (e.g. 40% midterm + 30% attendance + …).
- Linear regression fits this structure directly: coefficients correspond to **weights per component**.
- Mode 3 (custom) lets the doctor set **percentage weights**; the backend converts them into slopes. That mapping is straightforward with a linear model.

### 3. **Stable, predictable behaviour**

- No randomness at inference time (unlike some ensemble or sampling-based models).
- Same inputs always give the same prediction, which is important for fairness and auditing.
- Output is easy to **clamp** to [0, max_final] and to combine with current grades to get a course total.

### 4. **Easy to export and replicate offline**

- The model is fully defined by a small set of numbers: **coefficients + intercept**.
- These can be exported to JSON and reimplemented in **Dart** for offline prediction in the mobile app, so the app and API stay in sync without calling the server.
- No need for a heavy runtime (e.g. ONNX, TensorFlow Lite) on the device.

### 5. **Data and training**

- Works well with **moderate amounts of data** (e.g. hundreds or thousands of students per course).
- Training is fast and deterministic (e.g. `sklearn.linear_model.LinearRegression`).
- No GPUs or large infrastructure; a single script and a pickle file are enough.

### 6. **When might we use something else?**

- If the relationship between components and final grade were **strongly non-linear** and we had enough data, we might try polynomial terms or other models.
- For this use case, a linear relationship is a reasonable and policy-aligned choice; the main gain is interpretability and simplicity, not squeezing out extra accuracy from a more complex model.

---

## Why Flask?

### 1. **Lightweight and focused**

- The API does a **single job**: accept grades (and optional mode/weights), return a predicted final and course total.
- Flask provides routing, JSON request/response, and a test client **without** a full framework stack (ORM, auth, admin, etc.).
- Small dependency surface: easy to install, run, and deploy (e.g. in a lab or on a small server).

### 2. **Simple to integrate**

- The Flutter app only needs to **POST JSON** to a URL and read JSON back.
- No sessions, cookies, or complex auth for this prediction service; Flask’s `request.get_json()` and `jsonify()` are enough.
- Easy to add CORS if the app is served from another origin (e.g. web dashboard).

### 3. **Testability**

- Flask’s **test client** (`app.test_client()`) allows running all API tests **without** starting a real server or using real HTTP.
- Tests are fast and can be run in CI; no need for a separate “integration” server in the test suite.

### 4. **Deployment flexibility**

- Run with the built-in server for **development** or with **Waitress** (or Gunicorn, etc.) for production.
- Straightforward to **containerize** (Docker) or run behind a reverse proxy (nginx, etc.).
- Fits lab or university environments where a small, single-purpose service is preferred.

### 5. **Python ecosystem**

- Same language as the **training and evaluation scripts** (NumPy, pandas, scikit-learn).
- Model is loaded from disk (pickle) inside the same process; no separate “model server” required.
- Familiar for academic and small-team projects.

### 6. **Alternatives considered (briefly)**

- **FastAPI**: Better if we needed async, automatic OpenAPI docs, or more complex request validation; for a few synchronous JSON endpoints, Flask is sufficient.
- **Django**: More than we need for a single-purpose prediction API; would add weight and complexity.
- **Plain WSGI (e.g. Werkzeug only)**: Flask is a thin layer on top and gives us a clear app structure and routing for very little cost.

---

## Summary

| Choice              | Main reason                                                                 |
|---------------------|-----------------------------------------------------------------------------|
| **Linear Regression** | Interpretable, matches linear grading policy, easy to export to Dart, stable, simple to train and run. |
| **Flask**           | Lightweight, simple JSON API, easy to test and deploy, fits a single-purpose service. |

Together they keep the system **understandable**, **maintainable**, and **deployable** in environments like a university or lab without requiring heavy infrastructure or opaque models.
