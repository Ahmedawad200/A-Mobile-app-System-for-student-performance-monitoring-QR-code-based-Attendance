// Student/presentation/screens/attendance_history_screen.dart
//
// Fix summary vs previous version:
//  • _normalise() now reads both camelCase keys (live AttendanceModel objects
//    passed as Maps) AND snake_case keys (cached Maps from OfflineStorageService)
//    so that cached records show the correct scan time and status instead of
//    always falling back to DateTime.now() / 'Unknown'.
//  • _parseBoolFromMap() helper added to safely read ispresent as bool/int/String.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../shared/utils/student_utils.dart';
import '../blocs/attendace_bloc/attendance_cubit.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../../shared/widgets/logout_button.dart';
import '../../../shared/widgets/skeleton/skeleton_loader.dart';
import '../../../services/auth_service.dart';
import '../../../helpers/Attendance.dart';

// ── Supporting types ───────────────────────────────────────────────────────────

enum DeviceType { mobile, largeMobile, tablet, desktop }

class _Record {
  final String instanceId;
  final String status;
  final DateTime scanTime;
  final AttendanceType type;
  final String courseCode;
  final String courseName;

  const _Record({
    required this.instanceId,
    required this.status,
    required this.scanTime,
    required this.type,
    required this.courseCode,
    required this.courseName,
  });

  bool get isPresent => status.toLowerCase() == 'present';
}

class _CourseStats {
  final String courseCode;
  final String courseName;
  final List<_Record> lecturesPast;
  final List<_Record> sectionsPast;

  const _CourseStats({
    required this.courseCode,
    required this.courseName,
    required this.lecturesPast,
    required this.sectionsPast,
  });

  int get lecturePresentCount => lecturesPast.where((r) => r.isPresent).length;
  int get lectureAbsentCount => lecturesPast.length - lecturePresentCount;
  double get lectureRate => lecturesPast.isEmpty
      ? 0
      : lecturePresentCount / lecturesPast.length * 100;

  int get sectionPresentCount => sectionsPast.where((r) => r.isPresent).length;
  int get sectionAbsentCount => sectionsPast.length - sectionPresentCount;
  double get sectionRate => sectionsPast.isEmpty
      ? 0
      : sectionPresentCount / sectionsPast.length * 100;
}

// ── Screen ─────────────────────────────────────────────────────────────────────

class AttendanceHistoryScreen extends StatefulWidget {
  final String? studentId;
  const AttendanceHistoryScreen({super.key, this.studentId});

  @override
  State<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _headerAnimationController;
  late Animation<double> _headerAnimation;

  List<dynamic> _cachedRecords = [];
  bool _hasInitializedFetch = false;
  String? _studentId;

