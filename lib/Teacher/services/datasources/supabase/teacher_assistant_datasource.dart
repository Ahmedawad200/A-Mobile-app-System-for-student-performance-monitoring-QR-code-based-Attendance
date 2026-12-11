import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../services/app_storage_service.dart';
import '../../../models/teacher_assistant.dart';

/// Data source for Teacher Assistant operations with offline support.
///
/// Caches results directly via [AppStorageService] using inline string keys.
class TeacherAssistantDataSource {
  final _supabase = Supabase.instance.client;

  // ─────────────────────────────────────────────────────────────────────────
  // CACHE KEYS
  // ─────────────────────────────────────────────────────────────────────────

  static const String _allTAsKey = 'teacher_all_tas';
  static String _depKey(String depCode) => 'teacher_tas_dep_$depCode';
  static String _courseKey(String courseCode) => 'teacher_tas_course_$courseCode';

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _save(String key, List<Map<String, dynamic>> data) async {
    try {
      await AppStorageService.setString(key, jsonEncode(data));
      if (kDebugMode) debugPrint('✅ TA cache saved: $key (${data.length})');
    } catch (e) {
      if (kDebugMode) debugPrint('❌ TA cache write error [$key]: $e');
    }
  }

  Future<List<Map<String, dynamic>>> _load(String key) async {
    try {
      final s = await AppStorageService.getString(key);
      if (s == null || s.isEmpty) return [];
      return (jsonDecode(s) as List<dynamic>).cast<Map<String, dynamic>>();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ TA cache read error [$key]: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ALL TAs
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<TeacherAssistant>> getAllTeacherAssistants() async {
    try {
      final response =
      await _supabase.from('ta').select('*').order('tasnn');

      final list = List<Map<String, dynamic>>.from(response as List);
      await _save(_allTAsKey, list);

      return list.map((e) => TeacherAssistant.fromJson(e)).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('getAllTeacherAssistants error: $e');
      rethrow;
    }
  }

  Future<List<TeacherAssistant>> getCachedAllTAs() async {
    final raw = await _load(_allTAsKey);
    return raw.map((e) => TeacherAssistant.fromJson(e)).toList();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SEARCH
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<TeacherAssistant>> searchTeacherAssistants(String query) async {
    try {
      final q = query.toLowerCase();
      final response = await _supabase
          .from('ta')
          .select('*')
          .or('fullname.ilike.%$q%,email.ilike.%$q%')
          .order('tasnn');

      return (response as List<dynamic>)
          .map((e) => TeacherAssistant.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('searchTeacherAssistants error: $e');
      rethrow;
    }
  }

  /// Filter an already-loaded list locally by name or email (used when offline).
  List<TeacherAssistant> filterLocally(
      List<TeacherAssistant> tas, String query) {
    final q = query.toLowerCase();
    return tas
        .where((ta) =>
    ta.fullName.toLowerCase().contains(q) ||
        ta.email.toLowerCase().contains(q))
        .toList();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BY DEPARTMENT
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<TeacherAssistant>> getTeacherAssistantsByDepartment(
      String depCode) async {
    try {
      final response = await _supabase
          .from('ta')
          .select('*')
          .eq('depcode', depCode)
          .order('tasnn');

      final list = List<Map<String, dynamic>>.from(response as List);
      await _save(_depKey(depCode), list);

      return list.map((e) => TeacherAssistant.fromJson(e)).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('getTeacherAssistantsByDepartment error: $e');
      rethrow;
    }
  }

  Future<List<TeacherAssistant>> getCachedTAsByDepartment(
      String depCode) async {
    final raw = await _load(_depKey(depCode));
    return raw.map((e) => TeacherAssistant.fromJson(e)).toList();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BY COURSE
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<TeacherAssistant>> getTeacherAssistantsByCourse(
      String courseCode) async {
    try {
      final response = await _supabase
          .from('courseta')
          .select('ta(*)')
          .eq('coursecode', courseCode);

      final list = (response as List<dynamic>)
          .map((e) => e['ta'] as Map<String, dynamic>)
          .toList();

      await _save(_courseKey(courseCode), list);

      return list.map((e) => TeacherAssistant.fromJson(e)).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('getTeacherAssistantsByCourse error: $e');
      rethrow;
    }
  }

  Future<List<TeacherAssistant>> getCachedTAsByCourse(
      String courseCode) async {
    final raw = await _load(_courseKey(courseCode));
    return raw.map((e) => TeacherAssistant.fromJson(e)).toList();
  }
}