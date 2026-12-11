import 'package:flutter/foundation.dart';

class TeacherAssistant {
  String taSsn;
  String fullname;

  TeacherAssistant({
    required this.taSsn,
    required this.fullname,
  });

  /// Generates and displays QR code for section attendance
  void showSectionQRCode() {
    if (kDebugMode) debugPrint('Teacher Assistant $fullname is displaying section QR code...');

    // 1. Get current section instance
    String sectionInstanceId = _getCurrentSectionInstance();

    // 2. Set expiry time for QR code
    DateTime expiryTime = DateTime.now().add(Duration(minutes: 10));

    // 3. Generate QR code
    String qrCode = _generateQRCode(sectionInstanceId, expiryTime);

    // 4. Display QR code on screen
    if (kDebugMode) debugPrint('Section QR Code generated: $qrCode');
    if (kDebugMode) debugPrint('Expiry time: $expiryTime');

    // 5. Start timer to refresh QR code
    _refreshTimer(expiryTime);
  }

  String _getCurrentSectionInstance() {
    return 'SEC_INST_${DateTime.now().millisecondsSinceEpoch}';
  }

  String _generateQRCode(String instanceId, DateTime expiry) {
    return 'QR_${instanceId}_${expiry.millisecondsSinceEpoch}';
  }

  void _refreshTimer(DateTime expiry) {
    if (kDebugMode) debugPrint('QR code will refresh at: $expiry');
  }
}