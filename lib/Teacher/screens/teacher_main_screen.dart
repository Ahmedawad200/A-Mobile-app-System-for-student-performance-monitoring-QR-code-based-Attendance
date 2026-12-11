import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

import '../views/dashboard/teacher_dashboard_screen.dart';
import '../views/manual_attendance/manual_attendance_screen.dart';
import '../views/manual_grades/manual_grade_entry_screen.dart';
import '../views/past session screen.dart';
import '../views/students_list/students_list_screen.dart';
import 'teacher_profile_screen.dart';
import '../../../shared/utils/app_colors.dart';

class TeacherMainScreen extends StatefulWidget {
  final String facultyName;
  final String facultyEmail;
  final String facultyId;
  final String role;

  const TeacherMainScreen({
    super.key,
    required this.facultyName,
    required this.facultyEmail,
    required this.facultyId,
    required this.role,
  });

  @override
  State<TeacherMainScreen> createState() => _TeacherMainScreenState();
}

class _TeacherMainScreenState extends State<TeacherMainScreen> {
  static const String _tutorialDonePrefix = 'tutorial_done_teacher_';
  static const String _featureTourDonePrefix = 'tutorial_done_teacher_features_';
  int _currentIndex = 0;
  bool _requireProfileTutorial = false;
  bool _shouldRunFeatureTour = false;
  bool _featureTourStarted = false;
  bool _featureTourVisible = false;
  int _featureTourRetryCount = 0;
  static const Duration _coachFocusDuration = Duration(milliseconds: 420);
  static const Duration _coachUnfocusDuration = Duration(milliseconds: 260);
  static const Duration _coachPulseDuration = Duration(milliseconds: 720);
  static const Duration _coachMoveDuration = Duration(milliseconds: 180);
  final List<GlobalKey> _teacherNavKeys = List.generate(6, (_) => GlobalKey());
  final Map<int, Widget> _tabCache = {};

  @override
  void initState() {
    super.initState();
    _prepareTutorialState();
  }

  Future<void> _prepareTutorialState() async {
    final prefs = await SharedPreferences.getInstance();
    final done =
        prefs.getBool('$_tutorialDonePrefix${widget.facultyId}_${widget.role}') ??
            false;
    final featureDone = prefs
            .getBool(
                '$_featureTourDonePrefix${widget.facultyId}_${widget.role}') ??
        false;
    if (!mounted) return;
    setState(() {
      _requireProfileTutorial = !done;
      _shouldRunFeatureTour = !featureDone;
      if (_shouldRunFeatureTour) {
        _currentIndex = 0;
      } else if (_requireProfileTutorial) {
        _currentIndex = 5;
      }
    });
    _maybeStartTeacherFeatureTour();
  }

