  // Student/presentaion/blocs/attendace_bloc/attendance_cubit.dart
  import 'package:flutter/foundation.dart';
  import 'package:flutter_bloc/flutter_bloc.dart';
  import 'package:equatable/equatable.dart';
  import 'dart:async';

  import '../../../../helpers/Attendance.dart';
  import '../../../../shared/utils/error_messages.dart';
  import '../../../domain/repo/attendance_repository.dart';
  import '../../../../offlline scan QR/ConnectivityService.dart';

  part 'attendance_state.dart';

  class AttendanceCubit extends Cubit<AttendanceState> {
    final AttendanceRepository repository;
    final ConnectivityService_ connectivityService;
    StreamSubscription? _connectivitySubscription;

    // Keep reference to last loaded data
    List<Attendance>? _lastLoadedAttendances;

    AttendanceCubit(
        this.repository,
        this.connectivityService,
        ) : super(AttendanceInitial()) {
      _listenToConnectivity();
      _checkAndSyncOnStart();
    }

    void _listenToConnectivity() {
      _connectivitySubscription = connectivityService.connectionStatus.listen(
            (isOnline) async {
          if (kDebugMode) debugPrint('🌐 Cubit: Connection changed - isOnline: $isOnline'); // Debug
          if (isOnline) {
            await _syncPendingAttendance();
          }
        },
      );
    }

    Future<void> _checkAndSyncOnStart() async {
      final pendingCount = await repository.getPendingAttendanceCount();
      if (kDebugMode) debugPrint('🔍 Cubit: Pending count on start: $pendingCount'); // Debug
      if (pendingCount > 0 && connectivityService.isOnline) {
        await _syncPendingAttendance();
      }
    }

    Future<void> _syncPendingAttendance() async {
      try {
        final pendingCount = await repository.getPendingAttendanceCount();
        if (kDebugMode) debugPrint('🔄 Cubit: Starting sync, pending: $pendingCount'); // Debug

        if (pendingCount > 0) {
          // Don't emit syncing state if we have loaded data to avoid UI disruption
          if (_lastLoadedAttendances == null) {
            emit(AttendanceSyncing(pendingCount));
          }

          final result = await repository.syncPendingAttendance();
          final syncedCount = result['synced'] as int;
          final failedCount = result['failed'] as int;

          if (kDebugMode) debugPrint('✅ Cubit: Sync complete - synced: $syncedCount, failed: $failedCount'); // Debug

          // Only emit sync results if no data is currently loaded
          // This prevents disrupting the UI when user is viewing attendance
          if (_lastLoadedAttendances == null) {
            if (failedCount > 0) {
              emit(AttendanceSyncError(
                'Synced $syncedCount, failed $failedCount',
                failedCount,
              ));
            } else if (syncedCount > 0) {
              emit(AttendanceSynced(syncedCount));
            }
          } else {
            // If data is loaded, just log the sync result without changing state
            if (kDebugMode) debugPrint('ℹ️ Cubit: Sync completed in background while viewing data');
          }
        }
      } catch (e) {
        if (kDebugMode) debugPrint('❌ Cubit: Sync error: $e'); // Debug
        // Only emit error if no data is currently loaded
        if (_lastLoadedAttendances == null) {
          emit(AttendanceSyncError(ErrorMessages.toUserMessage(e.toString()), 0));
        }
      }
    }

    Future<void> fetchStudentAttendance(String studentId) async {
      emit(AttendanceLoading());
      try {
        final data = await repository.getAttendanceForStudent(studentId);
        _lastLoadedAttendances = data; // Store the loaded data
        emit(AttendanceLoaded(data));
      } catch (e) {
        // Keep the last loaded data reference even on error
        emit(AttendanceError(ErrorMessages.toUserMessage(e.toString())));
      }
    }

    Future<void> markAttendance(String studentId, String instanceId) async {
      if (kDebugMode) debugPrint('📝 Cubit: markAttendance called'); // Debug
      try {
        await repository.markAttendance(studentId, instanceId);
        if (kDebugMode) debugPrint('✅ Cubit: Mark attendance successful'); // Debug
        emit(AttendanceMarkedSuccess());
      } catch (e) {
        String errorMessage = _cleanErrorMessage(e.toString());
        if (kDebugMode) debugPrint('❌ Cubit: Mark attendance error: $errorMessage'); // Debug

        // Check if it's an offline error (starts with "offline-")
        if (errorMessage.startsWith('offline-')) {
          // Remove the offline- prefix for display
          final displayMessage = errorMessage.substring(8);
          if (kDebugMode) debugPrint('📴 Cubit: Emitting AttendanceSavedOffline'); // Debug
          emit(AttendanceSavedOffline(displayMessage));
        } else {
          // Regular error (business logic: not enrolled, already marked, etc.)
          if (kDebugMode) debugPrint('⚠️ Cubit: Emitting AttendanceError'); // Debug
          emit(AttendanceError(errorMessage));
        }
      }
    }

    /// Helper method to clean error messages
    String _cleanErrorMessage(String error) {
      String cleaned = error;

      // Remove "Exception: " prefix
      if (cleaned.startsWith('Exception: ')) {
        cleaned = cleaned.substring(11);
      }

      return cleaned;
    }

    Future<void> manualSync() async {
      await _syncPendingAttendance();
    }

    Future<int> getPendingCount() async {
      return await repository.getPendingAttendanceCount();
    }

    Future<List<Map<String, dynamic>>> getPendingList() async {
      return await repository.getPendingAttendanceList();
    }

    @override
    Future<void> close() {
      _connectivitySubscription?.cancel();
      return super.close();
    }
  }