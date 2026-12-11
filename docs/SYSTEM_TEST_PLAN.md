# System Test Plan - ClassTrack

## 1) Objective
Validate that the full integrated system works end-to-end for student performance monitoring and QR-based attendance, including:
- Authentication and role routing
- Face registration and face verification
- QR generation/scanning and attendance marking
- Offline queueing and auto/manual sync
- Student/Teacher dashboards
- Security and authorization behavior

## 2) Scope
### In Scope
- Android app integrated behavior
- Supabase read/write integration
- Local secure storage and offline queue behavior
- Network transitions (online/offline/flaky)
- Role restrictions (student/faculty/TA)

### Out of Scope
- Unit-level function internals (covered by unit tests)
- Load/performance benchmarking on backend
- Penetration testing (full security audit)

## 3) Test Environment
- App: Flutter Android debug/release
- Devices:
  - Real Android phone (primary)
  - Android emulator (secondary)
- Network modes:
  - Stable online
  - Offline (airplane mode)
  - Intermittent connectivity
- Backend: Supabase project with seeded data

## 4) Test Accounts / Roles
- Student A (enrolled in target lecture/section)
- Student B (not enrolled in target lecture/section)
- Faculty account (can generate session QR)
- TA account (role-restricted areas validated)

## 5) Data Preconditions
- Active lecture/section instances with valid QR
- At least one expired QR token/session
- Existing attendance records for duplicate-scan checks
- Student profile combinations:
  - Face not registered
  - Face already registered

## 6) System Test Types
- Functional system testing
- End-to-end workflow testing
- Integration testing (App <-> Supabase <-> Secure/local storage)
- Negative testing
- Offline and sync reliability testing
- Authorization/security behavior testing
- Basic compatibility testing (device/OS variance)

## 7) Entry Criteria
- Build compiles and runs
- Test users/data seeded
- Environment credentials configured
- No blocker in startup/login

## 8) Exit Criteria
- All critical and high-priority tests passed
- No open blocker/critical defects
- Offline queue + sync validated
- Not-enrolled and duplicate attendance constraints validated

## 9) Deliverables
- `docs/SYSTEM_TEST_CASES.md`
- `docs/SYSTEM_TEST_DATA_SHEET.md`
- `docs/SYSTEM_BUG_LOG.md`
- `docs/SYSTEM_TEST_REPORT.md`

## 10) Execution Strategy (Applied)
- **Automated verification first:** analyzer, tests, and debug APK build.
- **Code verification second:** confirm critical scenarios are implemented in source.
- **Manual execution third:** run only scenarios marked `Manual Required` in `SYSTEM_TEST_CASES.md`.

## 11) Acceptance Rule
- Accept as internally test-ready when:
  - Automated checks are green.
  - Critical code-verified fixes are present.
  - No open Critical/High defects in `SYSTEM_BUG_LOG.md`.
- Accept as production-ready only after all Critical manual-required scenarios pass.
