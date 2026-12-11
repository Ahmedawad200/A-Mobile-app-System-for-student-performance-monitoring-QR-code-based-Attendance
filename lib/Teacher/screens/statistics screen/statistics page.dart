import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/offline_cached_banner.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/skeleton/skeleton_screens.dart';
import '../../../shared/widgets/teacher_style_snackbar.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../../shared/widgets/logout_button.dart';
import '../../../services/doctor_alert_service.dart';
import 'StatisticsCubit.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

class _BP {
  static const double sm = 480;
  static const double md = 600;
  static const double lg = 900;
}

class _Layout {
  final double width;
  const _Layout(this.width);
  bool get isSmall => width < _BP.sm;
  bool get isMedium => width >= _BP.sm && width < _BP.md;
  bool get isTablet => width >= _BP.md && width < _BP.lg;
  bool get isDesktop => width >= _BP.lg;
  double get horizontalPad {
    if (isDesktop) return 32;
    if (isTablet) return 24;
    if (isMedium) return 18;
    return 14;
  }

  int get summaryCardCols {
    if (isDesktop || isTablet) return 4;
    return 2;
  }

  double get summaryCardRatio {
    if (isDesktop) return 1.6;
    if (isTablet) return 1.4;
    if (isMedium) return 1.45;
    return 1.35;
  }

  int get scoreCardCols {
    if (isDesktop) return 5;
    if (isTablet) return 3;
    return 2;
  }

  double get scoreCardRatio {
    if (isDesktop) return 2.0;
    if (isTablet) return 1.7;
    return 1.6;
  }

  double get chartHeight {
    if (isDesktop) return 220;
    if (isTablet) return 190;
    return 160;
  }

  double get sectionTitleSize {
    if (isDesktop) return 18;
    if (isTablet) return 17;
    return 15;
  }

  double get statValueSize {
    if (isDesktop) return 26;
    if (isTablet) return 24;
    if (isMedium) return 22;
    return 20;
  }

  double get cardPad {
    if (isDesktop) return 20;
    if (isTablet) return 18;
    return 14;
  }
}

class StatisticsScreen extends StatefulWidget {
  final String facultyId;
  final String role;
  final String instructorName;

  const StatisticsScreen({
    super.key,
    required this.facultyId,
    required this.role,
    this.instructorName = '',
  });

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  bool _isPdfGenerating = false;
  String? _selectedSemester;
  List<String> _availableSemesters = [];
  bool _isComparisonMode = false;
  final List<String> _selectedComparisonCourses = [];

  // ─── FIX: Store last good course data so comparison mode doesn't blank the screen ───
  StatisticsCourseLoaded? _lastCourseData;

  // ─── FIX: Store comparison results keyed by offeringId ───
  final Map<String, List<Map<String, dynamic>>> _comparisonWeeklyData = {};
  final Map<String, String> _comparisonCourseNames = {};
  String? _lastRiskAlertKey;
  DateTime? _lastRiskAlertAt;

