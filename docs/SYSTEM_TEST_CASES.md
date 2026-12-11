# System Test Cases - ClassTrack

Status values: `Pass` | `Fail` | `Blocked` | `Not Run`  
Validation type: `Automated` | `Code Verified` | `Manual Required`

| ID | Priority | Scenario | Expected Result | Validation Type | Current Status |
|---|---|---|---|---|---|
| ST-001 | Critical | Student login success | Routed to student flow/home | Manual Required | Not Run |
| ST-002 | High | Wrong password blocked | Safe error shown, no session created | Manual Required | Not Run |
| ST-003 | High | Role mismatch blocked | Access denied with role error | Manual Required | Not Run |
| ST-004 | Critical | Face registration first time | Face saved + server semester flag updated | Manual Required | Not Run |
| ST-005 | Critical | Face registration blocked on second device | AddFace blocked when `face_registered_semester` exists | Code Verified | Pass |
| ST-006 | Critical | Face verification success | Verified user proceeds to QR scan | Manual Required | Not Run |
| ST-007 | High | Face verification wrong person | Verification rejected with mismatch message | Manual Required | Not Run |
| ST-008 | Critical | QR scan success (enrolled) | Attendance marked successfully | Manual Required | Not Run |
| ST-009 | Critical | QR scan blocked (not enrolled) | Not-enrolled error shown | Code Verified | Pass |
| ST-010 | High | Duplicate scan blocked | Already-marked error shown | Code Verified | Pass |
| ST-011 | High | Expired/invalid QR blocked | Invalid/expired message shown | Code Verified | Pass |
| ST-012 | Critical | Offline queue save | Attendance saved offline when no network | Code Verified | Pass |
| ST-013 | High | Offline queue dedup | No duplicate pending entry for same student+instance | Code Verified | Pass |
| ST-014 | Critical | Auto sync on reconnect | Pending records synced on reconnect | Code Verified | Pass |
| ST-015 | High | Sync handles business errors | Invalid queue items removed, no endless retry | Code Verified | Pass |
| ST-016 | Medium | Teacher sees updated attendance | Teacher views reflect attendance updates | Manual Required | Not Run |
| ST-017 | High | Unauthorized feature access blocked | Denied/redirected safely | Manual Required | Not Run |
| ST-018 | Medium | Manual sync action | Sync completes and reports status | Code Verified | Pass |
| ST-019 | Medium | App restart keeps queue | Pending queue persists until synced | Code Verified | Pass |
| ST-020 | Medium | Camera permission required for QR | Permission prompt/error handling works | Code Verified | Pass |
| ST-021 | High | Login duplicate-identity row hardening | Duplicate DB rows do not leak backend errors | Code Verified | Pass |
| ST-022 | High | Grade integer type safety | No `22P02` integer syntax error on save | Code Verified | Pass |
| ST-023 | Medium | Quick submit UX (attendance) | Submit available without scrolling bottom | Code Verified | Pass |
| ST-024 | Medium | Quick submit UX (grades) | Quick submit/save available without scrolling bottom | Code Verified | Pass |

## Automated Verification (Executed)
- `flutter analyze` -> Pass (exit code 0)
- `flutter test` -> Pass (exit code 0)
- `flutter build apk --debug --dart-define-from-file=dart_defines.json` -> Pass (exit code 0)

Note: `Code Verified` means implementation has been validated in source + static checks.  
`Manual Required` scenarios require live device/backend execution with seeded accounts.
