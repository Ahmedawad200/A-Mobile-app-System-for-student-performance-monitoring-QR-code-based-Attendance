# ClassTrack — Step-by-Step Setup Checklist

This is a **short checklist** for setting up the ClassTrack app with the Grade Prediction API and Supabase. For the full narrative guide (including backend details), see the **backend project**: `docs/PROJECT_DOCUMENTATION_STEP_BY_STEP.md` (in the **QR attendance 1** repo).

---

## Prerequisites

- Flutter SDK 3.x
- Python 3.11+ (for Prediction API)
- Supabase account
- (Optional) Docker for API deployment

---

## 1. Backend (Prediction API)

In the **QR attendance 1** project:

```powershell
cd path\to\QR attendance 1
python -m venv venv
.\venv\Scripts\Activate.ps1
pip install -r requirements.txt
python bin/app.py
```

Keep the API running. Ensure `models/grades_model.pkl` exists for Mode 1/2 predictions.

---

## 2. Supabase

1. Create a project at [supabase.com](https://supabase.com).
2. Copy **Project URL** and **anon key**.
3. In this app: edit `lib/ustils/supabase_manager.dart` and set `supabaseUrl` and `supabaseAnonKey`.
4. Run your database schema/migrations in the Supabase SQL editor.

---

## 3. ClassTrack app

```bash
cd path\to\A-Mobile-app-System-for-student-performance-monitoring-QR-code-based-Attendance-main
flutter pub get
flutter run
```

---

## 4. Connect app to Prediction API

Choose one:

- **Same Wi‑Fi:** Use your PC’s IP (e.g. `http://192.168.1.5:5000`). Set in `lib/prediction/prediction.dart` → `predictionApiBaseUrl`, or in-app settings if available.
- **ngrok:** Run `.\bin\start-ngrok.ps1` in the backend project, then `.\bin\get-ngrok-url.ps1`. Set that HTTPS URL as the prediction base URL in the app.

---

## 5. Test

1. API: open `http://localhost:5000/health` (or your base URL + `/health`).
2. App: log in as student; dashboard should show Current and Predicted grades when data exists and API is reachable.
3. Faculty: Profile → **Prediction weights** (only faculty; TAs see “Access restricted”).

---

## See also

- **Full step-by-step:** Backend repo → `docs/PROJECT_DOCUMENTATION_STEP_BY_STEP.md`
- **Prediction behaviour:** `docs/PREDICTION.md`
- **Doctor weights:** `docs/DOCTOR_CHANGE_WEIGHTS.md`
- **Weights & degrees:** `docs/STANDARD_WEIGHTS_AND_DEGREES.md`
