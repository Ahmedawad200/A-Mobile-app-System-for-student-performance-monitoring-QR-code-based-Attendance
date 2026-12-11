## Grade Prediction: End‑to‑End Overview

This document explains how the **ClassTrack** mobile app talks to the **QR attendance 1** Prediction API, how data from Supabase is mapped, what weights are used, and shows **concrete numeric examples** (the same ones you see in the UI screenshots).

---

## 1. Data sources and ranges

### 1.1 Supabase `evaluationsheet` table (per student / course)

For each lecture offering the DB stores:

- `lecture_attendance` — 0–7  
- `section_attendance` — 0–3  
- `assignments` — 0–5  
- `quizzes` — 0–5  
- `midterm` — 0–20  
- `labscore` — 0–10 (only for courses with lab)  
- `finalexam` — 0–60 (once available)  
- `totalgrade` — 0–100 (once available)

### 1.2 API grade fields and ranges

The Prediction API expects **five** grade fields plus a mode:

- `attendance` — 0–10  
- `assignments` — 0–5  
- `quizzes` — 0–5  
- `practical` — 0–10  
- `midterm` — 0–20  
- `mode` — 1 (with lab), 2 (no lab), 3 (custom weights)

For **no‑lab courses** the course total is:

- 10 (attendance) + 10 (year work) + 20 (midterm) + 60 (final) = **100**.

---

## 2. Mapping from DB → API request body

This mapping lives in `SupabaseRemoteDataSource` and `PredictionService`.

### 2.1 Attendance (lecture 0–7 + section 0–3 → 0–10)

We combine lecture + section into a single `attendance` on a 0–10 scale while preserving the 30% / 10% split:

```dart
// From evaluationsheet row (already clamped to ranges)
double lectureAttendance = _toDoubleOrNull(row['lecture_attendance']) ?? 0.0; // 0–7
double sectionAttendance = _toDoubleOrNull(row['section_attendance']) ?? 0.0; // 0–3

lectureAttendance = lectureAttendance.clamp(0.0, 7.0);
sectionAttendance = sectionAttendance.clamp(0.0, 3.0);

// 30% lecture + 10% section → attendance 0–10
double attendance = (lectureAttendance / 7.0) * 7.5 +
    (sectionAttendance / 3.0) * 2.5;
```

- Full marks (7 + 3) → \(7.5 + 2.5 = 10.0\)  
- Zero (0 + 0) → 0.0.

### 2.2 Year work (assignments + quizzes)

DB provides separate fields:

```dart
double assignments = _toDoubleOrNull(row['assignments']) ?? 0.0; // 0–5
double quizzes = _toDoubleOrNull(row['quizzes']) ?? 0.0;         // 0–5
assignments = assignments.clamp(0.0, 5.0);
quizzes = quizzes.clamp(0.0, 5.0);
```

For display and current-% calculation the app also exposes:

```dart
double yearwork = (assignments + quizzes).clamp(0.0, 10.0); // 0–10
```

- UI cards show **Year Work X out of 10** using this `yearwork` value.
- For the API call we send `assignments` and `quizzes` separately.

### 2.3 Midterm and practical

```dart
double midterm = _toDouble(evaluation['midterm']).clamp(0.0, 20.0);
double labScore = _toDouble(evaluation['labscore']).clamp(0.0, 10.0);
```

- **No‑lab courses**: `practical = 0.0`, `mode = 2`.  
- **With‑lab courses**: `practical = labScore`, `mode = 1`.

### 2.4 Final request body

For a typical **no‑lab** course:

```dart
final body = <String, dynamic>{
  'attendance': attendance.clamp(0.0, 10.0),
  'assignments': assignments.clamp(0.0, 5.0),
  'quizzes': quizzes.clamp(0.0, 5.0),
  'practical': 0.0,
  'midterm': midterm.clamp(0.0, 20.0),
  'mode': 2, // mode2WithoutPractical
};
```

`PredictionService.predictCourseFromEvaluation` sends this to:

```text
POST {baseUrl}/predict-mode
```

---

## 3. Standard weights (no‑lab course)

On the **course total (0–100)**:

- Attendance: 10% (10 marks)  
- Year work (assignments + quizzes): 10% (10 marks)  
- Midterm: 20% (20 marks)  
- Final exam: 60% (60 marks)

Inside the **current 40 marks** before the exam:

