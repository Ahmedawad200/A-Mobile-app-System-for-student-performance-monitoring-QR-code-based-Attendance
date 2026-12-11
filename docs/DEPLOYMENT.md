## Deployment & Environments

This project is designed to run both on a **developer machine** (for experiments
and integration) and on a **stable environment** (lab / server) so that
students and instructors can rely on a fixed API URL.

---

### 1. Local Development (Windows)

From the project root:

1. **Create and activate a virtual environment**

   ```powershell
   python -m venv venv
   .\venv\Scripts\Activate.ps1
   ```

2. **Install dependencies**

   ```powershell
   pip install -r requirements.txt
   ```

3. **Start the API**

   ```powershell
   python bin/app.py
   ```

   The API listens on `http://localhost:5000` by default (override with `PORT` and `HOST` env vars).

4. **Health check**

   ```powershell
   Invoke-RestMethod "http://localhost:5000/health"
   ```

Use this setup while iterating on the model, API, and prediction logic.

---

### 2. Exposing the API with ngrok (temporary URL)

For quick tests from phones or external networks, you can use **ngrok**:

1. Start the API locally (`python bin/app.py`).
2. In a new PowerShell window, run:

   ```powershell
   .\bin\start-ngrok.ps1
   ```

3. Copy the HTTPS URL shown by ngrok’s console or by:

   ```powershell
   .\bin\get-ngrok-url.ps1
   ```

4. Use that URL as `baseUrl` / `predictionApiBaseUrl` in your Flutter app.

Notes:

- ngrok URLs on free plans change when you restart ngrok.
- For lab/production usage, prefer a fixed URL (see below) or a stable local IP.

---

### 3. Fixed URL Inside a Lab (Local Network)

If all devices (teacher PC + lab machines / phones) are on the **same Wi‑Fi / LAN**, you can avoid ngrok and use a **fixed IP**:

1. On the machine running the API, find its IPv4 address:

   ```powershell
   ipconfig
   ```

   Look for a line like: `IPv4 Address . . . . . . . . . . : 192.168.x.x`

2. Start the API as usual: `python bin/app.py`

3. In the mobile app, use `http://192.168.x.x:5000` as the base URL.

This is ideal for a **faculty lab**: the lab app can be built once with this URL, while the developer can still use ngrok or other URLs in a separate build.

---

### 4. Docker Deployment

Use the Dockerfile in `deploy/` to build and run the API in a container. See also **README.md** → “Running with Docker”.

#### Build the image

From the project root:

```bash
docker build -f deploy/Dockerfile -t grade-prediction-api .
```

#### Run the container

**Option A – Mount the model directory (recommended)**  
If you already have `models/grades_model.pkl` on the host:

- **Windows (PowerShell):**
  ```powershell
  docker run -d -p 5000:5000 -v "${PWD}\models:/app/models" --name grade-prediction grade-prediction-api
  ```
- **Linux / macOS:**
  ```bash
  docker run -d -p 5000:5000 -v "$(pwd)/models:/app/models" --name grade-prediction grade-prediction-api
  ```

**Option B – No mount**  
The container will start but `/predict` and modes 1/2 will return 503 until a model is provided (e.g. copy it in later with `docker cp` or rebuild the image with the model inside).

```bash
docker run -d -p 5000:5000 --name grade-prediction grade-prediction-api
```

#### Health check

```bash
curl http://localhost:5000/health
```

The response includes `ml_model_loaded: true/false`. Docker’s HEALTHCHECK (in the Dockerfile) calls `/health` periodically.

#### Custom port

```bash
docker run -d -p 8080:5000 --name grade-prediction grade-prediction-api
```

Then access the API at `http://localhost:8080`.

You can place this container behind a reverse proxy (Nginx, Caddy, Traefik) with HTTPS and a custom domain, or use a managed host (Render, Railway, Fly.io) for a stable HTTPS URL.

---

### 5. Environment Configuration

| Variable   | Description | Default |
|-----------|-------------|---------|
| `PORT`    | Port for the API | `5000` |
| `HOST`    | Bind address (e.g. `0.0.0.0` in Docker) | `0.0.0.0` |
| `LOG_LEVEL` | Logging level (DEBUG, INFO, WARNING, ERROR) | `INFO` |

In containerized or managed environments, set these via the platform’s environment configuration or `docker run -e PORT=5000 -e HOST=0.0.0.0 ...`.

---

### 6. Recommended Setup for “Lab vs Developer”

- **Lab / Teacher machines**  
  Deploy the API once (Docker or bare metal) with a **fixed URL**. Build the lab APK with this URL baked in. Teachers and students see stable predictions.

- **Developer**  
  Use a separate build that reads the base URL from config, `.env`, or a debug settings screen, and can point to localhost, ngrok, or a staging server. This keeps experiments isolated from the lab.
