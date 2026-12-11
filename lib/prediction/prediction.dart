import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../Keys constants.dart';
import 'prediction_api_config_repository.dart';

const String predictionApiPath = '/predict-mode';

enum PredictionMode {
  mode1WithPractical,
  mode2WithoutPractical,
  mode3Custom,
}

class PredictionModeConfig {
  final PredictionMode mode;
  final double attendanceWeight;
  final double sectionAttendanceWeight;
  final double assignmentsWeight;
  final double quizzesWeight;
  final double practicalWeight;
  final double midtermWeight;
  final double finalMax;

  const PredictionModeConfig({
    required this.mode,
    required this.attendanceWeight,
    this.sectionAttendanceWeight = 0,
    required this.assignmentsWeight,
    required this.quizzesWeight,
    required this.practicalWeight,
    required this.midtermWeight,
    required this.finalMax,
  });

  double get combinedAttendanceWeight =>
      attendanceWeight + sectionAttendanceWeight;

  double get totalWeight =>
      attendanceWeight +
          sectionAttendanceWeight +
          assignmentsWeight +
          quizzesWeight +
          practicalWeight +
          midtermWeight;

  PredictionModeConfig copyWith({
    PredictionMode? mode,
    double? attendanceWeight,
    double? sectionAttendanceWeight,
    double? assignmentsWeight,
    double? quizzesWeight,
    double? practicalWeight,
    double? midtermWeight,
    double? finalMax,
  }) {
    return PredictionModeConfig(
      mode: mode ?? this.mode,
      attendanceWeight: attendanceWeight ?? this.attendanceWeight,
      sectionAttendanceWeight:
      sectionAttendanceWeight ?? this.sectionAttendanceWeight,
      assignmentsWeight: assignmentsWeight ?? this.assignmentsWeight,
      quizzesWeight: quizzesWeight ?? this.quizzesWeight,
      practicalWeight: practicalWeight ?? this.practicalWeight,
      midtermWeight: midtermWeight ?? this.midtermWeight,
      finalMax: finalMax ?? this.finalMax,
    );
  }

  Map<String, dynamic> toJson() => {
    'mode': _modeToString(mode),
    'attendanceWeight': attendanceWeight,
    'sectionAttendanceWeight': sectionAttendanceWeight,
    'assignmentsWeight': assignmentsWeight,
    'quizzesWeight': quizzesWeight,
    'practicalWeight': practicalWeight,
    'midtermWeight': midtermWeight,
    'finalMax': finalMax,
  };

  factory PredictionModeConfig.fromJson(Map<String, dynamic> json) {
    return PredictionModeConfig(
      mode: _modeFromString(json['mode'] as String?),
      attendanceWeight: (json['attendanceWeight'] as num?)?.toDouble() ?? 0,
      sectionAttendanceWeight:
      (json['sectionAttendanceWeight'] as num?)?.toDouble() ?? 0,
      assignmentsWeight: (json['assignmentsWeight'] as num).toDouble(),
      quizzesWeight: (json['quizzesWeight'] as num).toDouble(),
      practicalWeight: (json['practicalWeight'] as num).toDouble(),
      midtermWeight: (json['midtermWeight'] as num).toDouble(),
      finalMax: (json['finalMax'] as num).toDouble(),
    );
  }

  static String _modeToString(PredictionMode mode) {
    switch (mode) {
      case PredictionMode.mode1WithPractical:
        return 'mode1';
      case PredictionMode.mode2WithoutPractical:
        return 'mode2';
      case PredictionMode.mode3Custom:
        return 'mode3';
    }
  }

  static PredictionMode _modeFromString(String? value) {
    switch (value) {
      case 'mode1':
        return PredictionMode.mode1WithPractical;
      case 'mode2':
        return PredictionMode.mode2WithoutPractical;
      case 'mode3':
        return PredictionMode.mode3Custom;
      default:
        if (kDebugMode) {
          debugPrint(
              '⚠️ [PredictionModeConfig._modeFromString] Unknown mode string "$value" — defaulting to mode1WithPractical');
        }
        return PredictionMode.mode1WithPractical;
    }
  }

  @override
  String toString() =>
      'PredictionModeConfig(mode:${_modeToString(mode)}, '
          'att:$attendanceWeight, sectionAtt:$sectionAttendanceWeight, '
          'asg:$assignmentsWeight, qz:$quizzesWeight, '
          'prac:$practicalWeight, mid:$midtermWeight, '
          'finalMax:$finalMax, totalWeight:$totalWeight)';
}

