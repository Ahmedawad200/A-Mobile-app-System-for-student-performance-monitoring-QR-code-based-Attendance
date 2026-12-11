# Local Database Encryption & Secure Storage — Technical Reference

This document describes **how sensitive local data is protected** in the ClassTrack Flutter application: **SQLCipher-encrypted SQLite databases**, **random encryption keys** stored in **platform secure storage**, and how this relates to **password hashing** (BCrypt) for offline login. It is written for developers and security reviewers.

---

## 1. Scope and dependencies

| Component | Package / API | Role |
|-----------|-----------------|------|
| Encrypted SQLite | `sqflite_sqlcipher` (see `pubspec.yaml`; lockfile may show e.g. `3.2.0`) | Open `.db` files with a passphrase; native **SQLCipher** encrypts database pages. |
| Secure key storage | `flutter_secure_storage` | Persist DB passphrases and credentials outside plain `SharedPreferences`. |
| Password hashing (offline login) | `bcrypt` | Store **hashes** of user passwords, not plaintext. |

The Dart layer does **not** implement block ciphers for the database. It passes a **string passphrase** to `openDatabase(..., password: ...)`, which the native SQLCipher library uses internally.

---

## 2. What SQLCipher does (conceptual)

**SQLCipher** extends SQLite so the **database file on disk is encrypted**. Typical properties (exact defaults depend on the **SQLCipher version** linked by `sqflite_sqlcipher` on each platform):

- **Page-level encryption**: Data is encrypted in fixed-size pages (same logical schema as SQLite).
- **Passphrase → key**: When you supply `password: dbKey`, SQLCipher derives a binary encryption key using a **key derivation function (KDF)**—commonly **PBKDF2-HMAC-SHA512** or similar in modern SQLCipher 4.x configurations—with multiple iterations to slow brute-force attacks.
- **Cipher**: **AES** (often AES-256 in CBC mode for page content) combined with **HMAC** for page authentication in standard SQLCipher configurations.

