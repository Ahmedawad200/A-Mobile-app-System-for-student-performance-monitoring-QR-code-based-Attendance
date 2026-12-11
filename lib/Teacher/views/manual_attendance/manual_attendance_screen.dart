import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as path_helper;
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../../../services/secure_storage_service.dart';
import '../../../services/storage_keys.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/skeleton/skeleton_screens.dart';
import '../../../shared/utils/error_messages.dart';
import '../widgets/custom_app_bar.dart';

// ─── Debug Logger ─────────────────────────────────────────────────────────────
class _Log {
  static void i(String tag, String msg) =>
      debugPrint('ℹ  [$tag] $msg');
  static void ok(String tag, String msg) =>
      debugPrint(' [$tag] $msg');
  static void w(String tag, String msg) =>
      debugPrint('  [$tag] $msg');
  static void e(String tag, String msg, [Object? err]) =>
      debugPrint(' [$tag] $msg${err != null ? '\n   └─ $err' : ''}');
  static void d(String tag, String key, dynamic value) =>
      debugPrint(' [$tag] $key = $value');
}

// ─── AttendanceResponsive ─────────────────────────────────────────────────────
class AttendanceResponsive {
  static const double mobileSmall = 360;
  static const double mobile = 600;
  static const double tablet = 900;
  static const double desktop = 1200;
  static const double desktopLarge = 1440;

  static bool isSmallMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < mobileSmall;
  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < mobile;
  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= mobile &&
          MediaQuery.of(context).size.width < desktop;
  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktop;
  static bool isLargeDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktopLarge;

  static double getHorizontalPadding(BuildContext context) {
    if (isDesktop(context)) return 32.0;
    if (isTablet(context)) return 24.0;
    if (isSmallMobile(context)) return 12.0;
    return 16.0;
  }

  static double getVerticalPadding(BuildContext context) {
    if (isDesktop(context)) return 28.0;
    if (isTablet(context)) return 24.0;
    return 16.0;
  }

  static double getCardPadding(BuildContext context) {
    if (isDesktop(context)) return 20.0;
    if (isTablet(context)) return 18.0;
    if (isSmallMobile(context)) return 12.0;
    return 16.0;
  }

  static double getMaxContentWidth(BuildContext context) {
    if (isLargeDesktop(context)) return 1200;
    if (isDesktop(context)) return 1000;
    if (isTablet(context)) return 800;
    return double.infinity;
  }

  static double getTitleFontSize(BuildContext context) {
    if (isDesktop(context)) return 17.0;
    if (isTablet(context)) return 16.0;
    if (isSmallMobile(context)) return 14.0;
    return 15.0;
  }

  static double getBodyFontSize(BuildContext context) {
    if (isDesktop(context)) return 15.0;
    if (isTablet(context)) return 14.0;
    if (isSmallMobile(context)) return 13.0;
    return 14.0;
  }

  static double getCaptionFontSize(BuildContext context) {
    if (isSmallMobile(context)) return 10.0;
    if (isMobile(context)) return 11.0;
    return 12.0;
  }

  static double getIconSize(BuildContext context) {
    if (isDesktop(context)) return 26.0;
    if (isTablet(context)) return 24.0;
    if (isSmallMobile(context)) return 20.0;
    return 22.0;
  }

  static double getSmallIconSize(BuildContext context) {
    if (isDesktop(context)) return 20.0;
    if (isTablet(context)) return 18.0;
    if (isSmallMobile(context)) return 14.0;
    return 16.0;
  }

  static double getSpacing(BuildContext context) {
    if (isDesktop(context)) return 24.0;
    if (isTablet(context)) return 20.0;
    if (isSmallMobile(context)) return 12.0;
    return 16.0;
  }

  static double getSmallSpacing(BuildContext context) {
    if (isSmallMobile(context)) return 6.0;
    return 8.0;
  }

  static EdgeInsets getContentPadding(BuildContext context) {
    if (isDesktop(context)) {
      return const EdgeInsets.symmetric(horizontal: 16, vertical: 14);
    }
    if (isTablet(context)) {
      return const EdgeInsets.symmetric(horizontal: 14, vertical: 13);
    }
    if (isSmallMobile(context)) {
      return const EdgeInsets.symmetric(horizontal: 10, vertical: 10);
    }
    return const EdgeInsets.symmetric(horizontal: 12, vertical: 12);
  }

  static int getCrossAxisCount(BuildContext context) {
    if (isDesktop(context)) return 2;
    return 1;
  }

  static bool shouldUseCompactLayout(BuildContext context) =>
      MediaQuery.of(context).size.width < 400;
}

// ─── Main Screen ──────────────────────────────────────────────────────────────

class ManualAttendanceScreen extends StatefulWidget {
  final String facultyId;
  final String role;

  const ManualAttendanceScreen({
    super.key,
    required this.facultyId,
    required this.role,
  });

  @override
  State<ManualAttendanceScreen> createState() => _ManualAttendanceScreenState();
}

class _ManualAttendanceScreenState extends State<ManualAttendanceScreen> {
  static const _tag = 'ManualAttendanceScreen';

  final _supabase = Supabase.instance.client;

  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _allStudents = [];
  List<Map<String, dynamic>> _filteredStudents = [];
  List<String> _selectedStudents = [];

  String? _selectedCourseBase;
  String? _selectedCourse;
  String? _selectedSemester;
  Map<String, dynamic>? _selectedCourseSchedule;
  List<Map<String, dynamic>> _groupOptions = [];

  DateTime _selectedDate = DateTime.now();
  String _selectedStatus = 'Present';
  bool _isLoading = false;
  String _searchQuery = '';

