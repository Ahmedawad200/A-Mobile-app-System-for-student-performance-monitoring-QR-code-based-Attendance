import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../helpers/supabase_remote_data_source.dart';
import '../../../../prediction/prediction.dart';
import '../../../../prediction/prediction_settings_repository.dart';
import 'DashboardState.dart';

class DashboardCubit extends Cubit<DashboardState> {
  final SupabaseRemoteDataSource remote;
  final PredictionService predictionService;

  String? _lastStudentId;
  final SupabaseClient _supabase = Supabase.instance.client;
  final Map<String, RealtimeChannel> _templateChannels = {};
  DateTime? _lastTemplateRefreshAt;
  Future<void>? _inFlightLoad;
  String? _inFlightStudentId;
  DateTime? _lastCompletedLoadAt;
  String? _lastCompletedStudentId;
  static const Duration _reloadCooldown = Duration(seconds: 3);

  DashboardCubit(this.remote, this.predictionService)
      : super(DashboardInitial());

  Future<void> loadDashboard(String studentId,
      {bool showLoading = true}) async {
    final now = DateTime.now();
    if (_lastCompletedStudentId == studentId &&
        _lastCompletedLoadAt != null &&
        now.difference(_lastCompletedLoadAt!) < _reloadCooldown) {
      if (kDebugMode) {
        debugPrint('⏭️ [loadDashboard] Skipped recent duplicate load '
            'for studentId="${_mask(studentId)}" within cooldown.');
      }
      return;
    }

    if (_inFlightLoad != null && _inFlightStudentId == studentId) {
      if (kDebugMode) {
        debugPrint('⏳ [loadDashboard] Skipped duplicate in-flight load '
            'for studentId="${_mask(studentId)}".');
      }
      return _inFlightLoad!;
    }

    _inFlightStudentId = studentId;
    _inFlightLoad = _loadDashboardInternal(studentId, showLoading: showLoading);
    try {
      await _inFlightLoad!;
    } finally {
      _inFlightLoad = null;
      _inFlightStudentId = null;
    }
  }

