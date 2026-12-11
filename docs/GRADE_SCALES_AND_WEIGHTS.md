# Grade Scales and Standard Weights (Institution Reference)

This document records the **exact grade scales** and **standard weights** used for prediction so the app and API stay aligned.  
**Single source of truth for weights and degrees:** see [STANDARD_WEIGHTS_AND_DEGREES.md](STANDARD_WEIGHTS_AND_DEGREES.md).

---

## Your institution's component scales

| Component            | Max | Your DB / UI |
|---------------------|-----|--------------|
| **Lecture attendance** | **7**  | 7 / 7 |
| **Section attendance** | **3**  | 3 / 3 |
| **Quizzes**          | **5**  | 5 / 5 |
| **Assignments**      | **5**  | 5 / 5 |
| **Midterm**          | **20** | 20 / 20 |

**Total so far (before final):** 7 + 3 + 5 + 5 + 20 = **40** out of 100. Final exam is the remaining 60 (no lab) or 50 (with lab/practical).

---

## Standard weights (percent of course total)

| Component              | Weight |
|------------------------|--------|
| **Midterm**            | 40%    |
| **Assignments & Quizzes** | 20% (e.g. 10% + 10%) |
| **Lecture attendance** | 30%    |
| **Section attendance** | 10%    |

**Total:** 40 + 20 + 30 + 10 = 100%.

---

## Mapping your scales to the API

The API expects a single **attendance** value from 0 to 10. You have **lecture (0–7)** and **section (0–3)**. Use this formula so that the 30% + 10% split is preserved:

```text
attendance = (lecture / 7) * 7.5  +  (section / 3) * 2.5
```

- **Full marks:** lecture = 7, section = 3 → attendance = 7.5 + 2.5 = **10**
- **Zeros:** lecture = 0, section = 0 → attendance = **0**

**Other components:** Send as-is (clamped to API ranges):

- **assignments:** 0–5 ✓  
- **quizzes:** 0–5 ✓  
- **midterm:** 0–20 ✓  
- **practical:** 0 (no lab) or from lab score 0–10 (with lab)

---

## Standard weights for API (mode 3)

When calling the API with **mode 3** and standard weights (no lab), send:

```json
{
  "weights_percent": {
    "attendance": 40,
    "assignments": 10,
    "quizzes": 10,
    "practical": 0,
    "midterm": 40
  },
  "custom_max_final": 60,
  "has_practical": false
}
```

`attendance` = 40 represents **30% lecture + 10% section** combined. The single `attendance` value you send (0–10) is built from the formula above.

---

## Dart: building the request from your DB

```dart
// From DB: lecture_attendance 0–7, section_attendance 0–3, assignments 0–5, quizzes 0–5, midterm 0–20
double lecture = (evaluation['lecture_attendance'] as num?)?.toDouble() ?? 0.0;
double section = (evaluation['section_attendance'] as num?)?.toDouble() ?? 0.0;
lecture = lecture.clamp(0.0, 7.0);
section = section.clamp(0.0, 3.0);

// Combined attendance 0–10 (30% lecture + 10% section)
double attendance = (lecture / 7.0) * 7.5 + (section / 3.0) * 2.5;

double assignments = (evaluation['assignments'] as num?)?.toDouble() ?? 0.0;
double quizzes = (evaluation['quizzes'] as num?)?.toDouble() ?? 0.0;
assignments = assignments.clamp(0.0, 5.0);
quizzes = quizzes.clamp(0.0, 5.0);

double midterm = (evaluation['midterm'] as num?)?.toDouble() ?? 0.0;
midterm = midterm.clamp(0.0, 20.0);

double practical = 0.0; // or from labscore if course has lab

// Standard weights (no lab)
body['attendance'] = attendance;
body['assignments'] = assignments;
body['quizzes'] = quizzes;
body['practical'] = practical;
body['midterm'] = midterm;
body['mode'] = 3;
body['weights_percent'] = {
  'attendance': 40.0,
  'assignments': 10.0,
  'quizzes': 10.0,
  'practical': 0.0,
  'midterm': 40.0,
};
body['custom_max_final'] = 60.0;
body['has_practical'] = false;
```

---

## Summary

| Your scale   | API field    | Action |
|-------------|--------------|--------|
| Lecture 0–7, Section 0–3 | `attendance` 0–10 | `(lecture/7)*7.5 + (section/3)*2.5` |
| Assignments 0–5 | `assignments` 0–5 | Use as-is |
| Quizzes 0–5  | `quizzes` 0–5  | Use as-is |
| Midterm 0–20 | `midterm` 0–20 | Use as-is |

Standard weights: **Midterm 40%**, **Assignments & Quizzes 20%**, **Lecture 30%**, **Section 10%**.
