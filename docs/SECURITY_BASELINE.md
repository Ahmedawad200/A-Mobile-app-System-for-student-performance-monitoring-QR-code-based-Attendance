# Security Baseline and Rollout

## Required Runtime Secrets (`--dart-define`)

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `PREDICTION_API_BASE_URL`
- `FACE_RECOGNITION_BASE_URL`
- `PREDICTION_API_BEARER_TOKEN` (recommended)
- `FACE_API_BEARER_TOKEN` (recommended)
- `QR_SIGNING_SECRET` (required for signed/expiring QR payloads)
- `SENDGRID_API_KEY` (optional if Supabase OTP function is used)
- `SENDGRID_FROM_EMAIL`
- `SENDGRID_FROM_NAME`

## Supabase Migration Order

1. `supabase/migrations/20260409_0001_security_passwords_and_rls.sql`
2. `supabase/migrations/20260409_0002_storage_and_config_hardening.sql`

## Production Rollout Checklist

1. Rotate all exposed keys/tokens (Supabase anon key, API bearer tokens, SendGrid key).
2. Deploy and verify `send-otp-email` Supabase Edge Function or configure SendGrid HTTP.
3. Apply migrations in order and validate RLS with student/faculty/TA accounts.
4. Enforce session invalidation after rollout and force password reset for risky accounts.
5. Verify profile image bucket is private and signed URLs are being generated.
6. Verify QR payloads expire and old QR values are rejected.

## Incident Response (Leaked Key)

1. Revoke leaked key immediately.
2. Rotate corresponding runtime secret.
3. Redeploy mobile app backend/services with new key.
4. Audit `system_log` for suspicious access attempts.