  bool _isOnline = true;
  int _pendingCount = 0;
  bool _isSyncing = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _Log.i(_tag, 'initState — facultyId=${widget.facultyId} role=${widget.role}');
    _initConnectivityThenLoad();
    _refreshPendingCount();
  }

  @override
  void dispose() {
    _Log.i(_tag, 'dispose');
    _connectivitySubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initConnectivityThenLoad() async {
    _Log.i(_tag, 'Checking initial connectivity...');
    final results = await Connectivity().checkConnectivity();
    _Log.d(_tag, 'connectivityResults', results);
    _handleConnectivityChange(results);
    _connectivitySubscription =
        Connectivity().onConnectivityChanged.listen(_handleConnectivityChange);
    _loadCourses();
  }

  void _handleConnectivityChange(List<ConnectivityResult> results) {
    final isOnline = results.any((r) => r != ConnectivityResult.none);
    _Log.i(_tag, 'Connectivity changed → isOnline=$isOnline (raw=$results)');
    if (mounted) setState(() => _isOnline = isOnline);
    if (isOnline && _pendingCount > 0) {
      _Log.i(_tag, 'Back online with $_pendingCount pending — triggering auto-sync');
      _autoSync();
    }
  }

  Future<void> _refreshPendingCount() async {
    final count = await OfflineAttendanceService.getPendingCount();
    _Log.d(_tag, 'pendingCount', count);
    if (mounted) setState(() => _pendingCount = count);
  }

  Future<void> _autoSync() async {
    if (_isSyncing) {
      _Log.w(_tag, 'autoSync skipped — already syncing');
      return;
    }
    if (!mounted) return;
    _Log.i(_tag, 'autoSync starting...');
    setState(() => _isSyncing = true);
    try {
      final result = await OfflineAttendanceService.syncAll();
      _Log.ok(_tag, 'autoSync done — synced=${result.synced} failed=${result.failed}');
      await _refreshPendingCount();
      if (mounted && result.synced > 0) {
        _showSnackBar('✓ Synced ${result.synced} offline record(s)', isError: false);
      }
      if (mounted && result.failed > 0) {
        _showSnackBar('⚠️ ${result.failed} record(s) failed to sync', isError: true);
      }
    } catch (e) {
      _Log.e(_tag, 'autoSync unexpected error', e);
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  // ── Data loading ────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _deduplicateCourses(
      List<Map<String, dynamic>> rows) {
    final seen = <String>{};
    final unique = <Map<String, dynamic>>[];
    for (final row in rows) {
      final offeringId = widget.role == 'faculty'
          ? row['lectureofferingid']?.toString().trim()
          : (row['sectioncourseoffering'] as Map<String, dynamic>?)?[
                  'sectionofferingid']
              ?.toString()
              .trim();
      if (offeringId == null || offeringId.isEmpty || seen.contains(offeringId)) {
        continue;
      }
      seen.add(offeringId);
      unique.add(row);
    }
    return unique;
  }

  String? _extractOfferingId(Map<String, dynamic> row) {
    if (widget.role == 'faculty') {
      return row['lectureofferingid']?.toString();
    }
    return (row['sectioncourseoffering'] as Map<String, dynamic>?)?[
            'sectionofferingid']
        ?.toString();
  }

  Map<String, dynamic>? _extractCourseData(Map<String, dynamic> row) {
    if (widget.role == 'faculty') {
      return row['course'] as Map<String, dynamic>?;
    }
    return (row['sectioncourseoffering'] as Map<String, dynamic>?)?['course']
        as Map<String, dynamic>?;
  }

  String _extractCourseCode(Map<String, dynamic> row) =>
      _extractCourseData(row)?['coursecode']?.toString() ?? '';

  String _extractCourseName(Map<String, dynamic> row) =>
      _extractCourseData(row)?['coursename']?.toString() ?? 'Unknown Course';

  String _extractGroupTag(String offeringId) {
    final normalized = offeringId.toUpperCase();
    final secMatch = RegExp(r'SEC\s*0*(\d+)').firstMatch(normalized);
    if (secMatch != null) return 'G${secMatch.group(1)}';
    final gMatch = RegExp(r'(^|-)G\s*0*(\d+)($|-)').firstMatch(normalized);
    if (gMatch != null) return 'G${gMatch.group(2)}';
    final parts = offeringId.split('-');
    final last = parts.isNotEmpty ? parts.last : '';
    return last.isEmpty ? offeringId : last;
  }

  Map<String, dynamic>? _findCourseRowByOfferingId(String offeringId) {
    for (final row in _courses) {
      if (_extractOfferingId(row) == offeringId) return row;
    }
    return null;
  }

  Future<void> _loadCourses() async {
    _Log.i(_tag, 'loadCourses — isOnline=$_isOnline role=${widget.role} facultyId=${widget.facultyId}');
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      if (!_isOnline) {
        _Log.w(_tag, 'Offline — attempting cache load');
        final cached =
        await OfflineAttendanceService.getCachedCourses(widget.facultyId);
        if (!mounted) return;
        if (cached != null && cached.isNotEmpty) {
          _Log.ok(_tag, 'Loaded ${cached.length} courses from cache');
          setState(() => _courses = _deduplicateCourses(cached));
        } else {
          _Log.w(_tag, 'No cached courses found for facultyId=${widget.facultyId}');
          _showSnackBar('No cached courses. Connect to load courses.', isError: true);
        }
        return;
      }

      List<Map<String, dynamic>> fetched = [];

      if (widget.role == 'faculty') {
        _Log.i(_tag, 'Querying lecturecourseoffering WHERE facultysnn=${widget.facultyId}');
        final response = await _supabase.from('lecturecourseoffering').select('''
          lectureofferingid, coursecode, academicyear, semester,
          slotid, roomid,
          course(coursecode, coursename),
          timeslot(slotid, dayofweek, starttime, endtime)
        ''').eq('facultysnn', widget.facultyId);
        fetched = List<Map<String, dynamic>>.from(response as List);
        _Log.ok(_tag, 'Fetched ${fetched.length} lecture course(s)');
        if (fetched.isEmpty) {
          _Log.w(_tag, 'No rows — check that facultysnn="${widget.facultyId}" exists in lecturecourseoffering');
        } else {
          _Log.d(_tag, 'courses[0] keys', fetched[0].keys.toList());
          _Log.d(_tag, 'courses[0][lectureofferingid]', fetched[0]['lectureofferingid']);
          _Log.d(_tag, 'courses[0][course]', fetched[0]['course']);
          _Log.d(_tag, 'courses[0][timeslot]', fetched[0]['timeslot']);
        }
      } else {
        _Log.i(_tag, 'Querying sectionta WHERE tasnn=${widget.facultyId}');
        final response = await _supabase.from('sectionta').select('''
          sectionofferingid,
          sectioncourseoffering(
            sectionofferingid, coursecode, slotid, roomid, academicyear, semester,
            course(coursecode, coursename),
            timeslot(slotid, dayofweek, starttime, endtime)
          )
        ''').eq('tasnn', widget.facultyId);
        fetched = List<Map<String, dynamic>>.from(response as List);
        _Log.ok(_tag, 'Fetched ${fetched.length} section row(s) for TA');
        if (fetched.isEmpty) {
          _Log.w(_tag, 'No rows — check that tasnn="${widget.facultyId}" exists in sectionta');
        } else {
          _Log.d(_tag, 'courses[0] keys', fetched[0].keys.toList());
          final so = fetched[0]['sectioncourseoffering'];
          _Log.d(_tag, 'courses[0][sectioncourseoffering]', so);
          if (so is Map) {
            _Log.d(_tag, '  └─ sectionofferingid', so['sectionofferingid']);
            _Log.d(_tag, '  └─ course', so['course']);
            _Log.d(_tag, '  └─ timeslot', so['timeslot']);
          } else {
            _Log.w(_tag, 'sectioncourseoffering is NOT a Map — got ${so.runtimeType}. FK join may be broken.');
          }
        }
      }

      final uniqueFetched = _deduplicateCourses(fetched);
      if (!mounted) return;
      setState(() => _courses = uniqueFetched);
      unawaited(
        OfflineAttendanceService.cacheCourses(widget.facultyId, uniqueFetched)
            .then((_) {
          _Log.ok(_tag, 'Courses cached for facultyId=${widget.facultyId}');
        }).catchError((e) {
          _Log.w(_tag, 'cacheCourses failed (non-fatal): $e');
        }),
      );
    } catch (e) {
      _Log.e(_tag, 'loadCourses threw', e);
      final cached =
      await OfflineAttendanceService.getCachedCourses(widget.facultyId);
      if (!mounted) return;
      if (cached != null && cached.isNotEmpty) {
        _Log.w(_tag, 'Falling back to ${cached.length} cached course(s)');
        setState(() => _courses = _deduplicateCourses(cached));
        _showSnackBar('Using cached courses (network error)', isError: false);
      } else {
        _Log.e(_tag, 'No cache available — courses list will be empty');
        _showSnackBar(ErrorMessages.toUserMessage(e.toString()), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadStudents() async {
    if (_selectedCourse == null) {
      _Log.w(_tag, 'loadStudents called with null selectedCourse — skipping');
      return;
    }
    final courseIdAtRequest = _selectedCourse!;
    _Log.i(_tag, 'loadStudents — courseId=$courseIdAtRequest isOnline=$_isOnline');
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      if (!_isOnline) {
        _Log.w(_tag, 'Offline — attempting student cache load for $courseIdAtRequest');
        final cached =
        await OfflineAttendanceService.getCachedStudents(courseIdAtRequest);
        if (cached != null && cached.isNotEmpty) {
          final normalized = _normalizeStudents(cached);
          _Log.ok(_tag, 'Loaded ${normalized.length} students from cache');
          if (_selectedCourse != courseIdAtRequest) {
            _Log.w(_tag, 'Discarding stale cached students response '
                '(selected course changed to $_selectedCourse)');
            return;
          }
          setState(() {
            _allStudents = normalized;
            _filteredStudents = normalized;
          });
        } else {
          _Log.w(_tag, 'No cached students for courseId=$courseIdAtRequest');
          if (_selectedCourse != courseIdAtRequest) {
            _Log.w(_tag, 'Discarding stale empty cache response '
                '(selected course changed to $_selectedCourse)');
            return;
          }
          setState(() {
            _allStudents = [];
            _filteredStudents = [];
          });
          _showSnackBar(
              'No cached students for this course. Open it while online first.',
              isError: true);
        }
        return;
      }

      List<Map<String, dynamic>> studentsList = [];

      if (widget.role == 'faculty') {
        final selectedRow = _courses.firstWhere(
          (c) => c['lectureofferingid'] == courseIdAtRequest,
          orElse: () => {},
        );
        final selectedCourseData = selectedRow['course'] as Map<String, dynamic>?;
        final selectedCourseCode = selectedCourseData?['coursecode']?.toString();
        final selectedSemester = selectedRow['semester']?.toString();
        final selectedYear = selectedRow['academicyear']?.toString();

        if (selectedCourseCode != null &&
            selectedCourseCode.isNotEmpty &&
            selectedSemester != null &&
            selectedYear != null) {
          _Log.i(
            _tag,
            'Querying all lecture offerings for coursecode=$selectedCourseCode '
            'semester=$selectedSemester year=$selectedYear faculty=${widget.facultyId}',
          );
          final offeringsResponse = await _supabase
              .from('lecturecourseoffering')
              .select('lectureofferingid')
              .eq('facultysnn', widget.facultyId)
              .eq('coursecode', selectedCourseCode)
              .eq('semester', selectedSemester)
              .eq('academicyear', selectedYear);

          final offeringIds = List<Map<String, dynamic>>.from(
            offeringsResponse as List,
          )
              .map((e) => e['lectureofferingid']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList();

          if (offeringIds.isNotEmpty) {
            _Log.i(_tag, 'Loading students across ${offeringIds.length} offering(s): $offeringIds');
            final r = await _supabase
                .from('lectureenrollment')
                .select('studentid, student(studentid, fullname, email)')
                .inFilter('lectureofferingid', offeringIds);
            studentsList = List<Map<String, dynamic>>.from(r as List);
          } else {
            _Log.w(_tag, 'No offering ids found for selected course grouping; fallback to selected offering only');
          }
        }

        if (studentsList.isEmpty) {
          _Log.i(_tag, 'Fallback: Querying lectureenrollment WHERE lectureofferingid=$courseIdAtRequest');
          final r = await _supabase
              .from('lectureenrollment')
              .select('studentid, student(studentid, fullname, email)')
              .eq('lectureofferingid', courseIdAtRequest);
          studentsList = List<Map<String, dynamic>>.from(r as List);
        }

        _Log.ok(_tag, 'Got ${studentsList.length} lecture enrollment row(s) before dedupe');
        if (studentsList.isEmpty) {
          _Log.w(_tag, 'No students — verify lectureofferingid=$courseIdAtRequest has rows in lectureenrollment');
        } else {
          _Log.d(_tag, 'students[0] keys', studentsList[0].keys.toList());
          _Log.d(_tag, 'students[0][studentid]', studentsList[0]['studentid']);
          _Log.d(_tag, 'students[0][student]', studentsList[0]['student']);
          final nested = studentsList[0]['student'] as Map<String, dynamic>?;
          if (nested == null) {
            _Log.w(_tag, 'nested student map is NULL — FK join to student table may be broken');
          } else {
            _Log.d(_tag, 'students[0][student][fullname]', nested['fullname']);
          }
        }
      } else {
        _Log.i(_tag, 'Querying sectionenrollment WHERE sectionofferingid=$courseIdAtRequest');
        final r = await _supabase
            .from('sectionenrollment')
            .select('studentid, student(studentid, fullname, email)')
            .eq('sectionofferingid', courseIdAtRequest);
        studentsList = List<Map<String, dynamic>>.from(r as List);
        _Log.ok(_tag, 'Got ${studentsList.length} section enrollment(s)');
        if (studentsList.isEmpty) {
          _Log.w(_tag, 'No students — verify sectionofferingid=$courseIdAtRequest has rows in sectionenrollment');
        } else {
          _Log.d(_tag, 'students[0] keys', studentsList[0].keys.toList());
          _Log.d(_tag, 'students[0][studentid]', studentsList[0]['studentid']);
          _Log.d(_tag, 'students[0][student]', studentsList[0]['student']);
          final nested = studentsList[0]['student'] as Map<String, dynamic>?;
          if (nested == null) {
            _Log.w(_tag, 'nested student map is NULL — FK join to student table may be broken');
          } else {
            _Log.d(_tag, 'students[0][student][fullname]', nested['fullname']);
          }
        }
      }

      final normalizedStudents = _normalizeStudents(studentsList);
      if (_selectedCourse != courseIdAtRequest) {
        _Log.w(_tag, 'Discarding stale students response '
            '(selected course changed to $_selectedCourse)');
        return;
      }

      if (!mounted) return;
      setState(() {
        _allStudents = normalizedStudents;
        _filteredStudents = normalizedStudents;
      });
      unawaited(
        OfflineAttendanceService.cacheStudents(
          courseIdAtRequest,
          normalizedStudents,
        ).then((_) {
          _Log.ok(_tag, 'Students cached for courseId=$courseIdAtRequest');
        }).catchError((e) {
          _Log.w(_tag, 'cacheStudents failed (non-fatal): $e');
        }),
      );
    } catch (e) {
      _Log.e(_tag, 'loadStudents threw', e);
      final cached =
      await OfflineAttendanceService.getCachedStudents(courseIdAtRequest);
      if (cached != null && cached.isNotEmpty) {
        final normalized = _normalizeStudents(cached);
        _Log.w(_tag, 'Falling back to ${normalized.length} cached student(s)');
        if (_selectedCourse != courseIdAtRequest) {
          _Log.w(_tag, 'Discarding stale fallback response '
              '(selected course changed to $_selectedCourse)');
          return;
        }
        if (!mounted) return;
        setState(() {
          _allStudents = normalized;
          _filteredStudents = normalized;
        });
        _showSnackBar('Using cached student list (network error)', isError: false);
      } else {
        _Log.e(_tag, 'No student cache available');
        _showSnackBar(ErrorMessages.toUserMessage(e.toString()), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ── Submit ──────────────────────────────────────────────────────────────────

  Future<void> _submitAttendance() async {
    _Log.i(_tag, 'submitAttendance — course=$_selectedCourse '
        'students=${_selectedStudents.length} status=$_selectedStatus '
        'date=$_selectedDate isOnline=$_isOnline');

    if (_selectedCourse == null || _selectedStudents.isEmpty) {
      _Log.w(_tag, 'Validation failed — course null or no students selected');
      _showSnackBar('Please select course and students', isError: true);
      return;
    }
    if (!mounted) return;
    setState(() => _isLoading = true);
    final submittedCount = _selectedStudents.length;
    try {
      final dateStr = _selectedDate.toIso8601String().split('T')[0];
      final weekNumber =
      _calculateWeekNumber(_selectedDate, _selectedSemester ?? 'SPRING');
      _Log.d(_tag, 'dateStr', dateStr);
      _Log.d(_tag, 'weekNumber', weekNumber);
      _Log.d(_tag, 'selectedStudentIds', _selectedStudents);

      if (_isOnline) {
        await _submitOnline(dateStr, weekNumber, submittedCount);
      } else {
        await _submitOffline(dateStr, weekNumber, submittedCount);
      }
      if (!mounted) return;
      setState(() => _selectedStudents.clear());
      _Log.ok(_tag, 'submitAttendance complete');
    } catch (e) {
      _Log.e(_tag, 'submitAttendance threw', e);
      if (mounted) {
        _showSnackBar(ErrorMessages.toUserMessage(e.toString()), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ── Helper: extract the conflicting PK value from a 23505 details string ───
  //
  // Postgres detail format: "Key (sinstanceid)=(SCO-CS232-G7-W10-SUN-S9) already exists."
  // We parse out the value between the last ')=(' and the closing ')'.
  //
  static String? _extractConflictingId(String? details) {
    if (details == null) return null;
    // Match  )=( VALUE )
    final match = RegExp(r'\)=\(([^)]+)\)').firstMatch(details);
    return match?.group(1);
  }

  // ── get-or-create a sectioninstance ─────────────────────────────────────────
  //
  // Root cause: the DB has NO unique constraint on (sectionofferingid, meetingdate)
  // — only a PK on sinstanceid. Another subsystem inserts rows with its own ID
  // scheme (e.g. "SCO-CS232-G7-W10-SUN-S9") for a DIFFERENT meetingdate than
  // the one the user has selected (the trigger uses the scheduled day, we use
  // today). So our SELECT by (offeringId, today) finds nothing, our INSERT
  // conflicts on the PK, and a re-SELECT by (offeringId, today) also finds
  // nothing because the existing row has a different meetingdate.
  //
  // Strategy:
  //   1. SELECT by (sectionofferingid, dateStr) → reuse if found.
  //   2. INSERT our new row.
  //   3a. If 23505: extract the conflicting sinstanceid from the error details
  //       string and SELECT by that exact PK → always succeeds.
  //   3b. Fallback: SELECT by offeringId alone (no date filter) and take the
  //       most recent row.
  //
  Future<String> _getOrCreateSectionInstance({
    required String sectionOfferingId,
    required String dateStr,
    required int weekNumber,
  }) async {
    // ── Step 1: look for a row on this exact date ──
    final existing = await _supabase
        .from('sectioninstance')
        .select('sinstanceid')
        .eq('sectionofferingid', sectionOfferingId)
        .eq('meetingdate', dateStr)
        .limit(1);

    if (existing.isNotEmpty) {
      final id = existing[0]['sinstanceid'] as String;
      _Log.ok(_tag, 'Reusing sectioninstance id=$id');
      return id;
    }

    // ── Step 2: insert a new row ──
    final newId = _generateInstanceId('SI', sectionOfferingId, dateStr);
    final insertData = <String, dynamic>{
      'sinstanceid': newId,
      'sectionofferingid': sectionOfferingId,
      'meetingdate': dateStr,
      'weeknumber': weekNumber,
    };
    if (_selectedCourseSchedule != null) {
      _applyTimeToInstanceData(insertData);
    }
    _Log.i(_tag, 'INSERT sectioninstance $insertData');

    try {
      await _supabase.from('sectioninstance').insert(insertData);
      _Log.ok(_tag, 'sectioninstance created id=$newId');
      return newId;
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;

      _Log.w(_tag,
          'sectioninstance INSERT conflict (23505) — details: ${e.details}');

      // ── Step 3a: parse the conflicting ID directly from the error ──
      final conflictingId = _extractConflictingId(e.details?.toString());
      if (conflictingId != null) {
        _Log.ok(_tag, 'Extracted conflicting sinstanceid=$conflictingId from error; using it directly');
        return conflictingId;
      }

      // ── Step 3b: fallback — find the most recent instance for this offering ──
      _Log.w(_tag, 'Could not parse conflicting ID from details — falling back to latest row for offering');
      final fallback = await _supabase
          .from('sectioninstance')
          .select('sinstanceid, meetingdate')
          .eq('sectionofferingid', sectionOfferingId)
          .order('meetingdate', ascending: false)
          .limit(1);

      if (fallback.isNotEmpty) {
        final fallbackId = fallback[0]['sinstanceid'] as String;
        _Log.ok(_tag, 'Using fallback sectioninstance id=$fallbackId (meetingdate=${fallback[0]['meetingdate']})');
        return fallbackId;
      }

      _Log.e(_tag, 'All recovery attempts failed for sectioninstance');
      rethrow;
    }
  }

  // ── get-or-create a lectureinstance ─────────────────────────────────────────
  Future<String> _getOrCreateLectureInstance({
    required String lectureOfferingId,
    required String dateStr,
    required int weekNumber,
  }) async {
    // ── Step 1: look for a row on this exact date ──
    final existing = await _supabase
        .from('lectureinstance')
        .select('linstanceid')
        .eq('lectureofferingid', lectureOfferingId)
        .eq('meetingdate', dateStr)
        .limit(1);

    if (existing.isNotEmpty) {
      final id = existing[0]['linstanceid'] as String;
      _Log.ok(_tag, 'Reusing lectureinstance id=$id');
      return id;
    }

    // ── Step 2: insert a new row ──
    final newId = _generateInstanceId('LI', lectureOfferingId, dateStr);
    final instanceData = <String, dynamic>{
      'linstanceid': newId,
      'lectureofferingid': lectureOfferingId,
      'meetingdate': dateStr,
      'weeknumber': weekNumber,
    };
    _applyTimeToInstanceData(instanceData);
    _Log.i(_tag, 'INSERT lectureinstance $instanceData');

    try {
      await _supabase.from('lectureinstance').insert(instanceData);
      _Log.ok(_tag, 'lectureinstance created id=$newId');
      return newId;
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;

      _Log.w(_tag,
          'lectureinstance INSERT conflict (23505) — details: ${e.details}');

      // ── Step 3a: parse the conflicting ID from the error ──
      final conflictingId = _extractConflictingId(e.details?.toString());
      if (conflictingId != null) {
        _Log.ok(_tag, 'Extracted conflicting linstanceid=$conflictingId from error; using it directly');
        return conflictingId;
      }

      // ── Step 3b: fallback — find the most recent instance for this offering ──
      _Log.w(_tag, 'Could not parse conflicting ID from details — falling back to latest row for offering');
      final fallback = await _supabase
          .from('lectureinstance')
          .select('linstanceid, meetingdate')
          .eq('lectureofferingid', lectureOfferingId)
          .order('meetingdate', ascending: false)
          .limit(1);

      if (fallback.isNotEmpty) {
        final fallbackId = fallback[0]['linstanceid'] as String;
        _Log.ok(_tag, 'Using fallback lectureinstance id=$fallbackId (meetingdate=${fallback[0]['meetingdate']})');
        return fallbackId;
      }

      _Log.e(_tag, 'All recovery attempts failed for lectureinstance');
      rethrow;
    }
  }

  Future<void> _submitOnline(String dateStr, int weekNumber, int count) async {
    final isPresentStatus = _selectedStatus == 'Present';
    final isFaculty = widget.role == 'faculty';

    _Log.i(_tag, '_submitOnline — isFaculty=$isFaculty dateStr=$dateStr weekNumber=$weekNumber');

    if (isFaculty) {
      final finalInstanceId = await _getOrCreateLectureInstance(
        lectureOfferingId: _selectedCourse!,
        dateStr: dateStr,
        weekNumber: weekNumber,
      );

      final rows = _selectedStudents.map((id) => {
        'studentid': id,
        'linstanceid': finalInstanceId,
        'ispresent': isPresentStatus,
        'scannedat': DateTime.now().toIso8601String(),
      }).toList();
      _Log.i(_tag, 'UPSERT lectureattendance — ${rows.length} row(s) onConflict=studentid,linstanceid');
      _Log.d(_tag, 'rows sample', rows.take(2).toList());
      await _supabase.from('lectureattendance').upsert(
        rows,
        onConflict: 'studentid,linstanceid',
      );
      _Log.ok(_tag, 'lectureattendance upsert done');
    } else {
      final finalInstanceId = await _getOrCreateSectionInstance(
        sectionOfferingId: _selectedCourse!,
        dateStr: dateStr,
        weekNumber: weekNumber,
      );

      final rows = _selectedStudents.map((id) => {
        'studentid': id,
        'sinstanceid': finalInstanceId,
        'ispresent': isPresentStatus,
        'scannedat': DateTime.now().toIso8601String(),
      }).toList();
      _Log.i(_tag, 'UPSERT sectionattendance — ${rows.length} row(s) onConflict=studentid,sinstanceid');
      _Log.d(_tag, 'rows sample', rows.take(2).toList());
      await _supabase.from('sectionattendance').upsert(
        rows,
        onConflict: 'studentid,sinstanceid',
      );
      _Log.ok(_tag, 'sectionattendance upsert done');
    }

    if (mounted) {
      final statusLabel = _selectedStatus == 'Present' ? 'Present' : 'Absent';
      final dateFormatted = DateFormat('MMM dd, yyyy').format(_selectedDate);
      _showSnackBar(
        '✓ $count student(s) marked $statusLabel for $dateFormatted',
        isError: false,
      );
    }
  }

  Future<void> _submitOffline(String dateStr, int weekNumber, int count) async {
    _Log.i(_tag, '_submitOffline — saving ${_selectedStudents.length} student(s) locally');
    final record = PendingAttendanceRecord(
      courseId: _selectedCourse!,
      role: widget.role,
      dateStr: dateStr,
      weekNumber: weekNumber,
      status: _selectedStatus,
      studentIds: List<String>.from(_selectedStudents),
      courseSchedule: _selectedCourseSchedule,
      semester: _selectedSemester,
      createdAt: DateTime.now(),
    );
    _Log.d(_tag, 'offlineRecord', record.toMap());
    await OfflineAttendanceService.saveOffline(record);
    await _refreshPendingCount();
    _Log.ok(_tag, 'Offline record saved — total pending=$_pendingCount');

    if (mounted) {
      final statusLabel = _selectedStatus == 'Present' ? 'Present' : 'Absent';
      final dateFormatted = DateFormat('MMM dd, yyyy').format(_selectedDate);
      _showSnackBar(
        '📦 $count student(s) marked $statusLabel for $dateFormatted — saved offline',
        isError: false,
      );
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  String _generateInstanceId(String prefix, String courseId, String dateStr) {
    final shortCourse = courseId.length > 8
        ? courseId.substring(courseId.length - 8)
        : courseId;
    final compactDate = dateStr.replaceAll('-', '');
    final ts = DateTime.now().millisecondsSinceEpoch;
    final id = '$prefix-$shortCourse-$compactDate-$ts';
    _Log.d(_tag, 'generatedInstanceId', id);
    return id;
  }

  void _applyTimeToInstanceData(Map<String, dynamic> instanceData) {
    if (_selectedCourseSchedule == null) {
      _Log.w(_tag, '_applyTimeToInstanceData — selectedCourseSchedule is null, skipping');
      return;
    }
    final timeslot =
    _selectedCourseSchedule!['timeslot'] as Map<String, dynamic>?;
    if (timeslot == null) {
      _Log.w(_tag, '_applyTimeToInstanceData — timeslot key missing from courseSchedule');
      return;
    }
    final startTimeStr = timeslot['starttime']?.toString();
    final endTimeStr = timeslot['endtime']?.toString();
    _Log.d(_tag, 'applyTime', 'starttime=$startTimeStr endtime=$endTimeStr');
    if (startTimeStr != null) instanceData['starttime'] = startTimeStr;
    if (endTimeStr != null) instanceData['endtime'] = endTimeStr;
  }

  void _filterStudents(String query) {
    setState(() {
      _searchQuery = query;
      _filteredStudents = query.isEmpty
          ? _allStudents
          : _allStudents.where((student) {
        final d = student['student'] as Map<String, dynamic>?;
        final name = (d?['fullname'] ?? '').toString().toLowerCase();
        final email = (d?['email'] ?? '').toString().toLowerCase();
        final q = query.toLowerCase();
        return name.contains(q) || email.contains(q);
      }).toList();
    });
    _Log.i(_tag, 'filterStudents query="$query" → ${_filteredStudents.length} result(s)');
  }

  int _calculateWeekNumber(DateTime date, String semester) {
    int week;
    if (semester == 'FALL') {
      final start = DateTime(date.year, 9, 1);
      if (date.isBefore(start)) {
        week = 1;
      } else {
        week = (date.difference(start).inDays / 7).floor() + 1;
      }
    } else if (semester == 'SPRING') {
      final start = DateTime(date.year, 1, 1);
      week = (date.difference(start).inDays / 7).floor() + 1;
    } else {
      // BOTH — derive from calendar month
      final isFallMonth = date.month >= 9;
      if (isFallMonth) {
        final start = DateTime(date.year, 9, 1);
        week = (date.difference(start).inDays / 7).floor() + 1;
      } else {
        final start = DateTime(date.year, 1, 1);
        week = (date.difference(start).inDays / 7).floor() + 1;
      }
    }
    _Log.d(_tag, 'weekNumber($semester)', week);
    return week;
  }

  bool _isDateMatchingSchedule(DateTime date) {
    if (_selectedCourseSchedule == null) return true;
    final timeslot =
    _selectedCourseSchedule!['timeslot'] as Map<String, dynamic>?;
    if (timeslot == null) return true;
    final scheduledDay = timeslot['dayofweek']?.toString().toUpperCase().trim();
    if (scheduledDay == null) return true;
    const weekdayNames = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    final dateDayShort = weekdayNames[date.weekday - 1];
    return scheduledDay == dateDayShort ||
        scheduledDay == _toLongWeekdayName(dateDayShort);
  }

  String _toLongWeekdayName(String shortDay) {
    switch (shortDay) {
      case 'MON':
        return 'MONDAY';
      case 'TUE':
        return 'TUESDAY';
      case 'WED':
        return 'WEDNESDAY';
      case 'THU':
        return 'THURSDAY';
      case 'FRI':
        return 'FRIDAY';
      case 'SAT':
        return 'SATURDAY';
      case 'SUN':
        return 'SUNDAY';
      default:
        return shortDay;
    }
  }

  String _getScheduledDayName() {
    if (_selectedCourseSchedule == null) return 'N/A';
    final timeslot =
    _selectedCourseSchedule!['timeslot'] as Map<String, dynamic>?;
    if (timeslot == null) return 'N/A';
    final d = timeslot['dayofweek']?.toString();
    if (d == null) return 'N/A';
    return d[0].toUpperCase() + d.substring(1).toLowerCase();
  }

  DateTime _findMostRecentScheduledDate() {
    final now = DateTime.now();
    for (int i = 0; i <= 7; i++) {
      final check = now.subtract(Duration(days: i));
      if (_isDateMatchingSchedule(check)) {
        _Log.d(_tag, 'mostRecentScheduledDate', check.toIso8601String().split('T')[0]);
        return check;
      }
    }
    _Log.w(_tag, 'No matching scheduled date in last 7 days — defaulting to today');
    return now;
  }

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
    _Log.i(_tag, 'snackBar isError=$isError → "$message"');
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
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
        duration: const Duration(seconds: 5),
      ),
    );
  }

  String _getStudentName(Map<String, dynamic> student) {
    final d = student['student'] as Map<String, dynamic>?;
    if (d == null) {
      _Log.w(_tag, '_getStudentName — nested [student] map is null for row: $student');
    }
    return d?['fullname'] ?? 'Unknown Student';
  }

  String _getStudentCode(Map<String, dynamic> student) {
    final d = student['student'] as Map<String, dynamic>?;
    return d?['studentid'] ?? 'N/A';
  }

  String _getStudentId(Map<String, dynamic> student) {
    final id = student['studentid']?.toString() ?? '';
    if (id.isEmpty) {
      _Log.w(_tag, '_getStudentId — empty top-level studentid for row: $student');
    }
    return id;
  }

  List<Map<String, dynamic>> _normalizeStudents(
      List<Map<String, dynamic>> students) {
    final seenIds = <String>{};
    final normalized = <Map<String, dynamic>>[];
    for (final row in students) {
      final id = row['studentid']?.toString().trim() ?? '';
      if (id.isEmpty) continue;
      if (seenIds.add(id)) {
        normalized.add(row);
      }
    }
    return normalized;
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      appBar: const CustomAppBar(title: 'Manual Attendance'),
      floatingActionButton:
          _selectedStudents.isNotEmpty ? _buildQuickSubmitFab() : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      body: AnimatedGradientBackground(
        child: Column(
          children: [
            _buildConnectivityBanner(context, colorScheme, isDark),
            if (_pendingCount > 0 && _isOnline)
              _buildSyncBar(context, colorScheme, isDark),
            Expanded(
              child: _isLoading
                  ? _buildAttendanceLoadingSkeleton(context, isDark)
                  : LayoutBuilder(
                builder: (context, constraints) {
                  final useTwoColumn =
                      (AttendanceResponsive.isDesktop(context) &&
                          !isLandscape) ||
                          (AttendanceResponsive.isTablet(context) &&
                              isLandscape &&
                              constraints.maxWidth > 800);
                  return useTwoColumn
                      ? _buildTwoColumnLayout(context, colorScheme, isDark)
                      : _buildSingleColumnLayout(
                      context, colorScheme, isDark);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceLoadingSkeleton(BuildContext context, bool isDark) {
    return ShimmerSkeleton(
      child: Builder(
        builder: (innerContext) {
          final sk = ShimmerSkeleton.of(innerContext);
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: AttendanceResponsive.getHorizontalPadding(context),
              vertical: AttendanceResponsive.getVerticalPadding(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(color: sk, height: 100, borderRadius: 16),
                const SizedBox(height: 16),
                SkeletonBox(color: sk, height: 62, borderRadius: 14),
                const SizedBox(height: 12),
                SkeletonBox(color: sk, height: 62, borderRadius: 14),
                const SizedBox(height: 18),
                SkeletonSectionTitle(color: sk),
                const SizedBox(height: 10),
                ...List.generate(
                  7,
                  (_) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SkeletonBox(
                      color: sk,
                      height: 72,
                      borderRadius: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SkeletonBox(color: sk, height: 54, borderRadius: 14),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Connectivity & sync UI ──────────────────────────────────────────────────

  Widget _buildConnectivityBanner(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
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
          Expanded(
            child: Text(
              'You\'re offline — attendance will be saved and synced when reconnected',
              style: TextStyle(
                color: Colors.white,
                fontSize: AttendanceResponsive.getCaptionFontSize(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_pendingCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.25),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$_pendingCount pending',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: AttendanceResponsive.getCaptionFontSize(context),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSyncBar(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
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
                  ? 'Syncing $_pendingCount offline record(s)...'
                  : '$_pendingCount record(s) waiting to sync',
              style: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.8),
                fontSize: AttendanceResponsive.getCaptionFontSize(context),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (!_isSyncing)
            TextButton(
              onPressed: _autoSync,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Sync Now',
                style: TextStyle(
                  color: AppColors.primaryBlue,
                  fontSize: AttendanceResponsive.getCaptionFontSize(context),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Layouts ──────────────────────────────────────────────────────────────────

  Widget _buildTwoColumnLayout(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(
                AttendanceResponsive.getHorizontalPadding(context)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeaderCard(context, colorScheme, isDark),
                  SizedBox(height: AttendanceResponsive.getSpacing(context)),
                  _buildCourseSelection(context, colorScheme, isDark),
                  SizedBox(height: AttendanceResponsive.getSpacing(context)),
                  _buildDateStatusRow(context, colorScheme, isDark),
                  if (_selectedCourseSchedule != null) ...[
                    SizedBox(height: AttendanceResponsive.getSpacing(context)),
                    _buildScheduleInfo(context, colorScheme, isDark),
                  ],
                ],
              ),
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? colorScheme.surface.withOpacity(0.3)
                  : AppColors.primaryBlue.withOpacity(0.02),
              border: Border(
                  left: BorderSide(
                      color: colorScheme.outline.withOpacity(0.1))),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(
                  AttendanceResponsive.getHorizontalPadding(context)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_allStudents.isNotEmpty) ...[
                      _buildStudentSearch(context, colorScheme, isDark),
                      SizedBox(
                          height: AttendanceResponsive.getSpacing(context)),
                      _buildStudentListHeader(context, colorScheme),
                      const SizedBox(height: 12),
                      _buildStudentList(context, colorScheme, isDark),
                      SizedBox(
                          height: AttendanceResponsive.getSpacing(context)),
                      _buildSubmitButton(context),
                    ],
                    if (_selectedCourse != null &&
                        _allStudents.isEmpty &&
                        !_isLoading)
                      _buildEmptyStudentsState(context, colorScheme, isDark),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSingleColumnLayout(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: AttendanceResponsive.getHorizontalPadding(context),
        vertical: AttendanceResponsive.getVerticalPadding(context),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth: AttendanceResponsive.getMaxContentWidth(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeaderCard(context, colorScheme, isDark),
              SizedBox(height: AttendanceResponsive.getSpacing(context)),
              _buildCourseSelection(context, colorScheme, isDark),
              SizedBox(height: AttendanceResponsive.getSpacing(context)),
              _buildDateStatusRow(context, colorScheme, isDark),
              if (_selectedCourseSchedule != null) ...[
                SizedBox(height: AttendanceResponsive.getSpacing(context)),
                _buildScheduleInfo(context, colorScheme, isDark),
              ],
              SizedBox(
                  height: AttendanceResponsive.getSpacing(context) * 1.5),
              if (_allStudents.isNotEmpty) ...[
                _buildStudentSearch(context, colorScheme, isDark),
                SizedBox(height: AttendanceResponsive.getSpacing(context)),
                _buildStudentListHeader(context, colorScheme),
                const SizedBox(height: 12),
                _buildStudentList(context, colorScheme, isDark),
                SizedBox(height: AttendanceResponsive.getSpacing(context)),
                _buildSubmitButton(context),
              ],
              if (_selectedCourse != null &&
                  _allStudents.isEmpty &&
                  !_isLoading)
                _buildEmptyStudentsState(context, colorScheme, isDark),
            ],
          ),
        ),
      ),
    );
  }

  // ── Card / form widgets ───────────────────────────────────────────────────────

  Widget _buildHeaderCard(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: EdgeInsets.all(AttendanceResponsive.getCardPadding(context)),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primaryBlue.withOpacity(isDark ? 0.2 : 0.1),
            AppColors.accentPurple.withOpacity(isDark ? 0.15 : 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(
                AttendanceResponsive.shouldUseCompactLayout(context) ? 10 : 12),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.edit_calendar_rounded,
                color: Colors.white,
                size: AttendanceResponsive.getIconSize(context)),
          ),
          SizedBox(width: AttendanceResponsive.getSpacing(context)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Manual Attendance Entry',
                  style: TextStyle(
                      fontSize: AttendanceResponsive.getTitleFontSize(context),
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface),
                ),
                SizedBox(
                    height: AttendanceResponsive.getSmallSpacing(context)),
                Text(
                  'Record attendance for students manually',
                  style: TextStyle(
                      fontSize: AttendanceResponsive.getCaptionFontSize(context),
                      color: colorScheme.onSurface.withOpacity(0.6)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseSelection(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    final isTA = widget.role == 'teacher_assistant';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isTA ? 'Select Section' : 'Select Course',
          style: TextStyle(
              fontSize: AttendanceResponsive.getTitleFontSize(context),
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface),
        ),
        SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
        DropdownButtonFormField<String>(
          value: _selectedCourseBase,
          decoration: InputDecoration(
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                BorderSide(color: AppColors.primaryBlue, width: 2)),
            hintText: isTA ? 'Choose a section' : 'Choose a course',
            hintStyle: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.4),
                fontSize: AttendanceResponsive.getBodyFontSize(context)),
            filled: true,
            fillColor: isDark ? colorScheme.surface : Colors.white,
            contentPadding: AttendanceResponsive.getContentPadding(context),
          ),
          dropdownColor: colorScheme.surface,
          style: TextStyle(
              fontSize: AttendanceResponsive.getBodyFontSize(context),
              color: colorScheme.onSurface),
          isExpanded: true,
          items: (() {
            final seen = <String>{};
            final entries = <DropdownMenuItem<String>>[];
            for (final course in _courses) {
              final code = _extractCourseCode(course).trim();
              final name = _extractCourseName(course).trim();
              if (code.isEmpty) continue;
              if (!seen.add(code)) continue;
              entries.add(
                DropdownMenuItem<String>(
                  value: code,
                  child: Text(
                    '$code - $name',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              );
            }
            return entries;
          })(),
          onChanged: (value) {
            _Log.i(_tag, 'Course selected (base) → $value');
            setState(() {
              _selectedCourseBase = value;
              _groupOptions = _courses.where((c) {
                return _extractCourseCode(c) == value;
              }).toList();
              final firstOfferingId =
                  _groupOptions.isNotEmpty ? _extractOfferingId(_groupOptions.first) : null;
              _selectedCourse = (firstOfferingId != null && firstOfferingId.isNotEmpty)
                  ? firstOfferingId
                  : null;
              _allStudents.clear();
              _filteredStudents.clear();
              _selectedStudents.clear();
              _searchController.clear();
              _searchQuery = '';

              if (_selectedCourse != null) {
                final selectedRow = _findCourseRowByOfferingId(_selectedCourse!);
                if (widget.role == 'faculty') {
                  _selectedSemester = selectedRow?['semester']?.toString();
                  _selectedCourseSchedule = selectedRow;
                } else {
                  final so =
                      selectedRow?['sectioncourseoffering'] as Map<String, dynamic>?;
                  _selectedCourseSchedule = so;
                  _selectedSemester = so?['semester']?.toString() ?? 'SPRING';
                }
                _selectedDate = _findMostRecentScheduledDate();
              }
            });
            if (_selectedCourse != null) {
              _loadStudents();
            }
          },
        ),
        if (_selectedCourseBase != null && _groupOptions.isNotEmpty) ...[
          SizedBox(height: AttendanceResponsive.getSpacing(context)),
          Text(
            widget.role == 'faculty' ? 'Course Groups' : 'Section Groups',
            style: TextStyle(
                fontSize: AttendanceResponsive.getTitleFontSize(context),
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface),
          ),
          SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
          Container(
            width: double.infinity,
            padding: AttendanceResponsive.getContentPadding(context),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
              borderRadius: BorderRadius.circular(14),
              color: isDark ? colorScheme.surface : Colors.white,
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _groupOptions
                  .map((row) => _extractGroupTag(_extractOfferingId(row) ?? ''))
                  .where((g) => g.isNotEmpty)
                  .toSet()
                  .map((g) => Chip(label: Text(g)))
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildScheduleInfo(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    if (_selectedCourseSchedule == null) return const SizedBox.shrink();
    final timeslot =
    _selectedCourseSchedule!['timeslot'] as Map<String, dynamic>?;
    if (timeslot == null) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.all(
          AttendanceResponsive.getCardPadding(context) * 0.75),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded,
              size: AttendanceResponsive.getSmallIconSize(context),
              color: AppColors.primaryBlue),
          SizedBox(width: AttendanceResponsive.getSmallSpacing(context)),
          Expanded(
            child: Text(
              'Scheduled: ${timeslot['dayofweek']}, '
                  '${timeslot['starttime']} - ${timeslot['endtime']}',
              style: TextStyle(
                  fontSize: AttendanceResponsive.getCaptionFontSize(context),
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w500),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateStatusRow(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    if (AttendanceResponsive.isSmallMobile(context) ||
        AttendanceResponsive.shouldUseCompactLayout(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDateSelection(context, colorScheme, isDark),
          SizedBox(height: AttendanceResponsive.getSpacing(context)),
          _buildStatusSelection(context, colorScheme, isDark),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: _buildDateSelection(context, colorScheme, isDark)),
        const SizedBox(width: 16),
        Expanded(child: _buildStatusSelection(context, colorScheme, isDark)),
      ],
    );
  }

  Widget _buildDateSelection(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Date',
          style: TextStyle(
              fontSize: AttendanceResponsive.getTitleFontSize(context),
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface),
        ),
        SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
        InkWell(
          onTap: _selectedCourseSchedule == null
              ? null
              : () async {
            final now = DateTime.now();
            final firstDate = DateTime.now().subtract(const Duration(days: 365));
            final lastDate = DateTime(now.year, now.month, now.day);
            final initialDate = (_selectedDate.isAfter(lastDate) ||
                    _selectedDate.isBefore(firstDate) ||
                    !_isDateMatchingSchedule(_selectedDate))
                ? _findMostRecentScheduledDate()
                : _selectedDate;
            final date = await showDatePicker(
              context: context,
              initialDate: initialDate,
              firstDate: firstDate,
              lastDate: lastDate,
              selectableDayPredicate: _isDateMatchingSchedule,
              builder: (context, child) => Theme(
                data: Theme.of(context).copyWith(
                    colorScheme: colorScheme.copyWith(
                        primary: AppColors.primaryBlue)),
                child: child!,
              ),
            );
            if (date != null) {
              _Log.d(_tag, 'userSelectedDate', date.toIso8601String().split('T')[0]);
              setState(() => _selectedDate = date);
            }
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: AttendanceResponsive.getContentPadding(context),
            decoration: BoxDecoration(
              border: Border.all(
                  color: _selectedCourseSchedule == null
                      ? colorScheme.outline.withOpacity(0.3)
                      : AppColors.primaryBlue.withOpacity(0.3)),
              borderRadius: BorderRadius.circular(14),
              color: _selectedCourseSchedule == null
                  ? (isDark
                  ? colorScheme.surface.withOpacity(0.5)
                  : Colors.grey.shade100)
                  : (isDark ? colorScheme.surface : Colors.white),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _selectedCourseSchedule == null
                        ? 'Select a course first'
                        : DateFormat('MMM dd, yyyy').format(_selectedDate),
                    style: TextStyle(
                        fontSize: AttendanceResponsive.getBodyFontSize(context),
                        color: _selectedCourseSchedule == null
                            ? colorScheme.onSurface.withOpacity(0.4)
                            : colorScheme.onSurface),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.calendar_today_rounded,
                    size: AttendanceResponsive.getSmallIconSize(context),
                    color: _selectedCourseSchedule == null
                        ? colorScheme.onSurface.withOpacity(0.3)
                        : AppColors.primaryBlue),
              ],
            ),
          ),
        ),
        if (_selectedCourseSchedule != null) ...[
          SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(isDark ? 0.15 : 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline,
                    size: AttendanceResponsive.getSmallIconSize(context) * 0.9,
                    color: AppColors.primaryBlue),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Only ${_getScheduledDayName()} dates are selectable',
                    style: TextStyle(
                        fontSize:
                        AttendanceResponsive.getCaptionFontSize(context),
                        color: colorScheme.onSurface.withOpacity(0.7)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStatusSelection(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Status',
          style: TextStyle(
              fontSize: AttendanceResponsive.getTitleFontSize(context),
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface),
        ),
        SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
        DropdownButtonFormField<String>(
          value: _selectedStatus,
          decoration: InputDecoration(
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                BorderSide(color: AppColors.primaryBlue, width: 2)),
            filled: true,
            fillColor: isDark ? colorScheme.surface : Colors.white,
            contentPadding: AttendanceResponsive.getContentPadding(context),
          ),
          dropdownColor: colorScheme.surface,
          style: TextStyle(
              fontSize: AttendanceResponsive.getBodyFontSize(context),
              color: colorScheme.onSurface),
          items: ['Present', 'Absent'].map((status) {
            return DropdownMenuItem(
              value: status,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_getStatusIcon(status),
                      size: AttendanceResponsive.getSmallIconSize(context),
                      color: _getStatusColor(status)),
                  const SizedBox(width: 8),
                  Flexible(
                      child: Text(status,
                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              ),
            );
          }).toList(),
          onChanged: (value) {
            _Log.d(_tag, 'statusChanged', value);
            setState(() => _selectedStatus = value!);
          },
        ),
        SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.secondaryOrange
                .withOpacity(isDark ? 0.15 : 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline,
                  size: AttendanceResponsive.getSmallIconSize(context) * 0.9,
                  color: AppColors.secondaryOrange),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Note: Database only supports Present/Absent',
                  style: TextStyle(
                      fontSize:
                      AttendanceResponsive.getCaptionFontSize(context),
                      color: colorScheme.onSurface.withOpacity(0.7)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStudentSearch(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Search Students',
          style: TextStyle(
              fontSize: AttendanceResponsive.getTitleFontSize(context),
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface),
        ),
        SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search_rounded,
                color: AppColors.primaryBlue,
                size: AttendanceResponsive.getIconSize(context) * 0.9),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                icon: Icon(Icons.clear_rounded,
                    color: colorScheme.onSurface.withOpacity(0.5),
                    size: AttendanceResponsive.getIconSize(context) * 0.9),
                onPressed: () {
                  _searchController.clear();
                  _filterStudents('');
                })
                : null,
            hintText: 'Search by name or email...',
            hintStyle: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.4),
                fontSize: AttendanceResponsive.getBodyFontSize(context)),
            filled: true,
            fillColor: isDark ? colorScheme.surface : Colors.white,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                BorderSide(color: AppColors.primaryBlue, width: 2)),
            contentPadding: AttendanceResponsive.getContentPadding(context),
          ),
          style: TextStyle(
              color: colorScheme.onSurface,
              fontSize: AttendanceResponsive.getBodyFontSize(context)),
          onChanged: _filterStudents,
        ),
        if (_searchQuery.isNotEmpty) ...[
          SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
          Text(
            'Found ${_filteredStudents.length} student(s)',
            style: TextStyle(
                fontSize: AttendanceResponsive.getCaptionFontSize(context),
                color: colorScheme.onSurface.withOpacity(0.6)),
          ),
        ],
      ],
    );
  }

  Widget _buildStudentListHeader(
      BuildContext context, ColorScheme colorScheme) {
    final isCompact = AttendanceResponsive.shouldUseCompactLayout(context);
    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Select Students',
                style: TextStyle(
                    fontSize: AttendanceResponsive.getTitleFontSize(context),
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface),
              ),
              SizedBox(width: AttendanceResponsive.getSmallSpacing(context)),
              _buildCountBadge(context),
            ],
          ),
          SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
          SizedBox(width: double.infinity, child: _buildSelectAllButton(context)),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(
              'Select Students',
              style: TextStyle(
                  fontSize: AttendanceResponsive.getTitleFontSize(context),
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface),
            ),
            SizedBox(width: AttendanceResponsive.getSmallSpacing(context)),
            _buildCountBadge(context),
          ],
        ),
        _buildSelectAllButton(context),
      ],
    );
  }

  Widget _buildCountBadge(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(12)),
    child: Text(
      '${_selectedStudents.length}/${_filteredStudents.length}',
      style: TextStyle(
          color: Colors.white,
          fontSize: AttendanceResponsive.getCaptionFontSize(context),
          fontWeight: FontWeight.bold),
    ),
  );

  Widget _buildSelectAllButton(BuildContext context) {
    final allSelected = _selectedStudents.length == _filteredStudents.length &&
        _filteredStudents.isNotEmpty;
    return TextButton.icon(
      onPressed: () {
        setState(() {
          if (allSelected) {
            _Log.i(_tag, 'Deselecting all students');
            _selectedStudents.clear();
          } else {
            _selectedStudents = _filteredStudents
                .map((s) => _getStudentId(s))
                .where((id) => id.isNotEmpty)
                .toList();
            _Log.i(_tag, 'Selected all ${_selectedStudents.length} student(s)');
          }
        });
      },
      icon: Icon(
          allSelected
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded,
          color: AppColors.primaryBlue,
          size: AttendanceResponsive.getSmallIconSize(context)),
      label: Text(
        allSelected ? 'Deselect All' : 'Select All',
        style: TextStyle(
            color: AppColors.primaryBlue,
            fontSize: AttendanceResponsive.getCaptionFontSize(context)),
      ),
    );
  }

  Widget _buildStudentList(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.2)),
        borderRadius: BorderRadius.circular(16),
        color: isDark ? colorScheme.surface : Colors.white,
      ),
      child: _filteredStudents.isEmpty
          ? Padding(
        padding: EdgeInsets.all(
            AttendanceResponsive.getCardPadding(context) * 1.5),
        child: Center(
          child: Text(
            'No students match your search',
            style: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.6),
                fontSize: AttendanceResponsive.getBodyFontSize(context)),
          ),
        ),
      )
          : ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _filteredStudents.length,
        separatorBuilder: (_, __) => Divider(
            height: 1, color: colorScheme.outline.withOpacity(0.15)),
        itemBuilder: (context, index) {
          final student = _filteredStudents[index];
          final studentId = _getStudentId(student);
          final name = _getStudentName(student);
          final code = _getStudentCode(student);
          final isSelected = _selectedStudents.contains(studentId);

          return CheckboxListTile(
            value: isSelected,
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  _selectedStudents.add(studentId);
                  _Log.i(_tag, 'Selected student id=$studentId name=$name');
                } else {
                  _selectedStudents.remove(studentId);
                  _Log.i(_tag, 'Deselected student id=$studentId');
                }
              });
            },
            title: Text(name,
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                    fontSize:
                    AttendanceResponsive.getBodyFontSize(context)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            subtitle: Text('ID: $code',
                style: TextStyle(
                    color: colorScheme.onSurface.withOpacity(0.6),
                    fontSize: AttendanceResponsive.getCaptionFontSize(
                        context)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            activeColor: AppColors.primaryBlue,
            checkboxShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4)),
            contentPadding: EdgeInsets.symmetric(
                horizontal:
                AttendanceResponsive.getCardPadding(context) * 0.75,
                vertical:
                AttendanceResponsive.getSmallSpacing(context)),
            secondary: Container(
              width:
              AttendanceResponsive.isSmallMobile(context) ? 36 : 40,
              height:
              AttendanceResponsive.isSmallMobile(context) ? 36 : 40,
              decoration: BoxDecoration(
                gradient: isSelected ? AppColors.primaryGradient : null,
                color: isSelected
                    ? null
                    : colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : colorScheme.onSurface.withOpacity(0.6),
                        fontWeight: FontWeight.bold,
                        fontSize: AttendanceResponsive.getBodyFontSize(
                            context))),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSubmitButton(BuildContext context) {
    final isCompact = AttendanceResponsive.shouldUseCompactLayout(context);
    final empty = _selectedStudents.isEmpty;
    final offline = !_isOnline;

    String label;
    if (empty) {
      label = 'Select students to continue';
    } else if (offline) {
      label = isCompact
          ? 'Save Offline (${_selectedStudents.length})'
          : 'Save Offline — Sync Later (${_selectedStudents.length} students)';
    } else {
      label = isCompact
          ? 'Record (${_selectedStudents.length})'
          : 'Record Attendance (${_selectedStudents.length} students)';
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: empty ? null : _submitAttendance,
        icon: Icon(
          offline ? Icons.cloud_off_rounded : Icons.check_circle_rounded,
          size: AttendanceResponsive.getSmallIconSize(context),
        ),
        label: Text(label,
            style: TextStyle(
                fontSize: AttendanceResponsive.getBodyFontSize(context),
                fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        style: ElevatedButton.styleFrom(
          backgroundColor:
          offline ? const Color(0xFFF59E0B) : AppColors.accentGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.tertiaryLightGray,
          disabledForegroundColor: Colors.white54,
          padding: EdgeInsets.symmetric(
              vertical:
              AttendanceResponsive.getCardPadding(context) * 0.8),
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
        ),
      ),
    );
  }

  Widget _buildQuickSubmitFab() {
    final offline = !_isOnline;
    final count = _selectedStudents.length;
    return FloatingActionButton.extended(
      onPressed: _isLoading ? null : _submitAttendance,
      backgroundColor: offline ? const Color(0xFFF59E0B) : AppColors.accentGreen,
      foregroundColor: Colors.white,
      icon: Icon(offline ? Icons.cloud_off_rounded : Icons.check_circle_rounded),
      label: Text(offline ? 'Save ($count)' : 'Submit ($count)'),
    );
  }

  Widget _buildEmptyStudentsState(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Center(
      child: Padding(
        padding:
        EdgeInsets.all(AttendanceResponsive.getCardPadding(context) * 2),
        child: Column(
          children: [
            Container(
              padding:
              EdgeInsets.all(AttendanceResponsive.getIconSize(context)),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  AppColors.primaryBlue.withOpacity(isDark ? 0.2 : 0.1),
                  AppColors.accentPurple.withOpacity(isDark ? 0.15 : 0.08),
                ]),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.people_outline_rounded,
                  size: AttendanceResponsive.getIconSize(context) * 2,
                  color: AppColors.primaryBlue),
            ),
            SizedBox(height: AttendanceResponsive.getSpacing(context)),
            Text('No students found',
                style: TextStyle(
                    fontSize: AttendanceResponsive.getTitleFontSize(context),
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface)),
            SizedBox(height: AttendanceResponsive.getSmallSpacing(context)),
            Text(
              'No students are enrolled in this '
                  '${widget.role == 'faculty' ? 'course' : 'section'} yet',
              style: TextStyle(
                  color: colorScheme.onSurface.withOpacity(0.6),
                  fontSize: AttendanceResponsive.getBodyFontSize(context)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'Present':
        return Icons.check_circle_rounded;
      case 'Absent':
        return Icons.cancel_rounded;
      default:
        return Icons.circle;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Present':
        return AppColors.accentGreen;
      case 'Absent':
        return AppColors.accentRed;
      default:
        return AppColors.tertiaryLightGray;
    }
  }
}

// ─── PendingAttendanceRecord ──────────────────────────────────────────────────

class PendingAttendanceRecord {
  final int? id;
  final String courseId;
  final String role;
  final String dateStr;
  final int weekNumber;
  final String status;
  final List<String> studentIds;
  final Map<String, dynamic>? courseSchedule;
  final String? semester;
  final DateTime createdAt;
  final String syncStatus;
  final String? errorMessage;

  PendingAttendanceRecord({
    this.id,
    required this.courseId,
    required this.role,
    required this.dateStr,
    required this.weekNumber,
    required this.status,
    required this.studentIds,
    this.courseSchedule,
    this.semester,
    required this.createdAt,
    this.syncStatus = 'pending',
    this.errorMessage,
  });

  Map<String, dynamic> toMap() => {
    if (id != null) 'id': id,
    'course_id': courseId,
    'role': role,
    'date_str': dateStr,
    'week_number': weekNumber,
    'status': status,
    'student_ids': jsonEncode(studentIds),
    'course_schedule':
    courseSchedule != null ? jsonEncode(courseSchedule) : null,
    'semester': semester,
    'created_at': createdAt.toIso8601String(),
    'sync_status': syncStatus,
    'error_message': errorMessage,
  };

  factory PendingAttendanceRecord.fromMap(Map<String, dynamic> map) =>
      PendingAttendanceRecord(
        id: map['id'],
        courseId: map['course_id'],
        role: map['role'],
        dateStr: map['date_str'],
        weekNumber: map['week_number'],
        status: map['status'],
        studentIds: List<String>.from(jsonDecode(map['student_ids'])),
        courseSchedule: map['course_schedule'] != null
            ? jsonDecode(map['course_schedule'])
            : null,
        semester: map['semester'],
        createdAt: DateTime.parse(map['created_at']),
        syncStatus: map['sync_status'] ?? 'pending',
        errorMessage: map['error_message'],
      );

  PendingAttendanceRecord copyWith({
    String? syncStatus,
    String? errorMessage,
  }) =>
      PendingAttendanceRecord(
        id: id,
        courseId: courseId,
        role: role,
        dateStr: dateStr,
        weekNumber: weekNumber,
        status: status,
        studentIds: studentIds,
        courseSchedule: courseSchedule,
        semester: semester,
        createdAt: createdAt,
        syncStatus: syncStatus ?? this.syncStatus,
        errorMessage: errorMessage ?? this.errorMessage,
      );
}

// ─── OfflineAttendanceService ─────────────────────────────────────────────────

class OfflineAttendanceService {
  static const _tag = 'OfflineAttendanceService';
  static const _dbName = 'attendance_offline.db';
  static const _dbVersion = 2;
  static const _tableName = 'pending_attendance';

  static Database? _database;

  static Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    _Log.i(_tag, 'Initializing SQLite DB...');
    final dbPath = await getDatabasesPath();
    final path = path_helper.join(dbPath, _dbName);
    final dbKey =
        await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyAttendanceOffline);
    _Log.d(_tag, 'dbPath', path);
    if (await _isLegacyPlainSqlite(path)) {
      _Log.w(_tag, 'Detected legacy plain sqlite db. Recreating encrypted db...');
      await deleteDatabase(path);
    }
    Future<Database> openEncrypted() {
      return openDatabase(
        path,
        password: dbKey,
        version: _dbVersion,
        onCreate: (db, version) async {
        _Log.i(_tag, 'onCreate — creating tables for v$version');
        await db.execute('''
          CREATE TABLE $_tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            course_id TEXT NOT NULL,
            role TEXT NOT NULL,
            date_str TEXT NOT NULL,
            week_number INTEGER NOT NULL,
            status TEXT NOT NULL,
            student_ids TEXT NOT NULL,
            course_schedule TEXT,
            semester TEXT,
            created_at TEXT NOT NULL,
            sync_status TEXT DEFAULT 'pending',
            error_message TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE cached_students (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            course_id TEXT NOT NULL,
            student_data TEXT NOT NULL,
            cached_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE cached_courses (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            faculty_id TEXT NOT NULL,
            course_data TEXT NOT NULL,
            cached_at TEXT NOT NULL
          )
        ''');
        _Log.ok(_tag, 'All tables created');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        _Log.w(_tag, 'DB upgrade $oldVersion → $newVersion');
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cached_students (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              course_id TEXT NOT NULL,
              student_data TEXT NOT NULL,
              cached_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cached_courses (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              faculty_id TEXT NOT NULL,
              course_data TEXT NOT NULL,
              cached_at TEXT NOT NULL
            )
          ''');
          _Log.ok(_tag, 'Migration to v2 complete');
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

  static Future<int> saveOffline(PendingAttendanceRecord record) async {
    _Log.i(_tag, 'saveOffline — courseId=${record.courseId} students=${record.studentIds.length}');
    final db = await database;
    final id = await db.insert(_tableName, record.toMap());
    _Log.ok(_tag, 'Saved with local id=$id');
    return id;
  }

  static Future<List<PendingAttendanceRecord>> getPendingRecords() async {
    final db = await database;
    final maps = await db.query(
      _tableName,
      where: "sync_status IN ('pending', 'failed')",
      orderBy: 'created_at ASC',
    );
    _Log.d(_tag, 'getPendingRecords count', maps.length);
    return maps.map((m) => PendingAttendanceRecord.fromMap(m)).toList();
  }

  static Future<void> updateSyncStatus(int id, String status,
      {String? errorMessage}) async {
    _Log.i(_tag, 'updateSyncStatus id=$id → $status'
        '${errorMessage != null ? ' err=$errorMessage' : ''}');
    final db = await database;
    await db.update(
      _tableName,
      {'sync_status': status, 'error_message': errorMessage},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<void> deleteSynced() async {
    final db = await database;
    final n = await db.delete(_tableName, where: "sync_status = 'synced'");
    _Log.i(_tag, 'deleteSynced — removed $n row(s)');
  }

  static Future<int> getPendingCount() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as count FROM $_tableName WHERE sync_status IN ('pending', 'failed')",
    );
    final count = Sqflite.firstIntValue(result) ?? 0;
    _Log.d(_tag, 'getPendingCount', count);
    return count;
  }

  // ── Sync ───────────────────────────────────────────────────────────────────

  static Future<SyncResult> syncAll() async {
    _Log.i(_tag, 'syncAll starting...');
    final supabase = Supabase.instance.client;
    final pending = await getPendingRecords();
    if (pending.isEmpty) {
      _Log.i(_tag, 'syncAll — nothing to do');
      return SyncResult(synced: 0, failed: 0);
    }
    _Log.i(_tag, 'syncAll — processing ${pending.length} record(s)');
    int synced = 0;
    int failed = 0;

    for (final record in pending) {
      _Log.i(_tag, 'Syncing id=${record.id} role=${record.role} '
          'course=${record.courseId} date=${record.dateStr} '
          'students=${record.studentIds.length}');
      try {
        await updateSyncStatus(record.id!, 'syncing');
        if (record.role == 'faculty') {
          await _syncLectureAttendance(supabase, record);
        } else {
          await _syncSectionAttendance(supabase, record);
        }
        await updateSyncStatus(record.id!, 'synced');
        synced++;
        _Log.ok(_tag, 'Record id=${record.id} synced');
      } catch (e) {
        _Log.e(_tag, 'Record id=${record.id} failed to sync', e);
        await updateSyncStatus(record.id!, 'failed', errorMessage: e.toString());
        failed++;
      }
    }

    await deleteSynced();
    _Log.ok(_tag, 'syncAll done — synced=$synced failed=$failed');
    return SyncResult(synced: synced, failed: failed);
  }

  // ── Student cache ──────────────────────────────────────────────────────────

  static Future<void> cacheStudents(
      String courseId, List<Map<String, dynamic>> students) async {
    _Log.i(_tag, 'cacheStudents — courseId=$courseId count=${students.length}');
    final db = await database;
    await db.delete('cached_students',
        where: 'course_id = ?', whereArgs: [courseId]);
    for (final student in students) {
      await db.insert('cached_students', {
        'course_id': courseId,
        'student_data': jsonEncode(student),
        'cached_at': DateTime.now().toIso8601String(),
      });
    }
    _Log.ok(_tag, 'Cached ${students.length} student(s) for $courseId');
  }

  static Future<List<Map<String, dynamic>>?> getCachedStudents(
      String courseId) async {
    try {
      _Log.i(_tag, 'getCachedStudents — courseId=$courseId');
      final db = await database;
      final maps = await db.query('cached_students',
          where: 'course_id = ?', whereArgs: [courseId]);
      if (maps.isEmpty) {
        _Log.w(_tag, 'No cached students for courseId=$courseId');
        return null;
      }
      final result = maps
          .map((m) =>
      jsonDecode(m['student_data'] as String) as Map<String, dynamic>)
          .toList();
      _Log.ok(_tag, 'Got ${result.length} cached student(s) for $courseId');
      return result;
    } catch (e) {
      _Log.e(_tag, 'getCachedStudents failed', e);
      return null;
    }
  }

  // ── Course cache ───────────────────────────────────────────────────────────

  static Future<void> cacheCourses(
      String facultyId, List<Map<String, dynamic>> courses) async {
    _Log.i(_tag, 'cacheCourses — facultyId=$facultyId count=${courses.length}');
    final db = await database;
    await db.delete('cached_courses',
        where: 'faculty_id = ?', whereArgs: [facultyId]);
    for (final course in courses) {
      await db.insert('cached_courses', {
        'faculty_id': facultyId,
        'course_data': jsonEncode(course),
        'cached_at': DateTime.now().toIso8601String(),
      });
    }
    _Log.ok(_tag, 'Cached ${courses.length} course(s) for $facultyId');
  }

  static Future<List<Map<String, dynamic>>?> getCachedCourses(
      String facultyId) async {
    try {
      _Log.i(_tag, 'getCachedCourses — facultyId=$facultyId');
      final db = await database;
      final maps = await db.query('cached_courses',
          where: 'faculty_id = ?', whereArgs: [facultyId]);
      if (maps.isEmpty) {
        _Log.w(_tag, 'No cached courses for facultyId=$facultyId');
        return null;
      }
      final result = maps
          .map((m) =>
      jsonDecode(m['course_data'] as String) as Map<String, dynamic>)
          .toList();
      _Log.ok(_tag, 'Got ${result.length} cached course(s) for $facultyId');
      return result;
    } catch (e) {
      _Log.e(_tag, 'getCachedCourses failed', e);
      return null;
    }
  }

  // ── Sync internals ─────────────────────────────────────────────────────────

  static Future<void> _syncLectureAttendance(
      SupabaseClient supabase, PendingAttendanceRecord record) async {
    _Log.i(_tag, '_syncLectureAttendance course=${record.courseId} date=${record.dateStr}');

    final finalInstanceId = await _getOrCreateLectureInstanceStatic(
      supabase: supabase,
      lectureOfferingId: record.courseId,
      dateStr: record.dateStr,
      weekNumber: record.weekNumber,
      courseSchedule: record.courseSchedule,
    );

    final rows = record.studentIds
        .map((sid) => {
      'studentid': sid,
      'linstanceid': finalInstanceId,
      'ispresent': record.status == 'Present',
      'scannedat': record.createdAt.toIso8601String(),
    })
        .toList();
    _Log.i(_tag, 'UPSERT lectureattendance ${rows.length} row(s)');
    await supabase.from('lectureattendance').upsert(
      rows,
      onConflict: 'studentid,linstanceid',
    );
    _Log.ok(_tag, '_syncLectureAttendance done');
  }

  static Future<void> _syncSectionAttendance(
      SupabaseClient supabase, PendingAttendanceRecord record) async {
    _Log.i(_tag, '_syncSectionAttendance course=${record.courseId} date=${record.dateStr}');

    final finalInstanceId = await _getOrCreateSectionInstanceStatic(
      supabase: supabase,
      sectionOfferingId: record.courseId,
      dateStr: record.dateStr,
      weekNumber: record.weekNumber,
      courseSchedule: record.courseSchedule,
    );

    final rows = record.studentIds
        .map((sid) => {
      'studentid': sid,
      'sinstanceid': finalInstanceId,
      'ispresent': record.status == 'Present',
      'scannedat': record.createdAt.toIso8601String(),
    })
        .toList();
    _Log.i(_tag, 'UPSERT sectionattendance ${rows.length} row(s)');
    await supabase.from('sectionattendance').upsert(
      rows,
      onConflict: 'studentid,sinstanceid',
    );
    _Log.ok(_tag, '_syncSectionAttendance done');
  }

  // ── static versions of get-or-create for use during offline sync ─────────
  // Uses the same 3-step strategy as the instance methods above:
  // parse conflicting ID from error details, then fallback to latest row.

  static Future<String> _getOrCreateSectionInstanceStatic({
    required SupabaseClient supabase,
    required String sectionOfferingId,
    required String dateStr,
    required int weekNumber,
    Map<String, dynamic>? courseSchedule,
  }) async {
    // Step 1: look for existing row on this exact date
    final existing = await supabase
        .from('sectioninstance')
        .select('sinstanceid')
        .eq('sectionofferingid', sectionOfferingId)
        .eq('meetingdate', dateStr)
        .limit(1);

    if (existing.isNotEmpty) {
      final id = existing[0]['sinstanceid'] as String;
      _Log.ok(_tag, 'Reusing sectioninstance id=$id');
      return id;
    }

    // Step 2: insert new
    final newId = _generateInstanceId('SI', sectionOfferingId, dateStr);
    final insertData = <String, dynamic>{
      'sinstanceid': newId,
      'sectionofferingid': sectionOfferingId,
      'meetingdate': dateStr,
      'weeknumber': weekNumber,
    };
    _applyTimeFromSchedule(insertData, courseSchedule);
    _Log.i(_tag, 'INSERT sectioninstance $insertData');

    try {
      await supabase.from('sectioninstance').insert(insertData);
      _Log.ok(_tag, 'sectioninstance created id=$newId');
      return newId;
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;

      _Log.w(_tag, 'sectioninstance INSERT conflict (23505) — details: ${e.details}');

      // Step 3a: extract conflicting ID from error details string
      final conflictingId = _extractConflictingIdStatic(e.details?.toString());
      if (conflictingId != null) {
        _Log.ok(_tag, 'Extracted conflicting sinstanceid=$conflictingId; using it directly');
        return conflictingId;
      }

      // Step 3b: fallback — latest row for this offering
      _Log.w(_tag, 'Could not parse conflicting ID — falling back to latest row for offering');
      final fallback = await supabase
          .from('sectioninstance')
          .select('sinstanceid, meetingdate')
          .eq('sectionofferingid', sectionOfferingId)
          .order('meetingdate', ascending: false)
          .limit(1);

      if (fallback.isNotEmpty) {
        final fallbackId = fallback[0]['sinstanceid'] as String;
        _Log.ok(_tag, 'Using fallback sectioninstance id=$fallbackId');
        return fallbackId;
      }

      rethrow;
    }
  }

  static Future<String> _getOrCreateLectureInstanceStatic({
    required SupabaseClient supabase,
    required String lectureOfferingId,
    required String dateStr,
    required int weekNumber,
    Map<String, dynamic>? courseSchedule,
  }) async {
    // Step 1: look for existing row on this exact date
    final existing = await supabase
        .from('lectureinstance')
        .select('linstanceid')
        .eq('lectureofferingid', lectureOfferingId)
        .eq('meetingdate', dateStr)
        .limit(1);

    if (existing.isNotEmpty) {
      final id = existing[0]['linstanceid'] as String;
      _Log.ok(_tag, 'Reusing lectureinstance id=$id');
      return id;
    }

    // Step 2: insert new
    final newId = _generateInstanceId('LI', lectureOfferingId, dateStr);
    final instanceData = <String, dynamic>{
      'linstanceid': newId,
      'lectureofferingid': lectureOfferingId,
      'meetingdate': dateStr,
      'weeknumber': weekNumber,
    };
    _applyTimeFromSchedule(instanceData, courseSchedule);
    _Log.i(_tag, 'INSERT lectureinstance $instanceData');

    try {
      await supabase.from('lectureinstance').insert(instanceData);
      _Log.ok(_tag, 'lectureinstance created id=$newId');
      return newId;
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;

      _Log.w(_tag, 'lectureinstance INSERT conflict (23505) — details: ${e.details}');

      // Step 3a: extract conflicting ID from error details string
      final conflictingId = _extractConflictingIdStatic(e.details?.toString());
      if (conflictingId != null) {
        _Log.ok(_tag, 'Extracted conflicting linstanceid=$conflictingId; using it directly');
        return conflictingId;
      }

      // Step 3b: fallback — latest row for this offering
      _Log.w(_tag, 'Could not parse conflicting ID — falling back to latest row for offering');
      final fallback = await supabase
          .from('lectureinstance')
          .select('linstanceid, meetingdate')
          .eq('lectureofferingid', lectureOfferingId)
          .order('meetingdate', ascending: false)
          .limit(1);

      if (fallback.isNotEmpty) {
        final fallbackId = fallback[0]['linstanceid'] as String;
        _Log.ok(_tag, 'Using fallback lectureinstance id=$fallbackId');
        return fallbackId;
      }

      rethrow;
    }
  }

  // Parses: "Key (sinstanceid)=(SCO-CS232-G7-W10-SUN-S9) already exists."
  static String? _extractConflictingIdStatic(String? details) {
    if (details == null) return null;
    final match = RegExp(r'\)=\(([^)]+)\)').firstMatch(details);
    return match?.group(1);
  }

  // ── preloadForFaculty ──────────────────────────────────────────────────────

  static Future<void> preloadForFaculty({
    required String facultyId,
    required String role,
  }) async {
    _Log.i(_tag, 'preloadForFaculty — facultyId=$facultyId role=$role');
    try {
      final supabase = Supabase.instance.client;
      List<Map<String, dynamic>> courses = [];

      if (role == 'faculty') {
        final response = await supabase.from('lecturecourseoffering').select('''
          lectureofferingid, coursecode, academicyear, semester,
          slotid, roomid,
          course(coursecode, coursename),
          timeslot(slotid, dayofweek, starttime, endtime)
        ''').eq('facultysnn', facultyId);
        courses = List<Map<String, dynamic>>.from(response as List);
      } else {
        final response = await supabase.from('sectionta').select('''
          sectionofferingid,
          sectioncourseoffering(
            sectionofferingid, coursecode, slotid, roomid, academicyear, semester,
            course(coursecode, coursename),
            timeslot(slotid, dayofweek, starttime, endtime)
          )
        ''').eq('tasnn', facultyId);
        courses = List<Map<String, dynamic>>.from(response as List);
      }

      _Log.d(_tag, 'preload courses count', courses.length);
      if (courses.isNotEmpty) {
        await cacheCourses(facultyId, courses);
      }

      for (final course in courses) {
        try {
          String? courseId;
          List<Map<String, dynamic>> students = [];

          if (role == 'faculty') {
            courseId = course['lectureofferingid']?.toString();
            if (courseId == null) {
              _Log.w(_tag, 'Skipping faculty course with null lectureofferingid');
              continue;
            }
            final r = await supabase
                .from('lectureenrollment')
                .select('studentid, student(studentid, fullname, email)')
                .eq('lectureofferingid', courseId);
            students = List<Map<String, dynamic>>.from(r as List);
          } else {
            final so = course['sectioncourseoffering'] as Map<String, dynamic>?;
            courseId = so?['sectionofferingid']?.toString();
            if (courseId == null) {
              _Log.w(_tag, 'Skipping TA course with null sectionofferingid');
              continue;
            }
            final r = await supabase
                .from('sectionenrollment')
                .select('studentid, student(studentid, fullname, email)')
                .eq('sectionofferingid', courseId);
            students = List<Map<String, dynamic>>.from(r as List);
          }

          _Log.d(_tag, 'preload students for $courseId', students.length);
          if (students.isNotEmpty) {
            await cacheStudents(courseId, students);
          }
        } catch (e) {
          _Log.e(_tag, 'Preload students error for one course', e);
        }
      }

      _Log.ok(_tag, 'Preload complete for $facultyId (${courses.length} courses)');
    } catch (e) {
      _Log.e(_tag, 'preloadForFaculty failed', e);
    }
  }

  static String _generateInstanceId(
      String prefix, String courseId, String dateStr) {
    final shortCourse =
    courseId.length > 8 ? courseId.substring(courseId.length - 8) : courseId;
    final compactDate = dateStr.replaceAll('-', '');
    final ts = DateTime.now().millisecondsSinceEpoch;
    final id = '$prefix-$shortCourse-$compactDate-$ts';
    _Log.d(_tag, 'generatedInstanceId', id);
    return id;
  }

  static void _applyTimeFromSchedule(
      Map<String, dynamic> instanceData, Map<String, dynamic>? courseSchedule) {
    if (courseSchedule == null) {
      _Log.w(_tag, '_applyTimeFromSchedule — courseSchedule is null, skipping time fields');
      return;
    }
    final timeslot = courseSchedule['timeslot'] as Map<String, dynamic>?;
    if (timeslot == null) {
      _Log.w(_tag, '_applyTimeFromSchedule — timeslot key missing from courseSchedule');
      return;
    }
    final s = timeslot['starttime']?.toString();
    final e = timeslot['endtime']?.toString();
    _Log.d(_tag, 'applyTime', 'starttime=$s endtime=$e');
    if (s != null) instanceData['starttime'] = s;
    if (e != null) instanceData['endtime'] = e;
  }
}

// ─── SyncResult ───────────────────────────────────────────────────────────────

class SyncResult {
  final int synced;
  final int failed;
  SyncResult({required this.synced, required this.failed});
}





//nice