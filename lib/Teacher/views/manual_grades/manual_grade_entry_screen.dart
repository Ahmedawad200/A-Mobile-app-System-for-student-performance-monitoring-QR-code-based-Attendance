import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../../../services/auth_service.dart';
import '../../../services/secure_storage_service.dart';
import '../../../services/storage_keys.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/skeleton/skeleton_screens.dart';
import 'excel_grade_upload_screen.dart';
import '../widgets/custom_app_bar.dart';

/// Manual Grade Entry Screen — enter grades for students manually.
/// Supports full offline mode with SQLite queuing and auto-sync.
///
/// DB columns written to evaluationsheet:
///   studentid, lectureofferingid  (composite PK)
///   midterm, quizzes, assignments, labscore, finalexam, totalgrade
///
/// NOTE: MiniProject has no dedicated DB column — its score is folded
/// into the `assignments` total, which is the correct academic mapping.
class ManualGradeEntryScreen extends StatefulWidget {
  final String facultyId;
  final String role;

  const ManualGradeEntryScreen({
    super.key,
    required this.facultyId,
    required this.role,
  });

  @override
  State<ManualGradeEntryScreen> createState() => _ManualGradeEntryScreenState();
}

class _ManualGradeEntryScreenState extends State<ManualGradeEntryScreen> {
  static const String _allGroupsValue = '__ALL_GROUPS__';
  final _supabase = Supabase.instance.client;

  // ── data ───────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _allStudents = [];
  List<Map<String, dynamic>> _filteredStudents = [];

  /// studentId → (gradeType → controller)
  final Map<String, Map<String, TextEditingController>> _gradeControllers = {};

  String? _selectedCourseBase;
  String? _selectedCourse;
  List<Map<String, dynamic>> _groupOptions = [];
  bool _courseHasLab = false;
  bool _courseHasMiniProject = false;

  String _selectedGradeType = 'Midterm';
  bool _isLoading = false;
  String _searchQuery = '';

  int _assignmentCount = 3;
  int _quizCount = 3;

  // ── offline / connectivity ──────────────────────────────────────────────────
  bool _isOnline = true;
  int _pendingCount = 0;
  bool _isSyncing = false;
  final Map<String, String> _studentOfferingMap = {};
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  final TextEditingController _searchController = TextEditingController();
  bool get _isTaRole =>
      widget.role == 'teacher_assistant' || widget.role == 'ta';

  // ── lifecycle ───────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _initConnectivityThenLoad();
    _refreshPendingCount();
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _searchController.dispose();
    for (final m in _gradeControllers.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  // ── connectivity ────────────────────────────────────────────────────────────

  Future<void> _initConnectivityThenLoad() async {
    final results = await Connectivity().checkConnectivity();
    _handleConnectivityChange(results);
    _connectivitySubscription =
        Connectivity().onConnectivityChanged.listen(_handleConnectivityChange);
    _loadCourses();
  }

  void _handleConnectivityChange(List<ConnectivityResult> results) {
    final isOnline = results.any((r) => r != ConnectivityResult.none);
    if (mounted) setState(() => _isOnline = isOnline);
    if (isOnline && _pendingCount > 0) _autoSync();
  }

  Future<void> _refreshPendingCount() async {
    final count = await OfflineGradeService.getPendingCount();
    if (mounted) setState(() => _pendingCount = count);
  }

  Future<void> _autoSync() async {
    if (_isSyncing || !mounted) return;
    setState(() => _isSyncing = true);
    try {
      final result = await OfflineGradeService.syncAll();
      await _refreshPendingCount();
      if (mounted && result.synced > 0) {
        _showSnackBar(
          '✅ Synced ${result.synced} offline grade record(s) successfully',
          isError: false,
        );
      }
      if (mounted && result.failed > 0) {
        _showSnackBar(
          '⚠️ ${result.failed} record(s) failed to sync. Will retry later.',
          isError: true,
        );
      }
    } catch (e) {
      debugPrint('Auto-sync error: $e');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  // ── data loading ────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _deduplicateCourses(
      List<Map<String, dynamic>> rows) {
    final seen = <String>{};
    final unique = <Map<String, dynamic>>[];
    for (final row in rows) {
      final parsed = _parseCourseRow(row);
      final cd = parsed.courseData;
      final code = cd?['coursecode']?.toString().trim() ?? '';
      final name = cd?['coursename']?.toString().trim() ?? '';
      final courseKey = '${code.toLowerCase()}|${name.toLowerCase()}';
      if (courseKey == '|' || seen.contains(courseKey)) continue;
      seen.add(courseKey);
      unique.add(row);
    }
    return unique;
  }

  String _courseBaseKey(Map<String, dynamic> row) {
    final parsed = _parseCourseRow(row);
    final code = parsed.courseData?['coursecode']?.toString() ?? '';
    return code.trim();
  }

  String _groupTagFromOfferingId(String offeringId) {
    final normalized = offeringId.toUpperCase();
    final secMatch = RegExp(r'SEC\s*0*(\d+)').firstMatch(normalized);
    if (secMatch != null) return 'G${secMatch.group(1)}';
    final gMatch = RegExp(r'(^|-)G\s*0*(\d+)($|-)').firstMatch(normalized);
    if (gMatch != null) return 'G${gMatch.group(2)}';
    final parts = offeringId.split('-');
    final last = parts.isNotEmpty ? parts.last : '';
    return last.isEmpty ? offeringId : last;
  }

  bool _parseHasLab(dynamic raw) {
    if (raw == null) return false;
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final v = raw.trim().toUpperCase();
      return v == 'YES' || v == 'TRUE' || v == '1';
    }
    return false;
  }

  bool _parseHasProject(Map<String, dynamic>? courseData) {
    if (courseData == null) return false;
    final raw = courseData['hasproject'] ??
        courseData['has_project'] ??
        courseData['project'] ??
        courseData['mini_project'];
    if (raw == null) return false;
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final v = raw.trim().toUpperCase();
      return v == 'YES' || v == 'TRUE' || v == '1';
    }
    return false;
  }