  final Set<String> _expandedCourses = {};
  final Map<String, bool> _calendarModeByCourse = {};
  final Map<String, DateTime> _selectedDateByCourse = {};
  final Map<String, DateTime> _calendarMonthByCourse = {};

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _headerAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _headerAnimation = CurvedAnimation(
      parent: _headerAnimationController,
      curve: Curves.easeOutCubic,
    );
    _headerAnimationController.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _initializeFetch();
  }

  @override
  void dispose() {
    _headerAnimationController.dispose();
    super.dispose();
  }

  // ── Data ──────────────────────────────────────────────────────────────────

  Future<void> _refreshAttendance() async {
    final cubit = context.read<AttendanceCubit>();
    String? id = _studentId;
    if (id == null || id.isEmpty) {
      final loginData = await AuthService.getLoginData();
      final email = loginData['email'] ?? '';
      final savedStudentId = loginData['studentId'];
      if (savedStudentId != null && savedStudentId.toString().isNotEmpty) {
        id = savedStudentId.toString();
      } else if (email.isNotEmpty) {
        id = StudentUtils.getStudentIdFromEmail(email);
      }
      _studentId = id;
    }
    if (id == null || id.isEmpty) return;

    await cubit.manualSync();
    await cubit.fetchStudentAttendance(id);
  }

  Future<void> _initializeFetch() async {
    if (_hasInitializedFetch) return;
    _hasInitializedFetch = true;

    final cubit = context.read<AttendanceCubit>();
    String? studentId = widget.studentId;
    if (studentId == null || studentId.isEmpty) {
      studentId = await AuthService.getCurrentStudentId();
    }

    if (studentId != null && studentId.isNotEmpty) {
      _studentId = studentId;
      cubit.fetchStudentAttendance(studentId);
    }
  }

  // ── Normalise raw records into _Record list ────────────────────────────────
  //
  // FIX: Records can arrive in two shapes:
  //   (a) A typed Attendance/AttendanceModel object — access via `.field`.
  //   (b) A Map from the live data source — uses camelCase keys
  //       (scanTime, instanceId, courseCode, courseName, type, status).
  //   (c) A Map from the offline cache — uses snake_case keys
  //       (scannedat, instanceid, coursecode, coursename, type, ispresent).
  //
  // The previous version only handled (a) and (b), so cached records always
  // resolved scanTime → DateTime.now() and status → 'Unknown'.

  /// Safely reads a boolean from a Map value that may be bool, int, or String.
  bool _parseBoolFromMap(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final lower = value.toLowerCase();
      return lower == 'true' || lower == '1';
    }
    return false;
  }

  /// Returns the first non-null, non-empty value from a list of keys on [m].
  String? _mapGet(Map m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v != null && v.toString().isNotEmpty) return v.toString();
    }
    return null;
  }

  List<_Record> _normalise(List<dynamic> raw) {
    return raw.map((r) {
      if (r is Map) {
        // Resolve scanTime: camelCase (live) or snake_case (cache).
        DateTime scanTime = DateTime.now();
        final scanRaw = _mapGet(r, ['scanTime', 'scannedat']);
        if (scanRaw != null) {
          scanTime = DateTime.tryParse(scanRaw) ?? DateTime.now();
        }

        // Resolve status: direct 'status' key (live) or 'ispresent' bool (cache).
        String status;
        if (r.containsKey('status') &&
            r['status'] != null &&
            r['status'].toString().isNotEmpty) {
          status = r['status'].toString();
        } else {
          // Cache path: ispresent stored as bool or int.
          status = _parseBoolFromMap(r['ispresent']) ? 'Present' : 'Absent';
        }

        // Resolve type: 'type' key present in both shapes.
        final typeStr = _mapGet(r, ['type']) ?? 'lecture';
        final type = typeStr == 'section'
            ? AttendanceType.section
            : AttendanceType.lecture;

        return _Record(
          instanceId: _mapGet(r, ['instanceId', 'instanceid']) ?? '',
          status: status,
          scanTime: scanTime,
          type: type,
          courseCode: _mapGet(r, ['courseCode', 'coursecode']) ?? '',
          courseName: _mapGet(r, ['courseName', 'coursename']) ?? '',
        );
      }

      // Typed Attendance / AttendanceModel object.
      return _Record(
        instanceId: r.instanceId?.toString() ?? '',
        status: r.status?.toString() ?? 'Unknown',
        scanTime: r.scanTime ?? DateTime.now(),
        type: r.type ?? AttendanceType.lecture,
        courseCode: r.courseCode?.toString() ?? '',
        courseName: r.courseName?.toString() ?? '',
      );
    }).toList();
  }

  // ── Group records into per-course stats ────────────────────────────────────

  String _extractBaseCourseCode(String value) {
    if (value.isEmpty) return '';
    final upper = value.toUpperCase();
    final match = RegExp(r'[A-Z]{2,}\d{2,}').firstMatch(upper);
    return match?.group(0) ?? '';
  }

  String _groupKeyForRecord(_Record r) {
    final baseFromCode = _extractBaseCourseCode(r.courseCode);
    if (baseFromCode.isNotEmpty) return 'code:$baseFromCode';

    final baseFromInstance = _extractBaseCourseCode(r.instanceId);
    if (baseFromInstance.isNotEmpty) return 'code:$baseFromInstance';

    final byName = r.courseName.trim().toLowerCase();
    if (byName.isNotEmpty) return 'name:$byName';

    return 'raw:${r.courseCode.isNotEmpty ? r.courseCode : r.instanceId}';
  }

  String _displayCourseCode(List<_Record> recs, String fallback) {
    for (final r in recs) {
      final raw = r.courseCode.trim();
      if (raw.isNotEmpty && !raw.toUpperCase().startsWith('SCO-')) {
        return raw;
      }
    }
    for (final r in recs) {
      final extracted = _extractBaseCourseCode(r.courseCode);
      if (extracted.isNotEmpty) return extracted;
    }
    for (final r in recs) {
      final extracted = _extractBaseCourseCode(r.instanceId);
      if (extracted.isNotEmpty) return extracted;
    }
    return fallback;
  }

  List<_CourseStats> _buildCourseStats(List<_Record> records) {
    final map = <String, List<_Record>>{};
    for (final r in records) {
      final key = _groupKeyForRecord(r);
      map.putIfAbsent(key, () => []).add(r);
    }

    final stats = <_CourseStats>[];
    for (final entry in map.entries) {
      final recs = entry.value;
      final code = _displayCourseCode(recs, entry.key);

      final courseName = recs
          .firstWhere((r) => r.courseName.isNotEmpty, orElse: () => recs.first)
          .courseName;

      stats.add(_CourseStats(
        courseCode: code,
        courseName: courseName,
        lecturesPast:
        recs.where((r) => r.type == AttendanceType.lecture).toList(),
        sectionsPast:
        recs.where((r) => r.type == AttendanceType.section).toList(),
      ));
    }

    stats.sort((a, b) => a.courseCode.compareTo(b.courseCode));
    return stats;
  }

  // ── Responsive helpers ─────────────────────────────────────────────────────

  DeviceType _getDeviceType(double width) {
    if (width >= 1200) return DeviceType.desktop;
    if (width >= 900) return DeviceType.tablet;
    if (width >= 600) return DeviceType.largeMobile;
    return DeviceType.mobile;
  }

  EdgeInsets _getResponsivePadding(DeviceType dt) {
    switch (dt) {
      case DeviceType.desktop:
        return const EdgeInsets.all(40);
      case DeviceType.tablet:
        return const EdgeInsets.all(28);
      case DeviceType.largeMobile:
        return const EdgeInsets.all(20);
      case DeviceType.mobile:
        return const EdgeInsets.all(16);
    }
  }

  double _sp(DeviceType dt, {bool large = false}) {
    if (large) {
      switch (dt) {
        case DeviceType.desktop:
          return 32;
        case DeviceType.tablet:
          return 28;
        case DeviceType.largeMobile:
          return 24;
        case DeviceType.mobile:
          return 20;
      }
    }
    switch (dt) {
      case DeviceType.desktop:
        return 20;
      case DeviceType.tablet:
        return 16;
      case DeviceType.largeMobile:
        return 14;
      case DeviceType.mobile:
        return 12;
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final size = MediaQuery.of(context).size;
    final dt = _getDeviceType(size.width);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {},
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: AnimatedGradientBackground(
          child: SafeArea(
            child: BlocConsumer<AttendanceCubit, AttendanceState>(
              listener: (context, state) {
                if (state is AttendanceLoaded && state.attendances.isNotEmpty) {
                  if (mounted) {
                    setState(() => _cachedRecords = state.attendances);
                  }
                }
              },
              builder: (context, state) {
                List<dynamic> displayRecords = [];
                bool showingCached = false;

                if (state is AttendanceLoaded) {
                  displayRecords = state.attendances;
                } else if (state is AttendanceError) {
                  if (_cachedRecords.isNotEmpty) {
                    displayRecords = _cachedRecords;
                    showingCached = true;
                  }
                } else if (state is AttendanceLoading) {
                  if (_cachedRecords.isNotEmpty) {
                    displayRecords = _cachedRecords;
                  } else {
                    return _buildAttendanceSkeleton(context, dt, theme);
                  }
                } else if (state is AttendanceSyncing ||
                    state is AttendanceSynced ||
                    state is AttendanceSyncError) {
                  if (_cachedRecords.isNotEmpty) {
                    displayRecords = _cachedRecords;
                  } else {
                    return _buildAttendanceSkeleton(context, dt, theme);
                  }
                } else {
                  displayRecords = _cachedRecords;
                }

                if (displayRecords.isEmpty && state is AttendanceLoading) {
                  return _buildAttendanceSkeleton(context, dt, theme);
                }

                if (displayRecords.isEmpty && state is AttendanceError) {
                  return _buildErrorState(context,
                      ErrorMessages.toUserMessage(state.message), dt, theme);
                }

                if (displayRecords.isEmpty) {
                  return _buildEmptyState(context, dt, theme, colorScheme);
                }

                final records = _normalise(displayRecords);
                final courseStatsList = _buildCourseStats(records);

                return RefreshIndicator(
                  color: AppColors.primaryBlue,
                  backgroundColor: theme.colorScheme.surface,
                  onRefresh: _refreshAttendance,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      _buildSliverAppBar(context, dt, theme, showingCached),
                      SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: dt == DeviceType.desktop
                                  ? 1400
                                  : double.infinity,
                            ),
                            child: Padding(
                              padding: _getResponsivePadding(dt),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (showingCached) ...[
                                    _buildOfflineBanner(context, dt),
                                    SizedBox(height: _sp(dt, large: true)),
                                  ],
                                  _buildOverallSummary(
                                      context, records, dt, theme),
                                  SizedBox(height: _sp(dt, large: true)),
                                  _buildSectionTitle(
                                    context: context,
                                    title:
                                    'Courses (${courseStatsList.length})',
                                    icon: Icons.school_rounded,
                                    dt: dt,
                                    theme: theme,
                                  ),
                                  SizedBox(height: _sp(dt)),
                                  ...courseStatsList
                                      .asMap()
                                      .entries
                                      .map((e) => _buildCourseCard(
                                    context: context,
                                    cs: e.value,
                                    index: e.key,
                                    dt: dt,
                                    theme: theme,
                                    colorScheme: colorScheme,
                                  )),
                                  const SizedBox(height: 100),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ── Skeleton ───────────────────────────────────────────────────────────────

  Widget _buildAttendanceSkeleton(
      BuildContext context, DeviceType dt, ThemeData theme) {
    final padding = _getResponsivePadding(dt);
    return ShimmerSkeleton(
      child: Builder(
        builder: (innerContext) {
          final sk = ShimmerSkeleton.of(innerContext);
          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _buildSliverAppBar(innerContext, dt, theme, false),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth:
                      dt == DeviceType.desktop ? 1400 : double.infinity,
                    ),
                    child: Padding(
                      padding: padding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(
                            color: sk,
                            height: dt == DeviceType.mobile ? 180 : 220,
                            borderRadius: 20,
                          ),
                          SizedBox(height: _sp(dt, large: true)),
                          SkeletonSectionTitle(color: sk),
                          SizedBox(height: _sp(dt)),
                          ...List.generate(
                            3,
                                (_) => Padding(
                              padding: EdgeInsets.only(bottom: _sp(dt)),
                              child:
                              _buildCourseSkeletonCard(innerContext, dt),
                            ),
                          ),
                          const SizedBox(height: 90),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCourseSkeletonCard(BuildContext context, DeviceType dt) {
    final sk = ShimmerSkeleton.of(context);
    return Container(
      padding: EdgeInsets.all(dt == DeviceType.mobile ? 14 : 18),
      decoration: BoxDecoration(
        color: sk.withOpacity(0.16),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: sk.withOpacity(0.45)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SkeletonCircle(
                  color: sk, size: dt == DeviceType.mobile ? 40 : 46),
              SizedBox(width: _sp(dt)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(
                        color: sk,
                        height: dt == DeviceType.mobile ? 16 : 18,
                        width: 150),
                    const SizedBox(height: 8),
                    SkeletonBox(
                        color: sk,
                        height: dt == DeviceType.mobile ? 12 : 14,
                        width: 70),
                  ],
                ),
              ),
              SkeletonBox(color: sk, width: 18, height: 18, borderRadius: 5),
            ],
          ),
          SizedBox(height: _sp(dt)),
          Row(
            children: [
              Expanded(
                child: SkeletonBox(
                    color: sk,
                    height: dt == DeviceType.mobile ? 106 : 122,
                    borderRadius: 12),
              ),
              SizedBox(width: _sp(dt)),
              Expanded(
                child: SkeletonBox(
                    color: sk,
                    height: dt == DeviceType.mobile ? 106 : 122,
                    borderRadius: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Overall summary card ───────────────────────────────────────────────────

  Widget _buildOverallSummary(
      BuildContext context,
      List<_Record> records,
      DeviceType dt,
      ThemeData theme,
      ) {
    final lecturesPast =
    records.where((r) => r.type == AttendanceType.lecture).toList();
    final sectionsPast =
    records.where((r) => r.type == AttendanceType.section).toList();
    final totalPresent = records.where((r) => r.isPresent).length;
    final totalAll = records.length;
    final overallRate = totalAll == 0 ? 0.0 : totalPresent / totalAll * 100;

    final padding = dt == DeviceType.mobile ? 20.0 : 28.0;
    final percentFontSize = dt == DeviceType.desktop
        ? 64.0
        : dt == DeviceType.tablet
        ? 56.0
        : dt == DeviceType.largeMobile
        ? 48.0
        : 40.0;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => Transform.scale(
        scale: 0.85 + 0.15 * value,
        child: Opacity(
          opacity: value,
          child: Container(
            padding: EdgeInsets.all(padding),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primaryBlue,
                  AppColors.primaryBlueDark.withOpacity(0.92),
                  AppColors.secondaryBlue.withOpacity(0.75),
                ],
              ),
              borderRadius:
              BorderRadius.circular(dt == DeviceType.mobile ? 20 : 28),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryBlue.withOpacity(0.4),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Overall Attendance',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.85),
                              fontSize: dt == DeviceType.mobile ? 13 : 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: overallRate),
                            duration: const Duration(milliseconds: 1200),
                            curve: Curves.easeOutCubic,
                            builder: (context, val, _) => Text(
                              '${val.toStringAsFixed(1)}%',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: percentFontSize,
                                height: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding:
                      EdgeInsets.all(dt == DeviceType.mobile ? 10 : 14),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.trending_up_rounded,
                        color: Colors.white,
                        size: dt == DeviceType.mobile ? 28 : 36,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: dt == DeviceType.mobile ? 16 : 20),
                Container(
                  padding: EdgeInsets.all(dt == DeviceType.mobile ? 12 : 16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.2)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _miniStat(
                          'Lectures', lecturesPast.length.toString(), dt),
                      _divider(dt),
                      _miniStat(
                          'Sections', sectionsPast.length.toString(), dt),
                      _divider(dt),
                      _miniStat('Present', totalPresent.toString(), dt),
                      _divider(dt),
                      _miniStat(
                          'Absent', (totalAll - totalPresent).toString(), dt),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value, DeviceType dt) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: dt == DeviceType.mobile ? 16 : 22,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withOpacity(0.75),
            fontSize: dt == DeviceType.mobile ? 10 : 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _divider(DeviceType dt) => Container(
    width: 1,
    height: dt == DeviceType.mobile ? 28 : 36,
    color: Colors.white.withOpacity(0.3),
  );

  // ── Course card ────────────────────────────────────────────────────────────

  Widget _buildCourseCard({
    required BuildContext context,
    required _CourseStats cs,
    required int index,
    required DeviceType dt,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final isExpanded = _expandedCourses.contains(cs.courseCode);
    final padding = dt == DeviceType.mobile ? 16.0 : 20.0;
    final borderRadius = dt == DeviceType.mobile ? 16.0 : 20.0;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 200 + (index * 60).clamp(0, 400)),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => Transform.translate(
        offset: Offset(0, 24 * (1 - value)),
        child: Opacity(
          opacity: value,
          child: Container(
            margin:
            EdgeInsets.only(bottom: dt == DeviceType.mobile ? 14 : 20),
            decoration: BoxDecoration(
              color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: isDark
                    ? AppColors.borderDarkBlue
                    : AppColors.primaryBlue.withOpacity(0.12),
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withOpacity(0.3)
                      : AppColors.primaryBlue.withOpacity(0.07),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                InkWell(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(borderRadius),
                    bottom: isExpanded
                        ? Radius.zero
                        : Radius.circular(borderRadius),
                  ),
                  onTap: () => setState(() {
                    if (isExpanded) {
                      _expandedCourses.remove(cs.courseCode);
                    } else {
                      _expandedCourses.add(cs.courseCode);
                    }
                  }),
                  child: Padding(
                    padding: EdgeInsets.all(padding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: EdgeInsets.all(
                                  dt == DeviceType.mobile ? 10 : 12),
                              decoration: BoxDecoration(
                                gradient: AppColors.primaryGradient,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.book_rounded,
                                color: Colors.white,
                                size: dt == DeviceType.mobile ? 20 : 24,
                              ),
                            ),
                            SizedBox(width: _sp(dt)),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cs.courseName.isNotEmpty
                                        ? cs.courseName
                                        : cs.courseCode,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontSize:
                                      dt == DeviceType.mobile ? 15 : 18,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (cs.courseName.isNotEmpty)
                                    Text(
                                      cs.courseCode,
                                      style: TextStyle(
                                        color: AppColors.primaryBlue,
                                        fontWeight: FontWeight.w700,
                                        fontSize:
                                        dt == DeviceType.mobile ? 12 : 13,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Icon(
                              isExpanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: theme.colorScheme.onSurface
                                  .withOpacity(0.4),
                            ),
                          ],
                        ),
                        SizedBox(height: dt == DeviceType.mobile ? 14 : 18),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTypeStats(
                                label: 'Lectures',
                                icon: Icons.menu_book_rounded,
                                presentCount: cs.lecturePresentCount,
                                absentCount: cs.lectureAbsentCount,
                                total: cs.lecturesPast.length,
                                rate: cs.lectureRate,
                                color: AppColors.primaryBlue,
                                dt: dt,
                                theme: theme,
                                isDark: isDark,
                              ),
                            ),
                            SizedBox(width: _sp(dt)),
                            Expanded(
                              child: _buildTypeStats(
                                label: 'Sections',
                                icon: Icons.groups_rounded,
                                presentCount: cs.sectionPresentCount,
                                absentCount: cs.sectionAbsentCount,
                                total: cs.sectionsPast.length,
                                rate: cs.sectionRate,
                                color: AppColors.secondaryOrange,
                                dt: dt,
                                theme: theme,
                                isDark: isDark,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (isExpanded) ...[
                  Divider(
                    height: 1,
                    color: isDark
                        ? AppColors.borderDarkBlue
                        : AppColors.primaryBlue.withOpacity(0.1),
                  ),
                  Padding(
                    padding: EdgeInsets.all(padding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSessionViewSwitcher(cs, dt, theme),
                        const SizedBox(height: 10),
                        (_calendarModeByCourse[cs.courseCode] ?? false)
                            ? _buildCourseCalendarView(
                            cs, dt, theme, colorScheme)
                            : _buildCourseListView(cs, dt, theme, colorScheme),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTypeStats({
    required String label,
    required IconData icon,
    required int presentCount,
    required int absentCount,
    required int total,
    required double rate,
    required Color color,
    required DeviceType dt,
    required ThemeData theme,
    required bool isDark,
  }) {
    return Container(
      padding: EdgeInsets.all(dt == DeviceType.mobile ? 12 : 14),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.08 : 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: dt == DeviceType.mobile ? 14 : 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: dt == DeviceType.mobile ? 12 : 13,
                ),
              ),
            ],
          ),
          SizedBox(height: dt == DeviceType.mobile ? 8 : 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statChip('Present', presentCount.toString(),
                  AppColors.accentGreen, dt),
              _statChip(
                  'Absent', absentCount.toString(), AppColors.accentRed, dt),
              _statChip('Total', total.toString(), color, dt),
            ],
          ),
          SizedBox(height: dt == DeviceType.mobile ? 8 : 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Attendance Rate',
                style: TextStyle(
                  color: theme.colorScheme.onSurface.withOpacity(0.55),
                  fontSize: dt == DeviceType.mobile ? 10 : 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                '${rate.toStringAsFixed(0)}%',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: dt == DeviceType.mobile ? 12 : 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : rate / 100,
              backgroundColor: color.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation<Color>(
                rate >= 75
                    ? AppColors.accentGreen
                    : rate >= 50
                    ? AppColors.secondaryOrange
                    : AppColors.accentRed,
              ),
              minHeight: dt == DeviceType.mobile ? 6 : 8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statChip(String label, String value, Color color, DeviceType dt) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: dt == DeviceType.mobile ? 14 : 16,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: color.withOpacity(0.85),
            fontWeight: FontWeight.w600,
            fontSize: dt == DeviceType.mobile ? 9 : 10,
          ),
        ),
      ],
    );
  }

  Widget _sessionGroupTitle(String title, DeviceType dt, ThemeData theme) {
    return Text(
      title,
      style: theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: dt == DeviceType.mobile ? 13 : 15,
      ),
    );
  }

  Widget _buildSessionViewSwitcher(
      _CourseStats cs, DeviceType dt, ThemeData theme) {
    final isCalendar = _calendarModeByCourse[cs.courseCode] ?? false;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Sessions',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: dt == DeviceType.mobile ? 13 : 15,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _viewModeChip(
                label: 'List',
                selected: !isCalendar,
                onTap: () => setState(() {
                  _calendarModeByCourse[cs.courseCode] = false;
                }),
              ),
              _viewModeChip(
                label: 'Calendar',
                selected: isCalendar,
                onTap: () => setState(() {
                  _calendarModeByCourse[cs.courseCode] = true;
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _viewModeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.primaryBlue,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildCourseListView(
      _CourseStats cs,
      DeviceType dt,
      ThemeData theme,
      ColorScheme colorScheme,
      ) {
    if (cs.lecturesPast.isEmpty && cs.sectionsPast.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No sessions yet',
            style: TextStyle(
                color: theme.colorScheme.onSurface.withOpacity(0.4)),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cs.lecturesPast.isNotEmpty) ...[
          _sessionGroupTitle(' Lecture Sessions', dt, theme),
          const SizedBox(height: 8),
          ...cs.lecturesPast
              .map((r) => _sessionRow(r, dt, theme, colorScheme)),
          SizedBox(height: _sp(dt)),
        ],
        if (cs.sectionsPast.isNotEmpty) ...[
          _sessionGroupTitle(' Section Sessions', dt, theme),
          const SizedBox(height: 8),
          ...cs.sectionsPast
              .map((r) => _sessionRow(r, dt, theme, colorScheme)),
        ],
      ],
    );
  }

  Widget _buildCourseCalendarView(
      _CourseStats cs,
      DeviceType dt,
      ThemeData theme,
      ColorScheme colorScheme,
      ) {
    final all = [...cs.lecturesPast, ...cs.sectionsPast]
      ..sort((a, b) => b.scanTime.compareTo(a.scanTime));
    if (all.isEmpty) {
      return _buildCourseListView(cs, dt, theme, colorScheme);
    }

    final key = cs.courseCode;
    final latest = all.first.scanTime;
    final selected = _selectedDateByCourse[key] ?? latest;
    final firstDate = all.last.scanTime;
    final lastDate = all.first.scanTime.add(const Duration(days: 30));
    final firstMonth = DateTime(firstDate.year, firstDate.month);
    final lastMonth = DateTime(lastDate.year, lastDate.month);
    DateTime shownMonth = _calendarMonthByCourse[key] ??
        DateTime(selected.year, selected.month);
    if (shownMonth.isBefore(firstMonth)) shownMonth = firstMonth;
    if (shownMonth.isAfter(lastMonth)) shownMonth = lastMonth;

    final summaries = _buildDaySummaries(all);
    final byDay = all.where((r) => _isSameDay(r.scanTime, selected)).toList();
    final lecturesByDay =
    byDay.where((r) => r.type == AttendanceType.lecture).toList();
    final sectionsByDay =
    byDay.where((r) => r.type == AttendanceType.section).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withOpacity(0.04),
            borderRadius: BorderRadius.circular(12),
            border:
            Border.all(color: AppColors.primaryBlue.withOpacity(0.12)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: _buildAttendanceCalendarGrid(
              key: key,
              shownMonth: shownMonth,
              selected: selected,
              firstDate: firstDate,
              lastDate: lastDate,
              summaries: summaries,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _calendarLegend('Present day', AppColors.accentGreen),
            _calendarLegend('Absent day', AppColors.accentRed),
            _calendarLegend('Mixed day', AppColors.secondaryOrange),
            _calendarLegend('Lecture day', AppColors.primaryBlue),
            _calendarLegend('Section day', AppColors.primaryBlueLight),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Sessions on ${DateFormat('MMM dd, yyyy').format(selected)}',
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (byDay.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(0.05),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'No attendance sessions on this day.',
              style: TextStyle(
                color: theme.colorScheme.onSurface.withOpacity(0.55),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        if (lecturesByDay.isNotEmpty) ...[
          _sessionGroupTitle(' Lecture Sessions', dt, theme),
          const SizedBox(height: 8),
          ...lecturesByDay.map((r) => _sessionRow(r, dt, theme, colorScheme)),
          SizedBox(height: _sp(dt)),
        ],
        if (sectionsByDay.isNotEmpty) ...[
          _sessionGroupTitle(' Section Sessions', dt, theme),
          const SizedBox(height: 8),
          ...sectionsByDay
              .map((r) => _sessionRow(r, dt, theme, colorScheme)),
        ],
      ],
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, ({int present, int absent, int lectures, int sections})>
  _buildDaySummaries(List<_Record> all) {
    final map =
    <String, ({int present, int absent, int lectures, int sections})>{};
    for (final r in all) {
      final k = _dayKey(r.scanTime);
      final current =
          map[k] ?? (present: 0, absent: 0, lectures: 0, sections: 0);
      final lectures =
          current.lectures + (r.type == AttendanceType.lecture ? 1 : 0);
      final sections =
          current.sections + (r.type == AttendanceType.section ? 1 : 0);
      map[k] = r.isPresent
          ? (
      present: current.present + 1,
      absent: current.absent,
      lectures: lectures,
      sections: sections,
      )
          : (
      present: current.present,
      absent: current.absent + 1,
      lectures: lectures,
      sections: sections,
      );
    }
    return map;
  }

  Widget _calendarLegend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildAttendanceCalendarGrid({
    required String key,
    required DateTime shownMonth,
    required DateTime selected,
    required DateTime firstDate,
    required DateTime lastDate,
    required Map<String,
        ({int present, int absent, int lectures, int sections})>
    summaries,
  }) {
    final firstDayOfMonth = DateTime(shownMonth.year, shownMonth.month, 1);
    final daysInMonth =
        DateTime(shownMonth.year, shownMonth.month + 1, 0).day;
    final startOffset = firstDayOfMonth.weekday % 7;
    final totalCells = ((startOffset + daysInMonth + 6) ~/ 7) * 7;
    final canPrev = DateTime(shownMonth.year, shownMonth.month)
        .isAfter(DateTime(firstDate.year, firstDate.month));
    final canNext = DateTime(shownMonth.year, shownMonth.month)
        .isBefore(DateTime(lastDate.year, lastDate.month));

    final weekday = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

    return Column(
      children: [
        Row(
          children: [
            Text(
              DateFormat('MMMM yyyy').format(shownMonth),
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            IconButton(
              onPressed: canPrev
                  ? () => setState(() {
                _calendarMonthByCourse[key] =
                    DateTime(shownMonth.year, shownMonth.month - 1);
              })
                  : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              onPressed: canNext
                  ? () => setState(() {
                _calendarMonthByCourse[key] =
                    DateTime(shownMonth.year, shownMonth.month + 1);
              })
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: weekday
              .map((d) => Expanded(
            child: Center(
              child: Text(d,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade600)),
            ),
          ))
              .toList(),
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 1.0,
          ),
          itemBuilder: (context, index) {
            final dayNumber = index - startOffset + 1;
            if (dayNumber < 1 || dayNumber > daysInMonth) {
              return const SizedBox.shrink();
            }
            final date =
            DateTime(shownMonth.year, shownMonth.month, dayNumber);
            final inRange = !date.isBefore(DateTime(firstDate.year,
                firstDate.month, firstDate.day)) &&
                !date.isAfter(
                    DateTime(lastDate.year, lastDate.month, lastDate.day));
            final isSelected = _isSameDay(date, selected);
            final summary = summaries[_dayKey(date)];
            final hasPresent = (summary?.present ?? 0) > 0;
            final hasAbsent = (summary?.absent ?? 0) > 0;
            final hasLectures = (summary?.lectures ?? 0) > 0;
            final hasSections = (summary?.sections ?? 0) > 0;
            Color? markerColor;
            if (hasPresent && hasAbsent) {
              markerColor = AppColors.secondaryOrange;
            } else if (hasPresent) {
              markerColor = AppColors.accentGreen;
            } else if (hasAbsent) {
              markerColor = AppColors.accentRed;
            }

            return InkWell(
              onTap: inRange
                  ? () => setState(() {
                _selectedDateByCourse[key] = date;
                _calendarMonthByCourse[key] =
                    DateTime(date.year, date.month);
              })
                  : null,
              borderRadius: BorderRadius.circular(10),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primaryBlue
                            : markerColor?.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(15),
                        border: markerColor != null && !isSelected
                            ? Border.all(color: markerColor.withOpacity(0.45))
                            : null,
                      ),
                      child: Text(
                        '$dayNumber',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : inRange
                              ? Colors.black87
                              : Colors.grey.shade400,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (markerColor != null)
                            Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: markerColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                          if (markerColor != null &&
                              (hasLectures || hasSections))
                            const SizedBox(width: 2),
                          if (hasLectures)
                            Container(
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                color: AppColors.primaryBlue,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          if (hasLectures && hasSections)
                            const SizedBox(width: 3),
                          if (hasSections)
                            Container(
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                color: AppColors.primaryBlueLight,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _sessionRow(
      _Record r,
      DeviceType dt,
      ThemeData theme,
      ColorScheme colorScheme,
      ) {
    final color = r.isPresent ? AppColors.accentGreen : AppColors.accentRed;
    final formattedDate = DateFormat('MMM dd, yyyy').format(r.scanTime);
    final formattedTime = DateFormat('hh:mm a').format(r.scanTime);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.symmetric(
        horizontal: dt == DeviceType.mobile ? 12 : 14,
        vertical: dt == DeviceType.mobile ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(
            r.isPresent ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: color,
            size: dt == DeviceType.mobile ? 18 : 20,
          ),
          SizedBox(width: _sp(dt)),
          Expanded(
            child: Text(
              formattedDate,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: dt == DeviceType.mobile ? 12 : 13,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface.withOpacity(0.8),
              ),
            ),
          ),
          if (r.isPresent)
            Text(
              formattedTime,
              style: TextStyle(
                fontSize: dt == DeviceType.mobile ? 11 : 12,
                color: colorScheme.onSurface.withOpacity(0.5),
                fontWeight: FontWeight.w500,
              ),
            ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              r.status.toUpperCase(),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: dt == DeviceType.mobile ? 9 : 10,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── App bar ────────────────────────────────────────────────────────────────

  Widget _buildSliverAppBar(BuildContext context, DeviceType dt,
      ThemeData theme, bool showingCached) {
    final expandedHeight = dt == DeviceType.desktop
        ? 180.0
        : dt == DeviceType.tablet
        ? 160.0
        : dt == DeviceType.largeMobile
        ? 140.0
        : 120.0;

    return SliverAppBar(
      expandedHeight: expandedHeight,
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: Colors.transparent,
      automaticallyImplyLeading: false,
      flexibleSpace: FlexibleSpaceBar(
        background: FadeTransition(
          opacity: _headerAnimation,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primaryBlue.withOpacity(0.1),
                  AppColors.secondaryOrange.withOpacity(0.05),
                ],
              ),
            ),
            padding: EdgeInsets.only(
              left: _getResponsivePadding(dt).left,
              right: _getResponsivePadding(dt).right,
              top: 60,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(
                          dt == DeviceType.mobile ? 10 : 14),
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryBlue.withOpacity(0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.event_available_rounded,
                        color: Colors.white,
                        size: dt == DeviceType.desktop ||
                            dt == DeviceType.tablet
                            ? 28
                            : 24,
                      ),
                    ),
                    SizedBox(width: _sp(dt)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Attendance',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: dt == DeviceType.desktop
                                  ? 32
                                  : dt == DeviceType.tablet
                                  ? 28
                                  : 24,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Per Course Overview',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withOpacity(0.6),
                              fontSize: dt == DeviceType.desktop ||
                                  dt == DeviceType.tablet
                                  ? 16
                                  : 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: const [
        Padding(
          padding: EdgeInsets.only(right: 8),
          child: ThemeToggleButton(),
        ),
        LogoutButton(showAsIcon: true),
      ],
    );
  }

  // ── Section title ──────────────────────────────────────────────────────────

  Widget _buildSectionTitle({
    required BuildContext context,
    required String title,
    required IconData icon,
    required DeviceType dt,
    required ThemeData theme,
  }) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(dt == DeviceType.mobile ? 8.0 : 10.0),
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon,
              color: Colors.white,
              size: dt == DeviceType.mobile ? 18.0 : 22.0),
        ),
        SizedBox(width: _sp(dt)),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: dt == DeviceType.mobile ? 20.0 : 26.0,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  // ── Offline banner ─────────────────────────────────────────────────────────

  Widget _buildOfflineBanner(BuildContext context, DeviceType dt) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.all(dt == DeviceType.mobile ? 12.0 : 16.0),
      decoration: BoxDecoration(
        color: AppColors.secondaryOrange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.secondaryOrange.withOpacity(0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded,
              color: AppColors.secondaryOrange,
              size: dt == DeviceType.mobile ? 18 : 20),
          SizedBox(width: dt == DeviceType.mobile ? 8 : 12),
          Expanded(
            child: Text(
              'Showing cached data - you may be offline',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondaryOrange,
                fontSize: dt == DeviceType.mobile ? 12 : 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Empty / Error states ───────────────────────────────────────────────────

  Widget _buildEmptyState(BuildContext context, DeviceType dt, ThemeData theme,
      ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: _getResponsivePadding(dt),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 350),
              curve: Curves.elasticOut,
              builder: (context, value, _) => Transform.scale(
                scale: value,
                child: Container(
                  padding:
                  EdgeInsets.all(dt == DeviceType.mobile ? 28 : 40),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      AppColors.secondaryOrange.withOpacity(0.2),
                      AppColors.primaryBlue.withOpacity(0.1),
                    ]),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.event_busy_rounded,
                      color: AppColors.secondaryOrange,
                      size: dt == DeviceType.mobile ? 56 : 80),
                ),
              ),
            ),
            SizedBox(height: dt == DeviceType.mobile ? 20 : 32),
            Text(
              'No Records Yet',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: dt == DeviceType.mobile ? 20 : 28,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: dt == DeviceType.mobile ? 8 : 12),
            Text(
              'Your attendance history will appear here',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurface.withOpacity(0.6),
                fontSize: dt == DeviceType.mobile ? 13 : 16,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(
      BuildContext context, String message, DeviceType dt, ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: Container(
        padding: EdgeInsets.all(dt == DeviceType.mobile ? 24 : 40),
        margin: _getResponsivePadding(dt),
        constraints: BoxConstraints(
            maxWidth: dt == DeviceType.desktop ? 500 : double.infinity),
        decoration: BoxDecoration(
          color: isDark
              ? theme.colorScheme.surfaceContainerHighest
              : Colors.white,
          borderRadius:
          BorderRadius.circular(dt == DeviceType.mobile ? 20 : 28),
          boxShadow: [
            BoxShadow(
              color: AppColors.accentRed.withOpacity(isDark ? 0.08 : 0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding:
              EdgeInsets.all(dt == DeviceType.mobile ? 14 : 20),
              decoration: BoxDecoration(
                color: AppColors.accentRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.error_outline_rounded,
                  size: dt == DeviceType.mobile ? 40 : 64,
                  color: AppColors.accentRed),
            ),
            SizedBox(height: dt == DeviceType.mobile ? 16 : 24),
            Text(
              'Unable to load attendance',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: dt == DeviceType.mobile ? 18 : 24,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: dt == DeviceType.mobile ? 8 : 12),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.accentRed.withOpacity(0.8),
                fontSize: dt == DeviceType.mobile ? 13 : 16,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}