For **authoritative** cipher suites and PRAGMA defaults, refer to the [SQLCipher documentation](https://www.zetetic.net/sqlcipher/documentation/) and the native libraries bundled with your Android/iOS builds—not the Dart source, which only forwards the passphrase.

---

## 3. Encryption keys for local databases (not the user’s login password)

### 3.1 Design choice

Database encryption keys are **not** derived from the user’s account password in the paths documented here. Instead, the app uses **`SecureStorageService.getOrCreateDbKey`**, which:

1. Reads a **stored passphrase** from secure storage under a **logical key name** (e.g. `db_key_general_local`).
2. If none exists, generates **32 cryptographically random bytes** using `Random.secure()`.
3. Encodes the bytes as **Base64-URL** (`base64UrlEncode`) for storage as a string.
4. Writes that string once to **Flutter Secure Storage** and returns it for every subsequent open.

**Implication**: Anyone who can read the device’s secure storage (or a backup that includes it) can decrypt the local DB files if they also have the files. The threat model assumes **OS-level protection** of the keystore / keychain. The keys protect **at-rest** file confidentiality if the `.db` files are copied off-device **without** the secure-storage extract.

### 3.2 API reference (`lib/services/secure_storage_service.dart`)

```text
Future<String> getOrCreateDbKey(String key, {int bytes = 32})
```

- **`key`**: Storage entry name (use constants from `StorageKeys`, see §4).
- **`bytes`**: Length of raw random material (default **32 bytes** = 256 bits before encoding).
- **Returns**: The same passphrase string on every call after the first successful creation.

On Android, `FlutterSecureStorage` is configured with `encryptedSharedPreferences: true` (and related options) where applicable so secrets are not held in plaintext preferences.

### 3.3 Logical key names (`lib/services/storage_keys.dart`)

These string constants identify **separate passphrases** for separate databases or subsystems:

| Constant | Storage key string | Typical use in codebase |
|----------|----------------------|-------------------------|
| `dbKeyGeneralLocal` | `db_key_general_local` | Shared “general” local encrypted DBs (GPA, notifications cache, past sessions, privacy screen DB, student list offline path, offline face attendance, `db_helper`, etc.) |
| `dbKeyGradesOffline` | `db_key_grades_offline` | Teacher manual grades offline SQLite |
| `dbKeyAttendanceOffline` | `db_key_attendance_offline` | Teacher manual attendance offline SQLite |
| `dbKeyOfflineSession` | `db_key_offline_session` | Offline session / QR generation service |

Using **different** `StorageKeys` values yields **different** random passphrases, so compromising one key does not automatically decrypt all databases (defense in depth at the application level).

---

## 4. Where encrypted databases are opened (file index)

Below is a **non-exhaustive** map of call sites that obtain a key via `getOrCreateDbKey` and pass it to `sqflite_sqlcipher` `openDatabase(..., password: dbKey)`.

| Storage key constant | Representative modules / files |
|------------------------|--------------------------------|
| `dbKeyGeneralLocal` | `lib/helpers/LocalDatabase GPA calculator.dart` (`gpa_calc.db`), `lib/ustils/db_helper.dart`, `lib/Teacher/screens/notification.dart`, `lib/Teacher/views/past session screen.dart`, `lib/Teacher/screens/Privacy security.dart`, `lib/Teacher/viewmodels/students/students_bloc.dart`, `lib/face recognition_  my version/Offline_face_attendance_screen.dart` |
| `dbKeyAttendanceOffline` | `lib/Teacher/views/manual_attendance/manual_attendance_screen.dart` |
| `dbKeyGradesOffline` | `lib/Teacher/views/manual_grades/manual_grade_entry_screen.dart` |
| `dbKeyOfflineSession` | `lib/generate code offline/offline_session_service.dart` |

Some screens implement **self-healing**: if opening the encrypted DB throws (e.g. legacy **plain** SQLite file, corruption, or wrong key), the code may **delete** the database file and recreate an encrypted database with the **current** key from secure storage. See `LocalDatabase GPA calculator.dart` and similar patterns in manual attendance.

---

## 5. Opening an encrypted database (code pattern)

Typical pattern:

```dart
final dbKey = await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyGeneralLocal);
return openDatabase(
  path,
  password: dbKey,
  version: n,
  onCreate: ...,
  onOpen: ...,
);
```

- **`path`**: Usually under `getDatabasesPath()` from `sqflite`/`path` helpers.
- **`password`**: The Base64-URL string from secure storage; SQLCipher treats it as the **passphrase** for KDF and internal key management.

---

## 6. Offline login passwords vs database keys (BCrypt)

These are **different mechanisms**:

| Mechanism | Purpose | Algorithm / storage |
|-----------|---------|---------------------|
| **DB passphrase** | Encrypt SQLite files on disk | Random bytes → Base64 → `getOrCreateDbKey` → `openDatabase(..., password:)` → SQLCipher |
| **Offline account password** | Verify user knows password when network is unavailable | **BCrypt** hash stored under `StorageKeys.offlinePassword*` via `AuthService.saveOfflineCredentials` (`BCrypt.hashpw`, `BCrypt.checkpw`) |

Storing **BCrypt hashes** of passwords does **not** encrypt the GPA/attendance databases; it only protects the **password secret** for offline authentication. Server-side or Supabase password columns may also use BCrypt hashes—see `login_screen.dart`, `Privacy security.dart`, `password_reset_handler.dart` for related flows.

---

## 7. Other secure storage usage (context)

- **`AuthService`** uses `FlutterSecureStorage` with `encryptedSharedPreferences: true` on Android for session and remembered credentials.
- **`SecureStorageService`** may fall back to `AppStorageService` on read errors—review `secure_storage_service.dart` for the exact fallback behavior if you harden deployments.

---

## 8. Security checklist integration

`lib/shared/security/security_checklist.dart` may probe whether DB key entries exist in secure storage (e.g. reads `StorageKeys.dbKey*` strings) as part of a **UI checklist**, not as a cryptographic guarantee. Treat it as a **best-effort indicator** for the user.

---

## 9. Operational notes

### 9.1 Key rotation

The current design does **not** automatically rotate DB passphrases. Rotating would require re-encrypting or recreating databases and updating stored keys—**not implemented** as a generic feature in the snippets referenced here.

### 9.2 Uninstall / clear data

Removing the app or clearing app data typically **wipes** secure storage and local files, so encrypted databases and keys are destroyed together.

### 9.3 Backups

OS backups that include app-private storage may include both **keys** and **database files**. Evaluate backup policies for your threat model.

### 9.4 Debugging

Avoid logging `dbKey` or full passphrases. Use `kDebugMode` guards and redaction helpers (e.g. `SecurityGuard.redact`) where applicable.

---

## 10. Related source files (quick index)

| File | Topic |
|------|--------|
| `lib/services/secure_storage_service.dart` | `getOrCreateDbKey`, secure read/write |
| `lib/services/storage_keys.dart` | Key name constants |
| `lib/helpers/LocalDatabase GPA calculator.dart` | GPA DB init, delete-on-failure recovery |
| `lib/services/auth_service.dart` | BCrypt offline credentials |
| `lib/Teacher/views/manual_attendance/manual_attendance_screen.dart` | Attendance DB + legacy migration notes |
| `pubspec.yaml` / `pubspec.lock` | Package versions |

---

## 11. Summary

1. **Local SQLite files** are encrypted using **SQLCipher** via **`sqflite_sqlcipher`**, by passing a **passphrase** to `openDatabase`.
2. **Passphrases** are **random 32-byte values** (Base64-URL), stored under named keys in **`flutter_secure_storage`**, created once per logical key via **`SecureStorageService.getOrCreateDbKey`**.
3. **Cryptographic details** of page encryption and KDF are defined by the **native SQLCipher** library, not reimplemented in Dart.
4. **User passwords** for offline login are stored as **BCrypt hashes**—separate from DB encryption keys.

---

*Last updated to reflect the codebase structure and patterns described above. Update this document when adding new encrypted databases or changing key management.*
