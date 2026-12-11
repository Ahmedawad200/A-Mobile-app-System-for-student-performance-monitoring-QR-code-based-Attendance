import 'package:flutter/material.dart';

import '../../Student/presentaion/screens/StudentView.dart';
import '../../Teacher/TeacherView.dart';
import '../../services/auth_service.dart';
import '../../shared/utils/app_colors.dart';
import '../../shared/widgets/skeleton/skeleton_screens.dart';
import 'welcome_screen.dart';
import 'onboarding_screen.dart';

/// Decides which first screen to show based on authentication state and role.
class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _isLoading = true;
  bool _isLoggedIn = false;
  bool _hasSeenOnboarding = false;
  Map<String, String?> _userData = {};

  @override
  void initState() {
    super.initState();
    _checkInitialState();
  }

  Future<void> _checkInitialState() async {
    final results = await Future.wait([
      AuthService.isLoggedIn(),
      AuthService.hasSeenOnboarding(),
    ]);
    final isLoggedIn = results[0];
    final hasSeenOnboarding = results[1];

    if (!mounted) return;

    if (isLoggedIn) {
      final userData = await AuthService.getLoginData();
      if (!mounted) return;
      setState(() {
        _isLoggedIn = true;
        _hasSeenOnboarding = true;
        _userData = userData;
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoggedIn = false;
      _hasSeenOnboarding = hasSeenOnboarding;
      _isLoading = false;
    });

    // If we would show onboarding, re-check once after a short delay (e.g. app
    // was recreated after login+biometric before storage was visible).
    if (hasSeenOnboarding) return; // would show WelcomeScreen, no retry needed
    await Future.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    final retryLoggedIn = await AuthService.isLoggedIn();
    if (retryLoggedIn) {
      final userData = await AuthService.getLoginData();
      if (!mounted) return;
      setState(() {
        _isLoggedIn = true;
        _hasSeenOnboarding = true;
        _userData = userData;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: AppColors.animatedGradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: ShimmerSkeleton(
            child: const SkeletonAuth(),
          ),
        ),
      );
    }

    if (_isLoggedIn) {
      final role = _userData['role'] ?? '';
      final userName = _userData['userName'] ?? '';
      final email = _userData['email'] ?? '';

      if (role == 'student') {
        return const StudentView();
      } else if (role == 'faculty' || role == 'teacher_assistant') {
        final facultyId = _userData['facultyId'] ??
            _userData['taId'] ??
            _userData['userId'] ??
            '';
        return TeacherView(
          facultyName: userName,
          facultyEmail: email,
          facultyId: facultyId,
          role: role,
        );
      }
    }

    if (!_hasSeenOnboarding) {
      return const OnboardingScreen();
    }

    return const WelcomeScreen();
  }
}
