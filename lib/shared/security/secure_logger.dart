import 'package:flutter/foundation.dart';

class SecureLogger {
  static final RegExp _emailRegex =
      RegExp(r'([A-Za-z0-9._%+-])[A-Za-z0-9._%+-]*@([A-Za-z0-9.-]+\.[A-Za-z]{2,})');
  static final RegExp _bearerRegex =
      RegExp(r'Bearer\s+[A-Za-z0-9\-\._~\+\/]+=*', caseSensitive: false);
  static final RegExp _longIdRegex = RegExp(r'\b\d{8,}\b');

  static String redactText(String input) {
    var out = input;
    out = out.replaceAllMapped(
      _emailRegex,
      (m) => '${m.group(1)}***@${m.group(2)}',
    );
    out = out.replaceAllMapped(
      _bearerRegex,
      (_) => 'Bearer ***REDACTED***',
    );
    out = out.replaceAllMapped(
      _longIdRegex,
      (m) {
        final raw = m.group(0)!;
        if (raw.length <= 4) return '****';
        return '${raw.substring(0, 2)}***${raw.substring(raw.length - 2)}';
      },
    );
    return out;
  }

  static void debugPrintRedacted(String? message, {int? wrapWidth}) {
    if (message == null) return;
    final redacted = redactText(message);
    debugPrintSynchronously(redacted, wrapWidth: wrapWidth);
  }
}

