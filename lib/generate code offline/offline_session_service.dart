import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../services/secure_storage_service.dart';
import '../services/storage_keys.dart';

class OfflineSessionService {
  static const String _dbName = 'offline_attendance.db';
  static Database? _database;

  /// Get database instance
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Initialize local database
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    final dbKey =
        await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyOfflineSession);
    Future<Database> openEncrypted() {
      return openDatabase(
        path,
        password: dbKey,
        version: 2,
        onCreate: (db, version) async {
        // Sessions table
        await db.execute('''
          CREATE TABLE sessions (
            id TEXT PRIMARY KEY,
            offering_id TEXT NOT NULL,
            course_title TEXT NOT NULL,
            course_code TEXT NOT NULL,
            duration_minutes INTEGER NOT NULL,
            start_time TEXT NOT NULL,
            end_time TEXT,
            is_synced INTEGER DEFAULT 0,
            created_at TEXT NOT NULL
          )
        ''');

        // Attendance records table
        await db.execute('''
          CREATE TABLE attendance (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            session_id TEXT NOT NULL,
            student_id TEXT NOT NULL,
            student_name TEXT,
            student_code TEXT,
            scan_time TEXT NOT NULL,
            status TEXT DEFAULT 'Present',
            is_synced INTEGER DEFAULT 0,
            FOREIGN KEY (session_id) REFERENCES sessions (id)
          )
        ''');
        await db.execute('''
          CREATE UNIQUE INDEX uq_attendance_session_student
          ON attendance(session_id, student_id)
        ''');

        // Index for faster queries
        await db.execute('''
          CREATE INDEX idx_session_id ON attendance(session_id)
        ''');

        await db.execute('''
          CREATE INDEX idx_is_synced ON sessions(is_synced)
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE UNIQUE INDEX IF NOT EXISTS uq_attendance_session_student
            ON attendance(session_id, student_id)
          ''');
        }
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

  /// Create an offline session with offering ID as session ID
  Future<String> createOfflineSession({
    required String offeringId,
    required String courseTitle,
    required String courseCode,
    required int durationMinutes,
  }) async {
    try {
      final db = await database;

      // Use offering ID as session ID for consistency
      final sessionId = offeringId;
      final startTime = DateTime.now();
      final endTime = startTime.add(Duration(minutes: durationMinutes));

      // Check if session already exists
      final existing = await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
      );

      if (existing.isNotEmpty) {
        if (kDebugMode) {
          debugPrint('⚠️ Session already exists: $sessionId, updating...');
        }
        // Update existing session
        await db.update(
          'sessions',
          {
            'course_title': courseTitle,
            'course_code': courseCode,
            'duration_minutes': durationMinutes,
            'start_time': startTime.toIso8601String(),
            'end_time': endTime.toIso8601String(),
            'is_synced': 0,
          },
          where: 'id = ?',
          whereArgs: [sessionId],
        );
      } else {
        // Insert new session
        await db.insert('sessions', {
          'id': sessionId,
          'offering_id': offeringId,
          'course_title': courseTitle,
          'course_code': courseCode,
          'duration_minutes': durationMinutes,
          'start_time': startTime.toIso8601String(),
          'end_time': endTime.toIso8601String(),
          'is_synced': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
      }

      if (kDebugMode) {
        debugPrint(
            '✅ Created/Updated offline session: $sessionId (offering: $offeringId)');
      }
      return sessionId;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error creating offline session: $e');
      }
      rethrow;
    }
  }

  /// Record attendance offline
  Future<void> recordAttendance({
    required String sessionId,
    required String studentId,
    String? studentName,
    String? studentCode,
  }) async {
    try {
      final db = await database;

      // Check if student already scanned
      final existing = await db.query(
        'attendance',
        where: 'session_id = ? AND student_id = ?',
        whereArgs: [sessionId, studentId],
      );

      if (existing.isNotEmpty) {
        if (kDebugMode) {
          debugPrint('⚠️ Student already scanned: $studentId');
        }
        return;
      }

      await db.insert('attendance', {
        'session_id': sessionId,
        'student_id': studentId,
        'student_name': studentName,
        'student_code': studentCode,
        'scan_time': DateTime.now().toIso8601String(),
        'status': 'Present',
        'is_synced': 0,
      });

      if (kDebugMode) {
        debugPrint(
            '✅ Recorded offline attendance for student: $studentId in session: $sessionId');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error recording offline attendance: $e');
      }
      rethrow;
    }
  }

  /// Get attendance list for a session.
  ///
  /// CHANGED: now rethrows on error instead of silently returning [].
  /// This lets [OfflineLiveAttendanceCubit] emit a proper error state
  /// rather than showing an empty list when the DB is broken.
  Future<List<Map<String, dynamic>>> getSessionAttendance(
      String sessionId) async {
    try {
      final db = await database;

      final results = await db.query(
        'attendance',
        where: 'session_id = ?',
        whereArgs: [sessionId],
        orderBy: 'scan_time DESC',
      );

      if (kDebugMode) {
        debugPrint(
            '📋 Retrieved ${results.length} attendance records for session: $sessionId');
      }

      return results
          .map((record) => {
        'studentId': record['student_id'],
        'studentName': record['student_name'],
        'studentCode': record['student_code'],
        'scanTime': DateTime.parse(record['scan_time'] as String),
        'status': record['status'],
      })
          .toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error getting session attendance: $e');
      }
      // CHANGED: rethrow so callers can emit error states properly
      rethrow;
    }
  }

  /// Get session info
  Future<Map<String, dynamic>?> getSessionInfo(String sessionId) async {
    try {
      final db = await database;

      final results = await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
      );

      if (results.isEmpty) return null;

      return results.first;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error getting session info: $e');
      }
      return null;
    }
  }

  /// Get all unsynced sessions
  Future<List<Map<String, dynamic>>> getUnsyncedSessions() async {
    try {
      final db = await database;

      return await db.query(
        'sessions',
        where: 'is_synced = ?',
        whereArgs: [0],
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error getting unsynced sessions: $e');
      }
      return [];
    }
  }

  /// Get all unsynced attendance records for a session
  Future<List<Map<String, dynamic>>> getUnsyncedAttendance(
      String sessionId) async {
    try {
      final db = await database;

      return await db.query(
        'attendance',
        where: 'session_id = ? AND is_synced = ?',
        whereArgs: [sessionId, 0],
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error getting unsynced attendance: $e');
      }
      return [];
    }
  }

  /// Sync offline session to server
  Future<bool> syncSession(
      String sessionId, {
        required Future<void> Function(String sessionId, List<Map<String, dynamic>>)
        uploadAttendance,
      }) async {
    try {
      final db = await database;

      // Get session data
      final sessions = await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
      );

      if (sessions.isEmpty) {
        if (kDebugMode) {
          debugPrint('⚠️ Session not found: $sessionId');
        }
        return false;
      }

      // Get unsynced attendance records
      final attendance = await getUnsyncedAttendance(sessionId);

      if (attendance.isEmpty) {
        if (kDebugMode) {
          debugPrint('ℹ️ No unsynced attendance for session: $sessionId');
        }
        // Mark session as synced anyway
        await db.update(
          'sessions',
          {'is_synced': 1},
          where: 'id = ?',
          whereArgs: [sessionId],
        );
        return true;
      }

      await db.transaction((txn) async {
        final attendanceList = attendance
            .map((record) => {
                  'student_id': record['student_id'],
                  'student_name': record['student_name'],
                  'student_code': record['student_code'],
                  'scan_time': record['scan_time'],
                  'status': record['status'],
                })
            .toList();

        await uploadAttendance(sessionId, attendanceList);

        await txn.update(
          'sessions',
          {'is_synced': 1},
          where: 'id = ?',
          whereArgs: [sessionId],
        );

        await txn.update(
          'attendance',
          {'is_synced': 1},
          where: 'session_id = ?',
          whereArgs: [sessionId],
        );
      });

      if (kDebugMode) {
        debugPrint(
            '✅ Successfully synced session: $sessionId (${attendance.length} records)');
      }
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error syncing session: $e');
      }
      return false;
    }
  }

  /// Delete old synced sessions (cleanup)
  Future<void> cleanupSyncedSessions({int daysOld = 7}) async {
    try {
      final db = await database;
      final cutoffDate = DateTime.now().subtract(Duration(days: daysOld));

      final deletedAttendance = await db.delete(
        'attendance',
        where: 'is_synced = 1 AND scan_time < ?',
        whereArgs: [cutoffDate.toIso8601String()],
      );

      final deletedSessions = await db.delete(
        'sessions',
        where: 'is_synced = 1 AND created_at < ?',
        whereArgs: [cutoffDate.toIso8601String()],
      );

      if (kDebugMode) {
        debugPrint(
            '✅ Cleaned up $deletedSessions sessions and $deletedAttendance attendance records');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error cleaning up sessions: $e');
      }
    }
  }

  /// Check if session exists in local database
  Future<bool> sessionExists(String sessionId) async {
    try {
      final db = await database;
      final results = await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      return results.isNotEmpty;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error checking session existence: $e');
      }
      return false;
    }
  }

  /// Close database
  Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
      if (kDebugMode) {
        debugPrint('✅ Database closed');
      }
    }
  }
}