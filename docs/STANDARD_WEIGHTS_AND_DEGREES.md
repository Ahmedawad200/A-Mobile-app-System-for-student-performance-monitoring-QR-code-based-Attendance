# Standard Weights and Degrees (Final Grade Prediction)

This document is the **single source of truth** for the institution’s standard grading scheme. We **predict the Final Grade** (final exam score). All defaults (No lab template, API fallback) must match this.

---

## 1. Standard weights (% of final course grade)

| Component            | Weight | Notes                          |
|---------------------|--------|--------------------------------|
| **Midterm exam**    | 40%    |                                |
| **Assignments**     | 10%    | Part of “year work”            |
| **Quizzes**         | 10%    | Part of “year work” (20% total)|
| **Lecture attendance** | 30% | From lecture sessions          |
| **Section attendance**  | 10% | From section/tutorial          |

**Total:** 100%.

- **Assignments + Quizzes** together = **20%** (year work).
- **Lecture + Section** together = **40%** (attendance). The API receives a single `attendance` value 0–10 built from both (see mapping below).

---

## 2. Degrees (maximum points per component)

| Component            | Max points | DB / API range |
|---------------------|------------|----------------|
| **Midterm**         | 20         | 0–20           |
| **Year work**       | 10         | 0–10 total     |
| ↳ Assignments       | 5          | 0–5            |
| ↳ Quizzes           | 5          | 0–5            |
| **Attendance**      | 10         | 0–10 combined  |
| ↳ Lecture attendance| 7          | 0–7            |
| ↳ Section attendance| 3          | 0–3            |
| **Final exam**      | 60         | 0–60 (no lab)  |

**Course total:** always **100** points.

| Scheme   | Current (before final) | Final exam | Total |
|----------|-------------------------|------------|-------|
| **No lab**  | 20 + 10 + 10 = **40**   | **60**    | 100   |
| **With lab**| 20 + 10 + 10 + 10 = **50** | **50** | 100   |

- **Current grade** = points earned so far (max 40 or 50).
- **We predict the Final Grade** = predicted **final exam score** (0–60 or 0–50).
- **Predicted course total %** = (current points + predicted final exam score) / 100 × 100.

---

## 3. Mapping attendance to API (preserve 30% / 10%)

The API expects one **attendance** value 0–10. We map lecture (0–7) and section (0–3) so that the 30% / 10% split is preserved:

```text
attendance = (lecture / 7) × 7.5  +  (section / 3) × 2.5
```

- Full marks: lecture = 7, section = 3 → attendance = **10**.
- Zeros → attendance = **0**.

---

## 4. Where this standard is used

- **Flutter**
  - `defaultWeightsNoLab`: midterm 40%, assignments 10%, quizzes 10%, lecture 30%, section 10%, `finalMax` 60.
  - `SupabaseRemoteDataSource`: builds `attendance` with the formula above; `yearwork` = assignments + quizzes (0–10).
  - `PredictionService.predictCourseFromEvaluation`: uses the same attendance formula and sends assignments/quizzes 0–5 each.
- **API (QR attendance 1)**
  - `_default_mode3_percent_template(has_lab=False)`: `attendance` 40, `assignments` 10, `quizzes` 10, `practical` 0, `midterm` 40, `custom_max_final` 60.

Doctors can override these via **Prediction weights** in the Teacher app (Profile → Prediction weights). See **[How to change weights (Doctor)](DOCTOR_CHANGE_WEIGHTS.md)** for step-by-step instructions (e.g. for Dr. Hanafy’s account). If no custom template is saved, this standard is used.
