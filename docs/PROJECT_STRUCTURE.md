# Project Structure

Run all commands from **project root**. This document lists every top-level folder and its role.

---

## Folders

| Folder | Purpose | Key files |
|--------|---------|-----------|
| **api/** | Backend Python package: Flask app, config, validation, predictor. | `app.py`, `config.py`, `validation.py`, `predictor.py` |
| **bin/** | Entry point and helper scripts to run or expose the API. | `app.py` (start API), `start-ngrok.ps1`, `get-ngrok-url.ps1` |
| **deploy/** | Docker and deployment assets. Build image from root with `-f deploy/Dockerfile`. | `Dockerfile`, `README.md` |
| **models/** | Trained model used by the API. | `grades_model.pkl` (created by `scripts/train_improved_model.py`) |
| **scripts/** | Training, evaluation, export to Dart, verification. | `train_improved_model.py`, `evaluate_model.py`, `export_dart_coefficients.py` |
| **tests/** | API and unit tests. | `helpers.py`, `test_health.py`, `test_predict*.py`, `test_validation*.py` |
| **docs/** | Architecture, API reference, deployment, algorithm, Flutter integration. | `ARCHITECTURE.md`, `API_REFERENCE.md`, `DEPLOYMENT.md`, `GRADE_SCALES_AND_WEIGHTS.md` |
| **dart/** | Offline Dart predictor and constants for the Flutter app. | `grade_predictor.dart`, `grade_constants.dart` |
| **backups/** | Optional backup copies of the model; not loaded by the API. | e.g. `grades_model_backup.pkl` |

---

## Root files

| File | Purpose |
|------|---------|
| `README.md` | Project overview, quick start, structure. |
| `CONTRIBUTING.md` | How to run, test, and contribute. |
| `pyproject.toml` | Project metadata, pytest/ruff/mypy/coverage config. |
| `requirements.txt` | Production dependencies (Flask, scikit-learn, etc.). |
| `requirements-dev.txt` | Dev dependencies (pytest, ruff, mypy). |
| `.dockerignore` | Excludes venv, docs, tests, etc. from Docker build context. |

---

## Commands

| Command | Purpose |
|---------|---------|
| `python bin/app.py` | Start the API (from project root). |
| `.\bin\start-ngrok.ps1` | Expose API via ngrok. |
| `pip install -r requirements-dev.txt` then `python -m pytest tests/ -v` | Run tests. |
| `python scripts/train_improved_model.py` | Retrain the model. |
| `python scripts/export_dart_coefficients.py` | Export coefficients for Dart after retrain. |
| `python scripts/evaluate_model.py` | Evaluate model accuracy. |
| `docker build -f deploy/Dockerfile -t grade-prediction-api .` | Build Docker image. |

---

## Changing grade scales

Edit `api/config.py` → run `python scripts/train_improved_model.py` → run `python scripts/export_dart_coefficients.py` → update Dart constants and Flutter app if needed.
