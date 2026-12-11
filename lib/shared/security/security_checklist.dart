import '../../Keys constants.dart';
import '../../services/auth_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/storage_keys.dart';
import 'security_guard.dart';

class SecurityChecklistItem {
  final String title;
  final String status;
  final bool ok;

  const SecurityChecklistItem({
    required this.title,
    required this.status,
    required this.ok,
  });
}

class SecurityChecklist {
  static Future<List<SecurityChecklistItem>> run() async {
    final items = <SecurityChecklistItem>[];

    // 1) Certificate / pinning status
    final predictionPinned = await SecurityGuard.verifyPinnedHost(
      baseUrl: predictionApiBaseUrl,
      sha256Pin: predictionApiSha256Pin,
    );
    final facePinned = await SecurityGuard.verifyPinnedHost(
      baseUrl: faceRecognitionBaseUrl,
      sha256Pin: faceApiSha256Pin,
    );
    final pinningOk = predictionPinned && facePinned;
    items.add(
      SecurityChecklistItem(
        title: 'Certificate Pinning',
        status: pinningOk
            ? 'Verified for critical hosts'
            : 'Pinning failed or pin missing',
        ok: pinningOk,
      ),
    );

    // 2) Storage encryption status (DB keys in secure storage)
    final dbKeyGrades =
        await SecureStorageService.getString(StorageKeys.dbKeyGradesOffline);
    final dbKeyAttendance =
        await SecureStorageService.getString(StorageKeys.dbKeyAttendanceOffline);
    final dbKeySession =
        await SecureStorageService.getString(StorageKeys.dbKeyOfflineSession);
    final dbKeyGeneral =
        await SecureStorageService.getString(StorageKeys.dbKeyGeneralLocal);
    final storageOk = (dbKeyGrades?.isNotEmpty ?? false) &&
        (dbKeyAttendance?.isNotEmpty ?? false) &&
        (dbKeySession?.isNotEmpty ?? false) &&
        (dbKeyGeneral?.isNotEmpty ?? false);
    items.add(
      SecurityChecklistItem(
        title: 'Local Storage Encryption',
        status: storageOk
            ? 'Encrypted DB keys available in secure storage'
            : 'One or more encryption keys are missing',
        ok: storageOk,
      ),
    );

    // 3) Tamper status
    final compromised = await SecurityGuard.isCompromisedDevice();
    items.add(
      SecurityChecklistItem(
        title: 'Tamper / Integrity Check',
        status: compromised
            ? 'Compromised device indicators detected'
            : 'No root/emulator/hooking indicators detected',
        ok: !compromised,
      ),
    );

    // 4) Session security status
    final loggedIn = await AuthService.isLoggedIn();
    final sensitiveOk = await AuthService.canRunSensitiveAction();
    final sessionOk = loggedIn && sensitiveOk;
    items.add(
      SecurityChecklistItem(
        title: 'Session Security',
        status: sessionOk
            ? 'Session valid and sensitive window active'
            : 'Session expired or re-auth required',
        ok: sessionOk,
      ),
    );

    return items;
  }
}

