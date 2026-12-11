// Student/presentaion/blocs/attendace_bloc/attendance_state.dart
part of 'attendance_cubit.dart';

abstract class AttendanceState extends Equatable {
  const AttendanceState();

  @override
  List<Object?> get props => [];
}

class AttendanceInitial extends AttendanceState {}

class AttendanceLoading extends AttendanceState {}

class AttendanceLoaded extends AttendanceState {
  final List<Attendance> attendances;
  const AttendanceLoaded(this.attendances);

  @override
  List<Object?> get props => [attendances];
}

class AttendanceMarkedSuccess extends AttendanceState {}

class AttendanceSavedOffline extends AttendanceState {
  final String message;
  const AttendanceSavedOffline(this.message);

  @override
  List<Object?> get props => [message];
}

class AttendanceSyncing extends AttendanceState {
  final int pendingCount;
  const AttendanceSyncing(this.pendingCount);

  @override
  List<Object?> get props => [pendingCount];
}

class AttendanceSynced extends AttendanceState {
  final int syncedCount;
  const AttendanceSynced(this.syncedCount);

  @override
  List<Object?> get props => [syncedCount];
}

class AttendanceSyncError extends AttendanceState {
  final String message;
  final int failedCount;
  const AttendanceSyncError(this.message, this.failedCount);

  @override
  List<Object?> get props => [message, failedCount];
}

class AttendanceError extends AttendanceState {
  final String message;
  const AttendanceError(this.message);

  @override
  List<Object?> get props => [message];
}