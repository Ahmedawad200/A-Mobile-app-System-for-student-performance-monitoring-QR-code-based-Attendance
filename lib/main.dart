import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import 'package:qra/prediction/prediction.dart';
import 'package:qra/prediction/prediction_api_config_repository.dart';

import 'Student/data/repo_imp/StudentRepositoryImpl.dart';
import 'Student/data/repo_imp/attendance_repository_impl.dart';
import 'Student/data/repo_imp/searchFeature/StudentRepositoryImpl.dart';
import 'Student/presentaion/blocs/DashboardCubit/DashboardCubit.dart';
import 'Student/presentaion/blocs/SearchCuit.dart';
import 'Student/presentaion/blocs/attendace_bloc/attendance_cubit.dart';
import 'Student/presentaion/blocs/gpa cubit.dart';
import 'Student/presentaion/blocs/profile_cubit/profile_cubit.dart';

// Teacher imports
import 'Teacher/screens/statistics screen/StatisticsCubit.dart';
import 'Teacher/viewmodels/live_attendance/live_attendance_cubit.dart';
import 'Teacher/services/repositories/live_attendance_repository_impl.dart';
import 'Teacher/services/datasources/live_attendance_remote_source.dart';
import 'Teacher/services/datasources/supabase/attendance_datasource.dart';
import 'Teacher/services/datasources/supabase/grade_datasource.dart';
import 'Teacher/services/datasources/supabase/student_datasource.dart';
import 'Teacher/services/repositories/attendance_repository.dart';
import 'Teacher/services/repositories/grade_repository.dart';
import 'Teacher/services/repositories/student_repository.dart';
import 'Teacher/services/usecases/generate_qr_code_usecase.dart';
import 'Teacher/services/usecases/get_students_usecase.dart';
import 'Teacher/services/usecases/mark_attendance_usecase.dart';
import 'Teacher/services/usecases/submit_grades_usecase.dart';
import 'Teacher/viewmodels/attendance/attendance_bloc.dart';
import 'Teacher/viewmodels/grade_entry/grade_entry_cubit.dart';
import 'Teacher/viewmodels/students/students_bloc.dart';
import 'Teacher/viewmodels/dashboard/teacher_dashboard_cubit.dart';
import 'Teacher/services/repositories/faculty_repository.dart';
import 'Teacher/services/datasources/supabase/faculty_datasource.dart';
import 'Teacher/services/datasources/supabase/teacher_assistant_datasource.dart';
import 'Teacher/services/datasources/supabase/attendance_history_datasource.dart';
import 'Teacher/viewmodels/teacher_assistant/teacher_assistant_cubit.dart';
import 'Teacher/viewmodels/attendance_history/attendance_history_cubit.dart';

// Offline support imports
import 'offlline scan QR/ConnectivityService.dart';
import 'offlline scan QR/OfflineStorageService.dart';

import 'auth/screens/app_root.dart';
import 'auth/state/app_auth_state.dart';
import 'helpers/supabase_remote_data_source.dart';
import 'services/email/otp_email_config.dart';
import 'services/email/otp_email_sender.dart';
import 'services/notification_service.dart';
import 'shared/navigation/app_router.dart';
import 'shared/security/security_guard.dart';
import 'shared/security/secure_logger.dart';
import 'shared/theme/app_theme.dart';
import 'shared/theme/app_theme_dark.dart';
import 'shared/theme/theme_manager.dart';
import 'ustils/supabase_manager.dart';

import 'services/app_storage_service.dart';
import 'services/secure_storage_service.dart';
import 'Keys constants.dart';

