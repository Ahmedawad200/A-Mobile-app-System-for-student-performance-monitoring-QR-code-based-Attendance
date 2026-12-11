# Block Diagrams — ClassTrack

Complete block diagrams for every major subsystem / model in the project.
Diagrams use **Mermaid** (renders natively on GitHub, Cursor, VS Code).

Contents:

1. System overview (full app)
2. Grade Prediction model (end-to-end ML pipeline)
3. Face Recognition model
4. QR Attendance model (rotating tokens)
5. Authentication & Session model
6. Offline & Sync model
7. Data / Storage layer
8. Security layers

---

## 1. System overview

```mermaid
flowchart LR
    subgraph Client["Flutter App (Android)"]
        UI[UI Screens<br/>Student / Teacher]
        BLOC[Cubits & BLoCs]
        REPO[Repositories]
        LOCAL[(Local Cache<br/>SQLCipher + Secure Storage)]
    end

    subgraph Backend["Backend Services"]
        SB[(Supabase<br/>Postgres + Auth + Storage)]
        PRED[Prediction API<br/>/predict-mode<br/>/mode3-template]
        FACE[Face Recognition API<br/>Render]
        EMAIL[Email / OTP<br/>Service]
    end

    UI --> BLOC --> REPO
    REPO -->|read/write| LOCAL
    REPO -->|HTTPS+Pinned| SB
    REPO -->|HTTPS+Pinned| PRED
    REPO -->|HTTPS+Pinned| FACE
    REPO --> EMAIL

    SB <-. realtime broadcast .-> BLOC
    LOCAL -. sync when online .-> SB
```

---

## 2. Grade Prediction model (end-to-end)

### 2.1 High-level block diagram

```mermaid
flowchart TD
    A[Supabase<br/>evaluationsheet] -->|read per course| B[DashboardCubit]
    B --> C{finalexam or<br/>totalgrade exists?}
    C -- Yes --> Z[Skip prediction<br/>show actual grade]
    C -- No --> D[Build features]

    D --> E[Feature Vector<br/>attendance 0-10<br/>assignments 0-5<br/>quizzes 0-5<br/>practical 0-10<br/>midterm 0-20]

    B --> F{facultyId present?}
    F -- Yes --> G[Mode 3<br/>Doctor custom weights]
    F -- No, hasLab --> H[Mode 1<br/>With practical]
    F -- No, no lab --> I[Mode 2<br/>Without practical]

    G --> J[PredictionSettingsRepository]
    J --> K[Session cache]
    J --> L[GET /mode3-template<br/>backend RAM]
    J --> M[Defaults<br/>noLab / withLab]

    E --> N[PredictionService]
    G --> N
    H --> N
    I --> N

    N -->|POST /predict-mode| O[Prediction API]
    O --> P[Model Inference]
    P --> Q[Response<br/>predicted_final<br/>predicted_course_total<br/>course_max]

    Q --> R[PredictionResult]
    R --> S[Clamp: predicted >= current]
    S --> T[DashboardCubit attaches<br/>predicted_exam_score<br/>predicted_exam_max<br/>predicted_course_percentage]
    T --> U[UI: current %% + letter<br/>predicted %% + letter]
```

### 2.2 Prediction API internal pipeline (server side)

```mermaid
flowchart LR
    REQ[POST /predict-mode<br/>JSON body] --> VAL[Validate +<br/>auth bearer]
    VAL --> SEL{mode}
    SEL -- 1 --> W1[Weights: with-lab fixed]
    SEL -- 2 --> W2[Weights: no-lab fixed]
    SEL -- 3 --> W3[Load doctor template<br/>by faculty_id, has_lab]
    W1 --> FEAT[Normalize features]
    W2 --> FEAT
    W3 --> FEAT
    FEAT --> MODEL[Trained Regression Model<br/>grades_model_backup.pkl]
    MODEL --> POST[Compute:<br/>predicted_final_exam<br/>predicted_course_total<br/>letter + confidence]
    POST --> OUT[JSON response]
```

### 2.3 Mode-3 realtime update flow

