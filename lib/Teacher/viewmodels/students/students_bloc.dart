// students_bloc.dart

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../models/student_entity.dart';
import '../../services/usecases/get_students_usecase.dart';
import 'students_state.dart';

// students_bloc.dart

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../../../services/secure_storage_service.dart';
import '../../../services/storage_keys.dart';


// ─── Events ───────────────────────────────────────────────────────────────────

abstract class StudentsEvent {}

class LoadStudentsEvent extends StudentsEvent {
  final String? facultyId;
  final String? role;
  /// Pass the current connectivity state so the Bloc can choose between
  /// Supabase (online) and the local SQLite cache (offline).
  final bool isOnline;

  LoadStudentsEvent({
    this.facultyId,
    this.role,
    this.isOnline = true,
  });
}

class SearchStudentsEvent extends StudentsEvent {
  final String query;
  final String? facultyId;
  final String? role;

  SearchStudentsEvent(this.query, {this.facultyId, this.role});
}

class FilterStudentsEvent extends StudentsEvent {
  final String? level;   // expects "L1" / "L2" / "L3" / "L4" or null for all
  final String? status;
  final String? facultyId;
  final String? role;

  FilterStudentsEvent({
    this.level,
    this.status,
    this.facultyId,
    this.role,
  });
}

// ─── Bloc ─────────────────────────────────────────────────────────────────────

class StudentsBloc extends Bloc<StudentsEvent, StudentsState> {
  final GetStudentsUseCase getStudentsUseCase;

  /// Full unfiltered list kept in memory so search/filter work without
  /// re-querying Supabase (or SQLite) on every keystroke — works identically
  /// online and offline.
  List<StudentEntity> _allStudents = [];

  StudentsBloc(this.getStudentsUseCase) : super(StudentsInitial()) {
    on<LoadStudentsEvent>(_onLoadStudents);
    on<SearchStudentsEvent>(_onSearchStudents);
    on<FilterStudentsEvent>(_onFilterStudents);
  }

  // ── Load ────────────────────────────────────────────────────────────────────

  Future<void> _onLoadStudents(
      LoadStudentsEvent event,
      Emitter<StudentsState> emit,
      ) async {
    emit(StudentsLoading());

    // ── OFFLINE PATH ──────────────────────────────────────────────────────────
    if (!event.isOnline) {
      final cached = await OfflineStudentsService.getCachedStudents(
        facultyId: event.facultyId,
        role: event.role,
      );
      if (cached != null && cached.isNotEmpty) {
        _allStudents = cached;
        emit(StudentsLoaded(students: cached));
      } else {
        // Nothing cached yet — show empty list (screen shows helpful message)
        _allStudents = [];
        emit(StudentsLoaded(students: const []));
      }
      return;
    }

    // ── ONLINE PATH ───────────────────────────────────────────────────────────
    try {
      final students = await getStudentsUseCase.execute(
        facultyId: event.facultyId,
        role: event.role,
      );
      if (students.isEmpty) {
        final cached = await OfflineStudentsService.getCachedStudents(
          facultyId: event.facultyId,
          role: event.role,
        );
        if (cached != null && cached.isNotEmpty) {
          if (kDebugMode) {
            debugPrint(
              '⚠️ Online fetch returned empty list; preserving cached students (${cached.length}).',
            );
          }
          _allStudents = cached;
          emit(StudentsLoaded(students: cached));
          return;
        }
      }

      _allStudents = students;
      emit(StudentsLoaded(students: students));

      // Write to cache so the list is available next time the user is offline
      if (students.isNotEmpty) {
        await OfflineStudentsService.cacheStudents(
          facultyId: event.facultyId,
          role: event.role,
          students: students,
        );
      }
    } catch (e) {
      // Network call failed — fall back to SQLite cache if available
      final cached = await OfflineStudentsService.getCachedStudents(
        facultyId: event.facultyId,
        role: event.role,
      );
      if (cached != null && cached.isNotEmpty) {
        _allStudents = cached;
        emit(StudentsLoaded(students: cached));
      } else {
        emit(StudentsError(message: e.toString()));
      }
    }
  }

  // ── Search ──────────────────────────────────────────────────────────────────

  Future<void> _onSearchStudents(
      SearchStudentsEvent event,
      Emitter<StudentsState> emit,
      ) async {
    final query = event.query.trim().toLowerCase();

    if (query.isEmpty) {
      emit(StudentsLoaded(students: _allStudents));
      return;
    }

    final filtered = _allStudents.where((s) {
      return s.studentId.toLowerCase().contains(query) ||
          s.email.toLowerCase().contains(query) ||
          s.fullName.toLowerCase().contains(query);
    }).toList();

    emit(StudentsLoaded(students: filtered));
  }

