import 'package:flutter/foundation.dart';

class SystemLog {
  int logId;
  DateTime logTime;
  String action;

  SystemLog({
    required this.logId,
    required this.logTime,
    required this.action,
  });

  void logAction(String action) {
    if (kDebugMode) debugPrint('Logging action at ${DateTime.now()}: $action');
  }
}
