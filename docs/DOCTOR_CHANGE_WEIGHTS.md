# How to Change Prediction Weights (Doctor / Faculty Account)

This guide is for **doctors (faculty)** who want to use **custom weights** for grade prediction instead of the standard weights. For example, **Dr. Hanafy** (or any faculty member) can set different weights for their courses from their own account.

---

## 1. Who can change weights?

- **Only faculty (doctors)** can change prediction weights.
- **Teacher assistants cannot:** the “Prediction weights” option is hidden in their profile, and if they reach the screen by any other means they see “Access restricted”.

Weights are stored **per faculty account**. When you log in as a doctor, your **faculty ID** is used. All courses linked to your account use the weights you set.

---

## 2. Steps to change weights (e.g. Dr. Hanafy)

1. **Log in** to the **Teacher** app with the **doctor (faculty)** account (e.g. Hanafy’s credentials).
2. Open **Profile** (teacher profile screen).
3. Tap **“Prediction weights”** (or “Prediction Settings” / “Grade prediction weights”).
4. You will see two templates:
   - **No Lab** – for courses **without** a lab/practical (e.g. final exam max 60).
   - **With Lab** – for courses **with** a lab/practical (e.g. final exam max 50).
5. For each template you can set:
   - **Lecture attendance** (%)
   - **Section attendance** (%)
   - **Assignments** (%)
   - **Quizzes** (%)
   - **Practical** (%) – only for “With Lab”
   - **Midterm** (%)
   - **Final exam max** (points, e.g. 60 or 50)
6. Adjust the values. The total should be **100%** for the percentage weights.
7. Tap **Save** for “No Lab” and/or “With Lab” as needed.

After saving, the **prediction API** stores your template in memory keyed by your **faculty_id** and **has_lab**. Students in your courses will then see predictions using **your** custom weights instead of the standard ones.

---

## 3. Standard vs custom weights

- **Standard weights** (used when no custom template is set):
  - Midterm 40%, Assignments 10%, Quizzes 10%, Lecture attendance 30%, Section attendance 10%.
  - Final max: 60 (no lab) or 50 (with lab).

- **Custom weights**: whatever you set in Prediction weights. They apply only to **your** courses (identified by your faculty ID).

---

## 4. Technical notes

- Templates are stored **in the prediction backend API’s memory** (no database). They are lost when the API restarts; the doctor would need to save again.
- The app sends your **faculty_id** when loading and saving. No extra configuration is needed for “Hanafy’s account” as long as that account is a **faculty** account and has a valid faculty ID in the system.

---

## 5. Summary

| Step | Action |
|------|--------|
| 1 | Log in as **faculty (doctor)** |
| 2 | Profile → **Prediction weights** |
| 3 | Edit **No Lab** and/or **With Lab** |
| 4 | **Save** |

After that, predictions for **your** courses use your custom weights.
