# Documentation Hub

This folder is the central documentation location for the Flutter app and its related backend/security integration.

## Start Here

- Complete features & code map (single source of truth): `FEATURES_AND_CODE_OVERVIEW.md`
- Per-module deep dive (Email/OTP, GPA, Notifications, TA, Theme, Router, ...): `MODULES_REFERENCE.md`
- Block diagrams (Mermaid): `BLOCK_DIAGRAMS.md` — PlantUML: `BLOCK_DIAGRAMS_PLANTUML.md`, `FLOWCHARTS_PLANTUML.md`
- Full file index: `INDEX.md`
- New setup and deployment flow: `STEP_BY_STEP_SETUP.md`
- Production hardening baseline: `SECURITY_BASELINE.md`
- Release gate checklist: `GO_LIVE_SECURITY_CHECKLIST.md`
- System deployment notes: `DEPLOYMENT.md`

## Security and Database

- Local SQLite encryption (SQLCipher), key lifecycle, BCrypt vs DB keys: `LOCAL_ENCRYPTION_AND_SECURE_STORAGE.md`
- Security baseline and required secrets: `SECURITY_BASELINE.md`
- Go-live checklist with PASS/FAIL items: `GO_LIVE_SECURITY_CHECKLIST.md`
- Supabase policy verification SQL: `../supabase/verification/rls_storage_validation.sql`
- SQL scripts for data fixes and utility functions: `../database/`
- Versioned Supabase migrations: `../supabase/migrations/`

## Prediction and Grading

- Prediction behavior and modes: `PREDICTION.md`
- API integration from Flutter side: `FLUTTER_CLASSTRACK_INTEGRATION.md`
- Grade scales and standards: `STANDARD_WEIGHTS_AND_DEGREES.md`
- Worked examples: `PREDICTION_OVERVIEW_AND_EXAMPLES.md`
- Model training and report docs: `MODEL_TRAINING.md`, `model_accuracy_report.txt`, `training_report.txt`

## Architecture and Technical Notes

- High-level architecture: `ARCHITECTURE.md`
- API endpoints reference: `API_REFERENCE.md`
- Code and equations: `CODE_AND_ALGORITHM.md`
- Technology decisions: `TECHNOLOGY_CHOICES.md`
- Project structure reference: `PROJECT_STRUCTURE.md`
- First-run onboarding (coach marks, face registration, prefs keys): `APP_UPDATES_AND_ONBOARDING.md`

## Legacy / Change Logs

- Full change log details: `CHANGELOG_AND_CHANGES.md`
- Historical implementation/fix notes in this folder are retained for traceability.

## Conventions

- Put all new project documentation in `docs/`.
- Keep SQL scripts under `database/` or `supabase/migrations/` (versioned migrations preferred).
- Use relative paths in docs so links work in GitHub and local IDE views.
