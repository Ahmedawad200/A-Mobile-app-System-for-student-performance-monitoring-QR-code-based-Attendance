import 'package:flutter/foundation.dart';
import 'email_sender.dart';
import 'email_template_generator.dart';
import 'otp_email_sender.dart';

/// Email Service - Main interface for sending emails
///
/// This service provides a clean API for sending various types of emails:
/// - OTP emails for password reset
/// - Password reset links (Supabase Auth)
/// - Welcome emails
/// - Notifications
///
/// Features:
/// - Multiple sending methods (Supabase Functions, HTTP, SMTP)
/// - Automatic fallback on failure
/// - Professional HTML templates
/// - Error handling and logging
class EmailService {
  final OTPEmailSender _otpEmailSender;
  final EmailSender _emailSender;
  final EmailTemplateGenerator _templateGenerator;

  EmailService()
      : _otpEmailSender = OTPEmailSender(),
        _emailSender = EmailSender(),
        _templateGenerator = EmailTemplateGenerator();

  /// Sends an OTP email for password reset
  ///
  /// [email] - Recipient email address
  /// [otp] - One-time password code
  /// [userName] - User's display name
  ///
  /// Returns `true` if email was sent successfully, `false` otherwise
  Future<bool> sendOTPEmail({
    required String email,
    required String otp,
    required String userName,
  }) async {
    return await _otpEmailSender.sendOTP(
      email: email,
      otp: otp,
      userName: userName,
    );
  }

  /// Sends a password reset email using Supabase Auth
  ///
  /// [email] - Recipient email address
  ///
  /// Returns `true` if email was sent successfully, `false` otherwise
  Future<bool> sendPasswordResetEmail(String email) async {
    return await _emailSender.sendPasswordResetLink(email);
  }

  /// Sends a welcome email to new users
  ///
  /// [email] - Recipient email address
  /// [userName] - User's display name
  ///
  /// Returns `true` if email was sent successfully, `false` otherwise
  Future<bool> sendWelcomeEmail({
    required String email,
    required String userName,
  }) async {
    final htmlBody = _templateGenerator.generateWelcomeEmail(userName);
    final success = await _emailSender.sendCustomEmail(
      to: email,
      subject: 'Welcome to ClassTrack',
      body: htmlBody,
    );
    if (kDebugMode && !success) {
      debugPrint('📧 Welcome email to: $email failed');
    }
    return success;
  }

  /// Sends a notification email
  ///
  /// [email] - Recipient email address
  /// [subject] - Email subject
  /// [body] - Email body content (plain text or HTML)
  /// [isHtml] - Whether [body] is HTML (default true if body looks like HTML)
  ///
  /// Returns `true` if email was sent successfully, `false` otherwise
  Future<bool> sendNotificationEmail({
    required String email,
    required String subject,
    required String body,
    bool? isHtml,
  }) async {
    final useHtml = isHtml ?? body.trimLeft().startsWith('<');
    final htmlBody = useHtml
        ? body
        : _templateGenerator.generateNotificationEmail(subject, body);
    final success = await _emailSender.sendCustomEmail(
      to: email,
      subject: subject,
      body: htmlBody,
    );
    if (kDebugMode && !success) {
      debugPrint('📧 Notification to: $email failed');
    }
    return success;
  }
}