class PredictionResult {
  final double predictedExamScore;
  final double maxExamScore;
  final double currentTotal;
  final double maxCurrent;
  final double predictedCoursePercentage;

  const PredictionResult({
    required this.predictedExamScore,
    required this.maxExamScore,
    required this.currentTotal,
    required this.maxCurrent,
    required this.predictedCoursePercentage,
  });

  @override
  String toString() =>
      'PredictionResult(examScore:$predictedExamScore/$maxExamScore, '
          'currentTotal:$currentTotal/$maxCurrent, '
          'coursePercent:${predictedCoursePercentage.toStringAsFixed(2)}%)';
}

class CoursePredictionSettings {
  final String courseId;
  final PredictionMode mode;
  final PredictionModeConfig? customConfig;

  const CoursePredictionSettings({
    required this.courseId,
    required this.mode,
    this.customConfig,
  });

  CoursePredictionSettings copyWith({
    PredictionMode? mode,
    PredictionModeConfig? customConfig,
  }) {
    return CoursePredictionSettings(
      courseId: courseId,
      mode: mode ?? this.mode,
      customConfig: customConfig ?? this.customConfig,
    );
  }

  Map<String, dynamic> toJson() => {
    'courseId': courseId,
    'mode': PredictionModeConfig._modeToString(mode),
    'customConfig': customConfig?.toJson(),
  };

  factory CoursePredictionSettings.fromJson(Map<String, dynamic> json) {
    return CoursePredictionSettings(
      courseId: json['courseId'] as String,
      mode: PredictionModeConfig._modeFromString(json['mode'] as String?),
      customConfig: json['customConfig'] != null
          ? PredictionModeConfig.fromJson(
        json['customConfig'] as Map<String, dynamic>,
      )
          : null,
    );
  }
}

class PredictionService {
  final String baseUrl;
  final PredictionApiConfigRepository? apiConfigRepository;

  const PredictionService({
    this.baseUrl = predictionApiBaseUrl,
    this.apiConfigRepository,
  });

  // ─── URL resolution ────────────────────────────────────────────────────────

  String _sanitizeBaseUrl(String value) {
    var normalized = value.trim().replaceAll('"', '').replaceAll("'", '');
    if (normalized.startsWith('httpss://')) {
      normalized = normalized.replaceFirst('httpss://', 'https://');
    }
    return normalized;
  }

  Future<String> _resolveBaseUrl() async {
    final defaultBase = _sanitizeBaseUrl(baseUrl);
    if (apiConfigRepository != null) {
      final saved = await apiConfigRepository!.getBaseUrl();
      if (kDebugMode) {
        debugPrint('🌐 [_resolveBaseUrl] savedUrl from repo: "$saved"');
      }
      if (saved != null) {
        try {
          final sanitizedSaved = _sanitizeBaseUrl(saved);
          final savedUri = Uri.parse(sanitizedSaved);
          final defaultUri = Uri.parse(defaultBase);
          final savedHost = savedUri.host.toLowerCase();
          final defaultHost = defaultUri.host.toLowerCase();
          final isSavedNgrok = savedHost.contains('ngrok-free.app');
          final isDefaultNgrok = defaultHost.contains('ngrok-free.app');

          if (isSavedNgrok && isDefaultNgrok && savedHost != defaultHost) {
            if (kDebugMode) {
              debugPrint('⚠️ [_resolveBaseUrl] Stale ngrok URL: saved="$savedHost" != default="$defaultHost" — falling back to default.');
            }
          } else {
            if (kDebugMode) {
              debugPrint('✅ [_resolveBaseUrl] Using saved URL: "$sanitizedSaved"');
            }
            return sanitizedSaved;
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('❌ [_resolveBaseUrl] Failed to parse saved URL "$saved": $e — falling back to default.');
          }
        }
      } else {
        if (kDebugMode) {
          debugPrint('ℹ️ [_resolveBaseUrl] No saved URL.');
        }
      }
    } else {
      if (kDebugMode) {
        debugPrint('ℹ️ [_resolveBaseUrl] No apiConfigRepository — using compiled default: "$defaultBase"');
      }
    }
    if (defaultBase.isEmpty) {
      throw StateError(
        'Prediction API URL is missing. Configure PREDICTION_API_BASE_URL '
        'or save a URL in PredictionApiConfigRepository.',
      );
    }
    return defaultBase;
  }

