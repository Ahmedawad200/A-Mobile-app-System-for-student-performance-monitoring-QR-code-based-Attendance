import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/secure_storage_service.dart';

/// Repository for fetching course metadata relevant to prediction modes.
class PredictionCourseRepository {
  final SupabaseClient _supabase;

  PredictionCourseRepository({SupabaseClient? client})
      : _supabase = client ?? Supabase.instance.client;

  // ─── hasPracticalForLectureOffering ────────────────────────────────────────

  /// Returns true if the lecture offering has a practical / lab component.
  ///
  /// Handles both bool and string representations of the `haslab` column.
  Future<bool> hasPracticalForLectureOffering(String lectureOfferingId) async {
    if (kDebugMode) {
      debugPrint('── [hasPracticalForLectureOffering] lectureOfferingId="$lectureOfferingId"');
    }
    try {
      final response = await _supabase
          .from('lecturecourseoffering')
          .select('course(haslab)')
          .eq('lectureofferingid', lectureOfferingId)
          .maybeSingle();

      if (kDebugMode) {
        debugPrint('   [hasPracticalForLectureOffering] raw response: $response');
      }

      if (response == null) {
        if (kDebugMode) {
          debugPrint('⚠️  [hasPracticalForLectureOffering] No row found for id="$lectureOfferingId" — returning false.');
        }
        return false;
      }

      final course = response['course'] as Map<String, dynamic>?;
      final rawHasLab = course?['haslab'];

      if (kDebugMode) {
        debugPrint('   [hasPracticalForLectureOffering] course["haslab"] = "$rawHasLab" (${rawHasLab?.runtimeType})');
      }

      final result = _parseHasLab(rawHasLab);

      if (kDebugMode) {
        debugPrint('✅ [hasPracticalForLectureOffering] parsed → $result');
      }

      return result;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [hasPracticalForLectureOffering] Exception: $e\n$st');
      }
      return false;
    }
  }

  /// Parses `haslab` regardless of whether it arrives as a bool or a string.
  ///
  /// Truthy values: `true` (bool), `"YES"`, `"yes"`, `"true"`, `"1"`.
  static bool _parseHasLab(dynamic raw) {
    if (raw == null) {
      if (kDebugMode) {
        debugPrint('⚠️  [_parseHasLab] haslab is null — returning false. Check DB column.');
      }
      return false;
    }
    if (raw is bool) {
      if (kDebugMode) {
        debugPrint('   [_parseHasLab] haslab is bool: $raw');
      }
      return raw;
    }
    if (raw is String) {
      final upper = raw.trim().toUpperCase();
      final result = upper == 'YES' || upper == 'TRUE' || upper == '1';
      if (kDebugMode) {
        debugPrint('   [_parseHasLab] haslab is String: "$raw" → upper="$upper" → $result');
        if (!result && upper != 'NO' && upper != 'FALSE' && upper != '0') {
          debugPrint('⚠️  [_parseHasLab] Unrecognised haslab string value "$raw" — treating as false.');
        }
      }
      return result;
    }
    if (kDebugMode) {
      debugPrint('⚠️  [_parseHasLab] Unexpected haslab type ${raw.runtimeType} value="$raw" — returning false.');
    }
    return false;
  }

  // ─── getCoursesForUser ─────────────────────────────────────────────────────

  /// Returns courses for a faculty member or TA with basic metadata.
  ///
  /// Each map contains at minimum: lectureofferingid / sectionofferingid,
  /// coursecode, coursename, haslab (raw value — use [_parseHasLab]).
  Future<List<Map<String, dynamic>>> getCoursesForUser(
      String userSnn,
      String role,
      ) async {
    if (kDebugMode) {
      debugPrint('\n── [getCoursesForUser] userSnn="$userSnn", role="$role"');
    }
    if (role == 'teacher_assistant') {
      return _getTaCourses(userSnn);
    } else {
      return _getFacultyCourses(userSnn);
    }
  }

  Future<List<Map<String, dynamic>>> _getFacultyCourses(
      String facultyId) async {
    if (kDebugMode) {
      debugPrint('── [_getFacultyCourses] facultyId="$facultyId"');
    }
    try {
      final response = await _supabase.from('lecturecourseoffering').select('''
            lectureofferingid,
            coursecode,
            course(coursecode, coursename, haslab)
          ''').eq('facultysnn', facultyId);

      if (kDebugMode) {
        debugPrint('   [_getFacultyCourses] raw response count: ${(response as List).length}');
        for (final row in response) {
          final course = (row)['course'];
          final haslab = (course as Map<String, dynamic>?)?['haslab'];
          debugPrint('   → lectureofferingid="${row['lectureofferingid']}", '
              'coursecode="${row['coursecode']}", haslab="$haslab" (${haslab?.runtimeType})');
        }
      }

      return List<Map<String, dynamic>>.from(response as List);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [_getFacultyCourses] Exception: $e\n$st');
      }
      return const [];
    }
  }

  /// Fetches TA courses and flattens each nested `sectioncourseoffering` map
  /// to the top level so callers receive the same shape as faculty courses.
  Future<List<Map<String, dynamic>>> _getTaCourses(String taId) async {
    if (kDebugMode) {
      debugPrint('── [_getTaCourses] taId="$taId"');
    }
    try {
      final response = await _supabase.from('sectionta').select('''
            sectionofferingid,
            sectioncourseoffering(
              sectionofferingid,
              coursecode,
              course(coursecode, coursename, haslab)
            )
          ''').eq('tasnn', taId);

      if (kDebugMode) {
        debugPrint('   [_getTaCourses] raw response count: ${(response as List).length}');
        for (final row in response) {
          debugPrint('   → outer sectionofferingid="${(row as Map)['sectionofferingid']}", '
              'sectioncourseoffering=${row['sectioncourseoffering']}');
        }
      }

      // Flatten: promote each sectioncourseoffering map to the top level.
      final List<Map<String, dynamic>> result = [];
      for (final row in response as List) {
        final inner = (row as Map<String, dynamic>)['sectioncourseoffering'];
        if (inner is Map<String, dynamic>) {
          final course = inner['course'] as Map<String, dynamic>?;
          final haslab = course?['haslab'];
          if (kDebugMode) {
            debugPrint('   ✅ Flattened: sectionofferingid="${inner['sectionofferingid']}", '
                'coursecode="${inner['coursecode']}", haslab="$haslab" (${haslab?.runtimeType})');
          }
          result.add(inner);
        } else if (inner is Map) {
          final flat = Map<String, dynamic>.from(inner);
          if (kDebugMode) {
            debugPrint('   ✅ Flattened (cast): $flat');
          }
          result.add(flat);
        } else {
          if (kDebugMode) {
            debugPrint('⚠️  [_getTaCourses] sectioncourseoffering is null or unexpected type '
                '(${inner?.runtimeType}) for row: $row — skipping.');
          }
        }
      }

      if (kDebugMode) {
        debugPrint('✅ [_getTaCourses] Returning ${result.length} flattened course(s).');
      }
      return result;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [_getTaCourses] Exception: $e\n$st');
      }
      return const [];
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────


/// Persists the Prediction API base URL so the doctor can update it in
/// settings and all prediction calls pick it up without a restart.
class PredictionApiConfigRepository {
  static const String _baseUrlKey = 'prediction_api_base_url';
  static const List<String> _allowedProdHosts = [
    'onrender.com',
    'pythonanywhere.com',
    'supabase.co',
  ];

  Future<String?> getBaseUrl() async {
    final url = await SecureStorageService.getString(_baseUrlKey);
    final trimmed = url?.trim();
    if (kDebugMode) {
      if (trimmed == null || trimmed.isEmpty) {
        debugPrint('ℹ️  [PredictionApiConfigRepository.getBaseUrl] No saved URL — caller will use default.');
      } else {
        debugPrint('   [PredictionApiConfigRepository.getBaseUrl] Returning saved URL: "$trimmed"');
      }
    }
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  Future<void> setBaseUrl(String url) async {
    final trimmed = url.trim();
    _validateUrl(trimmed);
    if (kDebugMode) {
      debugPrint('── [PredictionApiConfigRepository.setBaseUrl] Saving URL: "$trimmed"');
    }
    await SecureStorageService.setString(_baseUrlKey, trimmed);
    if (kDebugMode) {
      debugPrint('✅ [PredictionApiConfigRepository.setBaseUrl] Saved.');
    }
  }

  Future<void> clearBaseUrl() async {
    if (kDebugMode) {
      debugPrint('── [PredictionApiConfigRepository.clearBaseUrl] Clearing saved URL.');
    }
    await SecureStorageService.remove(_baseUrlKey);
    if (kDebugMode) {
      debugPrint('✅ [PredictionApiConfigRepository.clearBaseUrl] Cleared — app will use compiled default.');
    }
  }

  void _validateUrl(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) {
      throw const FormatException('Invalid prediction API URL');
    }

    if (kReleaseMode) {
      final secureScheme = uri.scheme == 'https';
      final trustedHost = _allowedProdHosts.any((suffix) => uri.host.endsWith(suffix));
      if (!secureScheme || !trustedHost) {
        throw const FormatException(
          'Production URL must be HTTPS and hosted on an approved domain',
        );
      }
    }
  }
}