- Attendance: 10 / 40 = 25%  
- Year work: 10 / 40 = 25%  
- Midterm: 20 / 40 = 50%

The final exam contributes 60/100 = **60%** of the course.

---

## 4. How Current and Predicted are computed

### 4.1 Current percentage

For a no‑lab course:

\[
\text{current\_marks} = \text{attendance} + \text{yearwork} + \text{midterm}
\]

\[
\text{current\_max} = 10 + 10 + 20 = 40
\]

\[
\text{Current \%} = \frac{\text{current\_marks}}{\text{current\_max}} \times 100
\]

This is what the **“Current”** number in the course details and dashboard cards shows.

### 4.2 Predicted exam and course percentage

The API returns:

- `predicted_final` — predicted exam mark \(E\) (0–60 for mode 2)  
- `predicted_course_total` — total course marks (current + predicted final, clamped)  
- `course_max` — usually 100.

The app uses:

\[
\text{Predicted \%} =
  \frac{\text{predicted\_course\_total}}{\text{course\_max}} \times 100
\]

Additionally, `PredictionService` ensures the prediction is **never lower than what the student already guaranteed from current marks alone**, to avoid confusing “prediction worse than now” cases.

---

## 5. Worked numeric examples

These match the screenshots used during integration debugging.

### 5.1 Example 1 – Image Processing (no lab)

From the UI:

- Midterm: **20.0 / 20**  
- Year Work: **4.5 / 10**  
- Attendance: **7.9 / 10**  
- Predicted Final Exam: **55.9 / 60**  
- Current: **80.9%**  
- Predicted course: **92.9%**

#### 5.1.1 Current

Current marks before exam:

\[
\text{current\_marks} = 7.9 + 4.5 + 20.0 = 32.4
\]

\[
\text{current\_max} = 40
\Rightarrow
\text{Current \%} = \frac{32.4}{40} \times 100 \approx 80.9\%
\]

#### 5.1.2 Prediction

For prediction we use **assignments + quizzes separately**:

- Assignments = 4.5 / 5  
- Quizzes = 4.5 / 5  

So the internal current used by the API is:

\[
7.9\ (\text{attendance}) + 4.5\ (\text{assignments}) +
4.5\ (\text{quizzes}) + 20.0\ (\text{midterm}) = 36.9
\]

API predicted exam:

\[
E = 55.9 \text{ (out of 60)}
\]

Predicted course total:

\[
\text{predicted\_course\_total}
  \approx 36.9 + 55.9 = 92.8
\Rightarrow
\text{Predicted \%} \approx 92.8\%
\]

The UI rounds this to **92.9%**.

### 5.2 Example 2 – Pattern Recognition (no lab)

From the UI:

- Midterm: **14.0 / 20**  
- Year Work: **7.0 / 10**  
- Attendance: **6.0 / 10**  
- Predicted Final Exam: **40.4 / 60**  
- Current: **67.5%**  
- Predicted course: **67.4%**

#### 5.2.1 Current

\[
\text{current\_marks} = 6.0 + 7.0 + 14.0 = 27.0
\]

\[
\text{Current \%} = \frac{27.0}{40} \times 100 = 67.5\%
\]

#### 5.2.2 Prediction

Predicted exam:

\[
E = 40.4 \text{ (out of 60)}
\]

Total course marks:

\[
\text{predicted\_course\_total} = 27.0 + 40.4 = 67.4
\Rightarrow
\text{Predicted \%} = 67.4\%
\]

The model expects an exam roughly at the same performance level as the current work, so the overall course percentage stays near **67%**.

---

## 6. Quick reference

- **Supabase ranges:** lecture 0–7, section 0–3, assignments 0–5, quizzes 0–5, midterm 0–20, lab 0–10, final 0–60.  
- **API ranges:** attendance 0–10, assignments 0–5, quizzes 0–5, practical 0–10, midterm 0–20.  
- **Attendance mapping:**  
  \(attendance = (lecture/7) \times 7.5 + (section/3) \times 2.5\).  
- **Year work:** UI uses `(assignments + quizzes) / 2` as 0–5 (shown as 0–10); prediction uses `assignments` and `quizzes` separately.  
- **Weights (no lab):** 10% attendance, 10% year work, 20% midterm, 60% final.  
- **Current \%:** `current_marks / 40 * 100`.  
- **Predicted \%:** `predicted_course_total / course_max * 100`, with a clamp so it is never lower than the percentage implied by current marks alone.

