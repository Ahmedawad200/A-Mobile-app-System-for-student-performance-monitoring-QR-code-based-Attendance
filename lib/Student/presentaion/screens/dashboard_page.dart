import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../offlline scan QR/ConnectivityService.dart';
import '../../../services/secure_storage_service.dart';

import '../blocs/DashboardCubit/DashboardCubit.dart';
import '../blocs/DashboardCubit/DashboardState.dart';
import '../widgets/dashboard_buildProfileCard.dart';
import '../widgets/dashboard_buildSectionTitle.dart';
import '../widgets/dashboard_buildStatsRow.dart';
import '../widgets/dashboard_buildPerformanceChart.dart';
import '../../../shared/widgets/skeleton/skeleton_loader.dart';
import '../widgets/dashboard_skeleton.dart';
import '../widgets/dashbourd_buildScoreChart.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/staggered_animation_list.dart';
import '../../../helpers/course_grade_constants.dart';
import '../../../helpers/grade_letter_scale.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/loading_animation.dart';
import '../../../services/auth_service.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import 'StudentSearchPage.dart';
import 'faculty_search_page.dart';
import '../../../shared/utils/page_transitions.dart';
import '../../../shared/widgets/logout_button.dart';

class ProfileWrapper {
  final dynamic _data;

  ProfileWrapper(this._data);

  String get fullName {
    if (_data is Map) return _data['fullName'] ?? 'Unknown';
    return _data.fullName ?? 'Unknown';
  }

  String get major {
    if (_data is Map) return _data['major'] ?? 'Unknown';
    return _data.major ?? 'Unknown';
  }

  dynamic get academicLevel {
    if (_data is Map) return _data['academicLevel'] ?? 0;
    return _data.academicLevel ?? 0;
  }

  dynamic get semester {
    if (_data is Map) return _data['semester'] ?? 0;
    return _data.semester ?? 0;
  }

  double get gpa {
    if (_data is Map) return (_data['gpa'] ?? 0.0).toDouble();
    return (_data.gpa ?? 0.0).toDouble();
  }
}

class ResponsiveBreakpoints {
  static const double mobile = 600;
  static const double tablet = 900;
  static const double desktop = 1200;
}

class ResponsiveHelper {
  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < ResponsiveBreakpoints.mobile;

  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= ResponsiveBreakpoints.mobile &&
          MediaQuery.of(context).size.width < ResponsiveBreakpoints.desktop;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= ResponsiveBreakpoints.desktop;

  static double getContentWidth(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    if (width >= ResponsiveBreakpoints.desktop) {
      return ResponsiveBreakpoints.desktop;
    }
    return width;
  }

  static EdgeInsets getPadding(BuildContext context) {
    if (isDesktop(context)) return const EdgeInsets.all(32);
    if (isTablet(context)) return const EdgeInsets.all(24);
    return const EdgeInsets.all(18);
  }

  static int getCrossAxisCount(BuildContext context) {
    if (isDesktop(context)) return 3;
    if (isTablet(context)) return 2;
    return 1;
  }
}

/// Average current % (0–100) across courses with evaluation.
double? _computeAverageCurrent(List<Map<String, dynamic>> courses) {
  double sum = 0;
  int count = 0;
  for (final course in courses) {
    final evaluation = course['evaluation'] as Map<String, dynamic>?;
    if (evaluation == null) continue;
    double? value;
    if (evaluation['totalgrade'] != null) {
      value = (evaluation['totalgrade'] as num).toDouble();
    } else {
      value = _computeCurrentFromEvaluation(evaluation);
    }
    if (value != null) {
      sum += value;
      count++;
    }
  }
  if (count == 0) return null;
  return sum / count;
}

/// Average predicted % (0–100) across courses that have a prediction.
double? _computeAveragePredicted(List<Map<String, dynamic>> courses) {
  double sum = 0;
  int count = 0;
  for (final course in courses) {
    final predicted = course['predicted_course_percentage'] as num?;
    if (predicted != null) {
      sum += predicted.toDouble();
      count++;
    }
  }
  if (count == 0) return null;
  return sum / count;
}

/// Sum of credit hours across all current courses.
/// Reads credithours from the nested course data returned by getCurrentCourses.
int _computeTotalCreditHours(List<Map<String, dynamic>> courses) {
  int total = 0;
  for (final course in courses) {
    final offering =
    course['lecturecourseoffering'] as Map<String, dynamic>?;
    final courseData = offering?['course'] as Map<String, dynamic>?;
    final credits = courseData?['credithours'];
    if (credits is int) {
      total += credits;
    } else if (credits is String) {
      total += int.tryParse(credits) ?? 0;
    } else if (credits is num) {
      total += credits.toInt();
    }
  }
  return total;
}