  String _chartView = 'bar'; // 'bar' or 'heatmap'
  String _atRiskFilter = 'all'; // 'all', 'attendance', 'grade'
  String _atRiskSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 350),
      vsync: this,
    );
    _fadeAnim =
        CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context
          .read<StatisticsCubit>()
          .loadSummary(widget.facultyId, widget.role);
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  String _formatInstructorTitle(String name) {
    if (widget.role == 'teacher_assistant') return name;
    if (name.startsWith('Prof') || name.startsWith('Dr')) return name;
    return 'Prof. $name';
  }

  PreferredSizeWidget _buildAppBar(ColorScheme colorScheme, bool isDark) {
    final hasInstructor = widget.instructorName.isNotEmpty;
    final screenWidth = MediaQuery.of(context).size.width;
    final isNarrow = screenWidth < 380;
    final isMobile = screenWidth < 600;
    final useCompactHeader = isMobile && screenWidth < 430;
    final isTablet = screenWidth >= 600 && screenWidth < 1200;
    final isDesktop = screenWidth >= 1200;
    final orientation = MediaQuery.of(context).orientation;

    double getToolbarHeight() {
      if (hasInstructor) {
        if (orientation == Orientation.landscape) return isNarrow ? 56 : 64;
        return isNarrow ? 68 : (isMobile ? 76 : (isTablet ? 80 : 84));
      } else {
        if (orientation == Orientation.landscape) return isNarrow ? 48 : 52;
        return isNarrow ? 52 : (isMobile ? 56 : (isTablet ? 60 : 64));
      }
    }

    double getTitleFontSize() {
      if (isDesktop) return 22;
      if (isTablet) return 20;
      return isNarrow ? 17 : 18;
    }

    double getSubtitleFontSize() {
      if (isDesktop) return 14;
      if (isTablet) return 13;
      return isNarrow ? 11 : 12;
    }

    double getLeadingPadding() {
      if (isDesktop) return 8;
      if (isTablet) return 4;
      return 0;
    }

    double getBackIconSize() {
      if (isDesktop) return 24;
      if (isTablet) return 20;
      return 18;
    }

    return AppBar(
      elevation: isDesktop ? 0.5 : 0,
      backgroundColor: colorScheme.surface,
      toolbarHeight: getToolbarHeight(),
      leading: Padding(
        padding: EdgeInsets.only(left: getLeadingPadding()),
        child: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Container(
            padding: EdgeInsets.all(isMobile ? 8 : (isTablet ? 10 : 12)),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(isDark ? 0.2 : 0.1),
              borderRadius:
              BorderRadius.circular(isMobile ? 12 : (isTablet ? 14 : 16)),
            ),
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: AppColors.primaryBlue,
              size: getBackIconSize(),
            ),
          ),
        ),
      ),
      title: useCompactHeader
          ? _buildSemesterSwitcher(colorScheme)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: isDesktop ? 6 : (isTablet ? 5 : 4),
                      height: isDesktop ? 28 : (isTablet ? 24 : 22),
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(isDesktop ? 3 : 2),
                      ),
                    ),
                    SizedBox(width: isDesktop ? 12 : (isTablet ? 10 : 8)),
                    Flexible(
                      child: Text(
                        'Statistics',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: getTitleFontSize(),
                          color: colorScheme.onSurface,
                          letterSpacing: isDesktop ? -0.5 : -0.3,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
                if (hasInstructor && !isNarrow) ...[
                  SizedBox(height: isMobile ? 2 : 4),
                  Padding(
                    padding: EdgeInsets.only(
                        left: isDesktop ? 20 : (isTablet ? 16 : 14)),
                    child: Text(
                      _formatInstructorTitle(widget.instructorName),
                      style: GoogleFonts.inter(
                        fontSize: getSubtitleFontSize(),
                        color: colorScheme.onSurface.withOpacity(0.6),
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ],
            ),
      actions: [
        LayoutBuilder(
          builder: (context, constraints) {
            final totalWidth = constraints.maxWidth;
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: totalWidth *
                    (isDesktop ? 0.45 : (isTablet ? 0.55 : 0.65)),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!useCompactHeader) ...[
                      _buildSemesterSwitcher(colorScheme),
                      SizedBox(
                          width: _getResponsiveSpacing(
                              isNarrow, isMobile, isTablet)),
                    ],
                    useCompactHeader
                        ? _buildCompactChartToggleButton()
                        : _buildChartViewToggle(),
                    SizedBox(
                        width: _getResponsiveSpacing(
                            isNarrow, isMobile, isTablet)),
                    _buildResponsiveThemeButton(isDark, isMobile),
                    SizedBox(
                        width: _getResponsiveSpacing(
                            isNarrow, isMobile, isTablet)),
                    _buildResponsiveLogoutButton(isMobile),
                    SizedBox(
                        width:
                        _getResponsiveEndSpacing(isNarrow, isMobile)),
                  ],
                ),
              ),
            );
          },
        ),
      ],
      bottom: isDesktop || isTablet
          ? PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          height: 1,
          color: colorScheme.outline.withOpacity(0.1),
        ),
      )
          : null,
    );
  }

  double _getResponsiveSpacing(
      bool isNarrow, bool isMobile, bool isTablet) {
    if (isTablet) return 12;
    if (isMobile) return 8;
    return isNarrow ? 4 : 8;
  }

  double _getResponsiveEndSpacing(bool isNarrow, bool isMobile) {
    return isMobile ? (isNarrow ? 4 : 8) : 12;
  }

  Widget _buildResponsiveThemeButton(bool isDark, bool isMobile) {
    return Container(
      constraints: BoxConstraints(
        minWidth: isMobile ? 36 : 40,
        minHeight: isMobile ? 36 : 40,
      ),
      child: ThemeToggleButton(
        key: const ValueKey('statistics_theme_toggle'),
      ),
    );
  }

  Widget _buildResponsiveLogoutButton(bool isMobile) {
    return Container(
      constraints: BoxConstraints(
        minWidth: isMobile ? 36 : 40,
        minHeight: isMobile ? 36 : 40,
      ),
      child: LogoutButton(
        key: const ValueKey('statistics_logout_button'),
        showAsIcon: true,
      ),
    );
  }

  Widget _buildSemesterSwitcher(ColorScheme colorScheme) {
    if (_availableSemesters.isEmpty) return const SizedBox.shrink();

    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 600;
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          constraints: BoxConstraints(
            maxWidth: isSmallScreen ? 150 : 220,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isSmallScreen ? 6 : 8,
            vertical: isSmallScreen ? 2 : 4,
          ),
          decoration: BoxDecoration(
            color:
            colorScheme.surfaceContainerHighest.withOpacity(0.5),
            borderRadius: BorderRadius.circular(isIOS ? 10 : 12),
            border: Border.all(
              color: colorScheme.outlineVariant.withOpacity(0.3),
              width: 0.5,
            ),
          ),
          child: isIOS
              ? _buildIOSDropdown(colorScheme, isSmallScreen)
              : _buildMaterialDropdown(colorScheme, isSmallScreen,
              screenWidth >= 600 && screenWidth < 1200),
        );
      },
    );
  }

  Widget _buildMaterialDropdown(
      ColorScheme colorScheme, bool isSmallScreen, bool isTablet) {
    return DropdownButton<String>(
      value: _selectedSemester,
      isExpanded: true,
      hint: Text(
        'Semester',
        style: TextStyle(
          fontSize: isSmallScreen ? 12 : (isTablet ? 14 : 16),
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      underline: const SizedBox(),
      isDense: true,
      iconSize: isSmallScreen ? 18 : 24,
      style: TextStyle(
        fontSize: isSmallScreen ? 12 : (isTablet ? 14 : 16),
        color: colorScheme.onSurface,
        fontWeight: isSmallScreen ? FontWeight.normal : FontWeight.w500,
      ),
      items: _availableSemesters.map((s) {
        return DropdownMenuItem(
          value: s,
          child: Text(s, overflow: TextOverflow.ellipsis, maxLines: 1),
        );
      }).toList(),
      selectedItemBuilder: (context) => _availableSemesters
          .map((s) => Text(
                s,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(
                  fontSize: isSmallScreen ? 12 : (isTablet ? 14 : 16),
                  color: colorScheme.onSurface,
                  fontWeight:
                      isSmallScreen ? FontWeight.normal : FontWeight.w500,
                ),
              ))
          .toList(),
      onChanged: (value) {
        setState(() => _selectedSemester = value);
        context.read<StatisticsCubit>().loadSummary(
          widget.facultyId,
          widget.role,
          semester: value,
        );
      },
    );
  }

  Widget _buildIOSDropdown(ColorScheme colorScheme, bool isSmallScreen) {
    return CupertinoButton(
      padding: EdgeInsets.symmetric(
        horizontal: isSmallScreen ? 8 : 12,
        vertical: isSmallScreen ? 4 : 6,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _selectedSemester ?? 'Semester',
            style: TextStyle(
              fontSize: isSmallScreen ? 13 : 15,
              color: colorScheme.primary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            CupertinoIcons.chevron_down,
            size: isSmallScreen ? 14 : 16,
            color: colorScheme.primary,
          ),
        ],
      ),
      onPressed: () =>
          _showIOSPicker(context, colorScheme, isSmallScreen),
    );
  }

  Future<void> _showIOSPicker(BuildContext context, ColorScheme colorScheme,
      bool isSmallScreen) async {
    final selectedValue = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => Container(
        height: 280,
        color: colorScheme.surface,
        child: Column(
          children: [
            Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                border: Border(
                  bottom: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 0.5,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    child: Text('Cancel',
                        style: TextStyle(color: colorScheme.primary)),
                    onPressed: () => Navigator.pop(context),
                  ),
                  CupertinoButton(
                    child: Text('Done',
                        style: TextStyle(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.bold)),
                    onPressed: () =>
                        Navigator.pop(context, _selectedSemester),
                  ),
                ],
              ),
            ),
            Expanded(
              child: CupertinoPicker(
                magnification: 1.2,
                squeeze: 1.2,
                useMagnifier: true,
                itemExtent: 44,
                scrollController: FixedExtentScrollController(
                  initialItem: _availableSemesters
                      .indexOf(_selectedSemester ?? _availableSemesters.first),
                ),
                onSelectedItemChanged: (index) {
                  setState(
                          () => _selectedSemester = _availableSemesters[index]);
                },
                children: _availableSemesters
                    .map((semester) => Center(
                  child: Text(
                    semester,
                    style: TextStyle(
                      fontSize: isSmallScreen ? 16 : 18,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ))
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );

    if (selectedValue != null && selectedValue != _selectedSemester) {
      setState(() => _selectedSemester = selectedValue);
      if (!context.mounted) return;
      context.read<StatisticsCubit>().loadSummary(
        widget.facultyId,
        widget.role,
        semester: selectedValue,
      );
    }
  }

  Widget _buildChartViewToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildToggleIcon(Icons.bar_chart, 'bar'),
          _buildToggleIcon(Icons.grid_on, 'heatmap'),
        ],
      ),
    );
  }

  Widget _buildCompactChartToggleButton() {
    final isBar = _chartView == 'bar';
    return GestureDetector(
      onTap: () => setState(() => _chartView = isBar ? 'heatmap' : 'bar'),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: AppColors.primaryBlue.withOpacity(0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.primaryBlue.withOpacity(0.25)),
        ),
        child: Icon(
          isBar ? Icons.bar_chart : Icons.grid_on,
          size: 18,
          color: AppColors.primaryBlue,
        ),
      ),
    );
  }

  Widget _buildToggleIcon(IconData icon, String view) {
    final isSelected = _chartView == view;
    final screenWidth = MediaQuery.of(context).size.width;
    final isTablet = screenWidth >= 600;
    final isDesktop = screenWidth >= 1024;
    final double iconSize = isDesktop ? 24 : (isTablet ? 20 : 18);
    final double paddingSize = isDesktop ? 10 : (isTablet ? 8 : 6);
    final double borderRadius = isDesktop ? 12 : (isTablet ? 10 : 8);
    final Color selectedColor =
    Theme.of(context).brightness == Brightness.dark
        ? AppColors.primaryBlue
        : AppColors.primaryBlue;
    final Color unselectedColor =
    Theme.of(context).brightness == Brightness.dark
        ? Colors.grey[400]!
        : Colors.grey[600]!;
    final bool isMobile = !isDesktop && !isTablet;

    return GestureDetector(
      onTap: () {
        if (isMobile) HapticFeedback.lightImpact();
        setState(() => _chartView = view);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: EdgeInsets.all(paddingSize),
        decoration: BoxDecoration(
          color: isSelected ? selectedColor : Colors.transparent,
          borderRadius: BorderRadius.circular(borderRadius),
          border: isSelected
              ? null
              : Border.all(
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.grey[700]!
                : Colors.grey[300]!,
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          size: iconSize,
          color: isSelected ? Colors.white : unselectedColor,
        ),
      ),
    );
  }

  Future<void> _onPdfTap(StatisticsCourseLoaded courseData) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius:
          BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) =>
          _PdfBottomSheet(courseName: courseData.selectedCourseName),
    );
    if (action == null) return;
    setState(() => _isPdfGenerating = true);
    try {
      final bytes = await StatisticsPdfService.generateStatisticsReport(
        state: courseData,
        role: widget.role,
        instructorName: widget.instructorName.isNotEmpty
            ? _formatInstructorTitle(widget.instructorName)
            : widget.facultyId,
      );
      if (action == 'print') {
        await StatisticsPdfService.printReport(bytes);
      } else {
        await StatisticsPdfService.shareReport(
            bytes, courseData.selectedCourseId);
      }
    } catch (e) {
      if (mounted) {
        showTeacherStyleSnackBar(
          context,
          ErrorMessages.toUserMessage(e.toString()),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isPdfGenerating = false);
    }
  }

  void _showStudentDrillDown(
      Map<String, dynamic> student, String offeringId) async {
    if (!mounted) return;

    final details = await context.read<StatisticsCubit>().getStudentDetails(
      widget.facultyId,
      widget.role,
      offeringId,
      student['studentId'],
    );

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => StudentDrillDownSheet(
        student: student,
        details: details,
        offeringId: offeringId,
        role: widget.role,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: _buildAppBar(colorScheme, isDark),
      floatingActionButton: BlocBuilder<StatisticsCubit, StatisticsState>(
        builder: (_, state) {
          // FIX: Also use _lastCourseData when state is comparison
          final courseData = (state is StatisticsCourseLoaded)
              ? state
              : _lastCourseData;
          if (courseData == null) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            onPressed: _isPdfGenerating
                ? null
                : () => _onPdfTap(courseData),
            backgroundColor: AppColors.primaryBlue,
            icon: _isPdfGenerating
                ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2.5),
            )
                : const Icon(Icons.picture_as_pdf_rounded,
                color: Colors.white),
            label: Text(
              _isPdfGenerating ? 'Generating…' : 'Export PDF',
              style: const TextStyle(color: Colors.white),
            ),
          );
        },
      ),
      body: AnimatedGradientBackground(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final layout = _Layout(constraints.maxWidth);
              return BlocBuilder<StatisticsCubit, StatisticsState>(
                builder: (context, state) {
                // ─── FIX: Cache last course loaded state ───
                if (state is StatisticsCourseLoaded) {
                  _lastCourseData = state;
                  unawaited(_triggerAttendanceAlerts(state));
                }

                if (state is StatisticsLoading) {
                  return ShimmerSkeleton(
                      child: const SkeletonStatistics());
                }
                if (state is StatisticsError) {
                  return _buildError(
                      state.message, colorScheme, isDark, layout);
                }
                if (state is StatisticsInitial) {
                  return const SizedBox.shrink();
                }

                // ─── FIX: Handle comparison loaded state ───
                // When comparison is loaded, restore the last course data view
                if (state is StatisticsComparisonLoaded) {
                  final cached = _lastCourseData;
                  if (cached == null) return const SizedBox.shrink();
                  return _buildMainContent(
                    layout: layout,
                    colorScheme: colorScheme,
                    isDark: isDark,
                    totalStudents: cached.totalStudents,
                    totalSessions: cached.totalSessions,
                    attendanceRate: cached.attendanceRate,
                    avgGradePoint: cached.avgGradePoint,
                    courses: cached.courses,
                    isCourseLoading: false,
                    courseData: cached,
                    pendingCourseId: cached.selectedCourseId,
                    isFromCache: cached.isFromCache,
                    previousData: null,
                    comparisonData: state.comparisonData,
                  );
                }

                final int totalStudents;
                final int totalSessions;
                final double attendanceRate;
                final double avgGradePoint;
                final List<Map<String, dynamic>> courses;
                bool isCourseLoading = false;
                StatisticsCourseLoaded? courseData;
                String? pendingCourseId;
                bool isFromCache = false;
                Map<String, dynamic>? previousData;

                if (state is StatisticsSummaryLoaded) {
                  totalStudents = state.totalStudents;
                  totalSessions = state.totalSessions;
                  attendanceRate = state.attendanceRate;
                  avgGradePoint = state.avgGradePoint;
                  courses = state.courses;
                  isFromCache = state.isFromCache;
                  previousData = state.previousSemesterData;
                  if (_availableSemesters.isEmpty &&
                      courses.isNotEmpty) {
                    _availableSemesters = courses
                        .map((c) =>
                    '${c['academicYear']} - ${c['semester']}')
                        .toSet()
                        .toList();
                    _selectedSemester ??= _availableSemesters.first;
                  }
                } else if (state is StatisticsCourseLoading) {
                  totalStudents = state.totalStudents;
                  totalSessions = state.totalSessions;
                  attendanceRate = state.attendanceRate;
                  avgGradePoint = state.avgGradePoint;
                  courses = state.courses;
                  isCourseLoading = true;
                  pendingCourseId = state.selectedCourseId;
                } else if (state is StatisticsCourseLoaded) {
                  totalStudents = state.totalStudents;
                  totalSessions = state.totalSessions;
                  attendanceRate = state.attendanceRate;
                  avgGradePoint = state.avgGradePoint;
                  courses = state.courses;
                  courseData = state;
                  isFromCache = state.isFromCache;
                } else {
                  return const SizedBox.shrink();
                }

                return _buildMainContent(
                  layout: layout,
                  colorScheme: colorScheme,
                  isDark: isDark,
                  totalStudents: totalStudents,
                  totalSessions: totalSessions,
                  attendanceRate: attendanceRate,
                  avgGradePoint: avgGradePoint,
                  courses: courses,
                  isCourseLoading: isCourseLoading,
                  courseData: courseData,
                  pendingCourseId: pendingCourseId,
                  isFromCache: isFromCache,
                  previousData: previousData,
                  comparisonData: null,
                );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  /// ─── FIX: Extracted main content into a method so both normal and comparison states share it ───
  Widget _buildMainContent({
    required _Layout layout,
    required ColorScheme colorScheme,
    required bool isDark,
    required int totalStudents,
    required int totalSessions,
    required double attendanceRate,
    required double avgGradePoint,
    required List<Map<String, dynamic>> courses,
    required bool isCourseLoading,
    required StatisticsCourseLoaded? courseData,
    required String? pendingCourseId,
    required bool isFromCache,
    required Map<String, dynamic>? previousData,
    required List<Map<String, dynamic>>? comparisonData,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isFromCache)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: OfflineCachedBanner(
              message: ErrorMessages.showingCachedData,
              margin: EdgeInsets.zero,
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primaryBlue,
            onRefresh: () async => context
                .read<StatisticsCubit>()
                .loadSummary(widget.facultyId, widget.role),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.symmetric(
                  horizontal: layout.horizontalPad, vertical: 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildOverviewBadge(colorScheme, isDark),
                      const SizedBox(height: 20),
                      _buildTrendSummaryCards(
                        layout,
                        totalStudents,
                        totalSessions,
                        attendanceRate,
                        avgGradePoint,
                        isDark,
                        colorScheme,
                        previousData: previousData,
                      ),
                      const SizedBox(height: 28),
                      _buildSectionTitle('Select Course', colorScheme, layout),
                      const SizedBox(height: 12),
                      _buildCourseSelector(
                        layout,
                        courses,
                        courseData?.selectedCourseId ?? pendingCourseId,
                        colorScheme,
                        isDark,
                        totalStudents: totalStudents,
                        totalSessions: totalSessions,
                        attendanceRate: attendanceRate,
                        avgGradePoint: avgGradePoint,
                      ),
                      if (isCourseLoading) ...[
                        const SizedBox(height: 40),
                        Center(
                            child: CircularProgressIndicator(
                                color: AppColors.primaryBlue,
                                strokeWidth: 3)),
                      ],
                      if (courseData != null) ...[
                        const SizedBox(height: 28),
                        _buildComparisonModeToggle(
                            courseData, courses, colorScheme, isDark, layout),
                        const SizedBox(height: 16),

                        // ─── FIX: Show comparison chart when comparisonData is available ───
                        if (_isComparisonMode &&
                            comparisonData != null &&
                            comparisonData.isNotEmpty) ...[
                          _buildSectionTitle(
                              'Course Comparison', colorScheme, layout),
                          const SizedBox(height: 12),
                          _buildComparisonChart(
                              comparisonData, courses, isDark, colorScheme, layout),
                          const SizedBox(height: 28),
                        ],

                        if (!_isComparisonMode) ...[
                          _buildAttendanceVisualization(
                            courseData,
                            layout,
                            colorScheme,
                            isDark,
                          ),
                          const SizedBox(height: 28),
                        ],

                        if (widget.role == 'faculty' && !_isComparisonMode) ...[
                          _buildSectionTitle(
                              'Performance Radar', colorScheme, layout),
                          const SizedBox(height: 12),
                          _buildRadarChart(
                              courseData.averageScores, isDark, colorScheme),
                          const SizedBox(height: 28),
                        ],
                        if (widget.role == 'faculty' &&
                            courseData.gradeDistribution.isNotEmpty &&
                            !_isComparisonMode) ...[
                          _buildSectionTitle(
                              'Grade Distribution', colorScheme, layout),
                          const SizedBox(height: 12),
                          _buildGradeDistribution(
                              courseData.gradeDistribution, isDark, colorScheme),
                          const SizedBox(height: 28),
                        ],
                        if (widget.role == 'faculty' &&
                            courseData.averageScores.isNotEmpty &&
                            !_isComparisonMode) ...[
                          _buildSectionTitle(
                              'Average Scores', colorScheme, layout),
                          const SizedBox(height: 12),
                          _buildAverageScores(
                              courseData.averageScores, isDark, colorScheme, layout),
                          const SizedBox(height: 28),
                        ],
                        _buildSectionTitle(
                            'At-Risk Students (${_getFilteredAtRiskStudents(courseData.atRiskStudents).length})',
                            colorScheme,
                            layout),
                        const SizedBox(height: 12),
                        _buildAtRiskFilters(),
                        const SizedBox(height: 12),
                        _buildAtRiskStudents(
                            _getFilteredAtRiskStudents(
                                courseData.atRiskStudents),
                            courseData.selectedCourseId,
                            isDark,
                            colorScheme,
                            layout),
                        const SizedBox(height: 80),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _triggerAttendanceAlerts(StatisticsCourseLoaded state) async {
    if (!mounted) return;

    final lowAttendance = state.atRiskStudents.where((s) {
      final isLow = s['isLowAttendance'] == true;
      final name = (s['studentName']?.toString() ?? '').trim();
      return isLow && name.isNotEmpty;
    }).toList();

    if (lowAttendance.isEmpty) return;

    final key = '${state.selectedCourseId}:${lowAttendance.length}:'
        '${lowAttendance.map((s) => s['studentName']).join('|')}';
    final now = DateTime.now();
    if (_lastRiskAlertKey == key &&
        _lastRiskAlertAt != null &&
        now.difference(_lastRiskAlertAt!).inMinutes < 10) {
      return;
    }
    _lastRiskAlertKey = key;
    _lastRiskAlertAt = now;

    final sampleNames = lowAttendance
        .take(3)
        .map((s) => s['studentName']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');

    final namesList = lowAttendance
        .take(20)
        .map((s) {
          final name = s['studentName']?.toString() ?? 'Unknown';
          final rate = (s['attendanceRate'] as num?)?.toDouble();
          final rateText = rate == null ? '-' : '${rate.toStringAsFixed(1)}%';
          return '- $name (Attendance: $rateText)';
        })
        .join('<br>');

    final body = '''
<p>Hello,</p>
<p><b>${lowAttendance.length}</b> student(s) have low attendance in <b>${state.selectedCourseName}</b>.</p>
<p>Top flagged students:<br>$namesList</p>
<p>Generated by ClassTrack Statistics.</p>
''';

    await DoctorAlertService.instance.sendAlert(
      id: state.selectedCourseId.hashCode & 0x7fffffff,
      title: 'Low attendance alert',
      shortBody: lowAttendance.length == 1
          ? '1 student is at risk in ${state.selectedCourseName}.'
          : '${lowAttendance.length} students are at risk in ${state.selectedCourseName}.',
      emailSubject: 'Attendance Alert - ${state.selectedCourseName}',
      emailHtmlBody: body,
    );

    if (sampleNames.isNotEmpty && mounted) {
      showTeacherStyleSnackBar(
        context,
        'Alert sent: $sampleNames',
        isError: false,
      );
    }
  }

  // ─── FIX: Full comparison chart implementation ───
  Widget _buildComparisonChart(
      List<Map<String, dynamic>> comparisonData,
      List<Map<String, dynamic>> courses,
      bool isDark,
      ColorScheme colorScheme,
      _Layout layout,
      ) {
    // Build a map of offeringId -> courseCode for labels
    final courseMap = <String, String>{};
    for (final c in courses) {
      courseMap[c['id'] as String] = c['courseCode'] as String? ?? 'Unknown';
    }

    // Collect all unique week numbers across all courses
    final allWeeks = <int>{};
    for (final entry in comparisonData) {
      final weekly = entry['weeklyAttendance'] as List<Map<String, dynamic>>? ?? [];
      for (final w in weekly) {
        allWeeks.add(w['week'] as int);
      }
    }
    final sortedWeeks = allWeeks.toList()..sort();

    if (sortedWeeks.isEmpty) {
      return _buildEmptyCard('No comparison data available', isDark, colorScheme);
    }

    // Build series data for each course
    final colors = [
      AppColors.primaryBlue,
      AppColors.accentGreen,
      AppColors.secondaryOrange,
    ];

    final series = <CartesianSeries>[];
    for (int i = 0; i < comparisonData.length; i++) {
      final entry = comparisonData[i];
      final offeringId = entry['offeringId'] as String;
      final weekly = List<Map<String, dynamic>>.from(
          entry['weeklyAttendance'] as List? ?? []);
      final weekRateMap = <int, double>{};
      for (final w in weekly) {
        weekRateMap[w['week'] as int] = (w['rate'] as num).toDouble();
      }

      final dataPoints = sortedWeeks
          .map((week) => _ComparisonPoint(
        week: week,
        rate: weekRateMap[week] ?? 0.0,
      ))
          .toList();

      final color = colors[i % colors.length];
      final courseName = courseMap[offeringId] ?? offeringId;

      series.add(
        LineSeries<_ComparisonPoint, String>(
          dataSource: dataPoints,
          xValueMapper: (p, _) => 'W${p.week}',
          yValueMapper: (p, _) => p.rate,
          name: courseName,
          color: color,
          width: 2.5,
          markerSettings: MarkerSettings(
            isVisible: true,
            color: color,
            borderColor: color,
          ),
          dataLabelSettings: DataLabelSettings(
            isVisible: layout.isDesktop,
            textStyle: const TextStyle(fontSize: 9),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(layout.cardPad),
      decoration: _cardDecoration(isDark, colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Weekly Attendance Comparison',
            style: GoogleFonts.inter(
              fontSize: layout.sectionTitleSize - 2,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface.withOpacity(0.7),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Select up to 3 courses to compare their attendance trends',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: colorScheme.onSurface.withOpacity(0.5),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: layout.chartHeight + 40,
            child: SfCartesianChart(
              legend: const Legend(
                isVisible: true,
                position: LegendPosition.bottom,
                overflowMode: LegendItemOverflowMode.wrap,
              ),
              primaryXAxis: const CategoryAxis(
                title: AxisTitle(text: 'Week'),
              ),
              primaryYAxis: const NumericAxis(
                minimum: 0,
                maximum: 100,
                interval: 20,
                title: AxisTitle(text: 'Attendance %'),
                labelFormat: '{value}%',
              ),
              tooltipBehavior: TooltipBehavior(enable: true),
              series: series,
              plotAreaBorderWidth: 0,
            ),
          ),
          const SizedBox(height: 12),
          // Summary stats per course
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: comparisonData.asMap().entries.map((entry) {
              final i = entry.key;
              final d = entry.value;
              final offeringId = d['offeringId'] as String;
              final weekly = List<Map<String, dynamic>>.from(
                  d['weeklyAttendance'] as List? ?? []);
              double avg = 0;
              if (weekly.isNotEmpty) {
                avg = weekly.fold<double>(
                    0, (sum, w) => sum + (w['rate'] as num).toDouble()) /
                    weekly.length;
              }
              final color = colors[i % colors.length];
              final courseName = courseMap[offeringId] ?? offeringId;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.15 : 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: color.withOpacity(0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      courseName,
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: color),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Avg: ${avg.toStringAsFixed(1)}%',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          color: colorScheme.onSurface.withOpacity(0.7)),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _getFilteredAtRiskStudents(
      List<Map<String, dynamic>> students) {
    var filtered = List<Map<String, dynamic>>.from(students);

    if (_atRiskFilter == 'attendance') {
      filtered =
          filtered.where((s) => s['isLowAttendance'] == true).toList();
    } else if (_atRiskFilter == 'grade') {
      filtered = filtered.where((s) => s['isLowGrade'] == true).toList();
    }

    if (_atRiskSearchQuery.isNotEmpty) {
      filtered = filtered.where((s) {
        final name = s['studentName'] as String;
        return name
            .toLowerCase()
            .contains(_atRiskSearchQuery.toLowerCase());
      }).toList();
    }

    return filtered;
  }

  Widget _buildAtRiskFilters() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search students...',
              prefixIcon: const Icon(Icons.search, size: 20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: Colors.grey.withOpacity(0.1),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 0,
              ),
            ),
            onChanged: (value) =>
                setState(() => _atRiskSearchQuery = value),
          ),
        ),
        SizedBox(
          width: MediaQuery.of(context).size.width < 400 ? 6 : 12,
        ),
        Flexible(
          flex: 0,
          fit: FlexFit.loose,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            clipBehavior: Clip.hardEdge,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildFilterChip('All', 'all'),
                SizedBox(
                  width:
                  MediaQuery.of(context).size.width < 400 ? 4 : 8,
                ),
                _buildFilterChip('Low Attendance', 'attendance'),
                SizedBox(
                  width:
                  MediaQuery.of(context).size.width < 400 ? 4 : 8,
                ),
                _buildFilterChip('Low Grade', 'grade'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _atRiskFilter == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _atRiskFilter = value),
      backgroundColor: Colors.grey.withOpacity(0.1),
      selectedColor: AppColors.primaryBlue.withOpacity(0.2),
      labelStyle: TextStyle(
        color: isSelected ? AppColors.primaryBlue : null,
        fontWeight: isSelected ? FontWeight.w600 : null,
      ),
    );
  }

  // ─── FIX: Updated comparison toggle to pass needed params and update course names map ───
  Widget _buildComparisonModeToggle(
      StatisticsCourseLoaded courseData,
      List<Map<String, dynamic>> courses,
      ColorScheme colorScheme,
      bool isDark,
      _Layout layout,
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Switch(
              value: _isComparisonMode,
              onChanged: (value) {
                setState(() {
                  _isComparisonMode = value;
                  if (!value) {
                    _selectedComparisonCourses.clear();
                    _comparisonWeeklyData.clear();
                    _comparisonCourseNames.clear();
                  }
                });
              },
              activeColor: AppColors.primaryBlue,
            ),
            Text(
              'Compare Courses',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (_isComparisonMode) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${_selectedComparisonCourses.length}/3 selected',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_isComparisonMode && _selectedComparisonCourses.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: Text(
              'Tap courses above to select them for comparison (max 3)',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: colorScheme.onSurface.withOpacity(0.5),
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        if (_isComparisonMode && _selectedComparisonCourses.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ElevatedButton.icon(
              onPressed: () {
                // Build course name map
                for (final c in courses) {
                  _comparisonCourseNames[c['id'] as String] =
                      c['courseCode'] as String? ?? 'Unknown';
                }
                context.read<StatisticsCubit>().loadComparisonCourses(
                  widget.facultyId,
                  widget.role,
                  _selectedComparisonCourses,
                );
              },
              icon: const Icon(Icons.compare_arrows, size: 18),
              label: const Text('Compare Selected'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAttendanceVisualization(
      StatisticsCourseLoaded courseData,
      _Layout layout,
      ColorScheme colorScheme,
      bool isDark,
      ) {
    if (_chartView == 'heatmap' &&
        courseData.attendanceHeatmap.isNotEmpty) {
      return _buildAttendanceHeatmap(
          courseData, layout, colorScheme, isDark);
    }
    return _buildWeeklyChart(
        courseData.weeklyAttendance, isDark, colorScheme, layout);
  }

  Widget _buildAttendanceHeatmap(StatisticsCourseLoaded courseData,
      _Layout layout, ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: EdgeInsets.all(layout.cardPad),
      decoration: _cardDecoration(isDark, colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              const Spacer(),
              _buildLegendItem('Present', AppColors.accentGreen),
              const SizedBox(width: 12),
              _buildLegendItem('Absent', AppColors.accentRed),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 400,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                child: _buildHeatmapGrid(
                    courseData.attendanceHeatmap, layout),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeatmapGrid(
      List<Map<String, dynamic>> heatmap, _Layout layout) {
    if (heatmap.isEmpty) return const SizedBox.shrink();

    final students = heatmap;
    final weeks = students.isNotEmpty
        ? List.generate(
        students.first['attendance']?.length ?? 0, (i) => i + 1)
        : <int>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 120,
              padding: const EdgeInsets.all(8),
              child: Text('Student',
                  style:
                  GoogleFonts.inter(fontWeight: FontWeight.bold)),
            ),
            ...weeks.map((week) => Container(
              width: 40,
              padding: const EdgeInsets.all(8),
              child: Text(
                'W$week',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontWeight: FontWeight.bold, fontSize: 10),
              ),
            )),
          ],
        ),
        ...students.map((student) {
          final attendance =
              student['attendance'] as List<bool>? ?? [];
          return Row(
            children: [
              Container(
                width: 120,
                padding: const EdgeInsets.all(8),
                child: Text(
                  student['studentName'] as String,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 11),
                ),
              ),
              ...weeks.map((week) {
                final isPresent = week - 1 < attendance.length &&
                    attendance[week - 1];
                return GestureDetector(
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: Text(student['studentName']),
                        content: Text(
                            'Week $week: ${isPresent ? "Present" : "Absent"}'),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(context),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: isPresent
                          ? AppColors.accentGreen.withOpacity(0.7)
                          : AppColors.accentRed.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isPresent
                            ? AppColors.accentGreen
                            : AppColors.accentRed,
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        isPresent ? Icons.check : Icons.close,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                );
              }),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: GoogleFonts.inter(fontSize: 10)),
      ],
    );
  }

  Widget _buildTrendSummaryCards(
      _Layout layout,
      int totalStudents,
      int totalSessions,
      double attendanceRate,
      double avgGradePoint,
      bool isDark,
      ColorScheme colorScheme, {
        Map<String, dynamic>? previousData,
      }) {
    final isTA = widget.role == 'teacher_assistant';

    final attendanceTrend = previousData != null
        ? attendanceRate -
        (previousData['attendanceRate'] as double? ?? 0.0)
        : 0.0;
    final gradeTrend = previousData != null && !isTA
        ? avgGradePoint -
        (previousData['avgGradePoint'] as double? ?? 0.0)
        : 0.0;

    final cards = [
      _CardData(Icons.groups_rounded, 'Total Enrolled',
          '$totalStudents', AppColors.primaryBlue, 0.0),
      _CardData(Icons.event_note_rounded, 'Sessions Held',
          '$totalSessions', AppColors.accentGreen, 0.0),
      _CardData(
          Icons.how_to_reg_rounded,
          'Avg Attendance',
          '${attendanceRate.toStringAsFixed(1)}%',
          AppColors.secondaryOrange,
          attendanceTrend),
      if (!isTA)
        _CardData(
            Icons.grade_rounded,
            'Avg Grade Point',
            avgGradePoint.toStringAsFixed(2),
            AppColors.accentPurple,
            gradeTrend)
      else
        _CardData(Icons.school_rounded, 'Role', 'TA',
            AppColors.accentPurple, 0.0),
    ];

    return GridView.count(
      crossAxisCount: layout.summaryCardCols,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: layout.isSmall ? 10 : 12,
      mainAxisSpacing: layout.isSmall ? 10 : 12,
      childAspectRatio: layout.summaryCardRatio,
      children: cards
          .map((c) => _buildStatCard(c, isDark, colorScheme, layout))
          .toList(),
    );
  }

  Widget _buildStatCard(
      _CardData d, bool isDark, ColorScheme colorScheme, _Layout layout) {
    final hasTrend = d.trend != 0.0;
    final isPositive = d.trend > 0;

    return Container(
      padding: EdgeInsets.all(layout.cardPad),
      decoration: BoxDecoration(
        color: d.color.withOpacity(isDark ? 0.15 : 0.08),
        borderRadius:
        BorderRadius.circular(layout.isSmall ? 14 : 18),
        border:
        Border.all(color: d.color.withOpacity(0.25), width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: EdgeInsets.all(layout.isSmall ? 7 : 9),
                decoration: BoxDecoration(
                  color: d.color.withOpacity(isDark ? 0.3 : 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(d.icon,
                    color: d.color,
                    size: layout.isSmall ? 17 : 20),
              ),
              if (hasTrend)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: (isPositive
                        ? AppColors.accentGreen
                        : AppColors.accentRed)
                        .withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isPositive
                            ? Icons.arrow_upward
                            : Icons.arrow_downward,
                        size: 12,
                        color: isPositive
                            ? AppColors.accentGreen
                            : AppColors.accentRed,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${d.trend.abs().toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isPositive
                              ? AppColors.accentGreen
                              : AppColors.accentRed,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: layout.isSmall ? 8 : 10),
          Text(
            d.value,
            style: GoogleFonts.inter(
              fontSize: layout.statValueSize,
              fontWeight: FontWeight.w800,
              color: d.color,
            ),
          ),
          Text(
            d.label,
            style: GoogleFonts.inter(
              fontSize: layout.isSmall ? 10 : 11,
              color: colorScheme.onSurface.withOpacity(0.6),
              fontWeight: FontWeight.w500,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildRadarChart(
      Map<String, double> scores,
      bool isDark,
      ColorScheme colorScheme,
      ) {
    final data = [
      _RadarData('Midterm', scores['midterm'] ?? 0, 20),
      _RadarData('Assignments', scores['assignments'] ?? 0, 10),
      _RadarData('Quizzes', scores['quizzes'] ?? 0, 10),
      _RadarData('Lab', scores['lab'] ?? 0, 10),
      _RadarData('Final', scores['final'] ?? 0, 60),
      _RadarData('Lecture Att.', scores['lecture_attendance'] ?? 0, 7),
      _RadarData(
          'Section Att.', scores['section_attendance'] ?? 0, 3),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(isDark, colorScheme),
      height: 300,
      child: SfCartesianChart(
        primaryXAxis: CategoryAxis(
          labelRotation: -45,
          labelStyle: GoogleFonts.inter(fontSize: 11),
        ),
        primaryYAxis: const NumericAxis(
          minimum: 0,
          maximum: 100,
          labelFormat: '{value}%',
        ),
        title:
        const ChartTitle(text: 'Component Performance Analysis'),
        legend: const Legend(isVisible: true),
        tooltipBehavior: TooltipBehavior(enable: true),
        series: <CartesianSeries>[
          ColumnSeries<_RadarData, String>(
            dataSource: data,
            xValueMapper: (_RadarData d, _) => d.label,
            yValueMapper: (_RadarData d, _) => d.percentage,
            name: 'Score %',
            color: AppColors.primaryBlue,
            borderColor: AppColors.primaryBlue.withOpacity(0.8),
            borderWidth: 2,
            markerSettings: const MarkerSettings(isVisible: true),
            dataLabelSettings: const DataLabelSettings(
              isVisible: true,
              textStyle:
              TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyChart(
      List<Map<String, dynamic>> weekly,
      bool isDark,
      ColorScheme colorScheme,
      _Layout layout,
      ) {
    if (weekly.isEmpty) {
      return _buildEmptyCard(
          'No attendance data yet', isDark, colorScheme);
    }
    final avg = weekly
        .map((e) => (e['rate'] as num).toDouble())
        .fold(0.0, (a, b) => a + b) /
        weekly.length;
    final avgColor =
    avg >= 70 ? AppColors.accentGreen : AppColors.secondaryOrange;
    final chartH = layout.chartHeight - 30;
    return Container(
      padding: EdgeInsets.all(layout.cardPad),
      decoration: _cardDecoration(isDark, colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text('Attendance %',
                  style: TextStyle(
                      fontSize: layout.isSmall ? 11 : 12,
                      color: colorScheme.onSurface.withOpacity(0.6))),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: avgColor.withOpacity(isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Avg ${avg.toStringAsFixed(0)}%',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: avgColor)),
              ),
            ],
          ),
          SizedBox(height: layout.isSmall ? 14 : 20),
          SizedBox(
            height: layout.chartHeight,
            child: weekly.length > 12
                ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: weekly.length *
                    (layout.isSmall ? 30.0 : 42.0),
                child: _buildBarRow(
                    weekly, chartH, layout, colorScheme),
              ),
            )
                : _buildBarRow(weekly, chartH, layout, colorScheme),
          ),
          SizedBox(height: layout.isSmall ? 10 : 14),
          GestureDetector(
            onTap: () => _showWeekAbsenteesDialog(weekly),
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: layout.isSmall ? 10 : 12,
                  vertical: layout.isSmall ? 6 : 8),
              decoration: BoxDecoration(
                color: AppColors.accentRed.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: layout.isSmall ? 12 : 14,
                      color: AppColors.accentRed),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Tap any bar to see absent students',
                      style: TextStyle(
                          fontSize: layout.isSmall ? 10 : 11,
                          color: AppColors.accentRed),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showWeekAbsenteesDialog(
      List<Map<String, dynamic>> weekly) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Week'),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: ListView.builder(
            itemCount: weekly.length,
            itemBuilder: (_, index) {
              final week = weekly[index];
              return ListTile(
                title: Text('Week ${week['week']}'),
                subtitle: Text(
                    'Attendance: ${(week['rate'] as num).toStringAsFixed(1)}%'),
                onTap: () {
                  Navigator.pop(context);
                  _showAbsentStudentsList(week);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  // ─── FIX: Pass widget.role to getAbsentStudentsForWeek ───
  void _showAbsentStudentsList(Map<String, dynamic> weekData) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Week ${weekData['week']} - Absent Students'),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: context
                .read<StatisticsCubit>()
                .getAbsentStudentsForWeek(
              weekData['week'] as int,
              widget.role, // FIX: pass role
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator());
              }
              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const Center(
                    child: Text('No absent students for this week'));
              }
              return ListView.builder(
                itemCount: snapshot.data!.length,
                itemBuilder: (_, index) {
                  final student = snapshot.data![index];
                  return ListTile(
                    leading: CircleAvatar(
                      child: Text(
                          (student['studentName'] as String)[0]
                              .toUpperCase()),
                    ),
                    title: Text(student['studentName']),
                    subtitle:
                    Text(student['email'] ?? 'No email'),
                    trailing: IconButton(
                      icon: const Icon(Icons.email,
                          color: AppColors.primaryBlue),
                      onPressed: () =>
                          _sendEmail(student['email']),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendEmail(String? email) async {
    if (email == null) return;
    final Uri emailUri = Uri(
      scheme: 'mailto',
      path: email,
      query:
      'subject=Attendance Alert&body=Dear Student,\n\nYour attendance needs attention.\n\nBest regards,\nFaculty',
    );
    if (await canLaunchUrl(emailUri)) {
      await launchUrl(emailUri);
    }
  }

  Widget _buildBarRow(
      List<Map<String, dynamic>> weekly,
      double chartH,
      _Layout layout,
      ColorScheme colorScheme,
      ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: weekly.map((w) {
        final rate = (w['rate'] as num).toDouble();
        final week = w['week'] as int;
        final barH = (rate / 100 * chartH).clamp(4.0, chartH);
        final isLow = rate < 70;
        return Expanded(
          child: GestureDetector(
            // ─── FIX: Pass widget.role to the bar tap handler ───
            onTap: () => _showWeekAbsenteesForWeek(week, w),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: layout.isSmall ? 2 : 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!layout.isSmall || weekly.length <= 10)
                    Text(
                        '${rate.toStringAsFixed(0)}%',
                        style: TextStyle(
                            fontSize: layout.isSmall ? 7 : 9,
                            fontWeight: FontWeight.bold,
                            color: isLow
                                ? AppColors.accentRed
                                : AppColors.accentGreen)),
                  const SizedBox(height: 3),
                  Container(
                    height: barH,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: isLow
                            ? [
                          AppColors.accentRed.withOpacity(0.6),
                          AppColors.accentRed
                        ]
                            : [
                          AppColors.primaryBlue
                              .withOpacity(0.6),
                          AppColors.primaryBlue
                        ],
                      ),
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(5)),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text('W$week',
                      style: TextStyle(
                          fontSize: layout.isSmall ? 7 : 9,
                          color: colorScheme.onSurface
                              .withOpacity(0.5))),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ─── FIX: Pass widget.role to getAbsentStudentsForWeek ───
  void _showWeekAbsenteesForWeek(
      int week, Map<String, dynamic> weekData) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Week $week - Absent Students'),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: context
                .read<StatisticsCubit>()
                .getAbsentStudentsForWeek(
              week,
              widget.role, // FIX: pass role
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator());
              }
              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const Center(
                    child:
                    Text('No absent students for this week'));
              }
              return ListView.builder(
                itemCount: snapshot.data!.length,
                itemBuilder: (_, index) {
                  final student = snapshot.data![index];
                  return ListTile(
                    leading: CircleAvatar(
                      child: Text(
                          (student['studentName'] as String)[0]
                              .toUpperCase()),
                    ),
                    title: Text(student['studentName']),
                    subtitle:
                    Text(student['email'] ?? 'No email'),
                    trailing: IconButton(
                      icon: const Icon(Icons.email,
                          color: AppColors.primaryBlue),
                      onPressed: () =>
                          _sendEmail(student['email']),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildGradeDistribution(
      Map<String, int> dist,
      bool isDark,
      ColorScheme colorScheme,
      ) {
    final filtered =
    Map.fromEntries(dist.entries.where((e) => e.value > 0));
    if (filtered.isEmpty) {
      return _buildEmptyCard('No grade data yet', isDark, colorScheme);
    }
    final total = filtered.values.fold(0, (a, b) => a + b);
    final maxCount =
    filtered.values.fold(0, (a, b) => a > b ? a : b).toDouble();
    final gradeColors = {
      'A': AppColors.accentGreen,
      'A-': AppColors.accentGreen,
      'B+': AppColors.primaryBlue,
      'B': AppColors.primaryBlue,
      'B-': AppColors.secondaryBlue,
      'C+': AppColors.secondaryOrange,
      'C': AppColors.secondaryOrange,
      'C-': AppColors.secondaryOrange,
      'D': AppColors.accentRed,
      'F': AppColors.accentRed,
    };
    final orderedKeys =
    ['A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D', 'F']
        .where((k) => filtered.containsKey(k))
        .toList();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(isDark, colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total Graded: $total students',
              style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurface.withOpacity(0.6),
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 16),
          ...orderedKeys.map((grade) {
            final count = filtered[grade]!;
            final color =
                gradeColors[grade] ?? AppColors.primaryBlue;
            final percent =
            total > 0 ? count / total * 100 : 0.0;
            final frac = maxCount > 0 ? count / maxCount : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 26,
                    child: Text(grade,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: color)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stack(
                      children: [
                        Container(
                          height: 20,
                          decoration: BoxDecoration(
                            color: color.withOpacity(
                                isDark ? 0.1 : 0.07),
                            borderRadius:
                            BorderRadius.circular(5),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: frac,
                          child: Container(
                            height: 20,
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.75),
                              borderRadius:
                              BorderRadius.circular(5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 54,
                    child: Text(
                      '$count (${percent.toStringAsFixed(0)}%)',
                      style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurface
                              .withOpacity(0.6),
                          fontWeight: FontWeight.w600),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildAverageScores(
      Map<String, double> scores,
      bool isDark,
      ColorScheme colorScheme,
      _Layout layout,
      ) {
    final bool hasLab = (scores['lab'] ?? 0.0) > 0;
    final double finalMax = hasLab ? 50.0 : 60.0;
    final items = [
      {
        'label': 'Midterm',
        'key': 'midterm',
        'max': 20.0,
        'color': AppColors.primaryBlue
      },
      {
        'label': 'Assignments',
        'key': 'assignments',
        'max': 10.0,
        'color': AppColors.accentGreen
      },
      {
        'label': 'Quizzes',
        'key': 'quizzes',
        'max': 10.0,
        'color': AppColors.accentCyan
      },
      if (hasLab)
        {
          'label': 'Lab',
          'key': 'lab',
          'max': 10.0,
          'color': AppColors.accentPurple
        },
      {
        'label': 'Final',
        'key': 'final',
        'max': finalMax,
        'color': AppColors.secondaryOrange
      },
      {
        'label': 'Lecture Att.',
        'key': 'lecture_attendance',
        'max': 7.0,
        'color': AppColors.accentRed
      },
      {
        'label': 'Section Att.',
        'key': 'section_attendance',
        'max': 3.0,
        'color': AppColors.secondaryBlue
      },
    ];
    return GridView.count(
      crossAxisCount: layout.scoreCardCols,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: layout.scoreCardRatio,
      children: items.map((item) {
        final val = scores[item['key']] ?? 0.0;
        final max = item['max'] as double;
        final color = item['color'] as Color;
        final pct = max > 0 ? (val / max).clamp(0.0, 1.0) : 0.0;
        return Container(
          padding: EdgeInsets.all(layout.isSmall ? 12 : 14),
          decoration: BoxDecoration(
            color: color.withOpacity(isDark ? 0.12 : 0.07),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(item['label'] as String,
                      style: TextStyle(
                          fontSize: layout.isSmall ? 10 : 11,
                          fontWeight: FontWeight.w600,
                          color: color)),
                  const SizedBox.shrink(),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                  '${val.toStringAsFixed(1)} / ${max.toStringAsFixed(0)}',
                  style: TextStyle(
                      fontSize: layout.isSmall ? 14 : 16,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct,
                  backgroundColor: color.withOpacity(0.15),
                  valueColor: AlwaysStoppedAnimation(color),
                  minHeight: layout.isSmall ? 4 : 5,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAtRiskStudents(
      List<Map<String, dynamic>> students,
      String offeringId,
      bool isDark,
      ColorScheme colorScheme,
      _Layout layout,
      ) {
    if (students.isEmpty) {
      return _buildEmptyCard(
        'No at-risk students\nAll students are on track!',
        isDark,
        colorScheme,
        icon: Icons.check_circle_outline_rounded,
        iconColor: AppColors.accentGreen,
      );
    }
    if (layout.isTablet || layout.isDesktop) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: layout.isDesktop ? 3 : 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: layout.isDesktop ? 2.4 : 2.1,
        ),
        itemCount: students.length,
        itemBuilder: (_, i) => _buildAtRiskCard(students[i], i,
            offeringId, isDark, colorScheme, layout),
      );
    }
    return Column(
      children: students
          .asMap()
          .entries
          .map((e) => _buildAtRiskCard(
          e.value, e.key, offeringId, isDark, colorScheme, layout))
          .toList(),
    );
  }

  Widget _buildAtRiskCard(
      Map<String, dynamic> s,
      int index,
      String offeringId,
      bool isDark,
      ColorScheme colorScheme,
      _Layout layout,
      ) {
    final attRate =
    (s['attendanceRate'] as double).toStringAsFixed(1);
    final isLowAtt = s['isLowAttendance'] as bool;
    final isLowGrade = s['isLowGrade'] as bool;
    final letterGrade = s['letterGrade'] as String?;
    final totalGrade = s['totalGrade'] as double?;
    final email = s['email'] as String?;
    final isGrid = layout.isTablet || layout.isDesktop;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 180 + (index * 45)),
      builder: (context, v, child) => Transform.translate(
        offset: Offset(0, 12 * (1 - v)),
        child: Opacity(opacity: v, child: child),
      ),
      child: GestureDetector(
        onTap: () => _showStudentDrillDown(s, offeringId),
        child: Container(
          margin: isGrid
              ? EdgeInsets.zero
              : const EdgeInsets.only(bottom: 10),
          padding:
          EdgeInsets.all(layout.isSmall ? 12 : 14),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surface : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.18 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
                color: AppColors.accentRed.withOpacity(isDark ? 0.28 : 0.2)),
          ),
          child: Row(
            children: [
              Container(
                width: layout.isSmall ? 36 : 42,
                height: layout.isSmall ? 36 : 42,
                decoration: BoxDecoration(
                  color: AppColors.accentRed.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  child: Text(
                    (s['studentName'] as String)
                        .substring(0, 1)
                        .toUpperCase(),
                    style: TextStyle(
                        fontSize: layout.isSmall ? 15 : 17,
                        fontWeight: FontWeight.bold,
                        color: AppColors.accentRed),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(s['studentName'] as String,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: layout.isSmall ? 12 : 13,
                            color: colorScheme.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 3,
                      children: [
                        _buildRiskChip(
                            isLowAtt && isLowGrade ? 'High risk' : 'At risk',
                            AppColors.accentRed,
                            isDark,
                            layout),
                        if (isLowAtt)
                          _buildRiskChip('$attRate% att.',
                              AppColors.accentRed, isDark, layout),
                        if (isLowGrade && totalGrade != null)
                          _buildRiskChip(
                              'Grade: ${totalGrade.toStringAsFixed(1)}'
                                  '${letterGrade != null ? " ($letterGrade)" : ""}',
                              AppColors.secondaryOrange,
                              isDark,
                              layout),
                      ],
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.email,
                        color: AppColors.primaryBlue, size: 18),
                    onPressed: () => _sendEmail(email),
                  ),
                  const Icon(Icons.chevron_right,
                      color: Colors.grey, size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRiskChip(
      String label, Color color, bool isDark, _Layout layout) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: layout.isSmall ? 6 : 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: layout.isSmall ? 9 : 11,
              fontWeight: FontWeight.w600,
              color: color)),
    );
  }

  Widget _buildSectionTitle(
      String title, ColorScheme colorScheme, _Layout layout) {
    return Row(
      children: [
        Container(
          width: 4,
          height: layout.isSmall ? 16 : 20,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            title,
            style: GoogleFonts.inter(
              fontSize: layout.sectionTitleSize,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOverviewBadge(ColorScheme colorScheme, bool isDark) {
    final now = DateTime.now();
    final month = now.month;
    final semester = month >= 9
        ? 'Fall'
        : (month >= 2 && month < 7 ? 'Spring' : 'Academic');
    final year = now.year;
    return Container(
      padding:
      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue
            .withOpacity(isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBlue.withOpacity(0.2),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.analytics_outlined,
              size: 20, color: AppColors.primaryBlue),
          const SizedBox(width: 10),
          Text(
            'Performance Overview · $semester $year',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface.withOpacity(0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseSelector(
      _Layout layout,
      List<Map<String, dynamic>> courses,
      String? selectedId,
      ColorScheme colorScheme,
      bool isDark, {
        required int totalStudents,
        required int totalSessions,
        required double attendanceRate,
        required double avgGradePoint,
      }) {
    if (courses.isEmpty) {
      return _buildAnimatedEmptyState(isDark, colorScheme);
    }

    // Show each course once in selector (dedupe repeated offerings/sections).
    final seen = <String>{};
    final displayCourses = <Map<String, dynamic>>[];
    for (final c in courses) {
      final code = (c['courseCode']?.toString() ?? '').trim();
      final fallbackId = (c['id']?.toString() ?? '').trim();
      // Deduplicate by course code only; same code can appear multiple times
      // across groups/offerings for the same instructor.
      final key = (code.isNotEmpty ? code : fallbackId).toLowerCase();
      if (key.isEmpty || seen.contains(key)) continue;
      seen.add(key);
      displayCourses.add(c);
    }

    String? selectedCourseCode;
    if (selectedId != null) {
      for (final c in courses) {
        if ((c['id']?.toString() ?? '') == selectedId) {
          selectedCourseCode = c['courseCode']?.toString();
          break;
        }
      }
    }

    void onSelect(Map<String, dynamic> course) {
      if (_isComparisonMode) {
        // ─── FIX: In comparison mode, toggle selection without loading course details ───
        setState(() {
          if (_selectedComparisonCourses.contains(course['id'])) {
            _selectedComparisonCourses.remove(course['id']);
          } else if (_selectedComparisonCourses.length < 3) {
            _selectedComparisonCourses.add(course['id'] as String);
          } else {
            // Already have 3 - show snack
            showTeacherStyleSnackBar(
              context,
              'You can only compare up to 3 courses',
              isError: true,
            );
          }
        });
      } else {
        // Normal mode - load course details
        if (selectedId != course['id']) {
          context.read<StatisticsCubit>().loadCourseDetails(
            widget.facultyId,
            widget.role,
            course['id'],
            '${course['courseCode']} - ${course['courseTitle']}',
            totalStudents: totalStudents,
            totalSessions: totalSessions,
            attendanceRate: attendanceRate,
            avgGradePoint: avgGradePoint,
            courses: courses,
          );
        }
      }
    }

    if (layout.isTablet || layout.isDesktop) {
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: displayCourses.map((c) {
          final isSel = selectedId == c['id'] ||
              (selectedCourseCode != null &&
                  selectedCourseCode == c['courseCode']?.toString());
          final isSelectedForComparison =
          _selectedComparisonCourses.contains(c['id']);
          return GestureDetector(
            onTap: () => onSelect(c),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: (isSel && !_isComparisonMode)
                    ? AppColors.primaryGradient
                    : null,
                color: isSelectedForComparison && _isComparisonMode
                    ? AppColors.accentGreen.withOpacity(0.2)
                    : (isSel && !_isComparisonMode)
                    ? null
                    : (isDark ? colorScheme.surface : Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelectedForComparison && _isComparisonMode
                      ? AppColors.accentGreen
                      : (isSel && !_isComparisonMode)
                      ? Colors.transparent
                      : AppColors.primaryBlue.withOpacity(0.2),
                  width:
                  isSelectedForComparison && _isComparisonMode ? 2 : 1.5,
                ),
                boxShadow: (isSel && !_isComparisonMode)
                    ? [
                  BoxShadow(
                      color: AppColors.primaryBlue.withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4))
                ]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (_isComparisonMode)
                        Icon(
                          isSelectedForComparison
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 16,
                          color: isSelectedForComparison
                              ? AppColors.accentGreen
                              : Colors.grey,
                        ),
                      if (_isComparisonMode) const SizedBox(width: 8),
                      Text(c['courseCode'] ?? '',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: (isSel && !_isComparisonMode)
                                  ? Colors.white
                                  : colorScheme.onSurface
                                  .withOpacity(0.8))),
                    ],
                  ),
                  if ((c['courseTitle'] as String? ?? '').isNotEmpty)
                    Text(c['courseTitle'] ?? '',
                        style: TextStyle(
                            fontSize: 11,
                            color: (isSel && !_isComparisonMode)
                                ? Colors.white.withOpacity(0.8)
                                : colorScheme.onSurface.withOpacity(0.5)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          );
        }).toList(),
      );
    }

    return SizedBox(
      height: layout.isSmall ? 42 : 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: displayCourses.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final c = displayCourses[i];
          final isSel = selectedId == c['id'] ||
              (selectedCourseCode != null &&
                  selectedCourseCode == c['courseCode']?.toString());
          final isSelectedForComparison =
          _selectedComparisonCourses.contains(c['id']);
          return GestureDetector(
            onTap: () => onSelect(c),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: EdgeInsets.symmetric(
                  horizontal: layout.isSmall ? 12 : 16,
                  vertical: layout.isSmall ? 8 : 10),
              decoration: BoxDecoration(
                gradient: (isSel && !_isComparisonMode)
                    ? AppColors.primaryGradient
                    : null,
                color: isSelectedForComparison && _isComparisonMode
                    ? AppColors.accentGreen.withOpacity(0.2)
                    : (isSel && !_isComparisonMode)
                    ? null
                    : (isDark ? colorScheme.surface : Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelectedForComparison && _isComparisonMode
                      ? AppColors.accentGreen
                      : (isSel && !_isComparisonMode)
                      ? Colors.transparent
                      : AppColors.primaryBlue.withOpacity(0.2),
                  width:
                  isSelectedForComparison && _isComparisonMode ? 2 : 1.5,
                ),
                boxShadow: (isSel && !_isComparisonMode)
                    ? [
                  BoxShadow(
                      color: AppColors.primaryBlue.withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4))
                ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isComparisonMode)
                    Icon(
                      isSelectedForComparison
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 14,
                      color: isSelectedForComparison
                          ? AppColors.accentGreen
                          : Colors.grey,
                    ),
                  if (_isComparisonMode) const SizedBox(width: 4),
                  Center(
                    child: Text(c['courseCode'] ?? '',
                        style: TextStyle(
                            fontSize: layout.isSmall ? 12 : 13,
                            fontWeight: FontWeight.w700,
                            color: (isSel && !_isComparisonMode)
                                ? Colors.white
                                : colorScheme.onSurface
                                .withOpacity(0.7))),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAnimatedEmptyState(bool isDark, ColorScheme colorScheme) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 600),
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.scale(
            scale: 0.9 + (value * 0.1),
            child: child,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
            vertical: 32, horizontal: 24),
        decoration: BoxDecoration(
          color: isDark ? colorScheme.surface : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: AppColors.primaryBlue.withOpacity(0.12)),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 800),
              builder: (context, scale, _) {
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color:
                      AppColors.primaryBlue.withOpacity(0.08),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.school_rounded,
                        size: 36,
                        color: AppColors.primaryBlue.withOpacity(0.5)),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Text(
              'No courses assigned',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface.withOpacity(0.7),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Your course statistics will appear here once you have\nassigned lectures or sections for this semester.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: colorScheme.onSurface.withOpacity(0.5),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 1000),
              builder: (context, opacity, _) {
                return Opacity(
                  opacity: opacity,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.accentGreen.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 16,
                            color: AppColors.accentGreen),
                        const SizedBox(width: 8),
                        Text(
                          'Pull down to refresh',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accentGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration(bool isDark, ColorScheme colorScheme) =>
      BoxDecoration(
        color: isDark ? colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue
                .withOpacity(isDark ? 0.1 : 0.07),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(
            color: AppColors.primaryBlue.withOpacity(0.1)),
      );

  Widget _buildEmptyCard(
      String message,
      bool isDark,
      ColorScheme colorScheme, {
        IconData icon = Icons.bar_chart_rounded,
        Color? iconColor,
      }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
          vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: AppColors.primaryBlue.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Icon(icon,
              size: 36,
              color: (iconColor ?? AppColors.primaryBlue)
                  .withOpacity(0.45)),
          const SizedBox(height: 10),
          Text(message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: colorScheme.onSurface.withOpacity(0.5),
                  fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildError(String message, ColorScheme colorScheme,
      bool isDark, _Layout layout) {
    final isOffline = ErrorMessages.isNetworkError(message);
    final iconColor =
    isOffline ? AppColors.offlineAmber : AppColors.accentRed;
    final title = isOffline
        ? ErrorMessages.offlineEmptyTitle
        : ErrorMessages.somethingWentWrong;
    final subtitle = isOffline
        ? ErrorMessages.offlineEmptySubtitle('statistics')
        : message;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(layout.horizontalPad),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: iconColor.withOpacity(0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: iconColor.withOpacity(0.3), width: 1)),
                child: Icon(
                    isOffline
                        ? Icons.wifi_off_rounded
                        : Icons.error_outline_rounded,
                    size: 48,
                    color: iconColor)),
            const SizedBox(height: 20),
            Text(title,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface)),
            const SizedBox(height: 8),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: colorScheme.onSurface.withOpacity(0.6),
                    fontSize: 13)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => context
                  .read<StatisticsCubit>()
                  .loadSummary(widget.facultyId, widget.role),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(ErrorMessages.tryAgain),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Helper data class for comparison chart ───
class _ComparisonPoint {
  final int week;
  final double rate;
  const _ComparisonPoint({required this.week, required this.rate});
}

// Student Drill-Down Bottom Sheet
class StudentDrillDownSheet extends StatelessWidget {
  final Map<String, dynamic> student;
  final Map<String, dynamic>? details;
  final String offeringId;
  final String role;

  const StudentDrillDownSheet({
    super.key,
    required this.student,
    this.details,
    required this.offeringId,
    required this.role,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Center(
                        child: Text(
                          (student['studentName'] as String)[0]
                              .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            student['studentName'] as String,
                            style: GoogleFonts.inter(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Risk Analysis Report',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              color: AppColors.accentRed,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildRiskMetricCard(
                              'Attendance Rate',
                              '${(student['attendanceRate'] as double).toStringAsFixed(1)}%',
                              (student['attendanceRate'] as double) >= 70
                                  ? AppColors.accentGreen
                                  : AppColors.accentRed,
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (role == 'faculty')
                            Expanded(
                              child: _buildRiskMetricCard(
                                'Current Grade',
                                student['totalGrade'] != null
                                    ? '${(student['totalGrade'] as double).toStringAsFixed(1)}%'
                                    : 'N/A',
                                student['totalGrade'] != null &&
                                    (student['totalGrade'] as double) >= 50
                                    ? AppColors.accentGreen
                                    : AppColors.accentRed,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Weekly Attendance',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 200,
                        child: details != null &&
                            details!.containsKey('weeklyAttendance')
                            ? _buildStudentWeeklyChart(
                            details!['weeklyAttendance'], isDark)
                            : const Center(
                            child: CircularProgressIndicator()),
                      ),
                      const SizedBox(height: 20),
                      if (role == 'faculty' &&
                          details != null &&
                          details!.containsKey('scores'))
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Score Breakdown',
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _buildScoreBreakdown(
                                details!['scores'] as Map<String, double>,
                                isDark),
                            const SizedBox(height: 20),
                          ],
                        ),
                      Text(
                        'Risk Factors Analysis',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildRiskFactorsList(student, details),
                      const SizedBox(height: 20),
                      Text(
                        'Recommendations',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildRecommendations(student, details),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRiskMetricCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.inter(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentWeeklyChart(
      List<Map<String, dynamic>> weeklyData, bool isDark) {
    return SfCartesianChart(
      primaryXAxis: const CategoryAxis(),
      series: <CartesianSeries>[
        ColumnSeries<Map<String, dynamic>, String>(
          dataSource: weeklyData,
          xValueMapper: (data, _) => 'Week ${data['week']}',
          yValueMapper: (data, _) => data['rate'],
          pointColorMapper: (data, _) =>
          (data['rate'] as num).toDouble() < 70
              ? AppColors.accentRed
              : AppColors.primaryBlue,
          dataLabelSettings:
          const DataLabelSettings(isVisible: true),
        ),
      ],
      title: const ChartTitle(text: 'Weekly Attendance Trend'),
      tooltipBehavior: TooltipBehavior(enable: true),
    );
  }

  Widget _buildScoreBreakdown(Map<String, double> scores, bool isDark) {
    final items = [
      {'label': 'Midterm', 'value': scores['midterm'] ?? 0, 'max': 20},
      {
        'label': 'Assignments',
        'value': scores['assignments'] ?? 0,
        'max': 10
      },
      {'label': 'Quizzes', 'value': scores['quizzes'] ?? 0, 'max': 10},
      {'label': 'Lab', 'value': scores['lab'] ?? 0, 'max': 10},
      {'label': 'Final', 'value': scores['final'] ?? 0, 'max': 60},
      {
        'label': 'Lecture Att.',
        'value': scores['lecture_attendance'] ?? 0,
        'max': 7
      },
      {
        'label': 'Section Att.',
        'value': scores['section_attendance'] ?? 0,
        'max': 3
      },
    ];

    return Column(
      children: items.map((item) {
        final value = (item['value'] as num).toDouble();
        final max = item['max'] as int;
        final percentage = (value / max).clamp(0.0, 1.0);
        final color = percentage >= 0.7
            ? AppColors.accentGreen
            : (percentage >= 0.5
            ? AppColors.secondaryOrange
            : AppColors.accentRed);

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    item['label'] as String,
                    style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '${value.toStringAsFixed(1)} / $max',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: percentage,
                  backgroundColor: Colors.grey.withOpacity(0.2),
                  valueColor: AlwaysStoppedAnimation(color),
                  minHeight: 8,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRiskFactorsList(
      Map<String, dynamic> student, Map<String, dynamic>? details) {
    final List<Map<String, dynamic>> factors = [];

    if (student['isLowAttendance'] == true) {
      factors.add({
        'title': 'Low Attendance',
        'description':
        'Attendance rate is below 70%. Regular attendance is crucial for academic success.',
        'severity': 'High',
      });
    }

    if (student['isLowGrade'] == true) {
      factors.add({
        'title': 'Low Academic Performance',
        'description':
        'Current grade is below 50%. Immediate intervention recommended.',
        'severity': 'High',
      });
    }

    if (details != null && details.containsKey('trend')) {
      final trend = details['trend'] as String?;
      if (trend == 'declining') {
        factors.add({
          'title': 'Declining Performance',
          'description':
          "Student's performance has been consistently declining over the past weeks.",
          'severity': 'Medium',
        });
      }
    }

    if (factors.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.accentGreen.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.accentGreen),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'No major risk factors identified. Student is on track.',
                style: GoogleFonts.inter(fontSize: 14),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: factors.map((factor) {
        final severityColor = factor['severity'] == 'High'
            ? AppColors.accentRed
            : AppColors.secondaryOrange;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: severityColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border:
            Border.all(color: severityColor.withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: severityColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      factor['severity'],
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    factor['title'],
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: severityColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                factor['description'],
                style: GoogleFonts.inter(fontSize: 13),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRecommendations(
      Map<String, dynamic> student, Map<String, dynamic>? details) {
    final List<String> recommendations = [];

    if (student['isLowAttendance'] == true) {
      recommendations.add(
          '• Schedule a one-on-one meeting to discuss attendance importance');
      recommendations.add('• Set up attendance reminders and goals');
      recommendations
          .add('• Consider academic coaching or peer mentoring');
    }

    if (student['isLowGrade'] == true) {
      recommendations.add(
          '• Offer additional office hours or tutoring sessions');
      recommendations.add(
          '• Review missed assignments and provide extensions if appropriate');
      recommendations.add('• Create a personalized study plan');
    }

    if (details != null && details.containsKey('weakComponents')) {
      final weakComponents = details['weakComponents'] as List? ?? [];
      for (final component in weakComponents) {
        recommendations.add(
            '• Focus on improving $component performance through targeted practice');
      }
    }

    if (recommendations.isEmpty) {
      recommendations.add('• Continue current positive trajectory');
      recommendations.add(
          '• Encourage participation in advanced activities');
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: recommendations
            .map((rec) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(rec,
              style: GoogleFonts.inter(fontSize: 13)),
        ))
            .toList(),
      ),
    );
  }
}

// PDF action bottom sheet
class _PdfBottomSheet extends StatelessWidget {
  final String courseName;
  const _PdfBottomSheet({required this.courseName});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color:
                      colorScheme.onSurface.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 20),
            Text('Export Statistics Report',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface)),
            const SizedBox(height: 4),
            Text(courseName,
                style: TextStyle(
                    fontSize: 13,
                    color:
                    colorScheme.onSurface.withOpacity(0.55))),
            const SizedBox(height: 24),
            _ActionTile(
              icon: Icons.print_rounded,
              color: AppColors.primaryBlue,
              title: 'Print',
              subtitle: 'Open the system print dialog',
              onTap: () => Navigator.pop(context, 'print'),
            ),
            const SizedBox(height: 12),
            _ActionTile(
              icon: Icons.share_rounded,
              color: AppColors.accentGreen,
              title: 'Share PDF',
              subtitle: 'Send via email, WhatsApp, etc.',
              onTap: () => Navigator.pop(context, 'share'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Center(
                child: Text('Cancel',
                    style:
                    TextStyle(color: Colors.grey, fontSize: 14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: color)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withOpacity(0.5))),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded,
                size: 14,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withOpacity(0.35)),
          ],
        ),
      ),
    );
  }
}

// Internal data classes
class _CardData {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final double trend;

  const _CardData(
      this.icon, this.label, this.value, this.color, this.trend);
}

class _RadarData {
  final String label;
  final double value;
  final double max;

  _RadarData(this.label, this.value, this.max);

  double get percentage => (value / max) * 100;
}

// PDF Service
class StatisticsPdfService {
  static const _blue = PdfColor.fromInt(0xFF2563EB);
  static const _green = PdfColor.fromInt(0xFF16A34A);
  static const _orange = PdfColor.fromInt(0xFFF97316);
  static const _purple = PdfColor.fromInt(0xFF7C3AED);
  static const _red = PdfColor.fromInt(0xFFDC2626);
  static const _cyan = PdfColor.fromInt(0xFF0891B2);
  static const _grey100 = PdfColor.fromInt(0xFFF3F4F6);
  static const _grey600 = PdfColor.fromInt(0xFF4B5563);
  static const _grey700 = PdfColor.fromInt(0xFF374151);
  static const _white = PdfColors.white;

  static Future<Uint8List> generateStatisticsReport({
    required StatisticsCourseLoaded state,
    required String role,
    required String instructorName,
  }) async {
    final baseFont = await PdfGoogleFonts.notoSansRegular();
    final boldFont = await PdfGoogleFonts.notoSansBold();
    final pdf = pw.Document();
    final now = DateTime.now();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        theme: pw.ThemeData.withFont(
          base: baseFont,
          bold: boldFont,
        ),
        header: (_) => _buildHeader(
            state.selectedCourseName, instructorName, now),
        footer: (ctx) => _buildFooter(ctx, now),
        build: (ctx) => [
          pw.SizedBox(height: 20),
          _sectionTitle('Overview'),
          pw.SizedBox(height: 10),
          _buildKpiRow(
            state.totalStudents,
            state.totalSessions,
            state.attendanceRate,
            state.avgGradePoint,
            role,
          ),
          pw.SizedBox(height: 24),
          if (state.weeklyAttendance.isNotEmpty) ...[
            _sectionTitle('Weekly Attendance'),
            pw.SizedBox(height: 10),
            _buildWeeklyTable(state.weeklyAttendance),
            pw.SizedBox(height: 24),
          ],
          if (role == 'faculty' &&
              state.gradeDistribution.isNotEmpty) ...[
            _sectionTitle('Grade Distribution'),
            pw.SizedBox(height: 10),
            _buildGradeTable(state.gradeDistribution),
            pw.SizedBox(height: 24),
          ],
          if (role == 'faculty' &&
              state.averageScores.isNotEmpty) ...[
            _sectionTitle('Average Scores'),
            pw.SizedBox(height: 10),
            _buildScoresTable(state.averageScores),
            pw.SizedBox(height: 24),
          ],
          _sectionTitle(
              'At-Risk Students (${state.atRiskStudents.length})'),
          pw.SizedBox(height: 10),
          state.atRiskStudents.isEmpty
              ? _emptyNote(
              'No at-risk students — all students are on track!')
              : _buildAtRiskTable(state.atRiskStudents, role),
        ],
      ),
    );
    return pdf.save();
  }

  static Future<void> printReport(Uint8List bytes) async {
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  static Future<void> shareReport(
      Uint8List bytes, String courseCode) async {
    final safeCourseCode = courseCode.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final filename =
        'statistics_${safeCourseCode}_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf';
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static pw.Widget _buildHeader(
      String courseTitle, String instructor, DateTime now) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 14),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
            bottom: pw.BorderSide(color: _blue, width: 2.5)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('MTI University',
                  style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: _blue)),
              pw.SizedBox(height: 2),
              pw.Text('Statistics Report',
                  style: const pw.TextStyle(
                      fontSize: 13, color: _grey600)),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(courseTitle,
                  style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 2),
              pw.Text('Instructor: $instructor',
                  style: const pw.TextStyle(
                      fontSize: 10, color: _grey600)),
              pw.Text(
                  DateFormat('MMMM dd, yyyy - hh:mm a').format(now),
                  style: const pw.TextStyle(
                      fontSize: 9, color: _grey600)),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(pw.Context ctx, DateTime now) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 12),
      decoration: const pw.BoxDecoration(
          border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey400))),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('Generated by MTI Statistics System',
              style:
              const pw.TextStyle(fontSize: 9, color: _grey600)),
          pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style:
              const pw.TextStyle(fontSize: 9, color: _grey600)),
        ],
      ),
    );
  }

  static pw.Widget _buildKpiRow(int students, int sessions,
      double attendance, double gradePoint, String role) {
    final isTA = role == 'teacher_assistant';
    final cards = [
      _KpiData('Total Students', '$students', _blue),
      _KpiData('Sessions Held', '$sessions', _green),
      _KpiData('Avg Attendance',
          '${attendance.toStringAsFixed(1)}%', _orange),
      if (!isTA)
        _KpiData('Avg Grade Point', gradePoint.toStringAsFixed(2),
            _purple)
      else
        _KpiData('Role', 'TA', _purple),
    ];
    return pw.Row(
      children: cards
          .map((c) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.only(right: 8),
          padding: const pw.EdgeInsets.symmetric(
              horizontal: 12, vertical: 14),
          decoration: pw.BoxDecoration(
            color: _toPdfColorWithOpacity(c.color, 0.08),
            borderRadius: pw.BorderRadius.circular(10),
            border: pw.Border.all(
                color:
                _toPdfColorWithOpacity(c.color, 0.25),
                width: 1.2),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(c.value,
                  style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: c.color)),
              pw.SizedBox(height: 4),
              pw.Text(c.label,
                  style: const pw.TextStyle(
                      fontSize: 9, color: _grey600)),
            ],
          ),
        ),
      ))
          .toList(),
    );
  }

  static pw.Widget _buildWeeklyTable(
      List<Map<String, dynamic>> weekly) {
    final avg = weekly
        .map((e) => (e['rate'] as num).toDouble())
        .fold(0.0, (a, b) => a + b) /
        weekly.length;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
            'Overall average: ${avg.toStringAsFixed(1)}% (${weekly.length} weeks)',
            style:
            const pw.TextStyle(fontSize: 10, color: _grey600)),
        pw.SizedBox(height: 8),
        pw.Table(
          border:
          pw.TableBorder.all(color: PdfColors.grey300),
          columnWidths: {
            0: const pw.FixedColumnWidth(60),
            1: const pw.FlexColumnWidth(),
            2: const pw.FixedColumnWidth(80),
            3: const pw.FixedColumnWidth(90),
          },
          children: [
            _tableHeaderRow(
                ['Week', 'Attendance Bar', 'Present', 'Rate']),
            ...weekly.asMap().entries.map((e) {
              final w = e.value;
              final rate = (w['rate'] as num).toDouble();
              final present = w['presentCount'] as int;
              final enrolled = w['enrolledCount'] as int;
              final isLow = rate < 70;
              return pw.TableRow(
                decoration: e.key % 2 == 0
                    ? const pw.BoxDecoration(color: _grey100)
                    : null,
                children: [
                  _cell('Week ${w['week']}'),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8, vertical: 8),
                    child: pw.Row(children: [
                      pw.Expanded(
                        flex: (rate.clamp(0, 100)).toInt(),
                        child: pw.Container(
                          height: 12,
                          color: isLow
                              ? _toPdfColorWithOpacity(_red, 0.7)
                              : _toPdfColorWithOpacity(_blue, 0.7),
                        ),
                      ),
                      pw.Expanded(
                        flex: (100 - rate.clamp(0, 100)).toInt(),
                        child: pw.Container(
                          height: 12,
                          color: isLow
                              ? _toPdfColorWithOpacity(_red, 0.12)
                              : _toPdfColorWithOpacity(_blue, 0.12),
                        ),
                      ),
                    ]),
                  ),
                  _cell('$present / $enrolled',
                      align: pw.TextAlign.center),
                  _cell('${rate.toStringAsFixed(1)}%',
                      color: isLow ? _red : _green,
                      align: pw.TextAlign.center,
                      bold: true),
                ],
              );
            }),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildGradeTable(Map<String, int> dist) {
    final filtered = Map.fromEntries(
        dist.entries.where((e) => e.value > 0));
    final total = filtered.values.fold(0, (a, b) => a + b);
    final order =
    ['A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D', 'F']
        .where(filtered.containsKey)
        .toList();
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300),
      columnWidths: {
        0: const pw.FixedColumnWidth(60),
        1: const pw.FlexColumnWidth(),
        2: const pw.FixedColumnWidth(70),
        3: const pw.FixedColumnWidth(70),
      },
      children: [
        _tableHeaderRow(['Grade', 'Distribution', 'Count', '%']),
        ...order.asMap().entries.map((e) {
          final grade = e.value;
          final count = filtered[grade]!;
          final pct = total > 0 ? count / total * 100 : 0.0;
          final isPass = !['D', 'F'].contains(grade);
          final color = isPass ? _blue : _red;
          return pw.TableRow(
            decoration: e.key % 2 == 0
                ? const pw.BoxDecoration(color: _grey100)
                : null,
            children: [
              _cell(grade,
                  bold: true,
                  color: color,
                  align: pw.TextAlign.center),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8, vertical: 8),
                child: pw.Row(children: [
                  pw.Expanded(
                    flex: (pct.clamp(0, 100)).toInt(),
                    child: pw.Container(
                        height: 12,
                        color: _toPdfColorWithOpacity(color, 0.65)),
                  ),
                  pw.Expanded(
                    flex: (100 - pct.clamp(0, 100)).toInt(),
                    child: pw.Container(
                        height: 12,
                        color: _toPdfColorWithOpacity(color, 0.1)),
                  ),
                ]),
              ),
              _cell('$count', align: pw.TextAlign.center),
              _cell('${pct.toStringAsFixed(1)}%',
                  align: pw.TextAlign.center),
            ],
          );
        }),
        pw.TableRow(
          decoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFDBEAFE)),
          children: [
            _cell('Total', bold: true),
            _cell(''),
            _cell('$total',
                bold: true, align: pw.TextAlign.center),
            _cell('100%',
                bold: true, align: pw.TextAlign.center),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildScoresTable(Map<String, double> scores) {
    final hasLab = (scores['lab'] ?? 0.0) > 0;
    final finalMax = hasLab ? 50.0 : 60.0;
    final items = [
      _ScoreItem('Midterm', 'midterm', 20.0, _blue),
      _ScoreItem('Assignments', 'assignments', 10.0, _green),
      _ScoreItem('Quizzes', 'quizzes', 10.0, _cyan),
      if (hasLab) _ScoreItem('Lab', 'lab', 10.0, _purple),
      _ScoreItem('Final Exam', 'final', finalMax, _orange),
      _ScoreItem(
          'Lecture Att.', 'lecture_attendance', 7.0, _red),
      _ScoreItem('Section Att.', 'section_attendance', 3.0,
          const PdfColor.fromInt(0xFF2B7CB8)),
    ];
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300),
      columnWidths: {
        0: const pw.FixedColumnWidth(100),
        1: const pw.FlexColumnWidth(),
        2: const pw.FixedColumnWidth(80),
        3: const pw.FixedColumnWidth(80),
      },
      children: [
        _tableHeaderRow(
            ['Component', 'Score Bar', 'Score / Max', '%']),
        ...items.asMap().entries.map((e) {
          final item = e.value;
          final val = scores[item.key] ?? 0.0;
          final pct = item.max > 0
              ? (val / item.max).clamp(0.0, 1.0)
              : 0.0;
          final pctInt = (pct * 100).toInt();
          return pw.TableRow(
            decoration: e.key % 2 == 0
                ? const pw.BoxDecoration(color: _grey100)
                : null,
            children: [
              _cell(item.label, bold: true, color: item.color),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8, vertical: 8),
                child: pw.Row(children: [
                  pw.Expanded(
                    flex: pctInt,
                    child: pw.Container(
                        height: 12,
                        color: _toPdfColorWithOpacity(
                            item.color, 0.65)),
                  ),
                  pw.Expanded(
                    flex: 100 - pctInt,
                    child: pw.Container(
                        height: 12,
                        color: _toPdfColorWithOpacity(
                            item.color, 0.1)),
                  ),
                ]),
              ),
              _cell(
                  '${val.toStringAsFixed(1)} / ${item.max.toStringAsFixed(0)}',
                  align: pw.TextAlign.center),
              _cell(
                  '${(pct * 100).toStringAsFixed(1)}%',
                  align: pw.TextAlign.center),
            ],
          );
        }),
      ],
    );
  }

  static pw.Widget _buildAtRiskTable(
      List<Map<String, dynamic>> students, String role) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300),
      columnWidths: {
        0: const pw.FixedColumnWidth(30),
        1: const pw.FlexColumnWidth(3),
        2: const pw.FixedColumnWidth(80),
        if (role == 'faculty') 3: const pw.FixedColumnWidth(80),
        if (role == 'faculty') 4: const pw.FixedColumnWidth(60),
        5: const pw.FixedColumnWidth(80),
      },
      children: [
        _tableHeaderRow([
          '#',
          'Student Name',
          'Attendance',
          if (role == 'faculty') 'Total Grade',
          if (role == 'faculty') 'Letter',
          'Risk Flags',
        ]),
        ...students.asMap().entries.map((e) {
          final s = e.value;
          final att =
          (s['attendanceRate'] as double).toStringAsFixed(1);
          final isLowAtt = s['isLowAttendance'] as bool;
          final isLowGrade = s['isLowGrade'] as bool;
          final totalGrade = s['totalGrade'] as double?;
          final letterGrade = s['letterGrade'] as String?;
          final flags = [
            if (isLowAtt) 'Low Attendance',
            if (isLowGrade) 'Low Grade'
          ].join(', ');
          return pw.TableRow(
            decoration: e.key % 2 == 0
                ? const pw.BoxDecoration(color: _grey100)
                : null,
            children: [
              _cell('${e.key + 1}',
                  align: pw.TextAlign.center),
              _cell(s['studentName'] as String, bold: true),
              _cell('$att%',
                  color: isLowAtt ? _red : _green,
                  align: pw.TextAlign.center),
              if (role == 'faculty')
                _cell(
                    totalGrade != null
                        ? totalGrade.toStringAsFixed(1)
                        : 'N/A',
                    color: isLowGrade ? _red : null,
                    align: pw.TextAlign.center),
              if (role == 'faculty')
                _cell(letterGrade ?? 'N/A',
                    align: pw.TextAlign.center),
              _cell(flags, color: _red, fontSize: 9),
            ],
          );
        }),
      ],
    );
  }

  static pw.Widget _sectionTitle(String title) {
    return pw.Row(
      children: [
        pw.Container(
          width: 4,
          height: 18,
          decoration: pw.BoxDecoration(
              color: _blue,
              borderRadius: pw.BorderRadius.circular(2)),
        ),
        pw.SizedBox(width: 8),
        pw.Text(title,
            style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: _grey700)),
      ],
    );
  }

  static pw.TableRow _tableHeaderRow(List<String> labels) {
    return pw.TableRow(
      decoration: const pw.BoxDecoration(color: _blue),
      children: labels
          .map((l) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(
            horizontal: 8, vertical: 7),
        child: pw.Text(l,
            style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: _white),
            textAlign: pw.TextAlign.center),
      ))
          .toList(),
    );
  }

  static pw.Widget _cell(String text,
      {bool bold = false,
        PdfColor? color,
        pw.TextAlign align = pw.TextAlign.left,
        double fontSize = 10}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(
          horizontal: 8, vertical: 6),
      child: pw.Text(text,
          style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight:
              bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: color ?? PdfColors.black),
          textAlign: align),
    );
  }

  static pw.Widget _emptyNote(String message) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: _toPdfColorWithOpacity(_green, 0.08),
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(
            color: _toPdfColorWithOpacity(_green, 0.3)),
      ),
      child: pw.Text(message,
          style:
          const pw.TextStyle(color: _green, fontSize: 11)),
    );
  }

  static PdfColor _toPdfColorWithOpacity(
      PdfColor base, double opacity) {
    final r =
    (base.red + (1 - opacity) * (1 - base.red)).clamp(0.0, 1.0);
    final g = (base.green + (1 - opacity) * (1 - base.green))
        .clamp(0.0, 1.0);
    final b =
    (base.blue + (1 - opacity) * (1 - base.blue)).clamp(0.0, 1.0);
    return PdfColor(r, g, b);
  }
}

class _KpiData {
  final String label;
  final String value;
  final PdfColor color;

  const _KpiData(this.label, this.value, this.color);
}

class _ScoreItem {
  final String label;
  final String key;
  final double max;
  final PdfColor color;

  const _ScoreItem(this.label, this.key, this.max, this.color);
}