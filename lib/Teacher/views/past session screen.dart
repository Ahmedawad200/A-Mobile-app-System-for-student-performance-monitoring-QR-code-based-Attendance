import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:qra/Teacher/views/widgets/custom_app_bar.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../services/auth_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/storage_keys.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../services/pdf_generation_service.dart';

class _BP {
  static const double mobile = 600;
  static const double tablet = 900;
  static const double desktop = 1200;
}

// ─── Models ───────────────────────────────────────────────────────────────────

class PastSession {
  final String instanceId;
  final String courseTitle;
  final String courseCode;
  final DateTime meetingDate;
  final String startTime;
  final String endTime;
  final String sessionType;
  final int? totalAttendees;
  final int? groupNumber;

  PastSession({
    required this.instanceId,
    required this.courseTitle,
    required this.courseCode,
    required this.meetingDate,
    required this.startTime,
    required this.endTime,
    required this.sessionType,
    this.totalAttendees,
    this.groupNumber,
  });

  Map<String, dynamic> toJson() => {
    'instanceId': instanceId,
    'courseTitle': courseTitle,
    'courseCode': courseCode,
    'meetingDate': meetingDate.toIso8601String(),
    'startTime': startTime,
    'endTime': endTime,
    'sessionType': sessionType,
    'totalAttendees': totalAttendees,
    'groupNumber': groupNumber,
  };

  factory PastSession.fromJson(Map<String, dynamic> j) => PastSession(
    instanceId: j['instanceId'] as String,
    courseTitle: j['courseTitle'] as String,
    courseCode: j['courseCode'] as String,
    meetingDate: DateTime.parse(j['meetingDate'] as String),
    startTime: j['startTime'] as String,
    endTime: j['endTime'] as String,
    sessionType: j['sessionType'] as String,
    totalAttendees: j['totalAttendees'] as int?,
    groupNumber: j['groupNumber'] as int?,
  );
}

class AttendanceRecord {
  final String studentId;
  final String studentName;
  final String studentCode;
  final DateTime scanTime;
  final bool isPresent;

  AttendanceRecord({
    required this.studentId,
    required this.studentName,
    required this.studentCode,
    required this.scanTime,
    required this.isPresent,
  });

  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'studentName': studentName,
    'studentCode': studentCode,
    'scanTime': scanTime.toIso8601String(),
    'isPresent': isPresent ? 1 : 0,
  };

  factory AttendanceRecord.fromJson(Map<String, dynamic> j) => AttendanceRecord(
    studentId: j['studentId'] as String,
    studentName: j['studentName'] as String,
    studentCode: j['studentCode'] as String,
    scanTime: DateTime.parse(j['scanTime'] as String),
    isPresent: (j['isPresent'] as int?) == 1,
  );
}

// ─── Offline Cache Service ────────────────────────────────────────────────────

/// Dedicated SQLite cache for past sessions and their attendance records.
/// Completely independent from the attendance / grade offline DBs.
class OfflinePastSessionsService {
  static const _dbName = 'past_sessions_offline.db';
  static const _dbVersion = 1;
  static const _sessionsTable = 'cached_sessions';
  static const _recordsTable = 'cached_attendance_records';

  static Database? _database;

  static Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = '$dbPath/$_dbName';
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
          // One row per session, keyed by faculty_id + role
          await db.execute('''
          CREATE TABLE $_sessionsTable (
            id           INTEGER PRIMARY KEY AUTOINCREMENT,
            faculty_id   TEXT    NOT NULL,
            role         TEXT    NOT NULL,
            session_data TEXT    NOT NULL,
            cached_at    TEXT    NOT NULL
          )
        ''');
          await db.execute(
            'CREATE INDEX idx_sessions_faculty ON $_sessionsTable (faculty_id, role)',
          );