void main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    debugPrint = SecureLogger.debugPrintRedacted;
    ErrorWidget.builder = (FlutterErrorDetails details) {
      if (kDebugMode) {
        debugPrint('ErrorWidget captured: ${details.exceptionAsString()}');
      }
      return const _SafeErrorFallback();
    };

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      if (kDebugMode) {
        debugPrint('FlutterError: ${details.exception}');
        debugPrintStack(stackTrace: details.stack);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      if (kDebugMode) {
        debugPrint('PlatformDispatcher error: $error');
        debugPrintStack(stackTrace: stack);
      }
      return true;
    };

    await _safeInit(
      'AppStorageService',
      AppStorageService.ensureInitialized,
      required: true,
    );
    await _safeInit(
      'SecureStorageService',
      SecureStorageService.initialize,
      required: true,
    );
    await _safeInit('NotificationService', AppNotificationService.instance.init);
    await _safeInit('SupabaseManager', SupabaseManager.init, required: true);
    await SecurityGuard.runStartupChecks(
      predictionBaseUrl: predictionApiBaseUrl,
      faceBaseUrl: faceRecognitionBaseUrl,
    );

    if (kReleaseMode) {
      if (faceRecognitionBaseUrl.isEmpty) {
        throw StateError(
          'FACE_RECOGNITION_BASE_URL is empty. Omit the define to use the '
          'default hosted face API, or set a valid base URL.',
        );
      }
      if (predictionApiBaseUrl.isEmpty) {
        throw StateError(
          'PREDICTION_API_BASE_URL is empty. Omit the define to use the '
          'default hosted prediction API, or set a valid base URL.',
        );
      }
    }

    if (sendGridApiKey.isNotEmpty) {
      OTPEmailSender.httpConfig = OTPEmailHttpConfig.sendGrid(
        apiKey: sendGridApiKey,
        fromEmail: sendGridFromEmail,
        fromName: sendGridFromName,
      );
    }

    final connectivityService = ConnectivityService_();
    final offlineStorage = OfflineStorageService();
    final supabase = SupabaseRemoteDataSource();

    final attendanceRepo = AttendanceRepositoryImpl(
      supabase,
      offlineStorage,
      connectivityService,
    );
    final studentRepo = StudentRepositoryImpl(supabase);
    final searchRepo = StudentRepositorySearchImpl(supabase);

    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeManager()),
          ChangeNotifierProvider<AppAuthState>(
            create: (_) => AppAuthState()..loadFromStorage(),
          ),
          Provider<ConnectivityService_>.value(value: connectivityService),
          Provider<OfflineStorageService>.value(value: offlineStorage),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => AttendanceCubit(
                attendanceRepo,
                connectivityService,
              ),
            ),
            BlocProvider(create: (_) => GpaCubit()),
            BlocProvider(create: (_) => StatisticsCubit()),
            BlocProvider(
              create: (_) => StudentSearchCubit(repository: searchRepo),
            ),
            BlocProvider(create: (_) => StudentProfileCubit(studentRepo)),
            BlocProvider(
              create: (_) => DashboardCubit(
                supabase,
                PredictionService(
                  apiConfigRepository: PredictionApiConfigRepository(),
                ),
              ),
            ),
            BlocProvider<TeacherDashboardCubit>(
              create: (context) => TeacherDashboardCubit(
                FacultyRepository(FacultyDataSource()),
              ),
            ),
            BlocProvider<LiveAttendanceCubit>(
              create: (context) => LiveAttendanceCubit(
                LiveAttendanceRepositoryImpl(LiveAttendanceRemoteDataSource()),
              ),
            ),
            BlocProvider<AttendanceBloc>(
              create: (context) => AttendanceBloc(
                generateQRCodeUseCase: GenerateQRCodeUseCase(
                  AttendanceRepository(AttendanceDataSource()),
                ),
                markAttendanceUseCase: MarkAttendanceUseCase(
                  AttendanceRepository(AttendanceDataSource()),
                ),
                getStudentsUseCase: GetStudentsUseCase(
                  StudentRepository(StudentDataSource()),
                ),
              ),
            ),
            BlocProvider<StudentsBloc>(
              create: (context) => StudentsBloc(
                GetStudentsUseCase(StudentRepository(StudentDataSource())),
              ),
            ),
            BlocProvider<GradeEntryCubit>(
              create: (context) => GradeEntryCubit(
                SubmitGradesUseCase(GradeRepository(GradeDataSource())),
              ),
            ),
            BlocProvider<TeacherAssistantCubit>(
              create: (context) => TeacherAssistantCubit(
                TeacherAssistantDataSource(),
              ),
            ),
            BlocProvider<AttendanceHistoryCubit>(
              create: (context) => AttendanceHistoryCubit(
                AttendanceHistoryDataSource(),
                context.read<ConnectivityService_>(),
              ),
            ),
          ],
          child: const ClassTrackApp(),
        ),
      ),
    );
  }, (Object error, StackTrace stack) {
    if (kDebugMode) {
      debugPrint('Uncaught zone error: $error');
      debugPrintStack(stackTrace: stack);
    }
  });
}

Future<void> _safeInit(
  String name,
  Future<void> Function() task, {
  bool required = false,
}) async {
  try {
    await task();
  } catch (e, s) {
    if (kDebugMode) {
      debugPrint('$name init failed: $e');
      debugPrintStack(stackTrace: s);
    }
    if (required) {
      rethrow;
    }
  }
}

class ClassTrackApp extends StatelessWidget {
  const ClassTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeManager = Provider.of<ThemeManager>(context);

    return MaterialApp(
      title: 'ClassTrack',
      debugShowCheckedModeBanner: false,
      onGenerateRoute: AppRouter.onGenerateRoute,
      theme: AppTheme.light(),
      darkTheme: AppThemeDark.dark(),
      themeMode: themeManager.themeMode,
      // Disable theme interpolation to avoid runtime crashes caused by
      // mismatched TextStyle lerp and duplicate ink-renderer keys
      // during dark/light transitions on some screens.
      themeAnimationDuration: Duration.zero,
      scrollBehavior: const _SmoothScrollBehavior(),
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.20),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const AppRoot(),
    );
  }
}

class _SafeErrorFallback extends StatelessWidget {
  const _SafeErrorFallback();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white24),
          ),
          child: const Text(
            'Something went wrong.\nPlease go back and try again.',
            textAlign: TextAlign.center,
            style: TextStyle(
              inherit: true,
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth scroll physics for fluid mobile scrolling.
class _SmoothScrollBehavior extends ScrollBehavior {
  const _SmoothScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    final platform = getPlatform(context);
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
      return const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      );
    }
    return const ClampingScrollPhysics();
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return GlowingOverscrollIndicator(
      axisDirection: details.direction,
      color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
      child: child,
    );
  }
}
//6-15-2026