  void _maybeStartTeacherFeatureTour() {
    if (!mounted ||
        !_shouldRunFeatureTour ||
        _featureTourStarted) {
      return;
    }
    _featureTourStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) _startTeacherFeatureTour();
      });
    });
  }

  Future<void> _markTeacherFeatureTourDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      '$_featureTourDonePrefix${widget.facultyId}_${widget.role}',
      true,
    );
    if (mounted) {
      setState(() {
        _shouldRunFeatureTour = false;
        _currentIndex = 5; // After tutorial, move user to profile.
      });
    }
  }

  void _startTeacherFeatureTour() {
    if (_featureTourVisible) return;
    final allTargetsReady =
        _teacherNavKeys.every((k) => k.currentContext != null);
    if (!allTargetsReady) {
      _featureTourStarted = false;
      if (_featureTourRetryCount < 5) {
        _featureTourRetryCount++;
        Future.delayed(const Duration(milliseconds: 220), () {
          if (mounted) _maybeStartTeacherFeatureTour();
        });
      }
      return;
    }
    _featureTourRetryCount = 0;
    _featureTourVisible = true;

    final targets = <TargetFocus>[
      TargetFocus(
        identify: 'teacher_intro',
        targetPosition: TargetPosition(
          const Size(1, 1),
          Offset(MediaQuery.of(context).size.width / 2, 74),
        ),
        contents: [
          TargetContent(
            align: ContentAlign.bottom,
            child: _tourCard(
              'Welcome to ClassTrack',
              'This guided tour runs your main workflow in sequence.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'teacher_dashboard_tab',
        keyTarget: _teacherNavKeys[0],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 1/6 • Dashboard',
              'Overview of sessions, predictions, and today activity.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'teacher_attendance_tab',
        keyTarget: _teacherNavKeys[1],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 2/6 • Attendance',
              'Run attendance transactions for lectures/sections efficiently.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'teacher_grades_tab',
        keyTarget: _teacherNavKeys[2],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 3/6 • Grades',
              'Enter, validate, and submit grades with confidence.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'teacher_students_tab',
        keyTarget: _teacherNavKeys[3],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 4/6 • Students',
              'Track student lists and monitor academic status.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'teacher_records_tab',
        keyTarget: _teacherNavKeys[4],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 5/6 • Records',
              'View historical sessions and export attendance reports.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'teacher_profile_tab',
        keyTarget: _teacherNavKeys[5],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 6/6 • Profile',
              'Complete account setup, security, and notifications.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'teacher_finish',
        keyTarget: _teacherNavKeys[5],
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Final Step',
              'Continue from Profile to complete required onboarding actions.',
            ),
          ),
        ],
      ),
    ];

    TutorialCoachMark(
      targets: targets,
      colorShadow: Colors.black,
      opacityShadow: 0.62,
      hideSkip: false,
      disableBackButton: false,
      alignSkip: Alignment.bottomRight,
      textSkip: 'Skip',
      textStyleSkip: const TextStyle(
        color: Colors.white,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
      skipWidget: _buildSkipPill(),
      focusAnimationDuration: _coachFocusDuration,
      unFocusAnimationDuration: _coachUnfocusDuration,
      pulseAnimationDuration: _coachPulseDuration,
      pulseEnable: true,
      showSkipInLastTarget: false,
      imageFilter: ImageFilter.blur(sigmaX: 1.4, sigmaY: 1.4),
      beforeFocus: (target) async {
        if (!mounted) return;
        final id = '${target.identify}';
        if (id.contains('dashboard')) {
          setState(() => _currentIndex = 0);
        } else if (id.contains('attendance')) {
          setState(() => _currentIndex = 1);
        } else if (id.contains('grades')) {
          setState(() => _currentIndex = 2);
        } else if (id.contains('students')) {
          setState(() => _currentIndex = 3);
        } else if (id.contains('records')) {
          setState(() => _currentIndex = 4);
        } else if (id.contains('profile')) {
          setState(() => _currentIndex = 5);
        } else if (id.contains('finish')) {
          setState(() => _currentIndex = 5);
        }
        await Future<void>.delayed(_coachMoveDuration);
      },
      onFinish: () {
        _featureTourVisible = false;
        _markTeacherFeatureTourDone();
      },
      onSkip: () {
        // Skip acts as "next step" instead of closing the tour.
        return false;
      },
    ).show(context: context);
  }

  Widget _buildSkipPill() {
    return Container(
      margin: const EdgeInsets.only(right: 14, bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.42),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.35)),
      ),
      child: const Text(
        'Skip >',
        style: TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _tourCard(String title, String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.18)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: const TextStyle(
              color: Color(0xFF334155),
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  List<BottomNavigationBarItem> _buildNavItems() {
    final isTA = widget.role == 'teacher_assistant';
    return [
      const BottomNavigationBarItem(
        icon: Icon(Icons.dashboard_rounded),
        label: 'Dashboard',
      ),
      BottomNavigationBarItem(
        icon: const Icon(Icons.how_to_reg_rounded),
        label: isTA ? 'Attendance' : 'Attendance',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.grade_rounded),
        label: 'Grades',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.people_rounded),
        label: 'Students',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.history_edu_rounded),
        label: 'Records',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.person_rounded),
        label: 'Profile',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: _buildCurrentScreen(),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? colorScheme.surface : Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: SizedBox(
            height: 68,
            child: Row(
              children: _buildNavItems().asMap().entries.map((entry) {
                final index = entry.key;
                final item = entry.value;
                final isSelected = _currentIndex == index;

                return Expanded(
                  child: GestureDetector(
                    key: _teacherNavKeys[index],
                    onTap: () {
                      if (_featureTourVisible) return;
                      if (_requireProfileTutorial &&
                          !_shouldRunFeatureTour &&
                          index != 5) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Complete profile onboarding first.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }
                      if (index != _currentIndex) {
                        setState(() => _currentIndex = index);
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.primaryBlue.withOpacity(0.12)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: IconTheme(
                              data: IconThemeData(
                                color: isSelected
                                    ? AppColors.primaryBlue
                                    : (isDark
                                        ? Colors.grey[500]
                                        : Colors.grey[400]),
                                size: 22,
                              ),
                              child: item.icon,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label ?? '',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppColors.primaryBlue
                                  : (isDark
                                      ? Colors.grey[500]
                                      : Colors.grey[400]),
                            ),
                          ),
                          const SizedBox(height: 3),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            height: 4,
                            width: isSelected ? 4 : 0,
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlue,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentScreen() {
    if (_currentIndex == 5) {
      // Keep Profile live because tutorial flags can change dynamically.
      return TeacherProfileScreen(
        facultyName: widget.facultyName,
        facultyEmail: widget.facultyEmail,
        role: widget.role,
        facultyId: widget.facultyId,
        isVisibleForTutorial: _currentIndex == 5,
        requireFirstRunTutorial:
            _requireProfileTutorial && !_shouldRunFeatureTour,
        onFirstRunTutorialCompleted: () async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(
            '$_tutorialDonePrefix${widget.facultyId}_${widget.role}',
            true,
          );
          if (mounted) {
            setState(() => _requireProfileTutorial = false);
            _maybeStartTeacherFeatureTour();
          }
        },
      );
    }

    if (_tabCache.containsKey(_currentIndex)) {
      return _tabCache[_currentIndex]!;
    }

    late final Widget screen;
    switch (_currentIndex) {
      case 0:
        screen = TeacherDashboardScreen(
          facultyName: widget.facultyName,
          facultyId: widget.facultyId,
          role: widget.role,
        );
        break;
      case 1:
        screen = ManualAttendanceScreen(
          facultyId: widget.facultyId,
          role: widget.role,
        );
        break;
      case 2:
        screen = ManualGradeEntryScreen(
          facultyId: widget.facultyId,
          role: widget.role,
        );
        break;
      case 3:
        screen = StudentsListScreen(
          facultyId: widget.facultyId,
          role: widget.role,
        );
        break;
      case 4:
        screen = PastLecturesScreen(
          facultyId: widget.facultyId,
          facultyName: widget.facultyName,
          role: widget.role,
        );
        break;
      default:
        screen = TeacherDashboardScreen(
          facultyName: widget.facultyName,
          facultyId: widget.facultyId,
          role: widget.role,
        );
        break;
    }

    _tabCache[_currentIndex] = screen;
    return screen;
  }
}