/// Current % = earned / courseTotalDegrees (100). Same scale as Predicted.
double? _computeCurrentFromEvaluation(Map<String, dynamic> evaluation) {
  double earned = 0;
  void add(num? value) {
    if (value != null) earned += (value).toDouble();
  }

  add(evaluation['midterm']);
  add(evaluation['yearwork']);
  add(evaluation['attendance']);
  final lab = evaluation['labscore'] as num?;
  if (lab != null && lab.toDouble() > 0) add(lab);
  add(evaluation['finalexam']);
  return (earned / courseTotalDegrees) * 100.0;
}

/// Current display % = earned / 100 (same scale as dashboard: total 100).
double? _currentDisplayPct(Map<String, dynamic>? evaluation, bool hasLab) {
  if (evaluation == null) return null;
  double earned = 0;
  void add(num? value) {
    if (value != null) earned += value.toDouble();
  }

  add(evaluation['midterm'] as num?);
  add(evaluation['yearwork'] as num?);
  add(evaluation['attendance'] as num?);
  final lab = evaluation['labscore'] as num?;
  if (hasLab && lab != null) add(lab);
  add(evaluation['finalexam'] as num?);
  return (earned / courseTotalDegrees * 100.0).clamp(0.0, 100.0);
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String? _studentId;
  String? _studentName;
  String? _searchQuery;
  bool _isOfflineMode = false;
  DateTime? _lastSyncTime;

  Map<String, dynamic>? _cachedProfile;
  List<Map<String, dynamic>>? _cachedCourses;

  @override
  void initState() {
    super.initState();
    _loadStudentData();
    _searchController.addListener(_onSearchChanged);
  }

  Future<void> _loadStudentData() async {
    try {
      _studentId = await AuthService.getCurrentStudentId();
      _studentName = await AuthService.getCurrentStudentName();

      await _loadCachedData();
      if (mounted && _studentId != null && _studentId!.isNotEmpty) {
        final connectivity = context.read<ConnectivityService_>();
        final isConnected = await connectivity.isConnected();
        if (!mounted) return;
        if (!isConnected) {
          setState(() => _isOfflineMode = true);
        } else {
          await _loadDashboardData();
        }
      }
    } catch (e) {
      debugPrint('Error loading student data: $e');
      if (mounted) setState(() => _isOfflineMode = true);
    }
  }

  Future<void> _loadDashboardData() async {
    try {
      context.read<DashboardCubit>().loadDashboard(_studentId!);
    } catch (e) {
      debugPrint('Error loading from server: $e');
      if (mounted) setState(() => _isOfflineMode = true);
    }
  }

  Future<void> _loadCachedData() async {
    try {
      final cachedProfileJson =
      await SecureStorageService.getString('cached_profile_$_studentId');
      if (cachedProfileJson != null) {
        _cachedProfile = jsonDecode(cachedProfileJson);
      }
      final cachedCoursesJson =
      await SecureStorageService.getString('cached_courses_$_studentId');
      if (cachedCoursesJson != null) {
        final List<dynamic> decodedCourses = jsonDecode(cachedCoursesJson);
        _cachedCourses = decodedCourses
            .map((e) => Map<String, dynamic>.from(e as Map<String, dynamic>)
          ..remove('predicted_exam_score')
          ..remove('predicted_exam_max')
          ..remove('predicted_course_percentage'))
            .toList();
      }
      final lastSync =
      await SecureStorageService.getInt('last_sync_time_$_studentId');
      if (lastSync != null) {
        _lastSyncTime = DateTime.fromMillisecondsSinceEpoch(lastSync);
      }
      if (mounted && (_cachedProfile != null || _cachedCourses != null)) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Error loading cached data: $e');
    }
  }

  Future<void> _saveDashboardData(
      dynamic profile, List<Map<String, dynamic>> courses) async {
    try {
      Map<String, dynamic> profileMap;
      if (profile is Map<String, dynamic>) {
        profileMap = profile;
      } else {
        profileMap = {
          'fullName': profile.fullName,
          'major': profile.major,
          'academicLevel': profile.academicLevel,
          'semester': profile.semester,
          'gpa': profile.gpa,
        };
      }
      await SecureStorageService.setString(
          'cached_profile_$_studentId', jsonEncode(profileMap));
      final sanitizedCourses = courses
          .map((course) => Map<String, dynamic>.from(course)
        ..remove('predicted_exam_score')
        ..remove('predicted_exam_max')
        ..remove('predicted_course_percentage'))
          .toList();
      await SecureStorageService.setString(
          'cached_courses_$_studentId', jsonEncode(sanitizedCourses));
      await SecureStorageService.setInt(
          'last_sync_time_$_studentId', DateTime.now().millisecondsSinceEpoch);
      setState(() {
        _cachedProfile = profileMap;
        _cachedCourses = courses;
        _lastSyncTime = DateTime.now();
        _isOfflineMode = false;
      });
    } catch (e) {
      debugPrint('Error saving cached data: $e');
    }
  }

  Future<void> _refreshData() async {
    if (_studentId == null) return;
    final connectivity = context.read<ConnectivityService_>();
    final isConnected = await connectivity.isConnected();
    if (!mounted) return;
    if (!isConnected) {
      setState(() => _isOfflineMode = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.wifi_off, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(child: Text(ErrorMessages.noConnection)),
            ],
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ),
      );
      return;
    }
    try {
      setState(() => _isOfflineMode = false);
      await _loadDashboardData();
    } catch (e) {
      debugPrint('Error refreshing data: $e');
      setState(() => _isOfflineMode = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.wifi_off, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(ErrorMessages.toUserMessage(e.toString()))),
              ],
            ),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    }
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      setState(() => _searchQuery = _searchController.text.trim());
    });
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Widget _buildOfflineBanner() {
    if (!_isOfflineMode) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < ResponsiveBreakpoints.mobile;
        return Container(
          margin: EdgeInsets.only(
            bottom: ResponsiveHelper.isMobile(context) ? 12 : 16,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 12 : 16,
            vertical: isCompact ? 10 : 12,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.orange.shade400, Colors.orange.shade600],
            ),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.orange.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(Icons.wifi_off,
                  color: Colors.white, size: isCompact ? 18 : 20),
              SizedBox(width: isCompact ? 8 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Offline Mode',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: isCompact ? 12 : 14,
                      ),
                    ),
                    if (_lastSyncTime != null)
                      Text(
                        'Last synced: ${_formatLastSync(_lastSyncTime!)}',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: isCompact ? 10 : 12,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.refresh,
                    color: Colors.white, size: isCompact ? 18 : 20),
                onPressed: _refreshData,
                tooltip: 'Retry connection',
                padding: EdgeInsets.all(isCompact ? 4 : 8),
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatLastSync(DateTime time) {
    final now = DateTime.now();
    final difference = now.difference(time);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return BlocConsumer<DashboardCubit, DashboardState>(
      listener: (context, state) {
        if (state is DashboardLoaded) {
          _saveDashboardData(
              state.profile, List<Map<String, dynamic>>.from(state.courses));
        }
        if (state is DashboardError) {
          setState(() => _isOfflineMode = true);
        }
      },
      builder: (context, state) {
        if (state is DashboardLoading &&
            _cachedProfile == null &&
            _cachedCourses == null) {
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: _buildResponsiveAppBar(context, theme, colorScheme, isDark),
            body: RefreshIndicator(
              onRefresh: _refreshData,
              color: isDark ? AppColors.primaryBlue : colorScheme.primary,
              child: AnimatedGradientBackground(
                colors: AppColors.animatedGradientColors,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: ResponsiveHelper.getContentWidth(context),
                        ),
                        child:
                        ShimmerSkeleton(child: const DashboardSkeleton()),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        }

        if (state is DashboardError &&
            _cachedProfile == null &&
            _cachedCourses == null) {
          return Scaffold(
            body: AnimatedGradientBackground(
              colors: AppColors.animatedGradientColors,
              child: Center(
                child: Container(
                  margin: ResponsiveHelper.getPadding(context),
                  padding: EdgeInsets.all(
                      ResponsiveHelper.isMobile(context) ? 20 : 24),
                  constraints: BoxConstraints(
                    maxWidth: ResponsiveHelper.isMobile(context)
                        ? double.infinity
                        : 500,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: colorScheme.error.withOpacity(0.2),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline_rounded,
                          color: colorScheme.error,
                          size: ResponsiveHelper.isMobile(context) ? 40 : 48),
                      const SizedBox(height: 12),
                      Text(
                        'Unable to load dashboard',
                        style: TextStyle(
                          fontSize:
                          ResponsiveHelper.isMobile(context) ? 14 : 16,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ErrorMessages.toUserMessage(state.msg),
                        style: TextStyle(
                          color: colorScheme.onSurface.withOpacity(0.85),
                          fontSize:
                          ResponsiveHelper.isMobile(context) ? 13 : 14,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _refreshData,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        ProfileWrapper? profile;
        List<Map<String, dynamic>> courses = [];

        if (state is DashboardLoaded) {
          profile = ProfileWrapper(state.profile);
          courses = List<Map<String, dynamic>>.from(state.courses);
        } else if (_cachedProfile != null && _cachedCourses != null) {
          profile = ProfileWrapper(_cachedProfile);
          courses = _cachedCourses!;
        }

        if (profile == null) {
          if (_isOfflineMode) {
            return Scaffold(
              body: AnimatedGradientBackground(
                colors: AppColors.animatedGradientColors,
                child: Center(
                  child: Padding(
                    padding: ResponsiveHelper.getPadding(context),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wifi_off_rounded,
                            color: colorScheme.error, size: 48),
                        const SizedBox(height: 16),
                        Text(
                          ErrorMessages.noConnection,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: _refreshData,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          return Scaffold(
            body: AnimatedGradientBackground(
              colors: AppColors.animatedGradientColors,
              child: Center(
                child: LoadingAnimation(
                  size: ResponsiveHelper.isMobile(context) ? 40 : 50,
                  color: colorScheme.primary,
                ),
              ),
            ),
          );
        }

        final hasSearch = _searchQuery?.isNotEmpty ?? false;
        final query = (_searchQuery ?? '').toLowerCase();
        final List<Map<String, dynamic>> filteredCourses = hasSearch
            ? courses.where((course) {
          final courseTitle = course['lecturecourseoffering']?['course']
          ?['coursename']
              ?.toString()
              .toLowerCase() ??
              '';
          return courseTitle.contains(query);
        }).toList()
            : courses;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {},
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: _buildResponsiveAppBar(context, theme, colorScheme, isDark),
            body: RefreshIndicator(
              onRefresh: _refreshData,
              color: isDark ? AppColors.primaryBlue : colorScheme.primary,
              child: AnimatedGradientBackground(
                colors: AppColors.animatedGradientColors,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: ResponsiveHelper.getContentWidth(context),
                        ),
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: ResponsiveHelper.getPadding(context),
                          child: _buildResponsiveContent(
                            context,
                            profile!,
                            filteredCourses,
                            // Pass ALL courses (not filtered) for credit hours
                            // so the total doesn't change when searching.
                            courses,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildResponsiveAppBar(
      BuildContext context,
      ThemeData theme,
      ColorScheme colorScheme,
      bool isDark,
      ) {
    final isMobile = ResponsiveHelper.isMobile(context);

    return AppBar(
      backgroundColor: isDark ? Colors.transparent : null,
      elevation: 0,
      surfaceTintColor: isDark ? Colors.transparent : null,
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          Container(
            padding: EdgeInsets.all(isMobile ? 6 : 8),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(12),
              boxShadow: isDark
                  ? [
                BoxShadow(
                  color: AppColors.primaryBlue.withOpacity(0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ]
                  : null,
            ),
            child: Icon(Icons.dashboard_rounded,
                color: Colors.white, size: isMobile ? 20 : 24),
          ),
          SizedBox(width: isMobile ? 8 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Dashboard",
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: isMobile ? 18 : null,
                    color: isDark ? AppColors.textPrimaryDark : null,
                  ),
                ),
                if (_studentName != null)
                  Text(
                    "Welcome, $_studentName!",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppColors.textMutedDark
                          : colorScheme.onSurface.withOpacity(0.7),
                      fontSize: isMobile ? 11 : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        const ThemeToggleButton(),
        IconButton(
          icon: Container(
            padding: EdgeInsets.all(isMobile ? 6 : 8),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryBlue
                      .withOpacity(isDark ? 0.35 : 0.3),
                  blurRadius: isDark ? 10 : 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(Icons.search_rounded,
                color: Colors.white, size: isMobile ? 18 : 20),
          ),
          onPressed: () {
            showModalBottomSheet(
              context: context,
              backgroundColor: Colors.transparent,
              isScrollControlled: true,
              builder: (context) => _buildSearchSheet(context, isDark),
            );
          },
          tooltip: 'Search',
        ),
        LogoutButton(showAsIcon: true),
      ],
    );
  }

  static const double _sectionSpacing = 28.0;
  static const double _blockSpacing = 14.0;
  static const double _titleToContent = 12.0;

  Widget _buildResponsiveContent(
      BuildContext context,
      ProfileWrapper profile,
      List<Map<String, dynamic>> filteredCourses,
      List<Map<String, dynamic>> allCourses,
      ) {
    final isDesktop = ResponsiveHelper.isDesktop(context);
    final isTablet = ResponsiveHelper.isTablet(context);
    final avgCurrent = _computeAverageCurrent(filteredCourses);
    final avgPredicted = _computeAveragePredicted(filteredCourses);

    // ── Credit hours: always computed from ALL courses (not filtered),
    //    so the total doesn't fluctuate while the student searches.
    final totalCreditHours = _computeTotalCreditHours(allCourses);

    final statsRow = DashboardStatsRow(
      coursesCount: filteredCourses.length,
      averageCurrent: avgCurrent,
      averagePredicted: avgPredicted,
      creditHours: totalCreditHours,
    );

    final performanceChart =
    DashboardPerformanceChart(courses: filteredCourses);
    final scoreChart = ScoreChart(
      courses: filteredCourses,
      onCourseTap: (course) => Navigator.push(
        context,
        AdvancedSlidePageRoute(
          page: CourseDetailsPageDashboard(course: course),
          direction: SlideDirection.right,
        ),
      ),
    );

    final overviewBlock = StaggeredAnimationList(
      staggerDuration: const Duration(milliseconds: 50),
      children: [
        ProfileCard(profile: profile, studentId: _studentId),
        const SizedBox(height: _blockSpacing),
        statsRow,
      ],
    );

    final performanceBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          title: "Performance",
          icon: Icons.insights_rounded,
        ),
        const SizedBox(height: _titleToContent),
        performanceChart,
        const SizedBox(height: _sectionSpacing),
        SectionTitle(
          title: "Course Overview",
          icon: Icons.trending_up_rounded,
        ),
        const SizedBox(height: _titleToContent),
        scoreChart,
      ],
    );

    final double topPadding = isDesktop ? 8 : (isTablet ? 8 : 6);
    final double bottomPadding = isDesktop ? 32 : (isTablet ? 28 : 24);
    final int staggerMs = isDesktop || isTablet ? 60 : 50;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildOfflineBanner(),
        SizedBox(height: topPadding),
        StaggeredAnimationList(
          staggerDuration: Duration(milliseconds: staggerMs),
          children: [
            overviewBlock,
            const SizedBox(height: _sectionSpacing),
            performanceBlock,
          ],
        ),
        SizedBox(height: bottomPadding),
      ],
    );
  }

  Widget _buildSearchSheet(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final isMobile = ResponsiveHelper.isMobile(context);

    return Container(
      padding: EdgeInsets.only(
        left: isMobile ? 16 : 20,
        right: isMobile ? 16 : 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(0.2),
            blurRadius: 30,
            offset: const Offset(0, -10),
            spreadRadius: 5,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 5,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Search',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.primaryBlue,
              fontSize: isMobile ? 20 : null,
            ),
          ),
          const SizedBox(height: 20),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth > 400) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Expanded(
                      child: _buildQuickAction(
                        context,
                        icon: Icons.search_rounded,
                        label: 'Courses',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            AdvancedSlidePageRoute(
                              page: const CourseSearchPage(),
                              direction: SlideDirection.right,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildQuickAction(
                        context,
                        icon: Icons.person_search_rounded,
                        label: 'Faculty',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            AdvancedSlidePageRoute(
                              page: const FacultySearchPage(),
                              direction: SlideDirection.right,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              } else {
                return Column(
                  children: [
                    _buildQuickAction(
                      context,
                      icon: Icons.search_rounded,
                      label: 'Courses',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          AdvancedSlidePageRoute(
                            page: const CourseSearchPage(),
                            direction: SlideDirection.right,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildQuickAction(
                      context,
                      icon: Icons.person_search_rounded,
                      label: 'Faculty',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          AdvancedSlidePageRoute(
                            page: const FacultySearchPage(),
                            direction: SlideDirection.right,
                          ),
                        );
                      },
                    ),
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildQuickAction(
      BuildContext context, {
        required IconData icon,
        required String label,
        required VoidCallback onTap,
      }) {
    final isMobile = ResponsiveHelper.isMobile(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 20 : 24,
          vertical: isMobile ? 14 : 16,
        ),
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.35),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: isMobile ? 24 : 28),
            SizedBox(height: isMobile ? 6 : 8),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: isMobile ? 13 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── CourseDetailsPageDashboard is unchanged below ──────────────────────────

class CourseDetailsPageDashboard extends StatelessWidget {
  final Map<String, dynamic> course;

  const CourseDetailsPageDashboard({
    super.key,
    required this.course,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final lectureCourseOffering =
    course['lecturecourseoffering'] as Map<String, dynamic>?;
    final courseData =
    lectureCourseOffering?['course'] as Map<String, dynamic>?;
    final evaluation = course['evaluation'] as Map<String, dynamic>?;
    final predictedFinal =
    course['predicted_course_percentage'] as double?;
    final predictedExamScore = course['predicted_exam_score'] as double?;
    final predictedExamMax = course['predicted_exam_max'] as double?;

    final courseName =
        courseData?['coursename']?.toString() ?? 'Unknown Course';
    final courseCode = courseData?['coursecode']?.toString() ?? 'N/A';
    final credits = courseData?['credithours'] as int? ?? 0;
    final semester =
        lectureCourseOffering?['semester']?.toString() ?? 'N/A';
    final year =
        lectureCourseOffering?['academicyear']?.toString() ?? 'N/A';
    final hasLabValue = courseData?['haslab']?.toString().toUpperCase();
    final hasLab = hasLabValue == 'YES';

    final letterGrade = evaluation?['lettergrade']?.toString();
    final midterm = evaluation?['midterm'] as num?;
    final yearwork = evaluation?['yearwork'] as num?;
    final labScore = evaluation?['labscore'] as num?;
    final finalExam = evaluation?['finalexam'] as num?;
    final attendance = evaluation?['attendance'] as num?;

    final currentDisplayPct = _currentDisplayPct(evaluation, hasLab);
    final currentLetter = letterGrade ??
        (currentDisplayPct != null
            ? totalToLetter(currentDisplayPct)
            : null);

    return Scaffold(
      body: AnimatedGradientBackground(
        colors: AppColors.animatedGradientColors,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 200,
              pinned: true,
              backgroundColor: Colors.transparent,
              elevation: 0,
              flexibleSpace: FlexibleSpaceBar(
                background: Container(
                  decoration:
                  BoxDecoration(gradient: AppColors.primaryGradient),
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.3),
                                width: 1,
                              ),
                            ),
                            child: Text(courseCode,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ),
                          const SizedBox(height: 12),
                          Text(courseName,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(Icons.calendar_today_rounded,
                                  color: Colors.white.withOpacity(0.9),
                                  size: 16),
                              const SizedBox(width: 6),
                              Text('$semester $year',
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.9),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500)),
                              const SizedBox(width: 16),
                              Icon(Icons.school_rounded,
                                  color: Colors.white.withOpacity(0.9),
                                  size: 16),
                              const SizedBox(width: 6),
                              Text('$credits Credits',
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.9),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500)),
                              if (hasLab) ...[
                                const SizedBox(width: 16),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppColors.secondaryOrange,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text('Lab',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              leading: IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.arrow_back_rounded,
                      color: Colors.white),
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildOverallGradeCard(
                      courseName: courseName,
                      totalGrade: currentDisplayPct,
                      letterGrade: currentLetter,
                      predictedCoursePct: predictedFinal,
                      predictedExamScore: predictedExamScore,
                      predictedExamMax: predictedExamMax,
                    ),
                    const SizedBox(height: 24),
                    if (evaluation != null) ...[
                      _buildSectionTitle(context, 'Grade Breakdown',
                          Icons.pie_chart_rounded, isDark),
                      const SizedBox(height: 16),
                      _buildGradeComponent(
                          context,
                          'Midterm Exam',
                          midterm,
                          Icons.edit_note_rounded,
                          AppColors.primaryBlue,
                          isDark),
                      const SizedBox(height: 12),
                      _buildGradeComponent(
                        context,
                        'Year Work',
                        yearwork,
                        Icons.assignment_rounded,
                        AppColors.successScore,
                        isDark,
                      ),
                      const SizedBox(height: 12),
                      if (hasLab && labScore != null)
                        _buildGradeComponent(
                          context,
                          'Lab Score',
                          labScore,
                          Icons.science_rounded,
                          AppColors.secondaryBlue,
                          isDark,
                        ),
                      if (hasLab && labScore != null)
                        const SizedBox(height: 12),
                      if (finalExam != null)
                        _buildGradeComponent(
                          context,
                          'Final Exam',
                          finalExam,
                          Icons.school_rounded,
                          AppColors.primaryBlueDark,
                          isDark,
                        ),
                      const SizedBox(height: 12),
                      _buildGradeComponent(
                          context,
                          'Attendance',
                          attendance,
                          Icons.event_available_rounded,
                          AppColors.accentCyan,
                          isDark),
                      if (predictedExamScore != null &&
                          predictedExamMax != null) ...[
                        const SizedBox(height: 12),
                        _buildGradeComponent(
                          context,
                          'Predicted Final Exam',
                          predictedExamScore,
                          Icons.auto_awesome_rounded,
                          AppColors.secondaryOrange,
                          isDark,
                          customMaxScore: predictedExamMax,
                        ),
                      ],
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.bgSurfaceElevated
                              : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isDark
                                ? AppColors.borderDarkBlue
                                : AppColors.primaryBlue.withOpacity(0.12),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? Colors.black.withOpacity(0.3)
                                  : AppColors.primaryBlue.withOpacity(0.06),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.pending_actions_rounded,
                                size: 44,
                                color: isDark
                                    ? AppColors.textMutedDark
                                    : AppColors.tertiaryLightGray,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'No grades available yet',
                                style: TextStyle(
                                  color: isDark
                                      ? AppColors.textPrimaryDark
                                      : AppColors.tertiaryBlack,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Grades will appear here once posted',
                                style: TextStyle(
                                  color: isDark
                                      ? AppColors.textMutedDark
                                      : AppColors.textSecondary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (predictedFinal != null) ...[
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.bgSurfaceElevated
                              : Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isDark
                                ? AppColors.borderDarkBlue
                                : AppColors.primaryBlue.withOpacity(0.2),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryBlue
                                  .withOpacity(isDark ? 0.12 : 0.1),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                gradient: AppColors.predictedBadgeGradient,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primaryBlue
                                        .withOpacity(0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(Icons.auto_awesome_rounded,
                                  color: Colors.white, size: 24),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'AI Prediction',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? AppColors.textCodeDark
                                          : AppColors.primaryBlueDark,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Based on your current performance, your final course grade is predicted to be ${predictedFinal.toStringAsFixed(1)}%.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? AppColors.textMutedDark
                                          : AppColors.textSecondary,
                                      fontWeight: FontWeight.w500,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverallGradeCard({
    required String courseName,
    required num? totalGrade,
    required String? letterGrade,
    required double? predictedCoursePct,
    required double? predictedExamScore,
    required double? predictedExamMax,
  }) {
    final hasPrediction = predictedCoursePct != null;
    final scoreForColor =
    hasPrediction ? predictedCoursePct.round() : totalGrade?.toInt();
    final hasScoreForColor = scoreForColor != null;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: hasScoreForColor
            ? _getGradientForScore(scoreForColor)
            : LinearGradient(
            colors: [Colors.grey.shade400, Colors.grey.shade500]),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: hasScoreForColor
                ? _getColorForScore(scoreForColor).withOpacity(0.4)
                : Colors.grey.withOpacity(0.4),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          const Text(
            'Current vs Predicted',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text('Current',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          totalGrade != null
                              ? totalGrade.toStringAsFixed(1)
                              : 'N/A',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              height: 1),
                        ),
                        if (totalGrade != null)
                          const Padding(
                            padding: EdgeInsets.only(left: 2),
                            child: Text('%',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (hasPrediction) ...[
                Container(
                    width: 1,
                    height: 44,
                    color: Colors.white.withOpacity(0.25)),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Text('Predicted Total',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(predictedCoursePct.toStringAsFixed(1),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  height: 1)),
                          const Padding(
                            padding: EdgeInsets.only(left: 2),
                            child: Text('%',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ),
                          const SizedBox(width: 8),
                          Text(totalToLetter(predictedCoursePct),
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (hasPrediction &&
              predictedExamScore != null &&
              predictedExamMax != null &&
              predictedExamMax > 0) ...[
            const SizedBox(height: 12),
            Text(
              'Predicted Final Exam: ${predictedExamScore.toStringAsFixed(1)} / ${predictedExamMax.toStringAsFixed(0)}',
              style: TextStyle(
                  color: Colors.white.withOpacity(0.9),
                  fontSize: 14,
                  fontWeight: FontWeight.w500),
            ),
          ],
          if (hasPrediction || letterGrade != null) ...[
            const SizedBox(height: 8),
            Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Grade: ${hasPrediction ? totalToLetter(predictedCoursePct) : letterGrade ?? ''}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ],
          if (totalGrade != null || predictedCoursePct != null) ...[
            const SizedBox(height: 16),
            Text('Progress',
                style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            _buildProgressBarLikeDashboard(
              current: totalGrade?.toDouble() ?? 0,
              predicted:
              predictedCoursePct ?? totalGrade?.toDouble() ?? 0,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProgressBarLikeDashboard({
    required double current,
    required double predicted,
  }) {
    final currentFactor = (current / 100.0).clamp(0.0, 1.0);
    final predictedFactor = (predicted / 100.0).clamp(0.0, 1.0);
    const double barHeight = 8;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: barHeight,
        child: LayoutBuilder(builder: (context, constraints) {
          final w = constraints.maxWidth;
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                width: w,
                height: barHeight,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.25),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              if (predicted > 0)
                Positioned(
                  left: 0,
                  child: Container(
                    width: w * predictedFactor,
                    height: barHeight,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              if (current > 0)
                Positioned(
                  left: 0,
                  child: Container(
                    width: w * currentFactor,
                    height: barHeight,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.95),
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.15),
                          blurRadius: 3,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildSectionTitle(
      BuildContext context, String title, IconData icon, bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 4,
          height: 24,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(2),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue
                    .withOpacity(isDark ? 0.45 : 0.28),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue
                    .withOpacity(isDark ? 0.45 : 0.28),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            height: 1.25,
            letterSpacing: -0.2,
            color: isDark
                ? AppColors.textPrimaryDark
                : AppColors.tertiaryBlack,
          ),
        ),
      ],
    );
  }

  Widget _buildGradeComponent(
      BuildContext context,
      String title,
      num? score,
      IconData icon,
      Color color,
      bool isDark, {
        double? customMaxScore,
        String? customScoreText,
        String? detailText,
      }) {
    final hasScore = score != null;
    final scoreValue = hasScore ? score.toDouble() : 0.0;

    double maxScore;
    String scoreText;
    switch (title) {
      case 'Midterm Exam':
        maxScore = 20.0;
        scoreText = '${scoreValue.toStringAsFixed(1)} out of 20';
        break;
      case 'Year Work':
        maxScore = 10.0;
        scoreText = '${scoreValue.toStringAsFixed(1)} out of 10';
        break;
      case 'Lab Score':
        maxScore = 10.0;
        scoreText = '${scoreValue.toStringAsFixed(1)} out of 10';
        break;
      case 'Final Exam':
        maxScore = 60.0;
        scoreText = '${scoreValue.toStringAsFixed(1)} out of 60';
        break;
      case 'Attendance':
        maxScore = 10.0;
        scoreText = '${scoreValue.toStringAsFixed(1)} out of 10';
        break;
      default:
        maxScore = 100.0;
        scoreText = '${scoreValue.toStringAsFixed(1)} out of 100';
    }
    if (customMaxScore != null) {
      maxScore = customMaxScore;
      if (customScoreText == null) {
        scoreText =
        '${scoreValue.toStringAsFixed(1)} out of ${maxScore.toStringAsFixed(1)}';
      }
    }
    if (customScoreText != null) scoreText = customScoreText;

    final cardBg = isDark ? AppColors.bgSurfaceElevated : Colors.white;
    final borderColor =
    isDark ? AppColors.borderDarkBlue : color.withOpacity(0.2);
    final titleColor =
    isDark ? AppColors.textPrimaryDark : AppColors.tertiaryBlack;
    final subtitleColor =
    isDark ? AppColors.textMutedDark : AppColors.textSecondary;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.4)
                : color.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
          if (isDark)
            BoxShadow(
                color: color.withOpacity(0.06),
                blurRadius: 12,
                offset: const Offset(0, 0)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: color.withOpacity(isDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: color.withOpacity(isDark ? 0.35 : 0.2),
                          width: 1,
                        ),
                      ),
                      child: Icon(icon, color: color, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(title,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: titleColor)),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  gradient: hasScore
                      ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, color.withOpacity(0.8)],
                  )
                      : LinearGradient(colors: [
                    AppColors.tertiaryLightGray,
                    AppColors.tertiaryGray,
                  ]),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: hasScore
                          ? color.withOpacity(0.35)
                          : AppColors.tertiaryGray.withOpacity(0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  hasScore ? scoreValue.toStringAsFixed(1) : 'N/A',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.2),
                ),
              ),
            ],
          ),
          if (hasScore) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: scoreValue / maxScore,
                minHeight: 10,
                backgroundColor: isDark
                    ? AppColors.textMutedDark.withOpacity(0.15)
                    : color.withOpacity(0.12),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
            const SizedBox(height: 8),
            Text(scoreText,
                style: TextStyle(
                    fontSize: 13,
                    color: subtitleColor,
                    fontWeight: FontWeight.w500)),
            if (detailText != null) ...[
              const SizedBox(height: 4),
              Text(detailText,
                  style: TextStyle(
                      fontSize: 12,
                      color: subtitleColor.withOpacity(0.9),
                      fontWeight: FontWeight.w400)),
            ],
          ],
        ],
      ),
    );
  }

  Color _getColorForScore(int score) {
    if (score >= 85) return Colors.green.shade600;
    if (score >= 70) return AppColors.primaryBlue;
    if (score >= 60) return AppColors.secondaryOrange;
    return AppColors.accentRed;
  }

  LinearGradient _getGradientForScore(int score) {
    if (score >= 85) {
      return LinearGradient(
          colors: [Colors.green.shade600, Colors.green.shade400]);
    }
    if (score >= 70) return AppColors.primaryGradient;
    if (score >= 60) return AppColors.secondaryGradient;
    return LinearGradient(
        colors: [AppColors.accentRed, AppColors.accentRed.withOpacity(0.8)]);
  }
}