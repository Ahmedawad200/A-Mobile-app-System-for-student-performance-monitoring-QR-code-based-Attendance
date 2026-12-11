import 'dart:convert';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/teacher_assistant.dart';
import '../../services/datasources/supabase/teacher_assistant_datasource.dart';
import 'teacher_assistant_state.dart';

class TeacherAssistantCubit extends Cubit<TeacherAssistantState> {
  final TeacherAssistantDataSource _dataSource;

  TeacherAssistantCubit(this._dataSource) : super(TeacherAssistantInitial());

  // ─── Cache Helpers ────────────────────────────────────────────────

  Future<void> _saveCache(String key, List<TeacherAssistant> tas) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(tas.map((t) => t.toJson()).toList());
      await prefs.setString(key, encoded);
    } catch (_) {}
  }

  Future<List<TeacherAssistant>?> _loadCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return null;
      final List decoded = jsonDecode(raw);
      return decoded.map((e) => TeacherAssistant.fromJson(e)).toList();
    } catch (_) {
      return null;
    }
  }

  // ─── Core Load Logic ──────────────────────────────────────────────

  Future<void> _load({
    required String cacheKey,
    required Future<List<TeacherAssistant>> Function() fetcher,
  }) async {
    emit(TeacherAssistantLoading());
    try {
      final tas = await fetcher();
      await _saveCache(cacheKey, tas);
      emit(TeacherAssistantLoaded(tas));
    } catch (e) {
      final cached = await _loadCache(cacheKey);
      if (cached != null) {
        emit(TeacherAssistantLoaded(cached, isOffline: true));
      } else {
        emit(TeacherAssistantError(e.toString()));
      }
    }
  }

  // ─── Public Methods ───────────────────────────────────────────────

  Future<void> loadAllTeacherAssistants() async {
    await _load(
      cacheKey: 'ta_all',
      fetcher: () => _dataSource.getAllTeacherAssistants(),
    );
  }

  Future<void> loadTeacherAssistantsByDepartment(String depCode) async {
    await _load(
      cacheKey: 'ta_dep_$depCode',
      fetcher: () => _dataSource.getTeacherAssistantsByDepartment(depCode),
    );
  }

  Future<void> loadTeacherAssistantsByCourse(String courseCode) async {
    await _load(
      cacheKey: 'ta_course_$courseCode',
      fetcher: () => _dataSource.getTeacherAssistantsByCourse(courseCode),
    );
  }

  Future<void> searchTeacherAssistants(String query) async {
    if (query.isEmpty) {
      loadAllTeacherAssistants();
      return;
    }
    emit(TeacherAssistantLoading());
    try {
      final tas = await _dataSource.searchTeacherAssistants(query);
      emit(TeacherAssistantLoaded(tas));
    } catch (e) {
      emit(TeacherAssistantError(e.toString()));
    }
  }
}