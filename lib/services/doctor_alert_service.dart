import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'email/email_service.dart';
import 'notification_service.dart';
import '../ustils/supabase_manager.dart';

/// Sends doctor alerts to both channels:
/// 1) mobile notification
/// 2) email
class DoctorAlertService {
  DoctorAlertService._();
  static final DoctorAlertService instance = DoctorAlertService._();

  final EmailService _emailService = EmailService();

  Future<void> sendAlert({
    required int id,
    required String title,
    required String shortBody,
    required String emailSubject,
    required String emailHtmlBody,
  }) async {
    await AppNotificationService.instance.showSimple(
      id: id,
      title: title,
      body: shortBody,
    );

    final doctorEmail = await _resolveDoctorEmail();
    if (doctorEmail == null) {
      if (kDebugMode) {
        debugPrint('⚠️ [DoctorAlertService] No doctor email found; mobile alert only.');
      }
      return;
    }

    await _emailService.sendNotificationEmail(
      email: doctorEmail,
      subject: emailSubject,
      body: emailHtmlBody,
      isHtml: true,
    );
  }

  Future<String?> _resolveDoctorEmail() async {
    final loginData = await AuthService.getLoginData();
    final email = (loginData['email'] ?? '').trim();
    if (email.isNotEmpty && email.contains('@')) return email;

    final role = (loginData['role'] ?? '').trim();
    final facultyId = (loginData['facultyId'] ?? '').trim();
    final taId = (loginData['taId'] ?? '').trim();
    final supabase = SupabaseManager.client;

    try {
      if (role == 'faculty' && facultyId.isNotEmpty) {
        final row = await supabase
            .from('faculty')
            .select('email')
            .eq('facultysnn', facultyId)
            .maybeSingle();
        final dbEmail = (row?['email'] ?? '').toString().trim();
        if (dbEmail.isNotEmpty && dbEmail.contains('@')) return dbEmail;
      }

      if (role == 'teacher_assistant' && taId.isNotEmpty) {
        final row = await supabase
            .from('ta')
            .select('email')
            .eq('tasnn', taId)
            .maybeSingle();
        final dbEmail = (row?['email'] ?? '').toString().trim();
        if (dbEmail.isNotEmpty && dbEmail.contains('@')) return dbEmail;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [DoctorAlertService] Email fallback lookup failed: $e');
      }
    }

    return null;
  }
}