  // ── Filter ──────────────────────────────────────────────────────────────────

  Future<void> _onFilterStudents(
      FilterStudentsEvent event,
      Emitter<StudentsState> emit,
      ) async {
    if (event.level == null && event.status == null) {
      emit(StudentsLoaded(students: _allStudents));
      return;
    }

    final filtered = _allStudents.where((s) {
      // level filter: compare against academicLevelString ("L1", "L2", …)
      final matchesLevel =
          event.level == null || s.academicLevelString == event.level;
      // status has no field on StudentEntity — reserved for future use
      // so when a status filter is passed we keep all students for now
      return matchesLevel;
    }).toList();

    emit(StudentsLoaded(students: filtered));
  }
}

// ─── OfflineStudentsService ───────────────────────────────────────────────────

/// Manages SQLite caching of [StudentEntity] lists for offline use.
///
/// Uses its own dedicated DB (`students_offline.db`) — independent from the
/// attendance and grade offline databases.
class OfflineStudentsService {
  static const _dbName = 'students_offline.db';
  static const _dbVersion = 1;
  static const _table = 'cached_students';

  static Database? _database;

  static Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    final dbKey =
        await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyGeneralLocal);
    if (await _isLegacyPlainSqlite(path)) {
      await deleteDatabase(path);
    }

    Future<Database> openEncrypted() {
      return openDatabase(
        path,
        password: dbKey,
        version: _dbVersion,
        onCreate: (db, _) async {
          await db.execute('''
          CREATE TABLE $_table (
            id           INTEGER PRIMARY KEY AUTOINCREMENT,
            faculty_id   TEXT    NOT NULL DEFAULT '',
            role         TEXT    NOT NULL DEFAULT '',
            student_data TEXT    NOT NULL,
            cached_at    TEXT    NOT NULL
          )
        ''');
          // Fast lookups by faculty + role
          await db.execute(
            'CREATE INDEX idx_faculty_role ON $_table (faculty_id, role)',
          );
        },
      );
    }

    try {
      return await openEncrypted();
    } catch (_) {
      await deleteDatabase(path);
      return openEncrypted();
    }
  }

  static Future<bool> _isLegacyPlainSqlite(String dbPath) async {
    try {
      final file = File(dbPath);
      if (!await file.exists()) return false;
      final header = await file.openRead(0, 16).fold<List<int>>(
            <int>[],
            (acc, chunk) => acc..addAll(chunk),
          );
      if (header.length < 16) return false;
      final signature = utf8.decode(header, allowMalformed: true);
      return signature.startsWith('SQLite format 3');
    } catch (_) {
      return false;
    }
  }

  // ── Write ──────────────────────────────────────────────────────────────────

  static Future<void> cacheStudents({
    required String? facultyId,
    required String? role,
    required List<StudentEntity> students,
  }) async {
    try {
      final db = await database;
      final fid = facultyId ?? '';
      final r = role ?? '';
      final batch = db.batch();

      // Replace stale cache for this faculty/role combination
      batch.delete(
        _table,
        where: 'faculty_id = ? AND role = ?',
        whereArgs: [fid, r],
      );

      final now = DateTime.now().toIso8601String();
      for (final student in students) {
        batch.insert(_table, {
          'faculty_id': fid,
          'role': r,
          'student_data': jsonEncode(student.toJson()),
          'cached_at': now,
        });
      }

      await batch.commit(noResult: true);
      debugPrint('📦 Cached ${students.length} students for $fid ($r)');
    } catch (e) {
      debugPrint('⚠️ Failed to cache students: $e');
    }
  }

  // ── Read ───────────────────────────────────────────────────────────────────

  static Future<List<StudentEntity>?> getCachedStudents({
    required String? facultyId,
    required String? role,
  }) async {
    try {
      final db = await database;
      final fid = facultyId ?? '';
      final r = role ?? '';

      final maps = await db.query(
        _table,
        where: 'faculty_id = ? AND role = ?',
        whereArgs: [fid, r],
        orderBy: 'id ASC',
      );

      if (maps.isEmpty) return null;

      return maps.map((m) {
        final json =
        jsonDecode(m['student_data'] as String) as Map<String, dynamic>;
        return StudentEntity.fromJson(json);
      }).toList();
    } catch (e) {
      debugPrint('⚠️ Error reading cached students: $e');
      return null;
    }
  }

  // ── Invalidate ─────────────────────────────────────────────────────────────

  static Future<void> clearCache({
    required String? facultyId,
    required String? role,
  }) async {
    final db = await database;
    await db.delete(
      _table,
      where: 'faculty_id = ? AND role = ?',
      whereArgs: [facultyId ?? '', role ?? ''],
    );
  }
}
// Events