          // One row per attendance record, keyed by instance_id
          await db.execute('''
          CREATE TABLE $_recordsTable (
            id            INTEGER PRIMARY KEY AUTOINCREMENT,
            instance_id   TEXT    NOT NULL,
            record_data   TEXT    NOT NULL,
            cached_at     TEXT    NOT NULL
          )
        ''');
          await db.execute(
            'CREATE INDEX idx_records_instance ON $_recordsTable (instance_id)',
          );
        },
      );
    }

    try {
      return await openEncrypted();
    } catch (_) {
      await _forceDeleteDbFile(path);
      return openEncrypted();
    }
  }

  static Future<void> _forceDeleteDbFile(String path) async {
    try {
      await _database?.close();
    } catch (_) {}
    _database = null;
    try {
      await deleteDatabase(path);
    } catch (_) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }

  static Future<T> _withDbRecovery<T>(Future<T> Function(Database db) action) async {
    try {
      final db = await database;
      return await action(db);
    } on DatabaseException {
      final dbPath = await getDatabasesPath();
      final path = '$dbPath/$_dbName';
      await _forceDeleteDbFile(path);
      final db = await database;
      return action(db);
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

  // ── Sessions ───────────────────────────────────────────────────────────────

  static Future<void> cacheSessions({
    required String facultyId,
    required String role,
    required List<PastSession> sessions,
  }) async {
    try {
      await _withDbRecovery((db) async {
        final batch = db.batch();
        batch.delete(
          _sessionsTable,
          where: 'faculty_id = ? AND role = ?',
          whereArgs: [facultyId, role],
        );
        final now = DateTime.now().toIso8601String();
        for (final s in sessions) {
          batch.insert(_sessionsTable, {
            'faculty_id': facultyId,
            'role': role,
            'session_data': jsonEncode(s.toJson()),
            'cached_at': now,
          });
        }
        await batch.commit(noResult: true);
      });
      debugPrint('📦 Cached ${sessions.length} sessions for $facultyId ($role)');
    } catch (e) {
      debugPrint('⚠️ Failed to cache sessions: $e');
    }
  }

  static Future<List<PastSession>?> getCachedSessions({
    required String facultyId,
    required String role,
  }) async {
    try {
      final maps = await _withDbRecovery((db) {
        return db.query(
          _sessionsTable,
          where: 'faculty_id = ? AND role = ?',
          whereArgs: [facultyId, role],
          orderBy: 'id ASC',
        );
      });
      if (maps.isEmpty) return null;
      return maps
          .map((m) => PastSession.fromJson(
          jsonDecode(m['session_data'] as String) as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ Error reading cached sessions: $e');
      return null;
    }
  }

  // ── Attendance records ─────────────────────────────────────────────────────

  static Future<void> cacheAttendanceRecords({
    required String instanceId,
    required List<AttendanceRecord> records,
  }) async {
    try {
      await _withDbRecovery((db) async {
        final batch = db.batch();
        batch.delete(
          _recordsTable,
          where: 'instance_id = ?',
          whereArgs: [instanceId],
        );
        final now = DateTime.now().toIso8601String();
        for (final r in records) {
          batch.insert(_recordsTable, {
            'instance_id': instanceId,
            'record_data': jsonEncode(r.toJson()),
            'cached_at': now,
          });
        }
        await batch.commit(noResult: true);
      });
    } catch (e) {
      debugPrint('⚠️ Failed to cache attendance records: $e');
    }
  }

  static Future<List<AttendanceRecord>?> getCachedAttendanceRecords({
    required String instanceId,
  }) async {
    try {
      final maps = await _withDbRecovery((db) {
        return db.query(
          _recordsTable,
          where: 'instance_id = ?',
          whereArgs: [instanceId],
          orderBy: 'id ASC',
        );
      });
      if (maps.isEmpty) return null;
      return maps
          .map((m) => AttendanceRecord.fromJson(
          jsonDecode(m['record_data'] as String) as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ Error reading cached attendance records: $e');
      return null;
    }
  }
}

// ─── Data Source ──────────────────────────────────────────────────────────────

class PastSessionsDataSource {
  final supabase = sb.Supabase.instance.client;

  /// Fetches sessions online and caches them, or falls back to cache.
  Future<List<PastSession>> getPastSessions(
      String facultyId,
      String role, {
        bool isOnline = true,
      }) async {
    // ── OFFLINE PATH ──────────────────────────────────────────────────────────
    if (!isOnline) {
      final cached = await OfflinePastSessionsService.getCachedSessions(
        facultyId: facultyId,
        role: role,
      );
      return cached ?? [];
    }

    // ── ONLINE PATH ───────────────────────────────────────────────────────────
    try {
      final sessions = await _fetchFromNetwork(facultyId, role);
      // Cache for offline use
      await OfflinePastSessionsService.cacheSessions(
        facultyId: facultyId,
        role: role,
        sessions: sessions,
      );
      return sessions;
    } catch (e) {
      if (kDebugMode) debugPrint('⚠️ Network error, falling back to cache: $e');
      // Network failed — serve from cache
      final cached = await OfflinePastSessionsService.getCachedSessions(
        facultyId: facultyId,
        role: role,
      );
      if (cached != null) return cached;
      rethrow; // nothing cached, surface the error
    }
  }

  Future<List<PastSession>> _fetchFromNetwork(
      String facultyId, String role) async {
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    if (role == 'faculty') {
      final response = await supabase
          .from('lectureinstance')
          .select('''
            linstanceid, meetingdate, starttime, endtime,
            lecturecourseoffering!inner(
              lectureofferingid, coursecode, facultysnn,
              course:coursecode(coursename),
              lecture_group(groupnumber)
            )
          ''')
          .eq('lecturecourseoffering.facultysnn', facultyId)
          .lt('meetingdate', todayStr)
          .order('meetingdate', ascending: false)
          .limit(60);

      final sessionRows = List<Map<String, dynamic>>.from(response as List);
      final sessionIds = sessionRows
          .map((e) => e['linstanceid']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
      final attendanceRows = sessionIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await supabase
              .from('lectureattendance')
              .select('linstanceid, studentid')
              .inFilter('linstanceid', sessionIds));
      final attendeeCountByInstance = <String, int>{};
      for (final row in attendanceRows) {
        final id = row['linstanceid']?.toString() ?? '';
        if (id.isEmpty) continue;
        attendeeCountByInstance[id] = (attendeeCountByInstance[id] ?? 0) + 1;
      }

      final sessions = <PastSession>[];
      for (final e in sessionRows) {
        final offering = e['lecturecourseoffering'];

        final lectureGroups = offering['lecture_group'] as List<dynamic>?;
        final groupNumber =
        (lectureGroups != null && lectureGroups.isNotEmpty)
            ? lectureGroups.first['groupnumber'] as int?
            : null;

        sessions.add(PastSession(
          instanceId: e['linstanceid'].toString(),
          courseTitle: offering['course']?['coursename'] ?? '',
          courseCode: offering['coursecode'] ?? '',
          meetingDate: DateTime.parse(e['meetingdate'].toString()),
          startTime: e['starttime']?.toString() ?? '',
          endTime: e['endtime']?.toString() ?? '',
          sessionType: 'lecture',
          totalAttendees:
              attendeeCountByInstance[e['linstanceid']?.toString() ?? ''] ?? 0,
          groupNumber: groupNumber,
        ));
      }
      return sessions;
    } else {
      final sectionTAs = await supabase
          .from('sectionta')
          .select('sectionofferingid')
          .eq('tasnn', facultyId);
      if ((sectionTAs as List).isEmpty) return [];
      final sectionIds = sectionTAs.map((e) => e['sectionofferingid']).toList();

      final response = await supabase
          .from('sectioninstance')
          .select('''
            sinstanceid, meetingdate, starttime, endtime,
            sectioncourseoffering!fk_sectioninstance_offering(
              coursecode, groupnumber,
              course:coursecode(coursename)
            )
          ''')
          .inFilter('sectionofferingid', sectionIds)
          .lt('meetingdate', todayStr)
          .order('meetingdate', ascending: false)
          .limit(60);

      final sessionRows = List<Map<String, dynamic>>.from(response as List);
      final sessionIds = sessionRows
          .map((e) => e['sinstanceid']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
      final attendanceRows = sessionIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await supabase
              .from('sectionattendance')
              .select('sinstanceid, studentid')
              .inFilter('sinstanceid', sessionIds));
      final attendeeCountByInstance = <String, int>{};
      for (final row in attendanceRows) {
        final id = row['sinstanceid']?.toString() ?? '';
        if (id.isEmpty) continue;
        attendeeCountByInstance[id] = (attendeeCountByInstance[id] ?? 0) + 1;
      }

      final sessions = <PastSession>[];
      for (final e in sessionRows) {
        final offering = e['sectioncourseoffering'];
        sessions.add(PastSession(
          instanceId: e['sinstanceid'].toString(),
          courseTitle: offering['course']?['coursename'] ??
              'Section ${offering['groupnumber']}',
          courseCode: offering['coursecode'] ?? '',
          meetingDate: DateTime.parse(e['meetingdate'].toString()),
          startTime: e['starttime']?.toString() ?? '',
          endTime: e['endtime']?.toString() ?? '',
          sessionType: 'section',
          totalAttendees:
              attendeeCountByInstance[e['sinstanceid']?.toString() ?? ''] ?? 0,
          groupNumber: offering['groupnumber'] as int?,
        ));
      }
      return sessions;
    }
  }

  /// Fetches attendance records online and caches them, or falls back to cache.
  Future<List<AttendanceRecord>> getAttendanceForSession(
      String instanceId,
      String sessionType, {
        bool isOnline = true,
      }) async {
    // ── OFFLINE PATH ──────────────────────────────────────────────────────────
    if (!isOnline) {
      final cached =
      await OfflinePastSessionsService.getCachedAttendanceRecords(
        instanceId: instanceId,
      );
      return cached ?? [];
    }

    // ── ONLINE PATH ───────────────────────────────────────────────────────────
    try {
      final records = await _fetchAttendanceFromNetwork(instanceId, sessionType);
      await OfflinePastSessionsService.cacheAttendanceRecords(
        instanceId: instanceId,
        records: records,
      );
      return records;
    } catch (e) {
      if (kDebugMode) debugPrint('⚠️ Attendance fetch failed, using cache: $e');
      final cached =
      await OfflinePastSessionsService.getCachedAttendanceRecords(
        instanceId: instanceId,
      );
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<List<AttendanceRecord>> _fetchAttendanceFromNetwork(
      String instanceId, String sessionType) async {
    final table =
    sessionType == 'lecture' ? 'lectureattendance' : 'sectionattendance';
    final col = sessionType == 'lecture' ? 'linstanceid' : 'sinstanceid';
    final response = await supabase
        .from(table)
        .select(
        'studentid, scannedat, ispresent, student:studentid(fullname, studentid)')
        .eq(col, instanceId)
        .order('scannedat', ascending: true);

    return (response as List<dynamic>).map((json) {
      final s = json['student'];
      return AttendanceRecord(
        studentId: json['studentid'] ?? '',
        studentName: s?['fullname'] ?? 'Unknown',
        studentCode: s?['studentid'] ?? json['studentid'] ?? '',
        scanTime: DateTime.parse(
            json['scannedat'] ?? DateTime.now().toIso8601String()),
        isPresent: json['ispresent'] == true,
      );
    }).toList();
  }
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class PastLecturesScreen extends StatefulWidget {
  final String facultyId;
  final String facultyName;
  final String role;

  const PastLecturesScreen({
    super.key,
    required this.facultyId,
    required this.facultyName,
    required this.role,
  });

  @override
  State<PastLecturesScreen> createState() => _PastLecturesScreenState();
}

class _PastLecturesScreenState extends State<PastLecturesScreen>
    with SingleTickerProviderStateMixin {
  final PastSessionsDataSource _dataSource = PastSessionsDataSource();

  List<PastSession> _allSessions = [];
  List<PastSession> _filteredSessions = [];
  bool _isLoading = true;
  String? _errorMsg;
  String _searchQuery = '';
  String? _selectedCourseFilter;
  int? _selectedAcademicWeek;
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  // ── connectivity ────────────────────────────────────────────────────────────
  bool _isOnline = true;
  bool _connectivityResolved = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  // ── lifecycle ───────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _initConnectivityThenLoad();
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _initConnectivityThenLoad() async {
    // Resolve real connectivity state before the first load — same race-condition
    // fix used in ManualAttendanceScreen and StudentsListScreen.
    final results = await Connectivity().checkConnectivity();
    _applyConnectivity(results);

    _connectivitySub =
        Connectivity().onConnectivityChanged.listen(_applyConnectivity);

    if (mounted) {
      setState(() => _connectivityResolved = true);
      _loadSessions();
    }
  }

  void _applyConnectivity(List<ConnectivityResult> results) {
    final nowOnline = results.any((r) => r != ConnectivityResult.none);
    if (!mounted) return;
    final wasOffline = !_isOnline;
    setState(() => _isOnline = nowOnline);
    // Came back online — refresh silently to get any new sessions
    if (wasOffline && nowOnline && _connectivityResolved) {
      _loadSessions();
    }
  }

  // ── data ─────────────────────────────────────────────────────────────────────

  Future<void> _loadSessions() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });
    try {
      final sessions = await _dataSource.getPastSessions(
        widget.facultyId,
        widget.role,
        isOnline: _isOnline,
      );
      if (mounted) {
        setState(() {
          _allSessions = sessions;
          _applyFilters();
          _isLoading = false;
        });
        _animController.forward(from: 0);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _exportAllAttendance() async {
    final ctx = context;
    if (_filteredSessions.isEmpty) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text('No sessions to export.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    final canProceed = await AuthService.canRunSensitiveAction();
    if (!canProceed) {
      if (!ctx.mounted) return;
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text('Session confirmation required. Please login again before exporting.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (!ctx.mounted) return;

    try {
      showDialog(
        context: ctx,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final payload = <Map<String, dynamic>>[];
      for (final s in _filteredSessions) {
        final records = await _dataSource.getAttendanceForSession(
          s.instanceId,
          s.sessionType,
          isOnline: _isOnline,
        );
        payload.add({
          'courseCode': s.courseCode,
          'courseTitle': s.courseTitle,
          'week': _academicWeekForDate(s.meetingDate),
          'sessionDate': s.meetingDate,
          'sessionType': s.sessionType,
          'sessionId': s.instanceId,
          'records': records
              .map((r) => {
                    'studentCode': r.studentCode,
                    'studentName': r.studentName,
                    'scanTime': r.scanTime,
                    'status': r.isPresent ? 'Present' : 'Absent',
                  })
              .toList(),
        });
      }

      if (!ctx.mounted) return;
      Navigator.pop(ctx);

      _showBulkExportSheet(payload);
    } catch (e) {
      if (ctx.mounted) {
        Navigator.pop(ctx);
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showBulkExportSheet(List<Map<String, dynamic>> payload) {
    final ctx = context;
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        decoration: BoxDecoration(
          color: isDark ? Theme.of(ctx).colorScheme.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.ios_share_rounded,
                      color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Export Attendance',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${payload.length} session(s) will be exported',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(ctx).colorScheme.onSurface.withOpacity(0.65),
              ),
            ),
            const SizedBox(height: 16),
            _bulkExportRow(
              Icons.print_rounded,
              'Print PDF',
              'Open print dialog directly',
              const Color(0xFFD88A2D),
              isDark,
              () async {
                Navigator.pop(ctx);
                final pdfBytes =
                    await PdfGenerationService.generateCombinedAttendancePdf(
                  instructorName: widget.facultyName,
                  sessions: payload,
                );
                await PdfGenerationService.printReport(pdfBytes);
              },
            ),
            const SizedBox(height: 10),
            _bulkExportRow(
              Icons.picture_as_pdf_rounded,
              'Export PDF',
              'Professional report format',
              AppColors.primaryBlue,
              isDark,
              () async {
                Navigator.pop(ctx);
                await PdfGenerationService.shareCombinedAttendancePdf(
                  instructorName: widget.facultyName,
                  sessions: payload,
                );
              },
            ),
            const SizedBox(height: 10),
            _bulkExportRow(
              Icons.table_chart_rounded,
              'Export CSV',
              'Spreadsheet format (Excel compatible)',
              Colors.green[700]!,
              isDark,
              () async {
                Navigator.pop(ctx);
                await PdfGenerationService.shareCombinedAttendanceCsv(
                  instructorName: widget.facultyName,
                  sessions: payload,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _bulkExportRow(
    IconData icon,
    String label,
    String sub,
    Color color,
    bool isDark,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: color.withOpacity(isDark ? 0.12 : 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: color,
                    ),
                  ),
                  Text(
                    sub,
                    style: TextStyle(
                      fontSize: 11,
                      color: color.withOpacity(0.7),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: color.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }

  void _applyFilters() {
    _filteredSessions = _allSessions.where((s) {
      final q = _searchQuery.toLowerCase();
      final matchSearch = _searchQuery.isEmpty ||
          s.courseTitle.toLowerCase().contains(q) ||
          s.courseCode.toLowerCase().contains(q);
      final matchCourse =
          _selectedCourseFilter == null || s.courseCode == _selectedCourseFilter;
      final matchWeek = _selectedAcademicWeek == null ||
          _academicWeekForDate(s.meetingDate) == _selectedAcademicWeek;
      return matchSearch && matchCourse && matchWeek;
    }).toList();
  }

  int _academicWeekForDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    final termStart = normalized.month >= 9
        ? DateTime(normalized.year, 9, 1)
        : DateTime(normalized.year, 1, 1);
    final diffDays = normalized.difference(termStart).inDays;
    return (diffDays ~/ 7) + 1;
  }

  List<int> get _availableAcademicWeeks {
    final weeks = _allSessions
        .map((s) => _academicWeekForDate(s.meetingDate))
        .toSet()
        .toList()
      ..sort();
    return weeks;
  }

  List<String> get _uniqueCodes =>
      _allSessions.map((s) => s.courseCode).toSet().toList()..sort();

  Map<int, List<PastSession>> get _grouped {
    final map = <int, List<PastSession>>{};
    for (final s in _filteredSessions) {
      final key = _academicWeekForDate(s.meetingDate);
      map.putIfAbsent(key, () => []).add(s);
    }
    return map;
  }

  void _openDetail(PastSession session, bool isDesktop) {
    final BuildContext ctx = context;
    if (isDesktop) {
      showDialog(
        context: ctx,
        builder: (_) => Dialog(
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 580,
            height: MediaQuery.of(ctx).size.height * 0.82,
            child: _DetailContent(
              session: session,
              dataSource: _dataSource,
              facultyName: widget.facultyName,
              isDialog: true,
              isOnline: _isOnline,
            ),
          ),
        ),
      );
    } else {
      showModalBottomSheet(
        context: ctx,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _DetailSheet(
          session: session,
          dataSource: _dataSource,
          facultyName: widget.facultyName,
          isOnline: _isOnline,
        ),
      );
    }
  }

  // ── build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext ctx) {
    final w = MediaQuery.of(ctx).size.width;
    final isDesktop = w >= _BP.desktop;
    final isTablet = w >= _BP.tablet && !isDesktop;
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    final cs = Theme.of(ctx).colorScheme;
    final isTA = widget.role == 'teacher_assistant';

    return Scaffold(
      backgroundColor: isDark ? null : const Color(0xFFF4F6FB),
      appBar: CustomAppBar(
        title: isTA ? 'Attendance Records' : 'Attendance Records',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _isOnline ? _loadSessions : null,
            tooltip: _isOnline ? 'Refresh' : 'Offline — cannot refresh',
          ),
        ],
      ),
      body: AnimatedGradientBackground(
        child: Column(
          children: [
            // ── connectivity banner ──────────────────────────────────────────
            _buildConnectivityBanner(isDark),

            // ── main content ─────────────────────────────────────────────────
            Expanded(
              child: isDesktop
                  ? _buildDesktop(isDark, cs)
                  : Column(
                children: [
                  _buildFilters(isDark, cs, isTablet: isTablet),
                  Expanded(
                      child: _buildBody(isDark, cs,
                          isDesktop: false, isTablet: isTablet)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── connectivity banner ───────────────────────────────────────────────────

  Widget _buildConnectivityBanner(bool isDark) {
    if (_isOnline) return const SizedBox.shrink();
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFFF59E0B),
      child: const Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'You\'re offline — showing cached sessions',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // ── layout ────────────────────────────────────────────────────────────────

  Widget _buildDesktop(bool isDark, ColorScheme cs) {
    return Row(
      children: [
        SizedBox(
          width: 460,
          child: Column(
            children: [
              _buildFilters(isDark, cs, isTablet: true),
              Expanded(
                  child: _buildBody(isDark, cs,
                      isDesktop: true, isTablet: false)),
            ],
          ),
        ),
        VerticalDivider(
          width: 1,
          thickness: 1,
          color: isDark
              ? Colors.white.withOpacity(0.07)
              : Colors.grey.withOpacity(0.13),
        ),
        Expanded(child: _desktopPlaceholder(isDark)),
      ],
    );
  }

  Widget _desktopPlaceholder(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                AppColors.primaryBlue.withOpacity(isDark ? 0.14 : 0.07),
                AppColors.accentPurple.withOpacity(isDark ? 0.1 : 0.04),
              ]),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.touch_app_rounded,
                size: 48, color: AppColors.primaryBlue.withOpacity(0.4)),
          ),
          const SizedBox(height: 20),
          Text('Select a session',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white30 : Colors.grey[380])),
          const SizedBox(height: 8),
          Text(
            'Tap any session on the left\nto view attendance & generate reports.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white24 : Colors.grey[400]),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(bool isDark, ColorScheme cs, {bool isTablet = false}) {
    final hPad = isTablet ? 20.0 : 16.0;
    final activeFilters = _activeFilterCount();
    return Container(
      color: isDark ? cs.surface : Colors.white,
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(isDark ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.primaryBlue.withOpacity(0.25),
              ),
            ),
            child: Text(
              'Export remains available anytime, even after sessions end.',
              style: TextStyle(
                fontSize: isTablet ? 12 : 11.5,
                fontWeight: FontWeight.w600,
                color: cs.onSurface.withOpacity(0.82),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() {
              _searchQuery = v;
              _applyFilters();
            }),
            decoration: InputDecoration(
              prefixIcon:
              Icon(Icons.search_rounded, color: AppColors.primaryBlue),
              hintText: 'Search by course name or code…',
              hintStyle: TextStyle(
                  color: cs.onSurface.withOpacity(0.4),
                  fontSize: isTablet ? 14 : 13),
              filled: true,
              fillColor: isDark
                  ? cs.surfaceContainerHighest
                  : const Color(0xFFF4F6FB),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide:
                  BorderSide(color: AppColors.primaryBlue, width: 2)),
              contentPadding:
              EdgeInsets.symmetric(vertical: isTablet ? 14 : 12),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'Filters',
                style: TextStyle(
                  fontSize: isTablet ? 13 : 12,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface.withOpacity(0.7),
                ),
              ),
              const Spacer(),
              if (_selectedCourseFilter != null || _selectedAcademicWeek != null)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _selectedCourseFilter = null;
                      _selectedAcademicWeek = null;
                      _applyFilters();
                    });
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: const Text('Reset'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primaryBlue,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
            ],
          ),
          if (_uniqueCodes.length > 1) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _chip('All', _selectedCourseFilter == null, () {
                    setState(() {
                      _selectedCourseFilter = null;
                      _applyFilters();
                    });
                  }, isDark),
                  ..._uniqueCodes.map((code) =>
                      _chip(code, _selectedCourseFilter == code, () {
                        setState(() {
                          _selectedCourseFilter = code;
                          _applyFilters();
                        });
                      }, isDark)),
                ],
              ),
            ),
          ],
          if (_availableAcademicWeeks.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _chip(
                    'All Weeks',
                    _selectedAcademicWeek == null,
                    () {
                      setState(() {
                        _selectedAcademicWeek = null;
                        _applyFilters();
                      });
                    },
                    isDark,
                  ),
                  ..._availableAcademicWeeks.map((week) => _chip(
                        'W$week',
                        _selectedAcademicWeek == week,
                        () {
                          setState(() {
                            _selectedAcademicWeek = week;
                            _applyFilters();
                          });
                        },
                        isDark,
                      )),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Container(
              padding: const EdgeInsets.all(1.2),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(14),
              ),
              child: ElevatedButton.icon(
                onPressed: _exportAllAttendance,
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: Text(
                  _selectedAcademicWeek == null
                      ? 'Export Attendance'
                      : 'Export Week $_selectedAcademicWeek',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.filter_alt_rounded,
                size: 14,
                color: cs.onSurface.withOpacity(0.55),
              ),
              const SizedBox(width: 6),
              Text(
                'Showing ${_filteredSessions.length} of ${_allSessions.length} sessions'
                '${activeFilters == 0 ? '' : ' • $activeFilters active filter${activeFilters > 1 ? 's' : ''}'}',
                style: TextStyle(
                  fontSize: isTablet ? 12 : 11.5,
                  color: cs.onSurface.withOpacity(0.60),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  int _activeFilterCount() {
    var count = 0;
    if (_searchQuery.trim().isNotEmpty) count++;
    if (_selectedCourseFilter != null) count++;
    if (_selectedAcademicWeek != null) count++;
    return count;
  }

  Widget _chip(
      String label, bool selected, VoidCallback onTap, bool isDark) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.primaryGradient : null,
          color: selected
              ? null
              : (isDark
              ? Colors.white.withOpacity(0.08)
              : const Color(0xFFF0F2F8)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected
                  ? Colors.transparent
                  : AppColors.primaryBlue.withOpacity(0.2)),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected
                    ? Colors.white
                    : (isDark ? Colors.white70 : Colors.grey[700]))),
      ),
    );
  }

  Widget _buildBody(bool isDark, ColorScheme cs,
      {required bool isDesktop, required bool isTablet}) {
    if (_isLoading) return _loadingState();
    if (_errorMsg != null) return _errorState(cs, isDark);
    if (_filteredSessions.isEmpty) return _emptyState(isDark);
    return FadeTransition(
      opacity: _fadeAnim,
      child:
      _buildList(isDark, cs, isDesktop: isDesktop, isTablet: isTablet),
    );
  }

  Widget _buildList(bool isDark, ColorScheme cs,
      {required bool isDesktop, required bool isTablet}) {
    final grouped = _grouped;
    final keys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final hPad = (isDesktop || isTablet) ? 20.0 : 16.0;

    return ListView.builder(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
      itemCount: keys.length,
      itemBuilder: (_, i) {
        final week = keys[i];
        final sessions = grouped[week]!
          ..sort((a, b) => b.meetingDate.compareTo(a.meetingDate));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _weekHeader(week, sessions, isDark),
            const SizedBox(height: 8),
            isTablet
                ? _tabletGrid(sessions, isDark, cs, isDesktop)
                : Column(
              children: sessions.asMap().entries.map((entry) {
                return TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration:
                  Duration(milliseconds: 240 + entry.key * 55),
                  builder: (_, v, child) => Opacity(
                    opacity: v,
                    child: Transform.translate(
                        offset: Offset(0, 14 * (1 - v)),
                        child: child),
                  ),
                  child: _sessionCard(entry.value, isDark, cs,
                      isCompact: false, isDesktop: isDesktop),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  Widget _tabletGrid(List<PastSession> sessions, bool isDark, ColorScheme cs,
      bool isDesktop) {
    final rows = <Widget>[];
    for (int i = 0; i < sessions.length; i += 2) {
      rows.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              child: _sessionCard(sessions[i], isDark, cs,
                  isCompact: true, isDesktop: isDesktop)),
          const SizedBox(width: 12),
          Expanded(
            child: i + 1 < sessions.length
                ? _sessionCard(sessions[i + 1], isDark, cs,
                isCompact: true, isDesktop: isDesktop)
                : const SizedBox(),
          ),
        ],
      ));
      rows.add(const SizedBox(height: 12));
    }
    return Column(children: rows);
  }

  Widget _weekHeader(int week, List<PastSession> sessions, bool isDark) {
    final sortedDates = sessions.map((e) => e.meetingDate).toList()
      ..sort((a, b) => a.compareTo(b));
    final start = sortedDates.first;
    final end = sortedDates.last;
    final rangeLabel = DateFormat('MMM d').format(start) ==
            DateFormat('MMM d').format(end)
        ? DateFormat('MMM d, yyyy').format(start)
        : '${DateFormat('MMM d').format(start)} - ${DateFormat('MMM d, yyyy').format(end)}';
    final label = 'Week $week  •  $rangeLabel';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 10),
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.grey[600],
                  letterSpacing: 0.3)),
        ],
      ),
    );
  }

  Widget _sessionCard(
      PastSession s,
      bool isDark,
      ColorScheme cs, {
        required bool isCompact,
        required bool isDesktop,
      }) {
    final accent = AppColors.primaryBlue;
    final count = s.totalAttendees ?? 0;

    final card = Container(
      margin: isCompact ? EdgeInsets.zero : const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? cs.surface : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withOpacity(0.15)),
        boxShadow: [
          BoxShadow(
              color: accent.withOpacity(isDark ? 0.08 : 0.06),
              blurRadius: 16,
              offset: const Offset(0, 4))
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(isCompact ? 14 : 16),
        child: isCompact
            ? _compactContent(s, isDark, cs, accent, count)
            : _fullContent(s, isDark, cs, accent, count),
      ),
    );

    return GestureDetector(
      onTap: () => _openDetail(s, isDesktop),
      child: card,
    );
  }

  Widget _compactContent(
      PastSession s, bool isDark, ColorScheme cs, Color accent, int count) {
    final isLecture = s.sessionType == 'lecture';
    final groupLabel = s.groupNumber != null ? 'Group ${s.groupNumber}' : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  accent.withOpacity(isDark ? 0.3 : 0.15),
                  accent.withOpacity(isDark ? 0.15 : 0.07),
                ]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                  isLecture ? Icons.school_rounded : Icons.groups_2_rounded,
                  color: accent,
                  size: 20),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                  color: accent.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8)),
              child:
              Icon(Icons.chevron_right_rounded, color: accent, size: 16),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(s.courseTitle,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: cs.onSurface),
            maxLines: 2,
            overflow: TextOverflow.ellipsis),
        const SizedBox(height: 6),
        Wrap(spacing: 4, runSpacing: 4, children: [
          _pill(s.courseCode, AppColors.secondaryOrange, isDark),
          _pill(isLecture ? 'Lecture' : 'Section', accent, isDark),
          if (groupLabel != null)
            _pill(groupLabel, AppColors.accentPurple, isDark),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Icon(Icons.person_rounded,
              size: 12,
              color: count > 0
                  ? AppColors.accentGreen
                  : cs.onSurface.withOpacity(0.3)),
          const SizedBox(width: 4),
          Text('$count attended',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: count > 0 ? FontWeight.w600 : FontWeight.normal,
                  color: count > 0
                      ? AppColors.accentGreen
                      : cs.onSurface.withOpacity(0.4))),
        ]),
      ],
    );
  }

  Widget _fullContent(
      PastSession s, bool isDark, ColorScheme cs, Color accent, int count) {
    final isLecture = s.sessionType == 'lecture';
    final groupLabel = s.groupNumber != null ? 'Group ${s.groupNumber}' : null;

    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: [
                  accent.withOpacity(isDark ? 0.3 : 0.15),
                  accent.withOpacity(isDark ? 0.15 : 0.07),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
              isLecture ? Icons.school_rounded : Icons.groups_2_rounded,
              color: accent,
              size: 24),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.courseTitle,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                        letterSpacing: -0.2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Wrap(spacing: 6, children: [
                  _pill(s.courseCode, AppColors.secondaryOrange, isDark),
                  _pill(isLecture ? 'Lecture' : 'Section', accent, isDark),
                  if (groupLabel != null)
                    _pill(groupLabel, AppColors.accentPurple, isDark),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  Icon(Icons.access_time_rounded,
                      size: 13, color: cs.onSurface.withOpacity(0.45)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text('${_fmt(s.startTime)} – ${_fmt(s.endTime)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurface.withOpacity(0.5))),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.person_rounded,
                      size: 13,
                      color: count > 0
                          ? AppColors.accentGreen
                          : cs.onSurface.withOpacity(0.3)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text('$count attended',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: count > 0
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: count > 0
                                ? AppColors.accentGreen
                                : cs.onSurface.withOpacity(0.4))),
                  ),
                ]),
              ]),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10)),
          child:
          Icon(Icons.chevron_right_rounded, color: accent, size: 20),
        ),
      ],
    );
  }

  Widget _pill(String label, Color color, bool isDark) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(6)),
    child: Text(label,
        style: TextStyle(
            color: color, fontSize: 11, fontWeight: FontWeight.w700)),
  );

  String _fmt(String t) {
    if (t.isEmpty) return '--';
    try {
      final p = t.split(':');
      final h = int.parse(p[0]);
      final m = p.length > 1 ? int.parse(p[1]) : 0;
      final hr = h % 12 == 0 ? 12 : h % 12;
      return '$hr:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
    } catch (_) {
      return t;
    }
  }

  Widget _loadingState() => Center(
    child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
              color: AppColors.primaryBlue, strokeWidth: 3),
          const SizedBox(height: 16),
          Text('Loading past sessions…',
              style: TextStyle(color: Colors.grey[500], fontSize: 14)),
        ]),
  );

  Widget _errorState(ColorScheme cs, bool isDark) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  shape: BoxShape.circle),
              child: const Icon(Icons.error_outline_rounded,
                  size: 48, color: Colors.red),
            ),
            const SizedBox(height: 20),
            Text('Failed to load sessions',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface)),
            const SizedBox(height: 8),
            Text(_errorMsg ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: cs.onSurface.withOpacity(0.5), fontSize: 13)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadSessions,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14))),
            ),
          ]),
    ),
  );

  Widget _emptyState(bool isDark) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  AppColors.primaryBlue
                      .withOpacity(isDark ? 0.2 : 0.1),
                  AppColors.accentPurple
                      .withOpacity(isDark ? 0.15 : 0.07),
                ]),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.history_edu_rounded,
                  size: 56, color: AppColors.primaryBlue),
            ),
            const SizedBox(height: 24),
            const Text('No past sessions found',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              _searchQuery.isEmpty
                  ? (_isOnline
                  ? 'Your past lectures will appear here after they occur.'
                  : 'No cached sessions available.\nOpen this screen while online first.')
                  : 'Try a different search or filter.',
              textAlign: TextAlign.center,
              style:
              TextStyle(color: Colors.grey[500], fontSize: 14),
            ),
          ]),
    ),
  );
}

