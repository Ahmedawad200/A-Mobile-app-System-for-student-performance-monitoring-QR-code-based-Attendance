import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../services/repositories/live_attendance_repository.dart';
import 'live_attendance_state.dart';

class LiveAttendanceCubit extends Cubit<LiveAttendanceState> {
  final LiveAttendanceRepository repository;
  Timer? _pollingTimer;
  int _consecutivePollErrors = 0;
  static const int _maxSilentErrors = 3;

  LiveAttendanceCubit(this.repository) : super(const LiveAttendanceInitial());

  /// Start polling for attendance updates
  void startPolling(String instanceId, {int intervalSeconds = 3}) {
    if (instanceId.isEmpty) {
      emit(const LiveAttendanceError('Instance ID cannot be empty'));
      return;
    }

    if (kDebugMode) debugPrint('🔄 Starting polling for instance: $instanceId (every ${intervalSeconds}s)');

    // Initial fetch
    fetchAttend(instanceId);

    // Start periodic updates
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(
      Duration(seconds: intervalSeconds),
          (_) {
        if (kDebugMode) debugPrint('⏱️ Polling tick - fetching attendance...');
        fetchAttend(instanceId, silent: true);
      },
    );
  }

  /// Stop polling when session ends
  void stopPolling() {
    if (kDebugMode) debugPrint('🛑 Stopping attendance polling');
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  Future<void> fetchAttend(String instanceId, {bool silent = false}) async {
    if (instanceId.isEmpty) {
      emit(const LiveAttendanceError('Instance ID cannot be empty'));
      return;
    }

    try {
      // Only show loading state on initial fetch, not during polling
      if (!silent) {
        emit(const LiveAttendanceLoading());
      }

      final data = await repository.getAttendanceForLecture(instanceId);

      // Reset error counter on success
      _consecutivePollErrors = 0;

      if (!silent) {
        if (kDebugMode) debugPrint('✅ Initial fetch complete: ${data.length} records');
      } else {
        if (kDebugMode) debugPrint('🔄 Poll update: ${data.length} records');
      }

      emit(LiveAttendanceLoaded(data));
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error fetching attendance: $e');
      final errorMessage = e.toString().replaceFirst('Exception: ', '');

      if (!silent) {
        // Always surface errors on non-silent (initial) fetches
        emit(LiveAttendanceError(
          errorMessage.isNotEmpty
              ? errorMessage
              : 'Failed to fetch attendance data. Please try again.',
        ));
      } else {
        // During silent polling, track consecutive failures
        _consecutivePollErrors++;
        if (kDebugMode) {
          debugPrint('⚠️ Silent poll error #$_consecutivePollErrors: $e');
        }

        // After N consecutive silent failures, surface the error to the user
        if (_consecutivePollErrors >= _maxSilentErrors) {
          if (kDebugMode) {
            debugPrint('❌ Too many consecutive poll errors — surfacing to UI');
          }
          emit(const LiveAttendanceError(
            'Connection lost. Pull down to refresh.',
          ));
          _consecutivePollErrors = 0;
        }
      }
    }
  }

  void reset() {
    stopPolling();
    _consecutivePollErrors = 0;
    emit(const LiveAttendanceInitial());
  }

  @override
  Future<void> close() {
    stopPolling();
    return super.close();
  }
}