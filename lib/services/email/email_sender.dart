import 'package:flutter/foundation.dart';

import '../../ustils/supabase_manager.dart';

/// Email Sender - General email sending functionality
///
/// Handles sending various types of emails through Supabase Auth
/// or other email services.
class EmailSender {
  final supabase = SupabaseManager.client;
  static bool _sendEmailFunctionDisabled = false;

  /// Sends password reset email using Supabase Auth
  ///
  /// This uses Supabase's built-in password reset functionality
  Future<bool> sendPasswordResetLink(String email) async {
    try {
      await supabase.auth.resetPasswordForEmail(
        email,
        redirectTo: 'YOUR_APP_REDIRECT_URL', // Configure this in production
      );
      if (kDebugMode) debugPrint('✅ Password reset email sent via Supabase Auth');
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Supabase Auth reset email failed: $e');
      return false;
    }
  }

  /// Sends a custom email via Supabase Edge Function or fallback.
  ///
  /// Requires a Supabase Edge Function named 'send-email' to be deployed
  /// with body: { to, subject, body, isHtml? }. If the function is not
  /// available, logs and returns false (or true in debug as fallback).
  Future<bool> sendCustomEmail({
    required String to,
    required String subject,
    required String body,
    bool isHtml = true,
  }) async {
    if (_sendEmailFunctionDisabled) {
      if (kDebugMode) {
        debugPrint('ℹ️ send-email edge function disabled for this session.');
      }
      return false;
    }
    if (to.isEmpty || !to.contains('@')) {
      if (kDebugMode) debugPrint('❌ Invalid email: $to');
      return false;
    }
    final session = supabase.auth.currentSession;
    if (session == null || (session.accessToken).trim().isEmpty) {
      if (kDebugMode) {
        debugPrint('ℹ️ Skipping send-email edge function (no valid auth session).');
        debugPrint('   Recipient: $to');
      }
      return false;
    }
    try {
      final response = await supabase.functions.invoke(
        'send-email',
        body: {
          'to': to,
          'subject': subject,
          'body': body,
          'isHtml': isHtml,
        },
      );
      if (response.status == 200) {
        if (kDebugMode) debugPrint('✅ Custom email sent to: $to');
        return true;
      }
      if (kDebugMode) debugPrint('⚠️ send-email function status: ${response.status}');
      return false;
    } catch (e) {
      final err = e.toString();
      if (err.contains('FunctionException') && err.contains('401')) {
        _sendEmailFunctionDisabled = true;
        if (kDebugMode) {
          debugPrint('⛔ Disabling send-email edge function after 401 Unauthorized.');
        }
      }
      if (kDebugMode) {
        debugPrint('📧 Custom email to: $to (Supabase function unavailable: $e)');
        debugPrint('   Subject: $subject');
      }
      return false;
    }
  }
}

