import 'package:flutter/foundation.dart';

class Faculty {
  String facultySsn;
  String fullname;

  Faculty({
    required this.facultySsn,
    required this.fullname,
  });

   void pickExportFormat() {
    if (kDebugMode) debugPrint('Faculty $fullname is selecting export format...');

     List<String> formats = ['PDF', 'Excel', 'CSV'];
    if (kDebugMode) debugPrint('Available formats: ${formats.join(", ")}');

     String selectedFormat = 'PDF';
    if (kDebugMode) debugPrint('Selected format: $selectedFormat');
  }

   void downloadReport(String report) {
    if (kDebugMode) debugPrint('Faculty $fullname is downloading report: $report');

     Map<String, dynamic> reportData = _fetchReportData(report);

     String filePath = _generateReportFile(reportData);

     if (kDebugMode) debugPrint('Report downloaded successfully: $filePath');
  }

   void showLectureQRCode() {
    if (kDebugMode) debugPrint('Faculty $fullname is displaying lecture QR code...');

    // 1. Get current lecture instance
    String lectureInstanceId = _getCurrentLectureInstance();

    // 2. Set expiry time for QR code
    DateTime expiryTime = DateTime.now().add(Duration(minutes: 10));

    // 3. Generate QR code
    String qrCode = _generateQRCode(lectureInstanceId, expiryTime);

    // 4. Display QR code on screen
    if (kDebugMode) debugPrint('QR Code generated: $qrCode');
    if (kDebugMode) debugPrint('Expiry time: $expiryTime');
  }

  Map<String, dynamic> _fetchReportData(String reportType) {
    return {'type': reportType, 'data': []};
  }

  String _generateReportFile(Map<String, dynamic> data) {
    return '/downloads/report_${DateTime.now().millisecondsSinceEpoch}.pdf';
  }

  String _getCurrentLectureInstance() {
    return 'LEC_INST_${DateTime.now().millisecondsSinceEpoch}';
  }

  String _generateQRCode(String instanceId, DateTime expiry) {
    return 'QR_${instanceId}_${expiry.millisecondsSinceEpoch}';
  }
}
