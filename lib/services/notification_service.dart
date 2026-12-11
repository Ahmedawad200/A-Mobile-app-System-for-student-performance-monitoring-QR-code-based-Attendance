// Requires: flutter pub get (flutter_local_notifications in pubspec.yaml).
// If the IDE shows "Target of URI doesn't exist", run Flutter: Restart Analysis Server.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Centralized service for showing local (system) notifications.
class AppNotificationService {
  AppNotificationService._();
  static final AppNotificationService _instance = AppNotificationService._();
  static AppNotificationService get instance => _instance;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);

      await _plugin.initialize(initSettings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        const androidChannel = AndroidNotificationChannel(
          'classtrack_general',
          'ClassTrack Alerts',
          description: 'General notifications from ClassTrack',
          importance: Importance.high,
        );
        await androidPlugin.createNotificationChannel(androidChannel);
      }

      _initialized = true;
      if (kDebugMode) {
        debugPrint('AppNotificationService initialized');
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('AppNotificationService init error: $e\n$st');
      }
    }
  }

  Future<void> showSimple({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_initialized) {
      await init();
    }

    try {
      const androidDetails = AndroidNotificationDetails(
        'classtrack_general',
        'ClassTrack Alerts',
        channelDescription: 'General notifications from ClassTrack',
        importance: Importance.high,
        priority: Priority.high,
      );

      const details = NotificationDetails(android: androidDetails);
      await _plugin.show(id, title, body, details);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('AppNotificationService showSimple error: $e\n$st');
      }
    }
  }
}
