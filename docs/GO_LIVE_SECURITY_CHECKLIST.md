# Go-Live Security Checklist

Use this as a PASS/FAIL release gate for security.

## 1) Password Strategy (bcrypt everywhere)

- [ ] PASS: Login verifies only bcrypt hashes.
- [ ] PASS: Password reset writes bcrypt hashes.
- [ ] PASS: Offline credential verifier stores and checks bcrypt hashes.

## 2) Supabase Migrations

- [ ] PASS: Applied `supabase/migrations/20260409_0001_security_passwords_and_rls.sql`.
- [ ] PASS: Applied `supabase/migrations/20260409_0002_storage_and_config_hardening.sql`.

## 3) Policy Validation

- [ ] PASS: Student self-read succeeds.
- [ ] PASS: Student cross-read returns zero/denied.
- [ ] PASS: Faculty/TA scoped reads are limited correctly.
- [ ] PASS: `app-media` bucket is private (`public = false`).
- [ ] PASS: Storage object listing is not broadly exposed.
- [ ] PASS: Signed URL access path works in app.

Validation SQL helper:

- `supabase/verification/rls_storage_validation.sql`

## 4) Key Rotation

- [ ] PASS: Rotated Supabase anon key.
- [ ] PASS: Rotated API bearer tokens (prediction + face APIs).
- [ ] PASS: Rotated SendGrid key (if used).
- [ ] PASS: Updated runtime `--dart-define` values in CI/CD and app releases.

## 5) Runtime Config

- [ ] PASS: All required secrets provided at runtime.
- [ ] PASS: Missing runtime secrets fail fast in release startup.

## 6) Security Regression

- [ ] PASS: `flutter analyze` clean.
- [ ] PASS: `flutter test` clean.
- [ ] PASS: QR expired/tampered payloads are rejected.
- [ ] PASS: Password reset + login + offline login flows pass.
