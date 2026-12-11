# ClassTrack — Application Updates & Onboarding Documentation

This document describes the **guided onboarding (Coach Marks)**, **mandatory face registration**, persistence, and related UX fixes implemented in the Flutter app. It is intended for developers maintaining the project and for QA validation.

---

## 1. Scope

| Area | Description |
|------|-------------|
| **Package** | `tutorial_coach_mark: ^1.3.3` (see `pubspec.yaml`) |
| **Student shell** | `lib/Student/presentaion/screens/StudentView.dart` |
| **Student profile** | `lib/Student/presentaion/screens/ProfilePage.dart` |
| **Teacher / TA shell** | `lib/Teacher/screens/teacher_main_screen.dart` |
| **Teacher / TA profile** | `lib/Teacher/screens/teacher_profile_screen.dart` |
| **Bottom navigation + FAB** | `lib/shared/widgets/curved_bottom_nav_with_fab.dart` |

---

## 2. Two independent “flags” (SharedPreferences)

Onboarding is split into **two** persisted booleans per user so the **feature tour** and **profile / face onboarding** can be controlled independently.

### 2.1 Student (`StudentView`)

| Key pattern | Meaning when `false` / not set |
|-------------|--------------------------------|
| `tutorial_done_student_<studentId>` | User has **not** completed the full first-run flow that includes **mandatory face registration** on Profile. |
| `tutorial_done_student_features_<studentId>` | User has **not** completed the **tab + QR feature tour**. |

Derived UI state:

- `_requireProfileTutorial = !tutorial_done_student_*`
- `_shouldRunFeatureTour = !tutorial_done_student_features_*`

### 2.2 Teacher / TA (`TeacherMainScreen`)

| Key pattern | Meaning when `false` / not set |
|-------------|--------------------------------|
| `tutorial_done_teacher_<facultyId>_<role>` | Profile onboarding (including face) not completed. |
| `tutorial_done_teacher_features_<facultyId>_<role>` | Bottom-nav feature tour not completed. |

`role` distinguishes faculty vs teacher assistant flows.

---

## 3. Student: feature tour sequence

The tour is implemented with `TutorialCoachMark` and `TargetFocus` entries bound to:

- `_studentNavKeys[0..3]` — the four bottom-nav items (via `CurvedBottomNavWithFAB`)
- `_studentFabKey` — the center QR FAB

### 3.1 Step order (current design)

1. **Dashboard** — `student_dashboard_tab`
2. **Attendance** — `student_attendance_tab`
3. **GPA Calculator** — `student_gpa_tab`
4. **Profile** — `student_profile_tab`
5. **QR Attendance (FAB)** — `student_qr_fab` (`ShapeLightFocus.Circle`)

There is **no** separate “welcome” or “final” coach step in the student list; the tour ends after step 5.

### 3.2 Tab switching during the tour

`beforeFocus` updates `_currentIndex` so the correct tab is visible before each highlight. For the QR step, the index is set to **Profile (3)** so the FAB remains visible in the shell while the FAB itself is highlighted.

### 3.3 Skip button behavior

- **Skip** is implemented as **“Next step”** (`onSkip` returns `false` so the library does not close the tour).
- **`showSkipInLastTarget: false`** hides Skip on the **last** target (QR step).

### 3.4 Overlay interaction

- **`enableOverlayTab: true`** on tab/FAB targets so taps outside the strict target area are less likely to feel “frozen”; behavior is tuned per product requirements.

### 3.5 Visual polish

- Custom **Skip** widget (`_buildSkipPill()`).
- Card style via `_tourCard()` (white card, border, shadow).
- Optional light **blur** on overlay: `ImageFilter.blur(sigmaX: 1.4, sigmaY: 1.4)`.
- Animation durations: focus / unfocus / pulse (see `_coachFocusDuration`, etc.).

### 3.6 When the feature tour completes

`_markStudentFeatureTourDone()`:

- Writes `tutorial_done_student_features_<studentId> = true`
- Sets `_shouldRunFeatureTour = false`
- Sets **`_currentIndex = 3`** (Profile) so the user lands on Profile for the next phase.

---

## 4. Student: mandatory face registration (Profile)

### 4.1 Gating props on `ProfilePage`

| Parameter | Role |
|-----------|------|
| `requireFirstRunTutorial` | When `true`, user must complete face registration before first-run onboarding is considered done. **While the feature tour is running**, this is **`false`** (see §4.2). |
| `isVisibleForTutorial` | When `true`, Profile is the **active** tab; mandatory face coach logic may run. Prevents the face overlay from appearing when another tab is visible. |

### 4.2 Why `requireFirstRunTutorial` is false during the feature tour

During the tour, `_shouldRunFeatureTour` is `true`. The parent passes:

```dart
requireFirstRunTutorial: _requireProfileTutorial && !_shouldRunFeatureTour
```

So mandatory Profile onboarding is **deferred** until the feature tour finishes — avoiding overlapping coach marks and wrong sequencing.

### 4.3 After the tour: enabling mandatory onboarding

When the tour ends, `_shouldRunFeatureTour` becomes `false` and `requireFirstRunTutorial` becomes `true` **while the user may already be on Profile** (`isVisibleForTutorial` stays `true`). The same `ProfilePage` **State** can be reused (same `ValueKey` if index and other key parts did not change), so **`initState` does not run again**.

**Fix implemented:** `ProfilePage.didUpdateWidget` also reacts when:

- `requireFirstRunTutorial` changes from **`false` → `true`**, and  
- `isVisibleForTutorial` is `true`,

then resets `_tutorialFlowStarted` as needed and calls `_maybeStartMandatoryTutorial()`.

Without this, the face focus would **never** start after the tour.

### 4.4 Face coach mark behavior (`ProfilePage`)

