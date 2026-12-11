<div align="center">

# ClassTrack

### Student performance monitoring · QR attendance · Face recognition

[![Flutter](https://img.shields.io/badge/Flutter-3.24+-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.5+-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Supabase](https://img.shields.io/badge/Supabase-2.x-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?style=for-the-badge)](LICENSE)

**A Flutter app for attendance, grades, and analytics — with QR scanning, optional face verification, and guided first-run onboarding.**

[Features](#-features) · [Quick start](#-quick-start) · [Configuration](#-configuration) · [Documentation](#-documentation) · [Contributing](#-contributing)

</div>

---

## What’s inside

| | |
|---|---|
| **Multi-role** | Students, faculty, and teacher assistants — one codebase, role-based navigation. |
| **QR + face** | Session QR scanning; face registration and verification flows. |
| **Guided onboarding** | Tab-by-tab coach marks (`tutorial_coach_mark`); mandatory face registration on Profile after the tour. |
| **GPA & analytics** | Offline-capable GPA (encrypted SQLite), charts, and insights. |
| **Backend** | Supabase — auth, PostgreSQL, storage, realtime subscriptions. |
| **Reports** | PDF exports, Excel grade upload, attendance history. |

---

## Table of contents

- [Features](#-features)
- [Quick start](#-quick-start)
- [Tech stack](#-tech-stack)
- [Configuration](#-configuration)
- [First-run onboarding](#-first-run-onboarding)
- [Project structure](#-project-structure)
- [Documentation](#-documentation)
- [Development](#-development)
- [Contributing](#-contributing)
- [License](#-license)

---

## Features

### Students

| Feature | Description |
|--------|-------------|
| **Dashboard** | Courses, grades, predictions, and performance overview. |
| **Attendance** | History per course; stats and trends. |
| **QR attendance** | Face verification pipeline then scan session QR (`VerifyBeforeScanScreen`). |
| **GPA calculator** | Semesters and courses; local encrypted DB (`sqflite_sqlcipher`); works offline. |
| **Profile** | Identity, photo, face registration for attendance, theme toggle, logout. |
| **Onboarding** | Feature tour: Dashboard → Attendance → GPA → Profile → QR FAB; then Profile focus for face registration. |

### Faculty / teacher assistants

| Feature | Description |
|--------|-------------|
| **Dashboard** | Sessions, activity, and course overview. |
| **Attendance** | Manual attendance workflows for lectures/sections. |
| **Grades** | Manual entry and optional Excel upload. |
| **Students** | Rosters and academic status. |
| **Records** | Past sessions and exports. |
| **Profile** | Insights, settings, notifications, face registration for device login. |
| **Onboarding** | Multi-step bottom-nav tour + Profile completion step. |

### Platform notes

- **Security** — Secure storage for tokens; optional HTTP certificate pinning for sensitive calls.
- **Offline** — Local DB + cached profile data where implemented; sync when online.
- **UI** — Material Design, custom bottom nav + center FAB, dark mode support.

---

## Quick start

**Prerequisites:** [Flutter](https://flutter.dev/docs/get-started/install) **3.24+**, Dart **3.5+**, [Supabase](https://supabase.com) project (URL + anon/publishable key).

```bash
git clone https://github.com/YOUR_USERNAME/A-Mobile-app-System-for-student-performance-monitoring-QR-code-based-Attendance.git
cd A-Mobile-app-System-for-student-performance-monitoring-QR-code-based-Attendance

flutter pub get
```

**Run with compile-time defines** (recommended — keeps secrets out of source):

1. Copy `dart_defines.example.json` → `dart_defines.json` and fill in your Supabase values.
2. Run:

```bash
flutter run --dart-define-from-file=dart_defines.json
```

Or pass defines inline:

```bash
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

> Replace `YOUR_USERNAME` in clone URLs and Support links with your GitHub org or user. **Never commit** real keys or `dart_defines.json` if it contains secrets.

---

## Tech stack

| Layer | Tech |
|-------|------|
| **Framework** | Flutter 3.24+, Dart 3.5+ |
| **State** | `flutter_bloc` (Cubit / BLoC) |
| **Backend** | Supabase (`supabase_flutter`) — auth, Postgres, storage, realtime |
| **Local DB** | `sqflite` / `sqflite_sqlcipher` (encrypted SQLite for sensitive local data) |
| **Onboarding** | `tutorial_coach_mark` |
| **QR** | `mobile_scanner`, `qr_flutter` |
| **Face** | Camera, ML Kit face detection, TFLite (`tflite_flutter`), service/API integration |
| **Charts & UI** | `fl_chart`, Syncfusion charts/gauges, `google_fonts`, `lottie` |
| **Docs & export** | `pdf`, `printing`, `csv`, `excel`, `share_plus` |
| **Networking** | `http`, `http_certificate_pinning`, `connectivity_plus` |

---

## Configuration

### Supabase (required for cloud features)

| Define | Purpose |
|--------|--------|
| `SUPABASE_URL` | Project URL (`https://xxx.supabase.co`) |
| `SUPABASE_ANON_KEY` or publishable key | Client key (see `dart_defines.example.json` naming) |

Use the same keys in CI/release pipelines via `--dart-define` or `--dart-define-from-file`.

### Optional: face API

If your deployment uses a separate face service:

```bash
flutter run --dart-define-from-file=dart_defines.json --dart-define=FACE_RECOGNITION_BASE_URL=https://your-face-api.example.com
```

### Android

- **minSdk** 26 (see `android/app/build.gradle`).
- Core library desugaring enabled where required for notifications.

### iOS

- Open `ios/Runner.xcworkspace` in Xcode for signing and capabilities (camera, etc.).

---

## First-run onboarding

The app uses **two** persisted flags per user (SharedPreferences):

- **Feature tour complete** — tab + QR walkthrough finished.
- **Profile / face onboarding complete** — mandatory steps (including face registration where required) finished.

Details: **[docs/APP_UPDATES_AND_ONBOARDING.md](docs/APP_UPDATES_AND_ONBOARDING.md)** (step order, prefs keys, `ProfilePage` / `TeacherProfileScreen` behavior, QA reset).

---

## Project structure

```
lib/
├── auth/                 # Login, welcome, app root
├── Student/              # Student module (presentation, blocs, screens)
├── Teacher/              # Faculty / TA (views, services, viewmodels)
├── shared/               # Widgets, colors, navigation, utilities
├── services/             # Auth, email, storage, secure storage
├── helpers/              # Remote data sources, DB helpers
├── QRCode/               # QR-related UI
├── face recognition_  my version/   # Face registration / verification screens
├── prediction/           # Prediction settings repository
├── main.dart
└── ...
```

> Folder names in this repo may contain spaces; use quotes in shell paths. See `docs/PROJECT_STRUCTURE.md` for a deeper map.

---

## Documentation

| Doc | Description |
|-----|-------------|
| [docs/README.md](docs/README.md) | Documentation hub (setup, security, deployment, architecture) |
| [docs/APP_UPDATES_AND_ONBOARDING.md](docs/APP_UPDATES_AND_ONBOARDING.md) | Coach marks, mandatory face flow, prefs keys |
| [docs/LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md](docs/LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md) | SQLCipher DB encryption, secure keys, BCrypt offline passwords |
| [dart_defines.example.json](dart_defines.example.json) | Template for `--dart-define-from-file` |

---

## Development

```bash
# Static analysis
flutter analyze

# Run tests (when present)
flutter test
```

- Prefer **hot restart** after changing `--dart-define` values.
- Clear app data or onboarding prefs to retest first-run flows (see onboarding doc).

---

## Contributing

1. Fork the repository.
2. Branch: `git checkout -b feature/your-feature`
3. Commit: `git commit -m "Describe your change"`
4. Push: `git push origin feature/your-feature`
5. Open a Pull Request.

- Follow [Effective Dart](https://dart.dev/guides/language/effective-dart/style).
- Run `flutter analyze` before submitting.

---

## License

This project is licensed under the **MIT License** — see [LICENSE](LICENSE).

---

## Support

Open an [Issue](https://github.com/Ahmedawad200/A-Mobile-app-System-for-student-performance-monitoring-QR-code-based-Attendance/issues) for bugs or feature requests. Replace `Ahmedawad200` with the repository owner.

---

<div align="center">

**ClassTrack** — performance, attendance, and secure verification in one mobile app.

If this project helps you, consider giving the repository a star.

</div>
