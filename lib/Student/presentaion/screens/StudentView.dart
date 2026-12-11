// lib/presentation/views/student_view.dart

import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

import 'dashboard_page.dart';
import 'GpaCalcView.dart';
import 'ProfilePage.dart';
import 'view_attendance.dart';
import '../../../face recognition_  my version/verify_then_scan_screen.dart';

import '../blocs/DashboardCubit/DashboardCubit.dart';
import '../blocs/SearchCuit.dart';
import '../../../services/auth_service.dart';
import '../../../shared/utils/student_utils.dart';
import '../../../shared/widgets/curved_bottom_nav_with_fab.dart';
import '../../../shared/widgets/loading_animation.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../helpers/supabase_remote_data_source.dart';

class StudentView extends StatefulWidget {
  const StudentView({super.key});

  @override
  State<StudentView> createState() => _StudentViewState();
}

class _StudentViewState extends State<StudentView> {
  static const String _tutorialDonePrefix = 'tutorial_done_student_';
  static const String _featureTourDonePrefix = 'tutorial_done_student_features_';
  String? _studentId;
  bool _isLoading = true;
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

  final List<Widget> _pages = [];
  final List<GlobalKey> _studentNavKeys =
      List.generate(4, (_) => GlobalKey());
  final GlobalKey _studentFabKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadStudentData();
  }

  Future<void> _loadStudentData() async {
    try {
      final loginData = await AuthService.getLoginData();
      final email = (loginData['email'] ?? '');
      final savedStudentId = loginData['studentId'];
      // Determine studentId
      if (savedStudentId != null && savedStudentId.isNotEmpty) {
        _studentId = savedStudentId;
      } else if (email.isNotEmpty) {
        _studentId = StudentUtils.getStudentIdFromEmail(email);
      }

      // Fetch fullname from Supabase
      if (_studentId != null && _studentId!.isNotEmpty) {
        try {
          final remote = SupabaseRemoteDataSource();
          await remote.getStudentById(_studentId!);
        } catch (_) {
          // Ignore profile name failures here; ID is enough for this screen.
        }
      }

      if (_studentId != null && _studentId!.isNotEmpty && mounted) {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted) return;
        final tutorialDone =
            prefs.getBool('$_tutorialDonePrefix${_studentId!}') ?? false;
        final featureTourDone =
            prefs.getBool('$_featureTourDonePrefix${_studentId!}') ?? false;
        _requireProfileTutorial = !tutorialDone;
        _shouldRunFeatureTour = !featureTourDone;
        if (_shouldRunFeatureTour) {
          _currentIndex = 0;
        } else if (_requireProfileTutorial) {
          _currentIndex = 3;
        }

        // Set studentId in StudentSearchCubit if available
        try {
          final searchCubit = context.read<StudentSearchCubit>();
          searchCubit.setStudentId(_studentId!);
        } catch (_) {}

        // Request dashboard data if DashboardCubit exists
        try {
          context.read<DashboardCubit>().loadDashboard(_studentId!);
        } catch (_) {}

        // Initialize pages
        _pages.clear();
        _pages.addAll([
          const DashboardPage(),
          const AttendanceHistoryScreen(),
          const GpaCalcView(),
          ProfilePage(
            studentId: _studentId!,
            requireFirstRunTutorial:
                _requireProfileTutorial && !_shouldRunFeatureTour,
            isVisibleForTutorial: _currentIndex == 3,
            onFirstRunTutorialCompleted: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('$_tutorialDonePrefix${_studentId!}', true);
              if (mounted) {
                setState(() => _requireProfileTutorial = false);
                _maybeStartStudentFeatureTour();
              }
            },
          ),
        ]);
        _maybeStartStudentFeatureTour();
      }
    } catch (e, st) {
      debugPrint('Error loading student data: $e\n$st');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _onNavTapped(int index) {
    if (_featureTourVisible) return;
    if (_requireProfileTutorial && !_shouldRunFeatureTour && index != 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Complete profile onboarding first.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (index == 3 && _studentId != null && _studentId!.isNotEmpty) {
      // Rebuild profile tab so it always reflects latest dashboard template choice.
      _pages[3] = ProfilePage(
        key: ValueKey('profile_${DateTime.now().millisecondsSinceEpoch}'),
        studentId: _studentId!,
        isVisibleForTutorial: true,
        requireFirstRunTutorial:
            _requireProfileTutorial && !_shouldRunFeatureTour,
        onFirstRunTutorialCompleted: () async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('$_tutorialDonePrefix${_studentId!}', true);
          if (mounted) {
            setState(() => _requireProfileTutorial = false);
          }
        },
      );
    }
    setState(() {
      _currentIndex = index;
    });
  }

  void _maybeStartStudentFeatureTour() {
    if (!mounted ||
        _studentId == null ||
        !_shouldRunFeatureTour ||
        _featureTourStarted) {
      return;
    }
    _featureTourStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) _startStudentFeatureTour();
      });
    });
  }

  Future<void> _markStudentFeatureTourDone() async {
    if (_studentId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_featureTourDonePrefix${_studentId!}', true);
    if (mounted) {
      setState(() {
        _shouldRunFeatureTour = false;
        _currentIndex = 3; // After tutorial, move user to profile.
      });
    }
  }

  void _startStudentFeatureTour() {
    if (_featureTourVisible) return;
    final allTargetsReady = [
      ..._studentNavKeys,
      _studentFabKey,
    ].every((k) => k.currentContext != null);
    if (!allTargetsReady) {
      _featureTourStarted = false;
      if (_featureTourRetryCount < 5) {
        _featureTourRetryCount++;
        Future.delayed(const Duration(milliseconds: 220), () {
          if (mounted) _maybeStartStudentFeatureTour();
        });
      }
      return;
    }
    _featureTourRetryCount = 0;
    _featureTourVisible = true;

    final targets = <TargetFocus>[
      TargetFocus(
        identify: 'student_dashboard_tab',
        keyTarget: _studentNavKeys[0],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 1/5 • Dashboard',
              'Track performance, predictions, and your academic overview.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'student_attendance_tab',
        keyTarget: _studentNavKeys[1],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 2/5 • Attendance',
              'Review attendance history per course and stay on track.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'student_gpa_tab',
        keyTarget: _studentNavKeys[2],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 3/5 • GPA Calculator',
              'Manage semesters, estimate GPA, and monitor progress.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'student_profile_tab',
        keyTarget: _studentNavKeys[3],
        enableOverlayTab: true,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            child: _tourCard(
              'Step 4/5 • Profile',
              'Manage account, security, and onboarding requirements.',
            ),
          ),
        ],
      ),
      TargetFocus(
        identify: 'student_qr_fab',
        keyTarget: _studentFabKey,
        enableOverlayTab: true,
        shape: ShapeLightFocus.Circle,
        contents: [
          // FAB sits on the bottom edge: ContentAlign.bottom places the card
          // below the target (off-screen). Use top so the bubble appears above the FAB.
          TargetContent(
            align: ContentAlign.top,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: _tourCard(
              'Step 5/5 • QR Attendance',
              'Start attendance transaction with face verification and QR scan.',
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
        final id = '${target.identify}';
        if (!mounted) return;
        if (id.contains('dashboard')) {
          setState(() => _currentIndex = 0);
        } else if (id.contains('attendance')) {
          setState(() => _currentIndex = 1);
        } else if (id.contains('gpa')) {
          setState(() => _currentIndex = 2);
        } else if (id.contains('profile')) {
          setState(() => _currentIndex = 3);
        } else if (id.contains('qr')) {
          setState(() => _currentIndex = 3);
        }
        await Future<void>.delayed(_coachMoveDuration);
      },
      onFinish: () {
        _featureTourVisible = false;
        _markStudentFeatureTourDone();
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

  // void _openQRScanner() {
  //   if (_studentId == null || _studentId!.isEmpty) {
  //     ScaffoldMessenger.of(context).showSnackBar(
  //       const SnackBar(content: Text('Student ID not available.')),
  //     );
  //     return;
  //   }
  //
  //   _isOnline().then((online) {
  //     if (!mounted) return;
  //
  //     if (online) {
  //       // ── Online flow ──────────────────────────────────────────────────
  //       Navigator.push(
  //         context,
  //         MaterialPageRoute(
  //           builder: (_) => FaceVerificationScreen(
  //             studentName: _studentId!,
  //             onVerified: () async {
  //               Navigator.of(context).pop();
  //               await Future.delayed(const Duration(milliseconds: 800));
  //               if (!context.mounted) return;
  //               Navigator.push(
  //                 context,
  //                 MaterialPageRoute(
  //                   builder: (_) => ScanQRScreen(studentId: _studentId!),
  //                 ),
  //               );
  //             },
  //           ),
  //         ),
  //       );
  //     } else {
  //       // ── Offline flow ─────────────────────────────────────────────────
  //       Navigator.push(
  //         context,
  //         MaterialPageRoute(
  //           builder: (_) => OfflineFaceAttendanceScreen(
  //             studentId: _studentId!,
  //             onAttendanceRecorded: () {
  //               if (!mounted) return;
  //               ScaffoldMessenger.of(context).showSnackBar(
  //                 const SnackBar(
  //                   content: Text('Attendance saved! Will sync when online.'),
  //                   backgroundColor: Colors.orange,
  //                   behavior: SnackBarBehavior.floating,
  //                 ),
  //               );
  //             },
  //           ),
  //         ),
  //       );
  //     }
  //   });
  // }

  void _openQRScanner() {
    if (_studentId == null || _studentId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Student ID not available.')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VerifyBeforeScanScreen(studentId: _studentId!),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Center(
          child: LoadingAnimation(
            color: AppColors.primaryBlue,
            size: 50,
          ),
        ),
      );
    }

    if (_studentId == null || _studentId!.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Student View')),
        body: const Center(
          child: Text('Unable to determine student ID. Please login again.'),
        ),
      );
    }

    if (_pages.isEmpty) {
      return Scaffold(
        body: Center(
          child: LoadingAnimation(
            color: AppColors.primaryBlue,
            size: 50,
          ),
        ),
      );
    }

    _pages[3] = ProfilePage(
      key: ValueKey('profile_tab_${_currentIndex}_${_requireProfileTutorial}_${_studentId ?? ''}'),
      studentId: _studentId!,
      isVisibleForTutorial: _currentIndex == 3,
      requireFirstRunTutorial:
          _requireProfileTutorial && !_shouldRunFeatureTour,
      onFirstRunTutorialCompleted: () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('$_tutorialDonePrefix${_studentId!}', true);
        if (mounted) {
          setState(() => _requireProfileTutorial = false);
        }
      },
    );

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: CurvedBottomNavWithFAB(
        currentIndex: _currentIndex,
        onTap: _onNavTapped,
        navItemKeys: _studentNavKeys,
        fabKey: _studentFabKey,
        items: const [
          NavBarItem(icon: Icons.dashboard_rounded, label: 'Dashboard'),
          NavBarItem(icon: Icons.event_available_rounded, label: 'Attendance'),
          NavBarItem(icon: Icons.calculate_rounded, label: 'GPA Calc'),
          NavBarItem(icon: Icons.person_rounded, label: 'Profile'),
        ],
        onFABPressed: _openQRScanner,
        fabIcon: Icons.qr_code_scanner_rounded,
        fabTooltip: 'Scan QR Code for Attendance',
      ),
    );
  }
}





//wiki