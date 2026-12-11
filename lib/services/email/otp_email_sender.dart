import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../ustils/supabase_manager.dart';
import 'email_template_generator.dart';

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

/// Configuration for sending OTP emails via an HTTP API (e.g. SendGrid).
///
/// Set [OTPEmailSender.httpConfig] at app startup to use HTTP in production.
/// When unset, the sender uses Supabase Edge Function first, then simulates in dev.
///
/// Example (SendGrid):
/// ```dart
/// OTPEmailSender.httpConfig = OTPEmailHttpConfig.sendGrid(
///   apiKey: 'SG.xxx',
///   fromEmail: 'noreply@mti.edu.eg',
/// );
/// ```
class OTPEmailHttpConfig {
  /// HTTP endpoint (e.g. SendGrid v3 mail/send).
  final String endpointUrl;

  /// API key or Bearer token.
  final String apiKey;

  /// Sender email address.
  final String fromEmail;

  /// Sender display name.
  final String fromName;

  const OTPEmailHttpConfig({
    required this.endpointUrl,
    required this.apiKey,
    this.fromEmail = 'noreply@mti.edu.eg',
    this.fromName = 'MTI ClassTrack',
  });

  /// Preconfigured for SendGrid v3 API.
  factory OTPEmailHttpConfig.sendGrid({
    required String apiKey,
    String fromEmail = 'noreply@mti.edu.eg',
    String fromName = 'MTI ClassTrack',
  }) {
    return OTPEmailHttpConfig(
      endpointUrl: 'https://api.sendgrid.com/v3/mail/send',
      apiKey: apiKey,
      fromEmail: fromEmail,
      fromName: fromName,
    );
  }
}

// ---------------------------------------------------------------------------
// OTP Email Sender
// ---------------------------------------------------------------------------

/// Sends OTP verification emails for password reset with fallback chain:
///
/// 1. **Supabase Edge Function** `send-otp-email` (recommended)
/// 2. **HTTP** (when [httpConfig] is set, e.g. SendGrid)
/// 3. **Simulated send** (development only)
///
/// Set [OTPEmailSender.httpConfig] for production HTTP delivery.
class OTPEmailSender {
  OTPEmailSender() : _templateGenerator = EmailTemplateGenerator();

  final _supabase = SupabaseManager.client;
  final EmailTemplateGenerator _templateGenerator;

  static const int _otpLength = 6;
  static const int _maxRetries = 3;
  static const Duration _timeout = Duration(seconds: 30);
  static const Duration _simulationDelay = Duration(milliseconds: 150);
  static const String _supabaseFunctionName = 'send-otp-email';
  static const String _emailSubject = 'Password Reset OTP - MTI ClassTrack';

  /// Set at app startup to use HTTP for OTP emails (e.g. [OTPEmailHttpConfig.sendGrid]).
  static OTPEmailHttpConfig? httpConfig;

  /// Sends an OTP email to [email] with optional retries.
  ///
  /// [email] must be a valid address; [otp] must be exactly 6 digits.
  /// Returns `true` if any delivery method succeeded, `false` otherwise.
  Future<bool> sendOTP({
    required String email,
    required String otp,
    required String userName,
  }) async {
    if (!_isValidEmail(email)) {
      _log('❌ Invalid email format: $email');
      return false;
    }
    if (!_isValidOTP(otp)) {
      _log('❌ Invalid OTP format: expected $_otpLength digits');
      return false;
    }

    _log('📧 Sending OTP to: $email');

    final success = await _sendWithRetry(() => _sendViaSupabaseFunction(email, otp, userName));
    if (success) {
      _log('✅ OTP sent via Supabase');
      return true;
    }

    _log('🔄 Fallback: HTTP');
    final httpSuccess = await _sendWithRetry(() => _sendViaHTTP(email, otp, userName));
    if (httpSuccess) {
      _log('✅ OTP sent via HTTP');
      return true;
    }

    _log('❌ All delivery methods failed');
    return false;
  }

  bool _isValidEmail(String email) {
    final trimmed = email.trim();
    return trimmed.isNotEmpty &&
        trimmed.contains('@') &&
        trimmed.contains('.') &&
        trimmed.length > 5;
  }

  bool _isValidOTP(String otp) {
    return otp.length == _otpLength && int.tryParse(otp) != null;
  }

  Future<bool> _sendViaSupabaseFunction(
    String email,
    String otp,
    String userName,
  ) async {
    try {
      final response = await _supabase.functions
          .invoke(
            _supabaseFunctionName,
            body: {
              'email': email,
              'otp': otp,
              'userName': userName,
              'timestamp': DateTime.now().toIso8601String(),
            },
          )
          .timeout(_timeout);

      if (response.status == 200) return true;
      _log('⚠️ Supabase function status: ${response.status}');
      return false;
    } on TimeoutException {
      _log('⏱️ Supabase timeout (${_timeout.inSeconds}s)');
      return false;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('404') || msg.contains('NOT_FOUND') || msg.contains('not found')) {
        _log('ℹ️ Supabase function not deployed; using fallback');
      } else {
        _log('⚠️ Supabase error: $e');
      }
      return false;
    }
  }

  Future<bool> _sendViaHTTP(
    String email,
    String otp,
    String userName,
  ) async {
    final html = _templateGenerator.generateOTPEmail(otp, userName);
    final config = OTPEmailSender.httpConfig;

    if (config != null) return _sendViaHttpWithConfig(email, html, config);

    return _simulateSend(email, otp, userName);
  }

  Future<bool> _sendViaHttpWithConfig(
    String email,
    String htmlBody,
    OTPEmailHttpConfig config,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse(config.endpointUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${config.apiKey}',
            },
            body: jsonEncode({
              'personalizations': [
                {
                  'to': [
                    {'email': email}
                  ],
                  'subject': _emailSubject,
                }
              ],
              'from': {
                'email': config.fromEmail,
                'name': config.fromName,
              },
              'content': [
                {'type': 'text/html', 'value': htmlBody},
              ],
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200 || response.statusCode == 202) {
        return true;
      }
      _log('❌ HTTP ${response.statusCode}: failed to send OTP email');
      return false;
    } on TimeoutException {
      _log('⏱️ HTTP timeout');
      return false;
    } catch (e) {
      _log('❌ HTTP error: $e');
      return false;
    }
  }

  Future<bool> _simulateSend(String email, String otp, String userName) async {
    if (kReleaseMode) {
      throw StateError(
        'OTP email provider is not configured for production. '
        'Set Supabase function or HTTP provider config.',
      );
    }
    _log('📧 [DEV] Simulating OTP send to $email');
    await Future.delayed(_simulationDelay);
    _log('✅ [DEV] Simulation OK');
    return true;
  }

  Future<bool> _sendWithRetry(Future<bool> Function() send) async {
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final ok = await send();
        if (ok) return true;
        if (attempt < _maxRetries) {
          final delay = Duration(seconds: attempt * 2);
          _log('⏳ Retry $attempt/$_maxRetries in ${delay.inSeconds}s');
          await Future.delayed(delay);
        }
      } catch (e) {
        _log('❌ Attempt $attempt failed: $e');
        if (attempt == _maxRetries) return false;
        await Future.delayed(Duration(seconds: attempt * 2));
      }
    }
    return false;
  }

  static void _log(String message) {
    if (kDebugMode) debugPrint(message);
  }
}