  Future<void> _loadCourses() async {
    setState(() => _isLoading = true);
    try {
      if (!_isOnline) {
        final cached =
        await OfflineGradeService.getCachedCourses(widget.facultyId);
        if (cached != null && cached.isNotEmpty) {
          setState(() => _courses = _deduplicateCourses(cached));
        } else {
          _showSnackBar(
            'No cached courses available. Please connect to load courses.',
            isError: true,
          );
        }
        return;
      }

      List<Map<String, dynamic>> fetched;

      if (widget.role == 'faculty') {
        // Faculty: lecturecourseoffering filtered by facultysnn
        final response = await _supabase
            .from('lecturecourseoffering')
            .select('lectureofferingid, coursecode, academicyear, semester, '
            'course(coursecode, coursename, haslab)')
            .eq('facultysnn', widget.facultyId);
        fetched = List<Map<String, dynamic>>.from(response as List);
      } else {
        // FIX: sectionta columns are sectiontaid, sectionofferingid, tasnn.
        // Join to sectioncourseoffering via the sectionofferingid FK.
        final response = await _supabase
            .from('sectionta')
            .select('sectiontaid, sectionofferingid, '
            'sectioncourseoffering(sectionofferingid, coursecode, groupnumber, academicyear, semester, '
            'course(coursecode, coursename, haslab))')
            .eq('tasnn', widget.facultyId);
        fetched = List<Map<String, dynamic>>.from(response as List);
      }

      setState(() => _courses = fetched);
      unawaited(
        OfflineGradeService.cacheCourses(widget.facultyId, fetched)
            .catchError((_) {}),
      );
    } catch (e) {
      final cached =
      await OfflineGradeService.getCachedCourses(widget.facultyId);
        if (cached != null && cached.isNotEmpty) {
          setState(() => _courses = cached);
        _showSnackBar('Using cached courses (network error)', isError: false);
      } else {
        _showSnackBar(ErrorMessages.toUserMessage(e.toString()), isError: true);
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadStudents() async {
    if (_selectedCourse == null) return;
    final courseKeyAtRequest = _selectedCourse!;
    final bool allGroupsSelected =
        widget.role == 'faculty' && courseKeyAtRequest == _allGroupsValue;
    setState(() => _isLoading = true);

    try {
      _studentOfferingMap.clear();
      if (!_isOnline) {
        final cacheKey = allGroupsSelected
            ? '${_selectedCourseBase ?? ''}|all'
            : _selectedCourse!;
        final cached =
        await OfflineGradeService.getCachedStudents(cacheKey);
        if (cached != null && cached.isNotEmpty) {
          _initControllers(cached);
          setState(() {
            _allStudents = cached;
            _filteredStudents = cached;
          });
        } else {
          setState(() {
            _allStudents = [];
            _filteredStudents = [];
          });
          _showSnackBar(
            'No cached students for this course. '
                'Open this course while online first to enable offline use.',
            isError: true,
          );
        }
        return;
      }

      List<Map<String, dynamic>> studentsList;

      if (widget.role == 'faculty') {
        if (allGroupsSelected) {
          final offeringIds = _groupOptions
              .map((r) => _parseCourseRow(r).id)
              .where((id) => id.isNotEmpty)
              .toList();
          final response = await _supabase
              .from('lectureenrollment')
              .select('lectureofferingid, studentid, student(studentid, fullname, email)')
              .inFilter('lectureofferingid', offeringIds);
          final rows = List<Map<String, dynamic>>.from(response as List);
          final seen = <String>{};
          studentsList = [];
          for (final row in rows) {
            final sid = row['studentid']?.toString() ?? '';
            final oid = row['lectureofferingid']?.toString() ?? '';
            if (sid.isEmpty) continue;
            if (oid.isNotEmpty) _studentOfferingMap[sid] = oid;
            if (seen.add(sid)) studentsList.add(row);
          }
        } else {
          final response = await _supabase
              .from('lectureenrollment')
              .select('studentid, student(studentid, fullname, email)')
              .eq('lectureofferingid', _selectedCourse!);
          studentsList = List<Map<String, dynamic>>.from(response as List);
        }
      } else {
        // TA: load students across all section groups for the selected base course.
        final selectedRow = _groupOptions.isNotEmpty
            ? _groupOptions.first
            : _courses.firstWhere(
                (r) => _courseBaseKey(r) == (_selectedCourseBase ?? ''),
                orElse: () => {},
              );
        final parsed = _parseCourseRow(selectedRow);
        final selectedCode = parsed.courseData?['coursecode']?.toString();
        final semester = selectedRow['sectioncourseoffering']?['semester']?.toString();
        final year = selectedRow['sectioncourseoffering']?['academicyear']?.toString();

        if (selectedCode != null &&
            selectedCode.isNotEmpty &&
            semester != null &&
            year != null) {
          final offerings = await _supabase
              .from('sectionta')
              .select(
                  'sectionofferingid, sectioncourseoffering!inner(coursecode, semester, academicyear)')
              .eq('tasnn', widget.facultyId)
              .eq('sectioncourseoffering.coursecode', selectedCode)
              .eq('sectioncourseoffering.semester', semester)
              .eq('sectioncourseoffering.academicyear', year);

          final sectionIds = List<Map<String, dynamic>>.from(offerings as List)
              .map((e) => e['sectionofferingid']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList();

          final response = await _supabase
              .from('sectionenrollment')
              .select('sectionofferingid, studentid, student(studentid, fullname, email)')
              .inFilter('sectionofferingid', sectionIds);

          final rows = List<Map<String, dynamic>>.from(response as List);
          final seen = <String>{};
          studentsList = [];
          for (final row in rows) {
            final sid = row['studentid']?.toString() ?? '';
            if (sid.isEmpty) continue;
            if (seen.add(sid)) studentsList.add(row);
          }
        } else {
          final response = await _supabase
              .from('sectionenrollment')
              .select('studentid, student(studentid, fullname, email)')
              .eq('sectionofferingid', _selectedCourse!);
          studentsList = List<Map<String, dynamic>>.from(response as List);
        }
      }

      _initControllers(studentsList);

      setState(() {
        _allStudents = studentsList;
        _filteredStudents = studentsList;
      });

      // Pre-fill existing grades in background so list renders immediately.
      if (widget.role == 'faculty') {
        unawaited(_loadExistingGrades().then((_) {
          if (mounted && _selectedCourse == courseKeyAtRequest) {
            setState(() {});
          }
        }));
      }

      final cacheKey = allGroupsSelected
          ? '${_selectedCourseBase ?? ''}|all'
          : _selectedCourse!;
      unawaited(
        OfflineGradeService.cacheStudents(cacheKey, studentsList)
            .catchError((_) {}),
      );
    } catch (e) {
      final cacheKey = allGroupsSelected
          ? '${_selectedCourseBase ?? ''}|all'
          : _selectedCourse!;
      final cached =
      await OfflineGradeService.getCachedStudents(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        _initControllers(cached);
        setState(() {
          _allStudents = cached;
          _filteredStudents = cached;
        });
        _showSnackBar(
            'Using cached student list (network error)', isError: false);
      } else {
        _showSnackBar(ErrorMessages.toUserMessage(e.toString()), isError: true);
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  /// Create one TextEditingController per grade-type per student.
  /// Always pre-creates all possible slots (up to 10 quizzes/assignments)
  /// so toggling counts never causes a missing-controller crash.
  void _initControllers(List<Map<String, dynamic>> students) {
    // Dispose old controllers first
    for (final m in _gradeControllers.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    _gradeControllers.clear();

    for (final student in students) {
      final sid = _getStudentId(student);
      if (sid.isEmpty) continue;
      _gradeControllers[sid] = {
        'Midterm': TextEditingController(),
        'Final': TextEditingController(),
        'Lab': TextEditingController(),
        'MiniProject': TextEditingController(),
      };
      for (int i = 1; i <= 10; i++) {
        _gradeControllers[sid]!['Quiz$i'] = TextEditingController();
        _gradeControllers[sid]!['Assignment$i'] = TextEditingController();
      }
    }
  }

  /// Pre-fill controllers with values already stored in evaluationsheet.
  ///
  /// FIX: select uses the real DB columns `assignments` and `quizzes`,
  /// NOT the non-existent `yearwork` column.
  /// Individual quiz/assignment slots cannot be reverse-engineered from
  /// the stored totals, so only midterm, final, and lab are pre-filled.
  Future<void> _loadExistingGrades() async {
    if (_selectedCourse == null) return;
    try {
      final response = _selectedCourse == _allGroupsValue
          ? await _supabase
              .from('evaluationsheet')
              .select('studentid, midterm, assignments, quizzes, labscore, finalexam')
              .inFilter(
                'lectureofferingid',
                _groupOptions
                    .map((r) => _parseCourseRow(r).id)
                    .where((id) => id.isNotEmpty)
                    .toList(),
              )
          : await _supabase
              .from('evaluationsheet')
              .select('studentid, midterm, assignments, quizzes, labscore, finalexam')
              .eq('lectureofferingid', _selectedCourse!);

      for (final grade in List<Map<String, dynamic>>.from(response as List)) {
        final sid = grade['studentid']?.toString();
        if (sid == null || !_gradeControllers.containsKey(sid)) continue;
        final c = _gradeControllers[sid]!;

        if (grade['midterm'] != null) {
          c['Midterm']!.text = grade['midterm'].toString();
        }
        if (grade['finalexam'] != null) {
          c['Final']!.text = grade['finalexam'].toString();
        }
        if (grade['labscore'] != null && _courseHasLab) {
          c['Lab']!.text = grade['labscore'].toString();
        }
        // quizzes / assignments are aggregate totals in the DB —
        // we cannot split them back into Quiz1…QuizN, so individual
        // fields remain blank for re-entry.
      }
    } catch (e) {
      debugPrint('Error loading existing grades: $e');
    }
  }

  // ── helpers ─────────────────────────────────────────────────────────────────

  List<String> _getAvailableGradeTypes() => [
    'Midterm',
    for (int i = 1; i <= _quizCount; i++) 'Quiz$i',
    for (int i = 1; i <= _assignmentCount; i++) 'Assignment$i',
    if (_courseHasMiniProject) 'MiniProject',
    if (_courseHasLab) 'Lab',
    if (!_isTaRole) 'Final',
  ];

  int _getMaxGrade() {
    if (_selectedGradeType == 'Midterm') return 20;
    if (_selectedGradeType == 'Final') return _courseHasLab ? 50 : 60;
    if (_selectedGradeType.startsWith('Quiz')) return 5;
    if (_selectedGradeType.startsWith('Assignment')) return 5;
    if (_selectedGradeType == 'MiniProject') return 10;
    if (_selectedGradeType == 'Lab') return 10;
    return 100;
  }

  static const double _maxMidterm = 20.0;
  static const double _maxQuizzesStored = 5.0;
  static const double _maxAssignmentsStored = 5.0;
  static const double _maxAttendance = 10.0; // handled outside this screen
  static const double _maxLab = 10.0;

  double _maxFinal() => _courseHasLab ? 50.0 : 60.0;

  double _rawQuizzesMax() => _quizCount * 5.0;

  double _rawAssignmentsMax() =>
      (_assignmentCount * 5.0) + (_courseHasMiniProject ? 10.0 : 0.0);

  double _parseVal(String? text) =>
      (text == null || text.isEmpty) ? 0.0 : (double.tryParse(text) ?? 0.0);

  int _toDbInt(double value) => value.round();

  String _friendlyGradeSaveError(Object error) {
    final raw = error.toString();
    final lower = raw.toLowerCase();
    if (lower.contains('22p02') ||
        lower.contains('invalid input syntax for type integer') ||
        lower.contains('postgrestexception')) {
      return 'Could not save grade due to invalid numeric format. '
          'Please enter whole-number grades and try again.';
    }
    if (lower.contains('network') ||
        lower.contains('socket') ||
        lower.contains('connection') ||
        lower.contains('timeout')) {
      return 'Network issue while saving grades. Please try again.';
    }
    return 'Failed to save grades. Please try again.';
  }

  String _getStudentName(Map<String, dynamic> student) {
    final d = student['student'] as Map<String, dynamic>?;
    return d?['fullname'] as String? ?? 'Unknown Student';
  }

  String _getStudentId(Map<String, dynamic> student) =>
      student['studentid']?.toString() ?? '';

  void _filterStudents(String query) {
    setState(() {
      _searchQuery = query;
      _filteredStudents = query.isEmpty
          ? _allStudents
          : _allStudents.where((s) {
        final q = query.toLowerCase();
        return _getStudentName(s).toLowerCase().contains(q) ||
            _getStudentId(s).toLowerCase().contains(q);
      }).toList();
    });
  }

  /// Extract the offering ID and course metadata from a raw course row,
  /// handling both faculty (lecturecourseoffering) and TA (sectionta) shapes.
  ({String id, Map<String, dynamic>? courseData, String? academicYear, String? semester}) _parseCourseRow(
      Map<String, dynamic> row) {
    if (widget.role == 'faculty') {
      return (
      id: row['lectureofferingid']?.toString() ?? '',
      courseData: row['course'] as Map<String, dynamic>?,
      academicYear: row['academicyear']?.toString(),
      semester: row['semester']?.toString(),
      );
    }
    final so = row['sectioncourseoffering'] as Map<String, dynamic>?;
    return (
    id: so?['sectionofferingid']?.toString() ?? '',
    courseData: so?['course'] as Map<String, dynamic>?,
    academicYear: so?['academicyear']?.toString(),
    semester: so?['semester']?.toString(),
    );
  }

  // ── validation ──────────────────────────────────────────────────────────────

  bool _validateGrade(String value, int max) {
    final g = double.tryParse(value);
    return g != null && g >= 0 && g <= max;
  }

  List<String> _validateAllGrades() {
    final errors = <String>[];
    for (final student in _filteredStudents) {
      final sid = _getStudentId(student);
      final c = _gradeControllers[sid];
      if (c == null) continue;
      final name = _getStudentName(student);

      void check(String key, int max, String label) {
        final t = c[key]?.text ?? '';
        if (t.isNotEmpty && !_validateGrade(t, max)) {
          errors.add('$name: Invalid $label (max $max pts)');
        }
      }

      check('Midterm', 20, 'midterm grade');
      for (int i = 1; i <= _quizCount; i++) {
        check('Quiz$i', 5, 'Quiz $i');
      }
      for (int i = 1; i <= _assignmentCount; i++) {
        check('Assignment$i', 5, 'Assignment $i');
      }
      if (_courseHasMiniProject) check('MiniProject', 10, 'mini project');
      if (_courseHasLab) check('Lab', 10, 'lab score');
      if (!_isTaRole) {
        check('Final', _courseHasLab ? 50 : 60, 'final exam');
      }
    }
    return errors;
  }

  // ── submit ──────────────────────────────────────────────────────────────────

  Future<void> _submitGrades() async {
    if (_selectedCourse == null || _filteredStudents.isEmpty) {
      _showSnackBar('Please select a course and load students', isError: true);
      return;
    }
    if (_isTaRole && _selectedGradeType == 'Final') {
      _showSnackBar(
        'Only faculty can enter or submit Final grades.',
        isError: true,
      );
      return;
    }

    final errors = _validateAllGrades();
    if (errors.isNotEmpty) {
      _showSnackBar('Validation error — ${errors.first}', isError: true);
      return;
    }
    final canProceed = await AuthService.canRunSensitiveAction();
    if (!canProceed) {
      _showSnackBar(
        'Session confirmation required. Please login again before submitting grades.',
        isError: true,
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final gradeUpdates = _buildGradeUpdates();

      if (gradeUpdates.isEmpty) {
        _showSnackBar('No grades entered — nothing to save', isError: true);
        return;
      }

      await _saveGradeUpdates(
        gradeUpdates,
        successMessage: 'Grades saved for ${gradeUpdates.length} student(s)',
      );
    } catch (e) {
      if (mounted) {
        _showSnackBar(_friendlyGradeSaveError(e), isError: true);
      }
      debugPrint('Error saving grades: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitSingleStudent(Map<String, dynamic> student) async {
    if (_selectedCourse == null) {
      _showSnackBar('Please select a course first', isError: true);
      return;
    }
    if (_isTaRole && _selectedGradeType == 'Final') {
      _showSnackBar('Only faculty can enter or submit Final grades.', isError: true);
      return;
    }

    final sid = _getStudentId(student);
    if (sid.isEmpty) return;
    final controller = _gradeControllers[sid]?[_selectedGradeType];
    final text = controller?.text.trim() ?? '';
    if (text.isEmpty) {
      _showSnackBar('Enter a grade first, then submit', isError: true);
      return;
    }
    if (!_validateGrade(text, _getMaxGrade())) {
      _showSnackBar('Grade must be between 0 and ${_getMaxGrade()}', isError: true);
      return;
    }
    final canProceed = await AuthService.canRunSensitiveAction();
    if (!canProceed) {
      _showSnackBar(
        'Session confirmation required. Please login again before submitting grades.',
        isError: true,
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final gradeUpdates = _buildGradeUpdates(onlyStudentIds: {sid});
      if (gradeUpdates.isEmpty) {
        _showSnackBar('No valid grade data to save for this student', isError: true);
        return;
      }
      await _saveGradeUpdates(
        gradeUpdates,
        successMessage: 'Saved for ${_getStudentName(student)}',
      );
    } catch (e) {
      _showSnackBar(_friendlyGradeSaveError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveGradeUpdates(
    List<Map<String, dynamic>> gradeUpdates, {
    required String successMessage,
  }) async {
    final count = gradeUpdates.length;
    if (_isOnline) {
      await _supabase.from('evaluationsheet').upsert(
        gradeUpdates,
        onConflict: 'studentid,lectureofferingid',
      );
      if (mounted) {
        _showSnackBar(successMessage, isError: false);
      }
      return;
    }

    final record = PendingGradeRecord(
      courseId: _selectedCourse!,
      gradeUpdates: gradeUpdates, // already DB-aligned
      courseHasLab: _courseHasLab,
      createdAt: DateTime.now(),
    );
    await OfflineGradeService.saveOffline(record);
    await _refreshPendingCount();
    if (mounted) {
      _showSnackBar(
        'Grades for $count student(s) saved offline — will sync when online',
        isError: false,
      );
    }
  }

  /// Build upsert rows aligned with the real evaluationsheet schema.
  ///
  /// FIX — column mapping:
  ///   `quizzes`     = sum of all Quiz grades
  ///   `assignments` = sum of all Assignment grades + MiniProject (if any)
  ///   `yearwork`    = REMOVED (column does not exist in the DB)
  ///   `totalgrade`  = omitted here to avoid inconsistent totals; computed
  ///                  by existing app/server flows from canonical fields.
  List<Map<String, dynamic>> _buildGradeUpdates({Set<String>? onlyStudentIds}) {
    final updates = <Map<String, dynamic>>[];

    for (final student in _filteredStudents) {
      final sid = _getStudentId(student);
      if (sid.isEmpty) continue;
      if (onlyStudentIds != null && !onlyStudentIds.contains(sid)) continue;
      final c = _gradeControllers[sid];
      if (c == null) continue;

      final midterm = _parseVal(c['Midterm']?.text);
      final finalExam = _isTaRole ? null : _parseVal(c['Final']?.text);
      final labScore = _courseHasLab ? _parseVal(c['Lab']?.text) : null;

      double quizzesRawTotal = 0;
      for (int i = 1; i <= _quizCount; i++) {
        quizzesRawTotal += _parseVal(c['Quiz$i']?.text);
      }

      // assignments column = assignments + miniproject (both map to same column)
      double assignmentsRawTotal = 0;
      for (int i = 1; i <= _assignmentCount; i++) {
        assignmentsRawTotal += _parseVal(c['Assignment$i']?.text);
      }
      if (_courseHasMiniProject) {
        assignmentsRawTotal += _parseVal(c['MiniProject']?.text);
      }

      // App-wide canonical ranges: quizzes 0..5, assignments 0..5.
      final quizzesTotal = _rawQuizzesMax() > 0
          ? ((quizzesRawTotal / _rawQuizzesMax()) * _maxQuizzesStored)
              .clamp(0.0, _maxQuizzesStored)
          : 0.0;
      final assignmentsTotal = _rawAssignmentsMax() > 0
          ? ((assignmentsRawTotal / _rawAssignmentsMax()) *
                  _maxAssignmentsStored)
              .clamp(0.0, _maxAssignmentsStored)
          : 0.0;

      // Skip students where nothing was entered at all
      final hasAnyGrade = midterm != 0 ||
          quizzesRawTotal != 0 ||
          assignmentsRawTotal != 0 ||
          (finalExam != null && finalExam != 0) ||
          (labScore != null && labScore != 0);
      if (!hasAnyGrade) continue;

      final row = <String, dynamic>{
        'studentid': sid,
        'lectureofferingid': _selectedCourse == _allGroupsValue
            ? _studentOfferingMap[sid]
            : _selectedCourse,
        'midterm': _toDbInt(midterm),
        'quizzes': _toDbInt(quizzesTotal), // DB int-compatible
        'assignments': _toDbInt(assignmentsTotal), // DB int-compatible
      };
      if (row['lectureofferingid'] == null) continue;
      if (finalExam != null) row['finalexam'] = _toDbInt(finalExam);
      if (labScore != null) row['labscore'] = _toDbInt(labScore);

      updates.add(row);
    }
    return updates;
  }

  // ── snackbar / dialog ───────────────────────────────────────────────────────

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(this.context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError ? AppColors.accentRed : AppColors.accentGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _showGradeDistributionDialog() {
    final total = 100.0;

    showDialog(
      context: this.context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final colorScheme = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;

        return AlertDialog(
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: isDark ? colorScheme.surface : Colors.white,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.info_outline,
                    color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              const Text('Grade Distribution'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _distItem('Midterm', _maxMidterm.toInt(), total.toInt(), colorScheme,
                    Icons.school_outlined),
                const Divider(height: 16),
                _distItem(
                    'Quizzes', _maxQuizzesStored.toInt(), total.toInt(), colorScheme,
                    Icons.quiz_outlined,
                    subtitle:
                        '$_quizCount item(s) are normalised to ${_maxQuizzesStored.toInt()} pts'),
                const Divider(height: 16),
                _distItem(
                    'Assignments',
                    _maxAssignmentsStored.toInt(),
                    total.toInt(),
                    colorScheme,
                    Icons.assignment_outlined,
                    subtitle: _courseHasMiniProject
                        ? 'Assignments + Project are normalised to ${_maxAssignmentsStored.toInt()} pts'
                        : '$_assignmentCount item(s) are normalised to ${_maxAssignmentsStored.toInt()} pts'),
                if (_courseHasLab) ...[
                  const Divider(height: 16),
                  _distItem('Lab', _maxLab.toInt(), total.toInt(), colorScheme,
                      Icons.science_outlined),
                ],
                const Divider(height: 16),
                _distItem('Final Exam', _maxFinal().toInt(), total.toInt(),
                    colorScheme, Icons.checklist_rtl_outlined),
                const Divider(height: 16),
                _distItem(
                  'Attendance',
                  _maxAttendance.toInt(),
                  total.toInt(),
                  colorScheme,
                  Icons.event_available_outlined,
                  subtitle: 'Filled from attendance module',
                ),
                const Divider(height: 20, thickness: 2),
                _distItem('Total', total.toInt(), total.toInt(), colorScheme,
                    Icons.calculate_outlined,
                    isBold: true),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppColors.primaryBlue.withOpacity(0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lightbulb_outline,
                          color: AppColors.primaryBlue, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'This screen saves quizzes/assignments on the '
                              'canonical app scale (0..5 each). Attendance is '
                              'managed by attendance records and completes the '
                              'full 100-point total.',
                          style: TextStyle(
                              fontSize: 12,
                              color:
                              colorScheme.onSurface.withOpacity(0.8)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _distItem(
      String label,
      int points,
      int maxTotal,
      ColorScheme colorScheme,
      IconData icon, {
        String? subtitle,
        bool isBold = false,
      }) {
    final pct =
    maxTotal > 0 ? (points / maxTotal * 100).toStringAsFixed(1) : '0.0';
    return Row(
      children: [
        Icon(icon, color: AppColors.primaryBlue, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontWeight:
                      isBold ? FontWeight.bold : FontWeight.w500,
                      fontSize: isBold ? 15 : 14,
                      color: colorScheme.onSurface)),
              if (subtitle != null)
                Text(subtitle,
                    style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurface.withOpacity(0.6))),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('$points pts',
                style: TextStyle(
                    fontWeight:
                    isBold ? FontWeight.bold : FontWeight.w600,
                    fontSize: isBold ? 15 : 14,
                    color: colorScheme.onSurface)),
            Text('$pct%',
                style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurface.withOpacity(0.6))),
          ],
        ),
      ],
    );
  }

  // ── build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: const CustomAppBar(title: 'Manual Grade Entry'),
      floatingActionButton: (_selectedCourse != null && _allStudents.isNotEmpty)
          ? _buildQuickSubmitFab()
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      body: AnimatedGradientBackground(
        child: Column(
          children: [
            _buildConnectivityBanner(colorScheme),
            if (_pendingCount > 0 && _isOnline)
              _buildSyncBar(colorScheme, isDark),
            Expanded(
              child: _isLoading
                  ? _buildGradesLoadingSkeleton(context, isDark)
                  : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeaderCard(colorScheme, isDark),
                    const SizedBox(height: 12),
                    _buildExcelUploadButton(),
                    const SizedBox(height: 24),
                    _buildCourseSelection(colorScheme, isDark),
                    const SizedBox(height: 20),
                    if (_selectedCourse != null) ...[
                      _buildCourseSettings(colorScheme, isDark),
                      const SizedBox(height: 20),
                    ],
                    if (_allStudents.isNotEmpty) ...[
                      _buildGradeTypeSelector(colorScheme, isDark),
                      const SizedBox(height: 20),
                      _buildStudentSearch(colorScheme, isDark),
                      const SizedBox(height: 16),
                      _buildStudentsList(colorScheme, isDark),
                      const SizedBox(height: 24),
                      _buildSubmitButton(),
                      if (widget.role != 'faculty') ...[
                        const SizedBox(height: 12),
                        _buildTAWarning(colorScheme, isDark),
                      ],
                    ],
                    if (_selectedCourse != null &&
                        _allStudents.isEmpty &&
                        !_isLoading)
                      _buildEmptyState(colorScheme, isDark),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGradesLoadingSkeleton(BuildContext context, bool isDark) {
    return ShimmerSkeleton(
      child: Builder(
        builder: (innerContext) {
          final sk = ShimmerSkeleton.of(innerContext);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(color: sk, height: 96, borderRadius: 16),
                const SizedBox(height: 22),
                SkeletonBox(color: sk, height: 62, borderRadius: 14),
                const SizedBox(height: 18),
                SkeletonBox(color: sk, height: 56, borderRadius: 14),
                const SizedBox(height: 18),
                SkeletonBox(color: sk, height: 50, borderRadius: 12),
                const SizedBox(height: 14),
                ...List.generate(
                  6,
                  (_) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SkeletonBox(
                      color: sk,
                      height: 68,
                      borderRadius: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SkeletonBox(color: sk, height: 54, borderRadius: 14),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── connectivity UI ─────────────────────────────────────────────────────────

  Widget _buildConnectivityBanner(ColorScheme colorScheme) {
    if (_isOnline) return const SizedBox.shrink();
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFFF59E0B),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'You\'re offline — grades will be saved and synced when reconnected',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600),
            ),
          ),
          if (_pendingCount > 0)
            Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.25),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$_pendingCount pending',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSyncBar(ColorScheme colorScheme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: AppColors.primaryBlue.withOpacity(isDark ? 0.25 : 0.1),
      child: Row(
        children: [
          if (_isSyncing)
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.primaryBlue),
            )
          else
            Icon(Icons.cloud_upload_outlined,
                size: 18, color: AppColors.primaryBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isSyncing
                  ? 'Syncing $_pendingCount offline grade record(s)...'
                  : '$_pendingCount grade record(s) waiting to sync',
              style: TextStyle(
                  color: colorScheme.onSurface.withOpacity(0.8),
                  fontSize: 12,
                  fontWeight: FontWeight.w500),
            ),
          ),
          if (!_isSyncing)
            TextButton(
              onPressed: _autoSync,
              style: TextButton.styleFrom(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text('Sync Now',
                  style: TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }

  // ── form widgets ─────────────────────────────────────────────────────────────

  Widget _buildHeaderCard(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          AppColors.primaryBlue.withOpacity(isDark ? 0.2 : 0.1),
          AppColors.accentPurple.withOpacity(isDark ? 0.15 : 0.08),
        ]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.grade_rounded,
                color: Colors.white, size: 26),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Manual Grade Entry',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface)),
                const SizedBox(height: 4),
                Text(
                  widget.role == 'faculty'
                      ? 'Enter grades for students'
                      '${!_isOnline ? ' — offline mode' : ''}'
                      : 'View and prepare grades (TAs cannot submit)',
                  style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurface.withOpacity(0.6)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExcelUploadButton() {
    final canUpload = widget.role == 'faculty' || _isTaRole;
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: canUpload
            ? () {
                Navigator.of(this.context).push(
                  MaterialPageRoute(
                    builder: (_) => ExcelGradeUploadScreen(
                      facultyId: widget.facultyId,
                      role: widget.role,
                    ),
                  ),
                );
              }
            : null,
        icon: const Icon(Icons.upload_file_rounded),
        label: Text(
          canUpload
              ? 'Upload Grades from Excel / CSV'
              : 'Excel upload is unavailable for this role',
        ),
      ),
    );
  }

  Widget _buildCourseSelection(ColorScheme colorScheme, bool isDark) {
    final isTA = _isTaRole;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(isTA ? 'Select Section' : 'Select Course',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _selectedCourseBase,
          isExpanded: true,
          decoration: InputDecoration(
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                BorderSide(color: AppColors.primaryBlue, width: 2)),
            hintText: isTA ? 'Choose a section' : 'Choose a course',
            hintStyle:
            TextStyle(color: colorScheme.onSurface.withOpacity(0.4)),
            filled: true,
            fillColor: isDark ? colorScheme.surface : Colors.white,
          ),
          dropdownColor: colorScheme.surface,
          items: (() {
            final uniqueRows = _deduplicateCourses(_courses);
            return uniqueRows.map((row) {
              final parsed = _parseCourseRow(row);
              final cd = parsed.courseData;
              final code = cd?['coursecode']?.toString() ?? '';
              return DropdownMenuItem<String>(
                value: code,
                child: Text(
                  cd != null
                      ? '${cd['coursecode']} - ${cd['coursename']}'
                      : 'Unknown Course',
                  style:
                      TextStyle(fontSize: 13, color: colorScheme.onSurface),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList();
          })(),
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              _selectedCourseBase = value;
              _groupOptions = _courses.where((row) {
                return _courseBaseKey(row) == value;
              }).toList();
              final firstParsed = _groupOptions.isNotEmpty
                  ? _parseCourseRow(_groupOptions.first)
                  : (id: '', courseData: null, academicYear: null, semester: null);
              _selectedCourse = widget.role == 'faculty' && _groupOptions.length > 1
                  ? _allGroupsValue
                  : (firstParsed.id.isNotEmpty ? firstParsed.id : null);
              _allStudents.clear();
              _filteredStudents.clear();
              _searchController.clear();
              _searchQuery = '';
              _courseHasLab = _parseHasLab(firstParsed.courseData?['haslab']);
              _courseHasMiniProject = _parseHasProject(firstParsed.courseData);
            });
            _loadStudents();
          },
        ),
        if (_selectedCourseBase != null && _groupOptions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Course Groups',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.primaryBlue.withOpacity(0.25)),
              color: isDark ? colorScheme.surface : Colors.white,
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _groupOptions
                  .map((row) => _groupTagFromOfferingId(_parseCourseRow(row).id))
                  .toSet()
                  .map((g) => Chip(label: Text(g)))
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCourseSettings(ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Course Settings',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface)),
            IconButton(
              onPressed: _showGradeDistributionDialog,
              icon: Icon(Icons.info_outline, color: AppColors.primaryBlue),
              tooltip: 'View Grade Distribution',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surface : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: AppColors.secondaryOrange.withOpacity(0.2)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildCounterRow(
                label: 'Number of Assignments',
                icon: Icons.assignment_outlined,
                color: AppColors.accentPurple,
                count: _assignmentCount,
                onDecrement: _assignmentCount > 1
                    ? () => setState(() => _assignmentCount--)
                    : null,
                onIncrement: _assignmentCount < 10
                    ? () => setState(() => _assignmentCount++)
                    : null,
                colorScheme: colorScheme,
              ),
              const SizedBox(height: 12),
              Divider(color: colorScheme.outline.withOpacity(0.2)),
              const SizedBox(height: 12),
              _buildCounterRow(
                label: 'Number of Quizzes',
                icon: Icons.quiz_outlined,
                color: AppColors.secondaryOrange,
                count: _quizCount,
                onDecrement: _quizCount > 1
                    ? () => setState(() => _quizCount--)
                    : null,
                onIncrement: _quizCount < 10
                    ? () => setState(() => _quizCount++)
                    : null,
                colorScheme: colorScheme,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCounterRow({
    required String label,
    required IconData icon,
    required Color color,
    required int count,
    required VoidCallback? onDecrement,
    required VoidCallback? onIncrement,
    required ColorScheme colorScheme,
  }) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
            child: Text(label,
                style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w500))),
        Container(
          decoration: BoxDecoration(
              border: Border.all(color: color.withOpacity(0.3)),
              borderRadius: BorderRadius.circular(8)),
          child: Row(
            children: [
              IconButton(
                onPressed: onDecrement,
                icon: const Icon(Icons.remove, size: 18),
                constraints:
                const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: EdgeInsets.zero,
                color: color,
              ),
              Container(
                  width: 40,
                  alignment: Alignment.center,
                  child: Text('$count',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface))),
              IconButton(
                onPressed: onIncrement,
                icon: const Icon(Icons.add, size: 18),
                constraints:
                const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: EdgeInsets.zero,
                color: color,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGradeTypeSelector(ColorScheme colorScheme, bool isDark) {
    final types = _getAvailableGradeTypes();

    // If the current type was removed (e.g. Lab toggled off), reset safely
    if (!types.contains(_selectedGradeType)) {
      WidgetsBinding.instance.addPostFrameCallback(
              (_) => setState(() => _selectedGradeType = 'Midterm'));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Select Grade Type',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: types.map((type) {
            final isSelected = _selectedGradeType == type;
            return ChoiceChip(
              label: Text(type),
              selected: isSelected,
              onSelected: (_) =>
                  setState(() => _selectedGradeType = type),
              selectedColor: AppColors.primaryBlue,
              backgroundColor:
              isDark ? colorScheme.surface : Colors.grey[200],
              labelStyle: TextStyle(
                  color: isSelected
                      ? Colors.white
                      : colorScheme.onSurface,
                  fontWeight: isSelected
                      ? FontWeight.bold
                      : FontWeight.normal),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue
                .withOpacity(isDark ? 0.15 : 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: AppColors.primaryBlue.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline,
                  size: 20, color: AppColors.primaryBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Entering grades for: $_selectedGradeType '
                      '(Max: ${_getMaxGrade()} pts)',
                  style: TextStyle(
                      color: colorScheme.onSurface, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStudentSearch(ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Search Students',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface)),
        const SizedBox(height: 8),
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search_rounded,
                color: AppColors.primaryBlue),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
              icon: Icon(Icons.clear_rounded,
                  color: colorScheme.onSurface.withOpacity(0.5)),
              onPressed: () {
                _searchController.clear();
                _filterStudents('');
              },
            )
                : null,
            hintText: 'Search by name or ID...',
            hintStyle: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.4),
                fontSize: 14),
            filled: true,
            fillColor: isDark ? colorScheme.surface : Colors.white,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                BorderSide(color: AppColors.primaryBlue, width: 2)),
            contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          style: TextStyle(color: colorScheme.onSurface, fontSize: 14),
          onChanged: _filterStudents,
        ),
        if (_searchQuery.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Found ${_filteredStudents.length} student(s)',
              style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurface.withOpacity(0.6))),
        ],
      ],
    );
  }

  Widget _buildStudentsList(ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Enter Grades',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface)),
            Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12)),
              child: Text('${_filteredStudents.length} students',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_filteredStudents.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: isDark ? colorScheme.surface : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: AppColors.primaryBlue.withOpacity(0.2)),
            ),
            child: Center(
                child: Text('No students match your search',
                    style: TextStyle(
                        color:
                        colorScheme.onSurface.withOpacity(0.6)))),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _filteredStudents.length,
            itemBuilder: (_, index) {
              final student = _filteredStudents[index];
              final sid = _getStudentId(student);
              final name = _getStudentName(student);
              final controller =
              _gradeControllers[sid]?[_selectedGradeType];

              if (controller == null) return const SizedBox.shrink();

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: isDark ? colorScheme.surface : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: AppColors.primaryBlue.withOpacity(0.2)),
                ),
                child: ListTile(
                  leading: Container(
                    decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        shape: BoxShape.circle),
                    child: CircleAvatar(
                      backgroundColor: Colors.transparent,
                      child: Text(
                          name.isNotEmpty
                              ? name[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                  title: Text(name,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface)),
                  subtitle: Text('ID: $sid',
                      style: TextStyle(
                          color:
                          colorScheme.onSurface.withOpacity(0.6))),
                  trailing: SizedBox(
                    width: 132,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.bold),
                            decoration: InputDecoration(
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                      color: AppColors.primaryBlue
                                          .withOpacity(0.3))),
                              focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                      color: AppColors.primaryBlue, width: 2)),
                              hintText: '0',
                              hintStyle: TextStyle(
                                  color: colorScheme.onSurface
                                      .withOpacity(0.3)),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 10),
                              suffixText: '/${_getMaxGrade()}',
                              suffixStyle: TextStyle(
                                  color: colorScheme.onSurface
                                      .withOpacity(0.5),
                                  fontSize: 11),
                              filled: true,
                              fillColor: isDark
                                  ? colorScheme.surfaceContainerHighest
                                  : null,
                            ),
                            onChanged: (value) {
                              if (value.isEmpty) return;
                              final grade = double.tryParse(value);
                              if (grade == null ||
                                  grade < 0 ||
                                  grade > _getMaxGrade()) {
                                controller.text = '';
                                _showSnackBar(
                                  'Grade must be between 0 and ${_getMaxGrade()}',
                                  isError: true,
                                );
                              }
                            },
                            onSubmitted: (_) => _submitSingleStudent(student),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Submit this student',
                          icon: const Icon(Icons.check_circle_rounded),
                          color: AppColors.accentGreen,
                          onPressed: _isLoading
                              ? null
                              : () => _submitSingleStudent(student),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    final canSubmit = widget.role == 'faculty' || _isTaRole;
    final offline = !_isOnline;

    final label = !canSubmit
        ? 'Cannot Submit Grades'
        : offline
        ? 'Save Offline — Sync Later'
        : 'Save Grades (${_filteredStudents.length} students)';

    final bgColor = !canSubmit
        ? Colors.grey
        : offline
        ? const Color(0xFFF59E0B)
        : AppColors.accentGreen;

    final icon = !canSubmit
        ? Icons.lock_outline
        : offline
        ? Icons.cloud_off_rounded
        : Icons.save_rounded;

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: canSubmit ? _submitGrades : null,
        icon: Icon(icon),
        label: Text(label,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600)),
        style: ElevatedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          elevation: 0,
        ),
      ),
    );
  }

  Widget _buildQuickSubmitFab() {
    final offline = !_isOnline;
    return FloatingActionButton.extended(
      onPressed: _isLoading ? null : _submitGrades,
      backgroundColor: offline ? const Color(0xFFF59E0B) : AppColors.accentGreen,
      foregroundColor: Colors.white,
      icon: Icon(offline ? Icons.cloud_off_rounded : Icons.save_rounded),
      label: Text(offline ? 'Save Offline' : 'Quick Submit'),
    );
  }

  Widget _buildTAWarning(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color:
        AppColors.secondaryOrange.withOpacity(isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: AppColors.secondaryOrange.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded,
              color: AppColors.secondaryOrange, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'As a TA, you can enter and submit all grade types except Final. '
                  'Final grade entry is restricted to faculty only.',
              style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurface,
                  height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme colorScheme, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  AppColors.primaryBlue
                      .withOpacity(isDark ? 0.2 : 0.1),
                  AppColors.accentPurple
                      .withOpacity(isDark ? 0.15 : 0.08),
                ]),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.people_outline_rounded,
                  size: 56, color: AppColors.primaryBlue),
            ),
            const SizedBox(height: 20),
            Text('No students found',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface)),
            const SizedBox(height: 8),
            Text(
              'No students are enrolled in this '
                  "${widget.role == 'faculty' ? 'course' : 'section'} yet",
              style: TextStyle(
                  color: colorScheme.onSurface.withOpacity(0.6),
                  fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── PendingGradeRecord ───────────────────────────────────────────────────────

/// Serialisable record stored in SQLite while the device is offline.
/// `gradeUpdates` already contains correctly shaped evaluationsheet rows
/// using `assignments` and `quizzes` (not `yearwork`).
class PendingGradeRecord {
  final int? id;
  final String courseId;
  final List<Map<String, dynamic>> gradeUpdates;
  final bool courseHasLab;
  final DateTime createdAt;
  final String syncStatus;
  final String? errorMessage;

  const PendingGradeRecord({
    this.id,
    required this.courseId,
    required this.gradeUpdates,
    required this.courseHasLab,
    required this.createdAt,
    this.syncStatus = 'pending',
    this.errorMessage,
  });

  Map<String, dynamic> toMap() => {
    if (id != null) 'id': id,
    'course_id': courseId,
    'grade_updates': jsonEncode(gradeUpdates),
    'course_has_lab': courseHasLab ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'sync_status': syncStatus,
    'error_message': errorMessage,
  };

  factory PendingGradeRecord.fromMap(Map<String, dynamic> map) =>
      PendingGradeRecord(
        id: map['id'] as int?,
        courseId: map['course_id'] as String,
        gradeUpdates: List<Map<String, dynamic>>.from(
            jsonDecode(map['grade_updates'] as String) as List),
        courseHasLab: (map['course_has_lab'] as int?) == 1,
        createdAt: DateTime.parse(map['created_at'] as String),
        syncStatus: (map['sync_status'] as String?) ?? 'pending',
        errorMessage: map['error_message'] as String?,
      );
}

// ─── OfflineGradeService ──────────────────────────────────────────────────────

/// Manages offline grade storage and sync with Supabase.
class OfflineGradeService {
  static const _dbName = 'grades_offline.db';
  static const _dbVersion = 1;
  static const _pendingTable = 'pending_grades';
  static const _studentTable = 'cached_grade_students';
  static const _courseTable = 'cached_grade_courses';

  static Database? _database;

  static Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    final dbKey =
        await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyGradesOffline);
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
          CREATE TABLE $_pendingTable (
            id               INTEGER PRIMARY KEY AUTOINCREMENT,
            course_id        TEXT    NOT NULL,
            grade_updates    TEXT    NOT NULL,
            course_has_lab   INTEGER NOT NULL DEFAULT 0,
            created_at       TEXT    NOT NULL,
            sync_status      TEXT    NOT NULL DEFAULT 'pending',
            error_message    TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE $_studentTable (
            id           INTEGER PRIMARY KEY AUTOINCREMENT,
            course_id    TEXT NOT NULL,
            student_data TEXT NOT NULL,
            cached_at    TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE $_courseTable (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            faculty_id  TEXT NOT NULL,
            course_data TEXT NOT NULL,
            cached_at   TEXT NOT NULL
          )
        ''');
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

  // ── Pending records ────────────────────────────────────────────────────────

  static Future<int> saveOffline(PendingGradeRecord record) async {
    final db = await database;
    return db.insert(_pendingTable, record.toMap());
  }

  static Future<List<PendingGradeRecord>> getPendingRecords() async {
    final db = await database;
    final maps = await db.query(
      _pendingTable,
      where: "sync_status IN ('pending', 'failed')",
      orderBy: 'created_at ASC',
    );
    return maps.map(PendingGradeRecord.fromMap).toList();
  }

  static Future<void> _updateSyncStatus(
      int id,
      String status, {
        String? errorMessage,
      }) async {
    final db = await database;
    await db.update(
      _pendingTable,
      {'sync_status': status, 'error_message': errorMessage},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<void> _deleteSynced() async {
    final db = await database;
    await db.delete(_pendingTable, where: "sync_status = 'synced'");
  }

  static Future<int> getPendingCount() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) AS count FROM $_pendingTable "
          "WHERE sync_status IN ('pending', 'failed')",
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // ── Sync ───────────────────────────────────────────────────────────────────

  static Future<GradeSyncResult> syncAll() async {
    final supabase = Supabase.instance.client;
    final pending = await getPendingRecords();
    if (pending.isEmpty) return const GradeSyncResult(synced: 0, failed: 0);

    int synced = 0;
    int failed = 0;

    for (final record in pending) {
      try {
        await _updateSyncStatus(record.id!, 'syncing');

        // gradeUpdates use correct DB column names (assignments, quizzes)
        await supabase.from('evaluationsheet').upsert(
          record.gradeUpdates,
          onConflict: 'studentid,lectureofferingid',
        );

        await _updateSyncStatus(record.id!, 'synced');
        synced++;
      } catch (e) {
        await _updateSyncStatus(record.id!, 'failed',
            errorMessage: e.toString());
        failed++;
        debugPrint('Grade sync failed for record ${record.id}: $e');
      }
    }

    await _deleteSynced();
    return GradeSyncResult(synced: synced, failed: failed);
  }

  // ── Student cache ──────────────────────────────────────────────────────────

  static Future<void> cacheStudents(
      String courseId, List<Map<String, dynamic>> students) async {
    final db = await database;
    await db.delete(_studentTable,
        where: 'course_id = ?', whereArgs: [courseId]);
    final batch = db.batch();
    for (final s in students) {
      batch.insert(_studentTable, {
        'course_id': courseId,
        'student_data': jsonEncode(s),
        'cached_at': DateTime.now().toIso8601String(),
      });
    }
    await batch.commit(noResult: true);
  }

  static Future<List<Map<String, dynamic>>?> getCachedStudents(
      String courseId) async {
    try {
      final db = await database;
      final maps = await db.query(_studentTable,
          where: 'course_id = ?', whereArgs: [courseId]);
      if (maps.isEmpty) return null;
      return maps
          .map((m) =>
      jsonDecode(m['student_data'] as String) as Map<String, dynamic>)
          .toList();
    } catch (e) {
      debugPrint('Error getting cached students: $e');
      return null;
    }
  }

  // ── Course cache ───────────────────────────────────────────────────────────

  static Future<void> cacheCourses(
      String facultyId, List<Map<String, dynamic>> courses) async {
    final db = await database;
    await db.delete(_courseTable,
        where: 'faculty_id = ?', whereArgs: [facultyId]);
    final batch = db.batch();
    for (final c in courses) {
      batch.insert(_courseTable, {
        'faculty_id': facultyId,
        'course_data': jsonEncode(c),
        'cached_at': DateTime.now().toIso8601String(),
      });
    }
    await batch.commit(noResult: true);
  }

  static Future<List<Map<String, dynamic>>?> getCachedCourses(
      String facultyId) async {
    try {
      final db = await database;
      final maps = await db.query(_courseTable,
          where: 'faculty_id = ?', whereArgs: [facultyId]);
      if (maps.isEmpty) return null;
      return maps
          .map((m) =>
      jsonDecode(m['course_data'] as String) as Map<String, dynamic>)
          .toList();
    } catch (e) {
      debugPrint('Error getting cached courses: $e');
      return null;
    }
  }
}

// ─── GradeSyncResult ──────────────────────────────────────────────────────────

class GradeSyncResult {
  final int synced;
  final int failed;
  const GradeSyncResult({required this.synced, required this.failed});
}