# System Testing Scenarios (Presentation Style)

Use this exact format in slides:
- **Test Case**
- **Input test data**
- **Result (Expected)**

---

## 1) Testing for Login 1 (Empty fields)
- **Test Case:** User attempts login without entering ID/Email and Password.
- **Input test data:** ID/Email = empty, Password = empty.
- **Result:** Validation messages appear under fields; login is blocked.

## 2) Testing for Login 2 (Password empty)
- **Test Case:** User enters valid ID/Email but leaves Password empty.
- **Input test data:** ID/Email = valid, Password = empty.
- **Result:** "Please enter your password" validation appears; login is blocked.

## 3) Testing for Login 3 (Invalid email format)
- **Test Case:** User enters malformed email and tries to login.
- **Input test data:** ID/Email = invalid format (example: `hh`), Password = any.
- **Result:** Email validation error appears; login is blocked.

## 4) Testing for Login 4 (Wrong credentials)
- **Test Case:** User enters ID/Email and wrong password.
- **Input test data:** ID/Email = existing user, Password = incorrect.
- **Result:** Safe message shown: "Invalid email/ID or password"; no backend/internal details shown.

## 5) Testing for Forgot Password flow
- **Test Case:** User clicks "Forgot Password?" from login.
- **Input test data:** Valid account email.
- **Result:** User moves to reset flow; OTP/reset instructions are shown.

## 6) Testing for Face Registration Lock (Cross-device security)
- **Test Case:** Same account already has face registered, user tries Add Face on another device.
- **Input test data:** `face_registered_semester` exists for account.
- **Result:** Registration is blocked with security message; user cannot re-enroll face.

## 7) Testing for QR Scan (Enrolled student)
- **Test Case:** Enrolled student scans active valid QR.
- **Input test data:** Valid session QR + enrolled student ID.
- **Result:** Attendance marked successfully.

## 8) Testing for QR Scan (Not enrolled)
- **Test Case:** Student not in lecture/section scans valid QR.
- **Input test data:** Valid QR + non-enrolled student.
- **Result:** Error shown ("not enrolled"); attendance not marked.

## 9) Testing for QR Scan (Duplicate)
- **Test Case:** Student scans same session after already marked.
- **Input test data:** Same student + same instance/session.
- **Result:** Error shown ("already marked"); no duplicate insert.

## 10) Testing for QR Scan (Expired/Invalid)
- **Test Case:** Student scans expired/invalid QR token.
- **Input test data:** Expired or malformed QR.
- **Result:** Error shown ("invalid/expired QR"); attendance not marked.

## 11) Testing for Offline Attendance Save
- **Test Case:** Student scans while internet is off.
- **Input test data:** Valid scan with offline network.
- **Result:** Attendance saved offline, user gets offline-save message.

## 12) Testing for Offline Dedup Queue
- **Test Case:** Same offline scan repeated.
- **Input test data:** Same `studentId + instanceId` scan again offline.
- **Result:** No duplicate queue item is added.

## 13) Testing for Auto Sync on Reconnect
- **Test Case:** Internet restored after offline saves.
- **Input test data:** Pending offline queue > 0, then network ON.
- **Result:** Sync starts automatically; successful records removed from queue.

## 14) Testing for Grade Save Type Safety
- **Test Case:** Save grade values where DB expects integer.
- **Input test data:** UI values potentially decimal-like.
- **Result:** App sends DB-safe integer values; no `22P02 invalid input syntax for type integer`.

## 15) Testing for Secure Error Messages
- **Test Case:** Trigger backend/database/network errors in key screens.
- **Input test data:** Invalid requests / network off / duplicate rows.
- **Result:** User sees friendly secure message only; raw exception details are hidden.

---

## Quick Execution Sheet (for your slide/report)

| Scenario ID | Executed By | Device | Result (Pass/Fail) | Notes |
|---|---|---|---|---|
| Login-1 |  |  |  |  |
| Login-2 |  |  |  |  |
| Login-3 |  |  |  |  |
| Login-4 |  |  |  |  |
| Forgot-Password |  |  |  |  |
| Face-Lock |  |  |  |  |
| QR-Enrolled |  |  |  |  |
| QR-NotEnrolled |  |  |  |  |
| QR-Duplicate |  |  |  |  |
| QR-Expired |  |  |  |  |
| Offline-Save |  |  |  |  |
| Offline-Dedup |  |  |  |  |
| Auto-Sync |  |  |  |  |
| Grade-TypeSafety |  |  |  |  |
| Secure-Errors |  |  |  |  |

---

## Current App Verification (Completed)
- **Automated:** `flutter analyze`, `flutter test`, and debug APK build are all passing.
- **Implemented in app (code-verified):**
  - Secure login error masking and duplicate-row protection.
  - Face re-registration lock on second device.
  - QR permission + invalid/not-enrolled/duplicate protections.
  - Offline attendance dedup and sync flow.
  - Grade save integer-safe payload handling.
  - Secure error sanitization in key user-facing screens.
  - Quick submit for manual attendance and manual grades.