  Future<void> _loadDashboardInternal(
    String studentId, {
    required bool showLoading,
  }) async {
    _lastStudentId = studentId;

    if (kDebugMode) {
      debugPrint('\n╔══════════════════════════════════════════════╗');
      debugPrint('║  [DashboardCubit.loadDashboard]              ║');
      debugPrint('║  studentId="${_mask(studentId)}"');
      debugPrint('║  showLoading=$showLoading');
      debugPrint('╚══════════════════════════════════════════════╝');
    }

    if (showLoading) {
      emit(DashboardLoading());
    }

    try {
      final profile = await remote.getStudentDashboard(studentId);
      final courses = await remote.getCurrentCourses(studentId);

      if (kDebugMode) {
        debugPrint(
            '📚 [loadDashboard] Found ${courses.length} course(s) for current student');
      }

      final coursesWithGrades =
      await _enrichCoursesWithGradesAndPredictions(studentId, courses);

      if (kDebugMode) {
        debugPrint('\n✅ [loadDashboard] Enrichment complete. Summary:');
        for (final c in coursesWithGrades) {
          final offering = c['lecturecourseoffering'] as Map<String, dynamic>?;
          final courseData = offering?['course'] as Map<String, dynamic>?;
          final code = courseData?['coursecode'] ?? '?';
          final predicted = c['predicted_course_percentage'];
          final examScore = c['predicted_exam_score'];
          final examMax = c['predicted_exam_max'];
          debugPrint('   → Course "$code": '
              'predicted_course_percentage=$predicted, '
              'predicted_exam_score=$examScore/$examMax');
        }
      }

      emit(DashboardLoaded(profile!, coursesWithGrades));
      _lastCompletedStudentId = studentId;
      _lastCompletedLoadAt = DateTime.now();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [loadDashboard] Error: $e');
      }
      if (showLoading) {
        emit(DashboardError(e.toString()));
      } else {
        if (kDebugMode) {
          debugPrint('⚠️ Silent dashboard refresh failed: $e');
        }
      }
    }
  }

  /// Enrich all courses in parallel for faster dashboard load.
  /// ✅ FIX: Each course gets a deep copy + its own PredictionSettingsRepository
  /// instance to prevent race conditions in parallel async execution.
  Future<List<Map<String, dynamic>>> _enrichCoursesWithGradesAndPredictions(
      String studentId,
      List<Map<String, dynamic>> courses,
      ) async {
    if (kDebugMode) {
      debugPrint('\n── [_enrichCoursesWithGradesAndPredictions] '
          'Enriching ${courses.length} course(s) in parallel...');
    }

    final futures = courses.map((course) {
      // ✅ FIX 1: Deep copy to avoid shared nested map references
      final deepCopy = jsonDecode(jsonEncode(course)) as Map<String, dynamic>;

      // ✅ FIX 2: Independent repo instance per course to prevent
      // race conditions caused by shared state across parallel awaits
      final localRepo = PredictionSettingsRepository();

      return _enrichSingleCourse(studentId, deepCopy, localRepo);
    });

    final results = await Future.wait(futures);
    return results;
  }

  Future<Map<String, dynamic>> _enrichSingleCourse(
      String studentId,
      Map<String, dynamic> enrichedCourse,

      // ✅ FIX: Each parallel call gets its own repo instance
      PredictionSettingsRepository localRepo,
      ) async {
    final course = enrichedCourse;
    final lectureOfferingId = course['lectureofferingid'] as String?;

    final offering = course['lecturecourseoffering'] as Map<String, dynamic>?;
    final courseData = offering?['course'] as Map<String, dynamic>?;
    final courseCode = courseData?['coursecode'] ?? '?';

    if (kDebugMode) {
      debugPrint('\n┌─── [_enrichSingleCourse] courseCode="$courseCode" ───');
      debugPrint('│  lectureOfferingId="$lectureOfferingId"');
    }

    if (lectureOfferingId == null) {
      if (kDebugMode) {
        debugPrint(
            '│  ⚠️  lectureOfferingId is null — skipping enrichment.');
        debugPrint('└───────────────────────────────────────────────────');
      }
      return enrichedCourse;
    }

    try {
      final evaluation =
      await remote.getEvaluationForCourse(studentId, lectureOfferingId);

      if (evaluation == null) {
        if (kDebugMode) {
          debugPrint(
              '│  ⚠️  No evaluation found for course="$courseCode" — skipping prediction.');
          debugPrint('└───────────────────────────────────────────────────');
        }
        return enrichedCourse;
      }

      enrichedCourse['evaluation'] = evaluation;

      final hasLab =
          ((courseData?['haslab'] as String?) ?? '').toUpperCase() == 'YES';

      // ✅ FIX: capture facultyId as a local final variable before any await
      final String? facultyId = offering?['facultysnn']?.toString();

      if (kDebugMode) {
        debugPrint('│  hasLab=$hasLab, facultyId="$facultyId"');
        debugPrint(
            '│  evaluation keys: ${evaluation.keys.toList()}');
        debugPrint('│  midterm=${evaluation['midterm']}, '
            'assignments=${evaluation['assignments']}, '
            'quizzes=${evaluation['quizzes']}, '
            'attendance=${evaluation['attendance']}, '
            'labscore=${evaluation['labscore']}, '
            'finalexam=${evaluation['finalexam']}');
      }

      PredictionMode mode;
      PredictionModeConfig? config;

      if (facultyId != null) {
        _ensureTemplateSubscription(facultyId);

        if (kDebugMode) {
          debugPrint('│  🔍 Fetching custom template for '
              'facultyId="$facultyId", hasLab=$hasLab...');
        }

        // ✅ FIX: use localRepo instead of shared _settingsRepo
        config = await localRepo.getCustomTemplateIfSet(facultyId, hasLab);

        if (config != null) {
          mode = PredictionMode.mode3Custom;
          if (kDebugMode) {
            debugPrint(
                '│  ✅ Custom template FOUND → using mode3Custom');
            debugPrint('│     config: $config');
          }
        } else {
          mode = hasLab
              ? PredictionMode.mode1WithPractical
              : PredictionMode.mode2WithoutPractical;
          if (kDebugMode) {
            debugPrint('│  ℹ️  No custom template — '
                'falling back to ${mode.toString()}');
          }
        }
      } else {
        mode = hasLab
            ? PredictionMode.mode1WithPractical
            : PredictionMode.mode2WithoutPractical;
        if (kDebugMode) {
          debugPrint('│  ⚠️  facultyId is null — '
              'using default ${mode.toString()}');
        }
      }

      if (evaluation['finalexam'] == null) {
        if (kDebugMode) {
          debugPrint(
              '│  🤖 Final exam not yet posted — running prediction...');
          debugPrint('│     mode=$mode, config=$config');
        }

        final prediction =
        await predictionService.predictCourseFromEvaluation(
          evaluation: evaluation,
          mode: mode,
          config: config,
          facultyId: facultyId,
          hasLab: hasLab,
        );

        if (prediction != null) {
          enrichedCourse['predicted_exam_score'] =
              prediction.predictedExamScore;
          enrichedCourse['predicted_exam_max'] = prediction.maxExamScore;
          enrichedCourse['predicted_course_percentage'] =
              prediction.predictedCoursePercentage;

          if (kDebugMode) {
            debugPrint('│  ✅ Prediction result:');
            debugPrint(
                '│     predicted_exam_score    = ${prediction.predictedExamScore}');
            debugPrint(
                '│     predicted_exam_max      = ${prediction.maxExamScore}');
            debugPrint(
                '│     predicted_course_%      = ${prediction.predictedCoursePercentage.toStringAsFixed(2)}%');
            debugPrint(
                '│     current_total           = ${prediction.currentTotal}');
          }
        } else {
          if (kDebugMode) {
            debugPrint('│  ❌ Prediction returned NULL — '
                'check backend /predict-mode endpoint and ngrok URL.');
          }
        }
      } else {
        if (kDebugMode) {
          debugPrint('│  ℹ️  Final exam already posted '
              '(finalexam=${evaluation['finalexam']}) — skipping prediction.');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('│  ❌ Exception in _enrichSingleCourse: $e');
      }
    }

    if (kDebugMode) {
      debugPrint('└───────────────────────────────────────────────────');
    }

    return enrichedCourse;
  }

  void _ensureTemplateSubscription(String facultyId) {
    // Ephemeral templates (no storage): listen to realtime broadcast events.
    if (PredictionSettingsRepository.ephemeralTemplates) {
      if (_templateChannels.containsKey(facultyId)) {
        if (kDebugMode) {
          debugPrint('📡 [_ensureTemplateSubscription] '
              'Already subscribed to broadcast channel for facultyId="$facultyId"');
        }
        return;
      }

      if (kDebugMode) {
        debugPrint('📡 [_ensureTemplateSubscription] '
            'Subscribing to broadcast channel for facultyId="$facultyId"');
      }

      final channel = _supabase
          .channel('mode3_templates_broadcast:$facultyId')
          .onBroadcast(
        event: PredictionSettingsRepository.broadcastEventTemplateUpdated,
        callback: (payload) {
          if (kDebugMode) {
            debugPrint(
                '\n🔔 ════════════════════════════════════════════');
            debugPrint(
                '🔔 [Realtime Broadcast RECEIVED] facultyId="$facultyId"');
            debugPrint(
                '🔔 event="${PredictionSettingsRepository.broadcastEventTemplateUpdated}"');
            debugPrint('🔔 payload=$payload');
            debugPrint(
                '🔔 → Clearing session cache and reloading dashboard...');
            debugPrint(
                '🔔 ════════════════════════════════════════════\n');
          }

          final now = DateTime.now();
          if (_lastTemplateRefreshAt != null &&
              now.difference(_lastTemplateRefreshAt!) <
                  const Duration(milliseconds: 400)) {
            if (kDebugMode) {
              debugPrint('⏳ [Broadcast] Debounced — too soon after last refresh.');
            }
            return;
          }
          _lastTemplateRefreshAt = now;

          PredictionSettingsRepository.clearSessionTemplateForFaculty(
              facultyId);
          final sid = _lastStudentId;
          if (sid != null) {
            loadDashboard(sid, showLoading: false);
          } else {
            if (kDebugMode) {
              debugPrint(
                  '⚠️  [Broadcast] _lastStudentId is null — cannot reload dashboard.');
            }
          }
        },
      )
          .subscribe((status, [error]) {
        if (kDebugMode) {
          final errorText = error?.toString() ?? '';
          final isTransientWsClose = errorText.contains('code: 1002');
          if (isTransientWsClose) {
            debugPrint('📡 [_ensureTemplateSubscription] '
                'Transient channel reconnect for facultyId="$facultyId" '
                '(status=$status).');
          } else {
            debugPrint('📡 [_ensureTemplateSubscription] '
                'Channel status for facultyId="$facultyId": $status'
                '${error != null ? ", error=$error" : ""}');
          }
        }
      });

      _templateChannels[facultyId] = channel;
      return;
    }

    // Stored mode — Postgres Changes.
    if (_templateChannels.containsKey(facultyId)) return;

    if (kDebugMode) {
      debugPrint('📡 [_ensureTemplateSubscription] '
          'Subscribing to Postgres Changes for facultyId="$facultyId"');
    }

    final channel = _supabase
        .channel('mode3_templates:$facultyId')
        .onPostgresChanges(
      schema: 'public',
      table: PredictionSettingsRepository.remoteTemplatesTable,
      event: PostgresChangeEvent.all,
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'faculty_id',
        value: facultyId,
      ),
      callback: (payload) {
        if (kDebugMode) {
          debugPrint(
              '\n🔔 [Postgres Change RECEIVED] facultyId="$facultyId"');
          debugPrint('   payload=$payload');
        }

        // Debounce reloads to avoid flooding if multiple rows update.
        final now = DateTime.now();
        if (_lastTemplateRefreshAt != null &&
            now.difference(_lastTemplateRefreshAt!) <
                const Duration(milliseconds: 400)) {
          if (kDebugMode) {
            debugPrint(
                '⏳ [Postgres Change] Debounced — too soon after last refresh.');
          }
          return;
        }
        _lastTemplateRefreshAt = now;

        final sid = _lastStudentId;
        if (sid != null) {
          if (kDebugMode) {
            debugPrint(
                '🔄 [Postgres Change] Reloading dashboard for studentId="$sid"...');
          }
          loadDashboard(sid, showLoading: false);
        }
      },
    )
        .subscribe();

    _templateChannels[facultyId] = channel;
  }

  String _mask(String value) {
    if (value.length <= 4) return '***';
    return '${value.substring(0, 2)}***${value.substring(value.length - 2)}';
  }

  @override
  Future<void> close() async {
    if (kDebugMode) {
      debugPrint('🗑️  [DashboardCubit.close] Unsubscribing from '
          '${_templateChannels.length} channel(s)...');
    }
    for (final entry in _templateChannels.entries) {
      try {
        await entry.value.unsubscribe();
        if (kDebugMode) {
          debugPrint(
              '   ✅ Unsubscribed from channel for facultyId="${entry.key}"');
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
              '   ⚠️  Failed to unsubscribe for facultyId="${entry.key}": $e');
        }
      }
    }
    _templateChannels.clear();
    return super.close();
  }
}



//fine