// ─── Detail Content ───────────────────────────────────────────────────────────

class _DetailContent extends StatefulWidget {
  final PastSession session;
  final PastSessionsDataSource dataSource;
  final String facultyName;
  final bool isDialog;
  final bool isOnline;
  final ScrollController? scrollController;

  const _DetailContent({
    required this.session,
    required this.dataSource,
    required this.facultyName,
    this.isDialog = false,
    this.isOnline = true,
    this.scrollController,
  });

  @override
  State<_DetailContent> createState() => _DetailContentState();
}

class _DetailContentState extends State<_DetailContent> {
  List<AttendanceRecord> _records = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final r = await widget.dataSource.getAttendanceForSession(
        widget.session.instanceId,
        widget.session.sessionType,
        isOnline: widget.isOnline,
      );
      if (mounted) {
        setState(() {
        _records = r;
        _isLoading = false;
      });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
        _error = e.toString();
        _isLoading = false;
      });
      }
    }
  }

  Future<void> _generateReport() async {
    final BuildContext ctx = context;
    if (_records.isEmpty) {
      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
          content:
          Text('No attendance records to generate a report from.'),
          backgroundColor: Colors.orange));
      return;
    }
    try {
      showDialog(
          context: ctx,
          barrierDismissible: false,
          builder: (_) =>
          const Center(child: CircularProgressIndicator()));

      final list = _records
          .map((r) => {
        'name': r.studentName,
        'code': r.studentCode,
        'time': r.scanTime,
        'status': r.isPresent ? 'Present' : 'Absent',
      })
          .toList();

      final pdf = await PdfGenerationService.generateAttendanceReport(
        courseTitle: widget.session.courseTitle,
        courseCode: widget.session.courseCode,
        sessionId: widget.session.instanceId,
        instructorName: widget.facultyName,
        date: widget.session.meetingDate,
        totalScans: _records.length,
        attendanceList: list,
      );

      if (!ctx.mounted) return;
      Navigator.pop(ctx);
      _showExportSheet(pdf, list);
    } catch (e) {
      if (ctx.mounted) {
        Navigator.pop(ctx);
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(ErrorMessages.toUserMessage(e.toString())),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showExportSheet(dynamic pdf, List<Map<String, dynamic>> list) {
    final BuildContext ctx = context;
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        decoration: BoxDecoration(
          color:
          isDark ? Theme.of(ctx).colorScheme.surface : Colors.white,
          borderRadius:
          const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.file_download_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              const Text('Export Report',
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 18),
            _exportRow(
                Icons.print_rounded,
                'Print PDF',
                'Send to printer',
                const Color(0xFFD88A2D),
                isDark, () {
              Navigator.pop(ctx);
              PdfGenerationService.printReport(pdf);
            }),
            const SizedBox(height: 10),
            _exportRow(
                Icons.picture_as_pdf_rounded,
                'Share PDF',
                'Share via apps',
                AppColors.primaryBlue,
                isDark, () {
              Navigator.pop(ctx);
              PdfGenerationService.sharePdf(
                  pdf,
                  'attendance_${widget.session.courseCode}_'
                      '${DateFormat('yyyyMMdd').format(widget.session.meetingDate)}.pdf');
            }),
            const SizedBox(height: 10),
            _exportRow(
                Icons.table_chart_rounded,
                'Export Excel',
                'Spreadsheet format',
                Colors.green[700]!,
                isDark, () async {
              Navigator.pop(ctx);
              await PdfGenerationService.shareExcel(
                courseTitle: widget.session.courseTitle,
                courseCode: widget.session.courseCode,
                sessionId: widget.session.instanceId,
                instructorName: widget.facultyName,
                date: widget.session.meetingDate,
                attendanceList: list,
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _exportRow(IconData icon, String label, String sub, Color color,
      bool isDark, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: color.withOpacity(isDark ? 0.12 : 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: color)),
                    Text(sub,
                        style: TextStyle(
                            fontSize: 11, color: color.withOpacity(0.7))),
                  ])),
          Icon(Icons.chevron_right_rounded, color: color.withOpacity(0.5)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext ctx) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    final cs = Theme.of(ctx).colorScheme;
    final s = widget.session;
    final isLecture = s.sessionType == 'lecture';
    final accent =
    isLecture ? AppColors.primaryBlue : AppColors.accentPurple;
    final w = MediaQuery.of(ctx).size.width;
    final isSmall = w < _BP.mobile;
    final groupLabel =
    s.groupNumber != null ? 'Group ${s.groupNumber}' : null;

    return Column(
      children: [
        // drag handle / close button
        if (!widget.isDialog)
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2)),
            ),
          )
        else
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 10, 0),
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.12),
                      shape: BoxShape.circle),
                  child: const Icon(Icons.close, size: 18),
                ),
              ),
            ),
          ),

        // ── offline notice inside detail ─────────────────────────────────
        if (!widget.isOnline)
          Container(
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: const Color(0xFFF59E0B).withOpacity(0.4)),
            ),
            child: const Row(children: [
              Icon(Icons.wifi_off_rounded,
                  size: 14, color: Color(0xFFF59E0B)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Offline — showing cached attendance records',
                  style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFFF59E0B),
                      fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),

        // header
        Padding(
          padding: EdgeInsets.fromLTRB(
              20, widget.isDialog ? 2 : 8, 20, 0),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  accent.withOpacity(0.2),
                  accent.withOpacity(0.08),
                ]),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                  isLecture
                      ? Icons.school_rounded
                      : Icons.groups_2_rounded,
                  color: accent,
                  size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.courseTitle,
                          style: TextStyle(
                              fontSize: isSmall ? 15 : 17,
                              fontWeight: FontWeight.bold),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(
                        '${s.courseCode}'
                            '${groupLabel != null ? '  •  $groupLabel' : ''}'
                            '  •  ${DateFormat('EEE, MMM d, yyyy').format(s.meetingDate)}',
                        style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withOpacity(0.5)),
                      ),
                    ])),
          ]),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Wrap(spacing: 10, runSpacing: 8, children: [
            _badge(
                Icons.access_time_rounded,
                '${_fmt(s.startTime)} – ${_fmt(s.endTime)}',
                AppColors.secondaryOrange),
            _badge(
                Icons.how_to_reg_rounded,
                '${_records.isNotEmpty ? _records.where((r) => r.isPresent).length : s.totalAttendees ?? 0} Present',
                AppColors.accentGreen),
            if (groupLabel != null)
              _badge(
                  Icons.group_rounded, groupLabel, AppColors.accentPurple),
          ]),
        ),
        const Divider(height: 1),

        Padding(
          padding:
          const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Attendance Records',
                  style: TextStyle(
                      fontSize: isSmall ? 13 : 15,
                      fontWeight: FontWeight.bold,
                      color: cs.onSurface)),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _generateReport,
                icon:
                const Icon(Icons.file_download_rounded, size: 15),
                label: Text(isSmall ? 'Report' : 'Generate Report'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(
                      horizontal: isSmall ? 10 : 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  textStyle: TextStyle(
                      fontSize: isSmall ? 11 : 13,
                      fontWeight: FontWeight.w600),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildRecords(isDark, cs, isSmall)),
      ],
    );
  }

  Widget _buildRecords(bool isDark, ColorScheme cs, bool isSmall) {
    if (_isLoading) {
      return Center(
          child: CircularProgressIndicator(
              color: AppColors.primaryBlue, strokeWidth: 2.5));
    }
    if (_error != null) {
      return Center(
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 40),
                const SizedBox(height: 12),
                Text('Failed to load records',
                    style: TextStyle(color: Colors.red[400])),
                const SizedBox(height: 12),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ]));
    }
    if (_records.isEmpty) {
      return Center(
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_off_rounded,
                    size: 48, color: Colors.grey[400]),
                const SizedBox(height: 12),
                Text('No attendance records',
                    style:
                    TextStyle(fontSize: 15, color: Colors.grey[500])),
                const SizedBox(height: 4),
                Text(
                  widget.isOnline
                      ? 'No students scanned during this session.'
                      : 'No cached records — open while online to cache them.',
                  style: TextStyle(fontSize: 12, color: Colors.grey[400]),
                  textAlign: TextAlign.center,
                ),
              ]));
    }
    return ListView.separated(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemCount: _records.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) =>
          _recordTile(_records[i], i, isDark, cs, isSmall),
    );
  }

  Widget _badge(IconData icon, String label, Color color) => Container(
    padding:
    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withOpacity(0.3)),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: color),
      const SizedBox(width: 6),
      Text(label,
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color)),
    ]),
  );

  Widget _recordTile(AttendanceRecord r, int i, bool isDark,
      ColorScheme cs, bool isSmall) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: isSmall ? 12 : 14, vertical: isSmall ? 10 : 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.04)
            : const Color(0xFFF7F9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: r.isPresent
                ? AppColors.accentGreen.withOpacity(0.2)
                : Colors.red.withOpacity(0.15)),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: isSmall ? 16 : 19,
          backgroundColor: AppColors.primaryBlue.withOpacity(0.1),
          child: Text('${i + 1}',
              style: TextStyle(
                  fontSize: isSmall ? 11 : 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBlue)),
        ),
        const SizedBox(width: 12),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.studentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: isSmall ? 13 : 14)),
                  const SizedBox(height: 2),
                  Text(
                      '${r.studentCode}  •  ${DateFormat('h:mm a').format(r.scanTime)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: isSmall ? 11 : 12,
                          color: cs.onSurface.withOpacity(0.5))),
                ])),
        Container(
          padding: EdgeInsets.symmetric(
              horizontal: isSmall ? 8 : 10, vertical: 5),
          decoration: BoxDecoration(
            color: r.isPresent
                ? AppColors.accentGreen.withOpacity(0.12)
                : Colors.red.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
              r.isPresent
                  ? Icons.check_circle_rounded
                  : Icons.cancel_rounded,
              size: isSmall ? 12 : 14,
              color: r.isPresent ? AppColors.accentGreen : Colors.red,
            ),
            const SizedBox(width: 4),
            Text(r.isPresent ? 'Present' : 'Absent',
                style: TextStyle(
                    fontSize: isSmall ? 10 : 11,
                    fontWeight: FontWeight.w700,
                    color: r.isPresent
                        ? AppColors.accentGreen
                        : Colors.red)),
          ]),
        ),
      ]),
    );
  }

  String _fmt(String t) {
    if (t.isEmpty) return '--';
    try {
      final p = t.split(':');
      final h = int.parse(p[0]);
      final m = p.length > 1 ? int.parse(p[1]) : 0;
      final hr = h % 12 == 0 ? 12 : h % 12;
      return '$hr:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
    } catch (_) {
      return t;
    }
  }
}

// ─── Detail Sheet ─────────────────────────────────────────────────────────────

class _DetailSheet extends StatelessWidget {
  final PastSession session;
  final PastSessionsDataSource dataSource;
  final String facultyName;
  final bool isOnline;

  const _DetailSheet({
    required this.session,
    required this.dataSource,
    required this.facultyName,
    this.isOnline = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: isDark ? cs.surface : Colors.white,
          borderRadius:
          const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: _DetailContent(
          session: session,
          dataSource: dataSource,
          facultyName: facultyName,
          isDialog: false,
          isOnline: isOnline,
          scrollController: ctrl,
        ),
      ),
    );
  }
}