- Uses `TutorialCoachMark` with a single `TargetFocus` on the **Register Face** control (`GlobalKey _faceRegisterTargetKey`).
- **`hideSkip: true`** — face step is not skippable as part of onboarding.
- **`disableBackButton: true`** — back disabled while this overlay is active (product choice).
- **`onClickTarget`**: dismisses overlay quickly (`TutorialCoachMark.finish()`), then opens face registration flow.
- If the user **returns without success** (e.g. pops without completing registration), an **error SnackBar** is shown and the coach flow can **restart** until registration succeeds.
- **Offline**: face registration is blocked; user sees an appropriate message.

### 4.5 Completion

When face registration succeeds and onboarding requirements are met, `onFirstRunTutorialCompleted` runs and persists `tutorial_done_student_<studentId> = true`.

### 4.6 Post–face registration navigation lock

If `_requireProfileTutorial && !_shouldRunFeatureTour` and the user tries to leave Profile before finishing onboarding, navigation shows a SnackBar (“Complete profile onboarding first.”) — see `_onNavTapped`.

---

## 5. Teacher / TA: feature tour

Implemented in `TeacherMainScreen` with six bottom-nav targets plus an intro and a “final” step on Profile.

Approximate sequence:

1. **Intro** — `teacher_intro` (positional target, welcome copy)
2. **Dashboard** — `teacher_dashboard_tab`
3. **Attendance** — `teacher_attendance_tab`
4. **Grades** — `teacher_grades_tab`
5. **Students** — `teacher_students_tab`
6. **Records** — `teacher_records_tab`
7. **Profile** — `teacher_profile_tab`
8. **Final** — `teacher_finish` (again highlights Profile tab)

Skip / overlay / animation behavior mirrors the student shell where applicable. On completion, `_markTeacherFeatureTourDone()` sets the feature flag and moves **`_currentIndex` to 5** (Profile).

`TeacherProfileScreen` uses the same **`requireFirstRunTutorial && !_shouldRunFeatureTour`** pattern and the same **`didUpdateWidget`** fix for **`requireFirstRunTutorial` false → true** while already visible.

---

## 6. QR step: why tooltip text must use `ContentAlign.top`

For `tutorial_coach_mark` **1.3.3**, `ContentAlign.bottom` positions content using `top = targetCenterY + haloHeight`, i.e. **below** the focus. The student QR FAB sits at the **bottom** of the screen, so a **bottom-aligned** content card is pushed **off-screen**.

**Student QR step** therefore uses **`ContentAlign.top`** so the explanation card appears **above** the FAB, with explicit padding.

---

## 7. Navigation bar keys (`CurvedBottomNavWithFAB`)

`GlobalKey`s are attached to the nav items (and FAB) so `TargetFocus.keyTarget` resolves after layout. Retry logic in the shell re-attempts starting the tour if keys are not ready (`_featureTourRetryCount`).

---

## 8. Issues addressed (summary)

| Topic | Resolution |
|-------|------------|
| Blank / empty coach overlay | Wait for `GlobalKey` contexts; delay show; ensure keys on real widgets |
| Screen feels frozen | `enableOverlayTab` on tour steps; tune `disableBackButton` per step |
| Face coach on wrong tab | `isVisibleForTutorial` + `didUpdateWidget` for visibility |
| Face coach never after tour | `didUpdateWidget` when `requireFirstRunTutorial` false → true on Profile |
| QR step missing text | `ContentAlign.top` for FAB target |
| Face overlay blocking tap | Finish coach / navigate in `onClickTarget`; optional delay before `Navigator.push` |
| Exit face flow without completing | SnackBar error + restart mandatory coach until success |

---

## 9. UI copy locations

- **Student tour strings:** `_startStudentFeatureTour()` in `StudentView.dart`
- **Teacher tour strings:** `_startTeacherFeatureTour()` in `teacher_main_screen.dart`
- **Face coach copy:** `ProfilePage` / `TeacherProfileScreen` `TutorialCoachMark` `TargetContent` widgets

To **localize**, replace these strings with `AppLocalizations` or your i18n layer.

---

## 10. QA: resetting onboarding (development only)

Clear the relevant `SharedPreferences` keys for a test user (student ID or `facultyId` + role), or uninstall the app / clear app data on the device/emulator.

Example key names (see §2):

- `tutorial_done_student_<studentId>`
- `tutorial_done_student_features_<studentId>`
- `tutorial_done_teacher_<facultyId>_<role>`
- `tutorial_done_teacher_features_<facultyId>_<role>`

---

## 11. Related stability work (broader codebase)

Earlier iterations of this project also addressed:

- **Encrypted local SQLite** resilience (e.g. recovery when DB files are corrupt or legacy plain SQLite is detected) in GPA and related flows.
- **Supabase Realtime** disconnect codes (e.g. treating some close codes as reconnect noise rather than hard errors) in dashboard logic.

See individual modules (`lib/helpers/`, cubits, teacher blocs) for implementation details; those concerns are **orthogonal** to the onboarding UI but affect first-run reliability.

---

## 12. File index (onboarding-focused)

| File | Responsibility |
|------|------------------|
| `StudentView.dart` | Student feature tour, prefs, tab index, Profile props |
| `ProfilePage.dart` | Mandatory face coach, face registration UI, `didUpdateWidget` fixes |
| `teacher_main_screen.dart` | Teacher feature tour, prefs, Profile tab |
| `teacher_profile_screen.dart` | Faculty/TA face coach, same lifecycle fixes |
| `curved_bottom_nav_with_fab.dart` | Keys on nav items + FAB for coach targets |

---

*Document generated to reflect the onboarding architecture and fixes described above. Update this file when changing step order, prefs keys, or mandatory gating rules.*