```mermaid
sequenceDiagram
    participant Doctor
    participant TS as Prediction Settings<br/>Screen
    participant Repo as PredictionSettings<br/>Repository
    participant API as Prediction API
    participant RT as Supabase Realtime
    participant Stu as Student<br/>DashboardCubit

    Doctor->>TS: Edit weights, Save
    TS->>Repo: saveWeightsNoLab/WithLab(config)
    Repo->>API: POST /mode3-template
    API-->>Repo: 200 OK (stored in backend RAM)
    Repo->>RT: broadcast mode3_templates_broadcast:<facultyId>
    RT-->>Stu: event received
    Stu->>Repo: getConfigForFaculty(facultyId, hasLab)
    Repo-->>Stu: new config
    Stu->>API: POST /predict-mode (mode=3)
    API-->>Stu: updated prediction
    Stu->>Stu: Refresh dashboard UI
```

---

## 3. Face Recognition model

### 3.1 Registration + verification pipeline

```mermaid
flowchart TD
    subgraph Registration["One-time Registration (AddFace)"]
        R1[Camera preview] --> R2[ML Kit<br/>FaceDetector]
        R2 --> R3{Pose = Front / L / R / Up / Down?}
        R3 -- Yes --> R4[Capture 5 images]
        R4 --> R5[FaceEmbeddingService<br/>TFLite model]
        R5 --> R6[Embedding vector<br/>float[128 or 192]]
        R6 --> R7[SharedPreferences<br/>face_embedding_<id>]
        R6 --> R8[Set student.<br/>face_registered_semester]
    end

    subgraph Verify["Verification (login / pre-scan)"]
        V1[Camera stream] --> V2[Liveness challenge<br/>SMILE/BLINK/TURN]
        V2 --> V3{Challenge passed?}
        V3 -- Yes --> V4[Stop image stream]
        V4 --> V5[takePicture]
        V5 --> V6[Compute embedding]
        V6 --> V7[Cosine similarity vs<br/>saved embedding]
        V7 --> V8{sim >= threshold<br/>0.55–0.85?}
        V8 -- Yes --> V9[Local match OK]
        V8 -- No --> V10[Online Face API<br/>fallback]
        V10 --> V11{Server match?}
        V11 -- Yes --> V9
        V11 -- No --> V12[Reject]
    end

    Registration -. face_registered_semester .-> Lock[Enrollment Lock Check]
    Lock --> Verify
```

### 3.2 Offline fallback

```mermaid
flowchart LR
    A[User opens<br/>Verify-then-Scan] --> B{Online?}
    B -- Yes --> C[FaceVerificationScreen<br/>local + server]
    B -- No --> D{local embedding<br/>exists?}
    D -- Yes --> E[OfflineFaceAttendance<br/>Screen]
    D -- No --> F[Dialog: register first]
    C --> G[Success -> ScanQRScreen]
    E --> G
```

---

## 4. QR Attendance model

### 4.1 Rotating token generation (Teacher)

```mermaid
flowchart LR
    S[sessionId UUID] --> T[QrTokenService]
    CLOCK[UTC unix_seconds] --> SLOT["slotIndex = seconds ÷ 10"]
    T --> TOK["token = sessionId | slotIndex"]
    TOK --> QR[QrImageView<br/>ErrorCorrection H<br/>logo 16%]
    TIMER["1 s UI timer"] --> TOK
```

### 4.2 Scan and validation pipeline (Student)

```mermaid
flowchart TD
    A[Open ScanQRScreen] --> B[Request camera permission]
    B --> C{granted?}
    C -- No --> Z[Guide to settings]
    C -- Yes --> D[Start MobileScanner<br/>1920x1080]
    D --> E{start OK?}
    E -- No --> F[Fallback default res]
    E -- Yes --> G[BarcodeCapture stream]
    F --> G

    G --> H[Pick best candidate:<br/>contains | and passes extract]
    H --> I{QrTokenService.<br/>extractSessionId OK?}
    I -- Yes --> J[sessionId OK]
    I -- No --> K["Fallback: split on last '|'<br/>sessionId only"]
    K --> J

    J --> L[AttendanceRepository.<br/>markAttendance]
    L --> M{online?}
    M -- Yes --> N[Supabase RPC<br/>mark_attendance]
    M -- No --> O[Queue in<br/>OfflineStorageService]

    N --> P{server result}
    P -- success --> Q[Show success]
    P -- business error<br/>not enrolled / expired / dup --> R[Show user message<br/>no queueing]
    P -- network error --> O

    O --> S[Sync on reconnect<br/>via ConnectivityService]
    S --> N
```