  Map<String, String> _headers() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'ngrok-skip-browser-warning': 'true',
    };
    if (predictionApiBearerToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $predictionApiBearerToken';
    }
    return headers;
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  double _toDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (kDebugMode) {
      debugPrint(
          '⚠️ [_toDouble] Unexpected type ${value.runtimeType} for "$value" — returning 0.0');
    }
    return 0.0;
  }

  double toPercentage(double score, double maxScore) {
    if (maxScore == 0) {
      if (kDebugMode) {
        debugPrint('⚠️ [toPercentage] maxScore=0 — divide-by-zero avoided, returning 0.0');
      }
      return 0.0;
    }
    return (score / maxScore) * 100;
  }

  // ─── predictFinalGrade ─────────────────────────────────────────────────────

  /// [combinedAttendanceScore] must be pre-combined (0–10 scale).
  /// Do NOT pass raw lecture attendance (0–7) here.
  Future<double?> predictFinalGrade({
    required double combinedAttendanceScore,
    required double assignmentsScore,
    required double quizzesScore,
    required double practicalScore,
    required double midtermScore,
    PredictionMode mode = PredictionMode.mode1WithPractical,
    PredictionModeConfig? config,
    String? facultyId,
    bool? hasLab,
  }) async {
    if (kDebugMode) {
      debugPrint('\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      debugPrint('📊 [predictFinalGrade] START');
      debugPrint('   mode                  : $mode  (int=${_modeToInt(mode)})');
      debugPrint('   combinedAttendance    : $combinedAttendanceScore');
      debugPrint('   assignments           : $assignmentsScore');
      debugPrint('   quizzes               : $quizzesScore');
      debugPrint('   practical             : $practicalScore');
      debugPrint('   midterm               : $midtermScore');
      debugPrint('   config                : $config');
      debugPrint('   facultyId             : $facultyId');
      debugPrint('   hasLab                : $hasLab');
      debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    }

    try {
      final base = await _resolveBaseUrl();
      final uri = Uri.parse('$base$predictionApiPath');

      final clampedAttendance  = combinedAttendanceScore.clamp(0.0, 10.0);
      final clampedAssignments = assignmentsScore.clamp(0.0, 5.0);
      final clampedQuizzes     = quizzesScore.clamp(0.0, 5.0);
      final clampedPractical   = practicalScore.clamp(0.0, 10.0);
      final clampedMidterm     = midtermScore.clamp(0.0, 20.0);

      if (kDebugMode) {
        // Highlight any values that were out of range before clamping.
        if (clampedAttendance != combinedAttendanceScore) {
          debugPrint('⚠️ [predictFinalGrade] attendance clamped $combinedAttendanceScore → $clampedAttendance');
        }
        if (clampedAssignments != assignmentsScore) {
          debugPrint('⚠️ [predictFinalGrade] assignments clamped $assignmentsScore → $clampedAssignments');
        }
        if (clampedQuizzes != quizzesScore) {
          debugPrint('⚠️ [predictFinalGrade] quizzes clamped $quizzesScore → $clampedQuizzes');
        }
        if (clampedPractical != practicalScore) {
          debugPrint('⚠️ [predictFinalGrade] practical clamped $practicalScore → $clampedPractical');
        }
        if (clampedMidterm != midtermScore) {
          debugPrint('⚠️ [predictFinalGrade] midterm clamped $midtermScore → $clampedMidterm');
        }
      }

      final body = <String, dynamic>{
        'attendance': clampedAttendance,
        'assignments': clampedAssignments,
        'quizzes': clampedQuizzes,
        'practical': clampedPractical,
        'midterm': clampedMidterm,
        'mode': _modeToInt(mode),
      };

      if (config != null && mode == PredictionMode.mode3Custom) {
        final total = config.totalWeight;
        if (kDebugMode) {
          if (total <= 0) {
            debugPrint('❌ [predictFinalGrade] config.totalWeight=$total — weights_percent will be all zeros!');
          }
          debugPrint('   [predictFinalGrade] Mode3 custom config. totalWeight=$total');
        }
        final factor = total > 0 ? 100.0 / total : 0.0;
        final weightsPercent = <String, double>{
          'attendance': config.combinedAttendanceWeight * factor,
          'assignments': config.assignmentsWeight * factor,
          'quizzes': config.quizzesWeight * factor,
          'practical': config.practicalWeight * factor,
          'midterm': config.midtermWeight * factor,
        };
        body['weights_percent'] = weightsPercent;
        body['custom_max_final'] = config.finalMax;
        body['has_practical'] = mode != PredictionMode.mode2WithoutPractical;
        if (kDebugMode) {
          debugPrint('   [predictFinalGrade] weights_percent: $weightsPercent');
          debugPrint('   [predictFinalGrade] custom_max_final: ${config.finalMax}');
        }
      } else if (config == null &&
          mode == PredictionMode.mode3Custom &&
          facultyId != null &&
          hasLab != null) {
        body['faculty_id'] = facultyId;
        body['has_lab'] = hasLab;
        body['has_practical'] = hasLab;
        if (kDebugMode) {
          debugPrint('   [predictFinalGrade] Mode3 template-based: faculty_id=$facultyId, has_lab=$hasLab');
        }
      } else if (mode == PredictionMode.mode3Custom) {
        if (kDebugMode) {
          debugPrint('⚠️ [predictFinalGrade] Mode3 but config=null and facultyId/hasLab missing — backend may fall back to defaults.');
        }
      }

      if (kDebugMode) {
        debugPrint('📤 [predictFinalGrade] POST $uri');
        debugPrint('📤 [predictFinalGrade] body: ${jsonEncode(body)}');
      }

      final response =
          await http.post(uri, headers: _headers(), body: jsonEncode(body));

      if (kDebugMode) {
        debugPrint('📥 [predictFinalGrade] status: ${response.statusCode}');
        debugPrint('📥 [predictFinalGrade] body:   ${response.body}');
      }

      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('❌ [predictFinalGrade] Non-200 → null. Check backend logs for status ${response.statusCode}.');
        }
        return null;
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;

      if (json['success'] != true || json['data'] == null) {
        if (kDebugMode) {
          debugPrint('❌ [predictFinalGrade] success=${json['success']} or data=null. Full body: ${response.body}');
        }
        return null;
      }

      final data = json['data'] as Map<String, dynamic>;
      final value = data['predicted_final'];

      if (kDebugMode) {
        debugPrint('   [predictFinalGrade] predicted_final: "$value" (${value?.runtimeType})');
      }

      if (value is num) {
        if (kDebugMode) {
          debugPrint('✅ [predictFinalGrade] Result: ${value.toDouble()}');
        }
        return value.toDouble();
      }

      if (kDebugMode) {
        debugPrint('❌ [predictFinalGrade] predicted_final not a num (${value?.runtimeType}) → null');
      }
      return null;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [predictFinalGrade] Exception: $e\n$st');
      }
      return null;
    }
  }

  // ─── predictFromEvaluation ─────────────────────────────────────────────────

  Future<double?> predictFromEvaluation(
      Map<String, dynamic> evaluation, {
        bool? hasLab,
      }) async {
    if (kDebugMode) {
      debugPrint('\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      debugPrint('📊 [predictFromEvaluation] START');
      debugPrint('   hasLab (explicit) : $hasLab');
      debugPrint('   evaluation keys   : ${evaluation.keys.toList()}');
    }

    try {
      final labScore = _toDouble(evaluation['labscore']);
      final bool hasPractical = hasLab ?? (labScore > 0);

      if (kDebugMode) {
        debugPrint('   labscore raw      : ${evaluation['labscore']} → parsed: $labScore');
        if (hasLab == null) {
          debugPrint('⚠️ [predictFromEvaluation] hasLab not provided. '
              'Inferred from labScore>0: $hasPractical. '
              'A student with labScore=0 on a lab course will be misclassified as no-lab!');
        } else {
          debugPrint('   hasPractical      : $hasPractical  (from explicit hasLab)');
        }
        final resolvedMode = hasPractical
            ? PredictionMode.mode1WithPractical
            : PredictionMode.mode2WithoutPractical;
        debugPrint('   resolved mode     : $resolvedMode');
      }

      final mode = hasPractical
          ? PredictionMode.mode1WithPractical
          : PredictionMode.mode2WithoutPractical;

      final result = await predictCourseFromEvaluation(
        evaluation: evaluation,
        mode: mode,
        hasLab: hasPractical,
      );

      if (kDebugMode) {
        debugPrint('   predictedExamScore: ${result?.predictedExamScore}');
        debugPrint('✅ [predictFromEvaluation] END');
      }

      return result?.predictedExamScore;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [predictFromEvaluation] Exception: $e\n$st');
      }
      return null;
    }
  }

  // ─── predictCourseFromEvaluation ───────────────────────────────────────────

  Future<PredictionResult?> predictCourseFromEvaluation({
    required Map<String, dynamic> evaluation,
    required PredictionMode mode,
    PredictionModeConfig? config,
    String? facultyId,
    bool? hasLab,
  }) async {
    if (kDebugMode) {
      debugPrint('\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      debugPrint('📊 [predictCourseFromEvaluation] START');
      debugPrint('   mode       : $mode');
      debugPrint('   hasLab     : $hasLab');
      debugPrint('   facultyId  : $facultyId');
      debugPrint('   config     : $config');
      debugPrint('   evaluation : $evaluation');
      debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    }

    try {
      // ── Step 1: Parse raw evaluation fields ─────────────────────────────────
      final double lectureAttendanceRaw = _toDouble(evaluation['lecture_attendance']);
      final double sectionAttendanceRaw = _toDouble(evaluation['section_attendance']);
      final double assignmentsRaw       = _toDouble(evaluation['assignments']);
      final double quizzesRaw           = _toDouble(evaluation['quizzes']);
      final double midtermRaw           = _toDouble(evaluation['midterm']);
      final double labScoreRaw          = _toDouble(evaluation['labscore']);

      final double lectureAttendance = lectureAttendanceRaw.clamp(0.0, 7.0);
      final double sectionAttendance = sectionAttendanceRaw.clamp(0.0, 3.0);
      final double assignmentsVal    = assignmentsRaw.clamp(0.0, 5.0);
      final double quizzesVal        = quizzesRaw.clamp(0.0, 5.0);
      final double midterm           = midtermRaw.clamp(0.0, 20.0);
      final double labScore          = labScoreRaw.clamp(0.0, 10.0);

      if (kDebugMode) {
        debugPrint('\n── Step 1: Field extraction & clamping ──');
        debugPrint('   lecture_attendance : raw=$lectureAttendanceRaw → $lectureAttendance  (max 7)');
        debugPrint('   section_attendance : raw=$sectionAttendanceRaw → $sectionAttendance  (max 3)');
        debugPrint('   assignments        : raw=$assignmentsRaw       → $assignmentsVal     (max 5)');
        debugPrint('   quizzes            : raw=$quizzesRaw           → $quizzesVal         (max 5)');
        debugPrint('   midterm            : raw=$midtermRaw           → $midterm            (max 20)');
        debugPrint('   labscore           : raw=$labScoreRaw          → $labScore           (max 10)');

        // Null field warnings — each null silently becomes 0.0.
        for (final field in ['lecture_attendance', 'section_attendance', 'assignments', 'quizzes', 'midterm']) {
          if (evaluation[field] == null) {
            debugPrint('⚠️  "$field" is NULL in evaluation row — defaulting to 0.0');
          }
        }
        if (evaluation['labscore'] == null) {
          debugPrint('ℹ️  "labscore" is NULL — 0.0 (expected for no-lab courses)');
        }

        // Out-of-range warnings.
        if (lectureAttendance != lectureAttendanceRaw) {
          debugPrint('⚠️  lecture_attendance out of range ($lectureAttendanceRaw) — clamped to $lectureAttendance');
        }
        if (sectionAttendance != sectionAttendanceRaw) {
          debugPrint('⚠️  section_attendance out of range ($sectionAttendanceRaw) — clamped to $sectionAttendance');
        }
        if (assignmentsVal != assignmentsRaw) {
          debugPrint('⚠️  assignments out of range ($assignmentsRaw) — clamped to $assignmentsVal');
        }
        if (quizzesVal != quizzesRaw) {
          debugPrint('⚠️  quizzes out of range ($quizzesRaw) — clamped to $quizzesVal');
        }
        if (midterm != midtermRaw) {
          debugPrint('⚠️  midterm out of range ($midtermRaw) — clamped to $midterm');
        }
        if (labScore != labScoreRaw) {
          debugPrint('⚠️  labscore out of range ($labScoreRaw) — clamped to $labScore');
        }
      }

      // ── Step 2: Compute combined attendance ──────────────────────────────────
      double attendance;
      final hasLectureOrSection = evaluation['lecture_attendance'] != null ||
          evaluation['section_attendance'] != null;

      if (hasLectureOrSection) {
        final lectureContrib = (lectureAttendance / 7.0) * 7.5;
        final sectionContrib = (sectionAttendance / 3.0) * 2.5;
        attendance = (lectureContrib + sectionContrib).clamp(0.0, 10.0);
        if (kDebugMode) {
          debugPrint('\n── Step 2: Attendance (split columns) ──');
          debugPrint('   lecture contrib : ($lectureAttendance/7) × 7.5 = $lectureContrib');
          debugPrint('   section contrib : ($sectionAttendance/3) × 2.5 = $sectionContrib');
          debugPrint('   combined att    : $attendance  (clamped 0–10)');
        }
      } else {
        attendance = _toDouble(evaluation['attendance']).clamp(0.0, 10.0);
        if (kDebugMode) {
          debugPrint('\n── Step 2: Attendance (fallback precomputed column) ──');
          debugPrint('   attendance col raw : ${evaluation['attendance']} → $attendance');
          if (evaluation['attendance'] == null) {
            debugPrint('❌  "attendance" column is ALSO null — attendance will be 0.0! Check DB schema.');
          }
        }
      }

      // ── Step 3: Determine hasPractical ───────────────────────────────────────
      final bool hasPractical =
          mode != PredictionMode.mode2WithoutPractical && (hasLab ?? labScore > 0);
      final double practicalVal = hasPractical ? labScore : 0.0;

      if (kDebugMode) {
        debugPrint('\n── Step 3: Practical determination ──');
        debugPrint('   mode              : $mode');
        debugPrint('   hasLab (explicit) : $hasLab');
        debugPrint('   labScore          : $labScore');
        if (hasLab == null) {
          debugPrint('⚠️  hasLab not provided — inferred hasPractical from labScore>0=$hasPractical. '
              'Zero lab score on a lab course → incorrect Mode2 classification!');
        }
        debugPrint('   hasPractical      : $hasPractical');
        debugPrint('   practicalVal sent : $practicalVal');
      }

      // ── Step 4: Compute currentTotal ─────────────────────────────────────────
      double currentTotal;

      if (config != null && mode == PredictionMode.mode3Custom) {
        final total = config.totalWeight;
        if (kDebugMode) {
          debugPrint('\n── Step 4: currentTotal  (Mode3 custom weights) ──');
          debugPrint('   config            : $config');
          debugPrint('   config.totalWeight: $total');
          if (total <= 0) {
            debugPrint('❌  totalWeight=$total — all contributions will be 0! Check config values.');
          }
        }
        final factor = total > 0 ? 100.0 / total : 0.0;
        final attPct  = config.combinedAttendanceWeight * factor;
        final asgPct  = config.assignmentsWeight * factor;
        final qzPct   = config.quizzesWeight * factor;
        final pracPct = config.practicalWeight * factor;
        final midPct  = config.midtermWeight * factor;

        final attContrib  = (attendance / 10.0) * attPct;
        final asgContrib  = (assignmentsVal / 5.0) * asgPct;
        final qzContrib   = (quizzesVal / 5.0) * qzPct;
        final pracContrib = (practicalVal / 10.0) * pracPct;
        final midContrib  = (midterm / 20.0) * midPct;

        currentTotal = attContrib + asgContrib + qzContrib + pracContrib + midContrib;

        if (kDebugMode) {
          debugPrint('   normalization factor: $factor');
          debugPrint('   att  pct=$attPct%   → ($attendance/10) × $attPct = $attContrib');
          debugPrint('   asg  pct=$asgPct%   → ($assignmentsVal/5) × $asgPct = $asgContrib');
          debugPrint('   qz   pct=$qzPct%    → ($quizzesVal/5) × $qzPct = $qzContrib');
          debugPrint('   prac pct=$pracPct%  → ($practicalVal/10) × $pracPct = $pracContrib');
          debugPrint('   mid  pct=$midPct%   → ($midterm/20) × $midPct = $midContrib');
          debugPrint('   currentTotal (pre-clamp): $currentTotal');
        }
      } else {
        // Standard weights: midterm 40%, A+Q 20%, lecture 30%, section 10%.
        final midtermWeighted = (midterm / 20.0) * 40.0;
        final aqWeighted      = ((assignmentsVal + quizzesVal) / 10.0) * 20.0;
        final lectureWeighted = (lectureAttendance / 7.0) * 30.0;
        final sectionWeighted = (sectionAttendance / 3.0) * 10.0;
        currentTotal = midtermWeighted + aqWeighted + lectureWeighted + sectionWeighted;

        if (kDebugMode) {
          debugPrint('\n── Step 4: currentTotal (standard weights) ──');
          debugPrint('   midterm  (40%): ($midterm/20) × 40 = $midtermWeighted');
          debugPrint('   A+Q      (20%): (($assignmentsVal+$quizzesVal)/10) × 20 = $aqWeighted');
          debugPrint('   lecture  (30%): ($lectureAttendance/7) × 30 = $lectureWeighted');
          debugPrint('   section  (10%): ($sectionAttendance/3) × 10 = $sectionWeighted');
          debugPrint('   currentTotal (pre-clamp): $currentTotal');
        }
      }

      currentTotal = currentTotal.clamp(0.0, 100.0);
      const double maxCurrent = 100.0;

      if (kDebugMode) {
        debugPrint('   currentTotal (clamped): $currentTotal');
      }

      // ── Step 5: Resolve maxExam ──────────────────────────────────────────────
      double maxExam;
      if (mode == PredictionMode.mode2WithoutPractical) {
        maxExam = config?.finalMax ?? 60.0;
      } else {
        maxExam = config?.finalMax ?? 50.0;
      }

      if (kDebugMode) {
        debugPrint('\n── Step 5: maxExam ──');
        debugPrint('   mode    : $mode');
        debugPrint('   maxExam : $maxExam  '
            '(source: ${config != null ? "config.finalMax=${config.finalMax}" : "default"})');
      }

      // ── Step 6: Build POST body ──────────────────────────────────────────────
      final base = await _resolveBaseUrl();
      final uri = Uri.parse('$base$predictionApiPath');

      final body = <String, dynamic>{
        'attendance': attendance.clamp(0.0, 10.0),
        'assignments': assignmentsVal.clamp(0.0, 5.0),
        'quizzes': quizzesVal.clamp(0.0, 5.0),
        'practical': practicalVal.clamp(0.0, 10.0),
        'midterm': midterm.clamp(0.0, 20.0),
        'mode': _modeToInt(mode),
      };

      if (config != null && mode == PredictionMode.mode3Custom) {
        final total = config.totalWeight;
        final factor = total > 0 ? 100.0 / total : 0.0;
        final weightsPercent = <String, double>{
          'attendance': config.combinedAttendanceWeight * factor,
          'assignments': config.assignmentsWeight * factor,
          'quizzes': config.quizzesWeight * factor,
          'practical': config.practicalWeight * factor,
          'midterm': config.midtermWeight * factor,
        };
        body['weights_percent'] = weightsPercent;
        body['custom_max_final'] = config.finalMax;
        body['has_practical'] = hasPractical;
        maxExam = config.finalMax;

        if (kDebugMode) {
          debugPrint('\n── Step 6a: Mode3 custom additions to body ──');
          debugPrint('   weights_percent  : $weightsPercent');
          debugPrint('   custom_max_final : ${config.finalMax}');
          debugPrint('   has_practical    : $hasPractical');
          debugPrint('   maxExam updated  : $maxExam');
        }
      } else if (config == null &&
          mode == PredictionMode.mode3Custom &&
          facultyId != null &&
          hasLab != null) {
        body['faculty_id'] = facultyId;
        body['has_lab'] = hasLab;
        body['has_practical'] = hasLab;
        if (kDebugMode) {
          debugPrint('\n── Step 6b: Mode3 template-based additions ──');
          debugPrint('   faculty_id  : $facultyId');
          debugPrint('   has_lab     : $hasLab');
        }
      } else if (mode == PredictionMode.mode3Custom) {
        if (kDebugMode) {
          debugPrint('⚠️  Mode3 but no config and no facultyId/hasLab — backend may use defaults unexpectedly.');
        }
      }

      if (kDebugMode) {
        debugPrint('\n📤 [predictCourseFromEvaluation] POST $uri');
        debugPrint('📤 body: ${jsonEncode(body)}');
      }

      final response =
          await http.post(uri, headers: _headers(), body: jsonEncode(body));

      if (kDebugMode) {
        debugPrint('📥 [predictCourseFromEvaluation] status: ${response.statusCode}');
        debugPrint('📥 body: ${response.body}');
      }

      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('❌ [predictCourseFromEvaluation] HTTP ${response.statusCode} — returning null.');
        }
        return null;
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;

      if (json['success'] != true || json['data'] == null) {
        if (kDebugMode) {
          debugPrint('❌ [predictCourseFromEvaluation] success=${json['success']}, data=${json['data']}.');
          debugPrint('   Full response: ${response.body}');
        }
        return null;
      }

      final data = json['data'] as Map<String, dynamic>;

      // ── Step 7: Parse response ───────────────────────────────────────────────
      if (kDebugMode) {
        debugPrint('\n── Step 7: Parse backend response ──');
        debugPrint('   response data keys       : ${data.keys.toList()}');
        debugPrint('   predicted_final          : ${data['predicted_final']}  (${data['predicted_final']?.runtimeType})');
        debugPrint('   predicted_course_total   : ${data['predicted_course_total']}');
        debugPrint('   course_max               : ${data['course_max']}');
        if (data['predicted_course_total'] == null) {
          debugPrint('⚠️  predicted_course_total missing — client-side fallback formula will be used.');
        }
        if (data['course_max'] == null) {
          debugPrint('⚠️  course_max missing — defaulting to 100.0');
        }
      }

      final predictedValue = data['predicted_final'];
      if (predictedValue is! num) {
        if (kDebugMode) {
          debugPrint('❌ [predictCourseFromEvaluation] predicted_final is not a num (${predictedValue?.runtimeType}) — null.');
        }
        return null;
      }

      final double predictedExam = predictedValue.toDouble();
      final double? predictedCourseTotal =
      (data['predicted_course_total'] as num?)?.toDouble();
      final double courseMax =
          (data['course_max'] as num?)?.toDouble() ?? 100.0;

      // ── Step 8: Resolve course percentage ────────────────────────────────────
      double coursePercentage;

      if (predictedCourseTotal != null) {
        coursePercentage = predictedCourseTotal;
        if (kDebugMode) {
          debugPrint('\n── Step 8: coursePercentage from backend ──');
          debugPrint('   predictedCourseTotal : $predictedCourseTotal  (used directly)');
          debugPrint('   courseMax            : $courseMax  (informational)');
        }
      } else {
        final double courseworkShare = maxCurrent / (maxCurrent + maxExam);
        final double examShare = maxExam / (maxCurrent + maxExam);
        final double courseworkPart = currentTotal * courseworkShare;
        final double examPart = (predictedExam / maxExam) * 100.0 * examShare;
        coursePercentage = courseworkPart + examPart;

        if (kDebugMode) {
          debugPrint('\n── Step 8: coursePercentage (client-side fallback blend) ──');
          debugPrint('   maxCurrent       : $maxCurrent');
          debugPrint('   maxExam          : $maxExam');
          debugPrint('   courseworkShare  : $courseworkShare');
          debugPrint('   examShare        : $examShare');
          debugPrint('   courseworkPart   : $currentTotal × $courseworkShare = $courseworkPart');
          debugPrint('   examPart         : ($predictedExam/$maxExam) × 100 × $examShare = $examPart');
          debugPrint('   coursePercentage (pre-clamp): $coursePercentage');
        }
      }

      coursePercentage = coursePercentage.clamp(0.0, 100.0);

      // Floor guard: only in standard mode; skip for custom config to avoid
      // overriding the backend result with a potentially mismatched baseline.
      if (config == null && coursePercentage < currentTotal) {
        if (kDebugMode) {
          debugPrint('⚠️  Floor guard: coursePercentage=$coursePercentage < currentTotal=$currentTotal → lifting.');
        }
        coursePercentage = currentTotal;
      }

      final result = PredictionResult(
        predictedExamScore: predictedExam,
        maxExamScore: maxExam,
        currentTotal: currentTotal,
        maxCurrent: maxCurrent,
        predictedCoursePercentage: coursePercentage,
      );

      if (kDebugMode) {
        debugPrint('\n✅ [predictCourseFromEvaluation] Final result: $result');
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n');
      }

      return result;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [predictCourseFromEvaluation] Exception: $e\n$st');
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n');
      }
      return null;
    }
  }

  int _modeToInt(PredictionMode mode) {
    switch (mode) {
      case PredictionMode.mode1WithPractical:
        return 1;
      case PredictionMode.mode2WithoutPractical:
        return 2;
      case PredictionMode.mode3Custom:
        return 3;
    }
  }
}

// version 3