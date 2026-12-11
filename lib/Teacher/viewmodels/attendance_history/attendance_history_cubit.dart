import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../offlline scan QR/ConnectivityService.dart';
import '../../../shared/utils/error_messages.dart';
import '../../models/attendance_record.dart';
import '../../services/datasources/supabase/attendance_history_datasource.dart';
import '../../services/teacher_offline_cache.dart';
import 'attendance_history_state.dart';

class AttendanceHistoryCubit extends Cubit<AttendanceHistoryState> {
  final AttendanceHistoryDataSource _dataSource;
  final ConnectivityService_ _connectivityService;

  AttendanceHistoryCubit(this._dataSource, this._connectivityService)
      : super(AttendanceHistoryInitial());

  Future<void> loadAttendanceHistory({
    String? courseCode,
    int? weekNumber,
    DateTime? startDate,
    DateTime? endDate,
    String? facultyId,
  }) async {
    emit(AttendanceHistoryLoading());
    final fid = facultyId ?? '';
    try {
      final isOnline = await _connectivityService.isConnected();
      if (!isOnline && fid.isNotEmpty) {
        final cached = await TeacherOfflineCache.getCachedAttendanceHistory(fid);
        if (cached.isNotEmpty) {
          final records = cached.map((m) => AttendanceRecord.fromCache(m)).toList();
          emit(AttendanceHistoryLoaded(records, isFromCache: true));
          return;
        }
        emit(AttendanceHistoryError(ErrorMessages.offlineEmptySubtitle('attendance history')));
        return;
      }
      final records = await _dataSource.getAllAttendanceRecords(
        courseCode: courseCode,
        weekNumber: weekNumber,
        startDate: startDate,
        endDate: endDate,
        facultyId: facultyId,
      );
      if (fid.isNotEmpty) {
        await TeacherOfflineCache.cacheAttendanceHistory(
          fid,
          records.map((r) => r.toJson()).toList(),
        );
      }
      emit(AttendanceHistoryLoaded(records));
    } catch (e) {
      final msg = ErrorMessages.toUserMessage(e.toString());
      if (fid.isNotEmpty && ErrorMessages.isNetworkError(msg)) {
        final cached = await TeacherOfflineCache.getCachedAttendanceHistory(fid);
        if (cached.isNotEmpty) {
          final records = cached.map((m) => AttendanceRecord.fromCache(m)).toList();
          emit(AttendanceHistoryLoaded(records, isFromCache: true));
          return;
        }
      }
      emit(AttendanceHistoryError(msg));
    }
  }

  Future<void> searchAttendance(String query) async {
    if (query.isEmpty) {
      loadAttendanceHistory();
      return;
    }
    
    emit(AttendanceHistoryLoading());
    try {
      final records = await _dataSource.searchAttendance(query);
      emit(AttendanceHistoryLoaded(records));
    } catch (e) {
      emit(AttendanceHistoryError(ErrorMessages.toUserMessage(e.toString())));
    }
  }
}