### 4.3 Token slot validity window

```mermaid
flowchart LR
    subgraph Time["Server time axis, 10-s slots"]
      G1[...past-6] --> G2[past-1] --> C[current slot] --> F1[future+1] --> F2[future+3]
    end
    subgraph Accept["Acceptance"]
      C -. always valid .-> OK
      G2 -. within past grace .-> OK
      F2 -. within future grace .-> OK
    end
    OUT[older than past-6<br/>or newer than future+3] -->|reject| NO[Invalid/Expired]
```

---

## 5. Authentication & Session model

```mermaid
flowchart TD
    A[Login Screen] --> B{Input is email or ID?}
    B -- Email --> C[Query user_credentials<br/>by email]
    B -- ID --> D[Normalize digits,<br/>query student/faculty/ta<br/>tolerant match]

    C --> E[Fetch role row<br/>limit 2]
    D --> E

    E --> F{exactly 1 row?}
    F -- No --> G[Reject:<br/>Invalid credentials]
    F -- Yes --> H{bcrypt hash?}
    H -- Yes --> I[BCrypt.checkpw]
    H -- No, plaintext --> J[Compare + upgrade<br/>to bcrypt]
    I --> K
    J --> K

    K{biometric available?}
    K -- Yes --> L[LocalAuth prompt]
    K -- No --> M
    L --> M{face registered?}
    M -- Yes --> N[FaceVerificationScreen]
    M -- No --> O[Skip]

    N --> P[AuthService.loginSuccess]
    O --> P
    P --> Q[(SecureStorage<br/>session + sliding 4h)]
    Q --> R[AuthWrapper routes to<br/>StudentView or TeacherView]

    R --> S{sensitive action?<br/>e.g. grade submit}
    S -- Yes --> T{within 15 min?}
    T -- No --> U[Re-prompt password/face]
    T -- Yes --> V[Allow]
```

---

## 6. Offline & Sync model

```mermaid
flowchart LR
    subgraph Device["On-device stores (per feature)"]
        A1[(pending_attendance<br/>SQLCipher)]
        A2[(pending_grades<br/>SQLCipher)]
        A3[(cached_sessions<br/>cached_attendance<br/>SQLCipher)]
        A4[(cached_students<br/>cached_courses)]
        A5[Secure Storage<br/>face embeddings / keys]
    end

    subgraph Conn["ConnectivityService"]
        CS[Stream<online>]
    end

    UI[User action] --> DEC{online?}
    DEC -- Yes --> SRV[Supabase call]
    DEC -- No --> Q[Queue in A1/A2]

    SRV --> OK{success?}
    OK -- Yes --> DONE[Done]
    OK -- Business error --> USER[Show message<br/>do not queue]
    OK -- Network error --> Q

    CS -- online event --> SYNC[Sync Worker]
    SYNC --> A1 --> SRV
    SYNC --> A2 --> SRV
```

---

## 7. Data / Storage layer

```mermaid
flowchart LR
    subgraph App["Flutter app"]
        RC[Repositories]
        RC --> SSS[SecureStorageService]
        RC --> DBA[(Attendance DB<br/>SQLCipher)]
        RC --> DBG[(Grades DB<br/>SQLCipher)]
        RC --> DBS[(Sessions DB<br/>SQLCipher)]
        RC --> DBL[(General Local DB<br/>SQLCipher)]
        RC --> PREFS[SharedPreferences<br/>non-sensitive]
    end

    SSS -->|read/write| KSTORE[(EncryptedSharedPreferences<br/>Android Keystore)]
    KSTORE --> K1[db_key_attendance_offline]
    KSTORE --> K2[db_key_grades_offline]
    KSTORE --> K3[db_key_offline_session]
    KSTORE --> K4[db_key_general_local]
    KSTORE --> K5[session token, creds]

    RC --> NET[HTTP clients<br/>with cert pinning]
    NET --> SBN[(Supabase)]
    NET --> PAPI[(Prediction API)]
    NET --> FAPI[(Face API)]
```

