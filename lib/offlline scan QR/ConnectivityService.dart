import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../Teacher/services/repositories/live_attendance_repository.dart';

class ConnectivityService_ {
  final Connectivity _connectivity = Connectivity();
  final StreamController<bool> _connectionStatusController =
      StreamController<bool>.broadcast();

  Stream<bool> get connectionStatus => _connectionStatusController.stream;
  bool _isOnline = true;
  bool _wasOffline = false; // tracks previous state to detect restore events

  ConnectivityService_() {
    _initConnectivity();
    _connectivity.onConnectivityChanged.listen(_updateConnectionStatus);
  }

  Future<void> _initConnectivity() async {
    try {
      final results = await _connectivity.checkConnectivity();
      if (kDebugMode) {
        debugPrint('🌐 ConnectivityService: Initial check: $results');
      }
      _updateConnectionStatus(results);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ ConnectivityService: Init error: $e');
      }
      _isOnline = false;
      _wasOffline = true;
      _connectionStatusController.add(false);
    }
  }

  void _updateConnectionStatus(List<ConnectivityResult> results) {
    final nowOnline = results.any(
      (result) => result != ConnectivityResult.none,
    );

    // Detect transition: offline → online
    if (nowOnline && _wasOffline) {
      if (kDebugMode) {
        debugPrint(
          '🔄 ConnectivityService: Back online — triggering offline sync...',
        );
      }
      // Fire-and-forget: sync queued offline attendance to Supabase
      AttendanceSyncService().syncAllPendingSessions();
    }

    _wasOffline = !nowOnline;
    _isOnline = nowOnline;

    if (kDebugMode) {
      debugPrint(
        '🌐 ConnectivityService: Status updated - isOnline: $_isOnline',
      );
    }
    _connectionStatusController.add(_isOnline);
  }

  Future<bool> isConnected() async {
    final results = await _connectivity.checkConnectivity();
    final connected = results.any(
      (result) => result != ConnectivityResult.none,
    );
    if (kDebugMode) {
      debugPrint('🌐 ConnectivityService: isConnected check: $connected');
    }
    return connected;
  }

  bool get isOnline {
    if (kDebugMode) {
      debugPrint('🌐 ConnectivityService: isOnline getter: $_isOnline');
    }
    return _isOnline;
  }

  void dispose() {
    _connectionStatusController.close();
  }
}