---

## 8. Security layers (defense-in-depth)

```mermaid
flowchart TD
    L1[Startup Hardening<br/>SecurityGuard] --> L1a[HTTPS only]
    L1 --> L1b[Host allowlist]
    L1 --> L1c[Cert pinning SHA-256]
    L1 --> L1d[Root/emulator/hook detect]

    L2[Auth] --> L2a[bcrypt passwords]
    L2 --> L2b[single-row login<br/>_singleOrNullSecure]
    L2 --> L2c[Sliding 4h session]
    L2 --> L2d[15-min sensitive window]
    L2 --> L2e[Biometric + Face gate]

    L3[At-rest encryption] --> L3a[SecureStorage<br/>EncryptedSharedPrefs]
    L3 --> L3b[SQLCipher per-DB keys]
    L3 --> L3c[Embeddings only local]

    L4[In-transit] --> L4a[TLS + Pinning]
    L4 --> L4b[Bearer tokens for APIs]

    L5[App logic defenses] --> L5a[QR rotating token + server check]
    L5 --> L5b[Face enrollment lock<br/>face_registered_semester]
    L5 --> L5c[Duplicate-mark prevention on server]
    L5 --> L5d[Role-gated screens]

    L6[Observability hygiene] --> L6a[SecureLogger redaction<br/>emails / tokens / IDs]
    L6 --> L6b[ErrorMessages.toUserMessage<br/>no raw errors leak]
```

---

## 9. Where to find each block in the code

| Block | Source file(s) |
|-------|----------------|
| System overview | `lib/main.dart`, `lib/helpers/supabase_remote_data_source.dart` |
| Prediction pipeline | `lib/prediction/prediction.dart`, `lib/prediction/prediction_settings_repository.dart`, `lib/Student/presentaion/blocs/DashboardCubit/DashboardCubit.dart` |
| Prediction doctor UI | `lib/Teacher/screens/prediction_settings_screen.dart` |
| Prediction model (server) | `backups/grades_model_backup.pkl` + backend `/predict-mode` |
| Face registration | `lib/face recognition_  my version/addFace.dart`, `FaceEmbeddingService.dart` |
| Face verification | `lib/face recognition_  my version/face_verification_screen.dart`, `verify_then_scan_screen.dart`, `Offline_face_attendance_screen.dart` |
| QR token generation | `lib/Teacher/Qr token service.dart`, `lib/Teacher/views/widgets/qr_with_logo.dart`, `lib/Teacher/views/live_attendance/live_attendance_screen.dart` |
| QR scan + validation | `lib/Student/presentaion/screens/QR_scan_page.dart`, `lib/Student/data/repo_imp/attendance_repository_impl.dart` |
| Authentication | `lib/auth/screens/login_screen.dart`, `lib/auth/screens/auth_wrapper.dart`, `lib/services/auth_service.dart` |
| Offline & Sync | `lib/offlline scan QR/OfflineStorageService.dart`, `lib/offlline scan QR/ConnectivityService.dart`, per-screen `Offline*Service` classes |
| Storage / Keys | `lib/services/secure_storage_service.dart`, `lib/services/storage_keys.dart` |
| Security | `lib/shared/security/security_guard.dart`, `lib/shared/security/secure_logger.dart`, `lib/shared/utils/error_messages.dart` |

---

## 10. Rendering tips

- All diagrams above use Mermaid inside fenced ```` ```mermaid ```` blocks.
- GitHub, Cursor, and VS Code (with Markdown Preview Mermaid Support) render
  them natively.
- To export a diagram to PNG/SVG, paste the Mermaid source into
  <https://mermaid.live> and export.
- If you need a printable single-page poster, combine §1, §2.1, §3.1, §4.2
  into one slide — that covers the full system flow for a defense / demo.
