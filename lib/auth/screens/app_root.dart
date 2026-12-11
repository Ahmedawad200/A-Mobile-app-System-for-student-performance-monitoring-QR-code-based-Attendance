import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../Student/presentaion/screens/StudentView.dart';
import '../../Teacher/TeacherView.dart';
import '../../shared/utils/app_colors.dart';
import 'auth_wrapper.dart';
import '../state/app_auth_state.dart';

/// Root screen that decides what to show based on [AppAuthState].
/// - Loading: show loading UI.
/// - Logged in: show StudentView or TeacherView from state (no storage read).
/// - Not logged in: show AuthWrapper (onboarding or welcome).
/// This avoids any race after login+biometric: we update state and pop to root.
class AppRoot extends StatelessWidget {
  const AppRoot({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppAuthState>(
      builder: (context, auth, _) {
        if (auth.loading) {
          return _LoadingScreen();
        }
        if (auth.isLoggedIn && auth.userData.isNotEmpty) {
          final role = auth.userData['role'] ?? '';
          final userName = auth.userData['userName'] ?? '';
          final email = auth.userData['email'] ?? '';
          final facultyId = auth.userData['facultyId'] ??
              auth.userData['taId'] ??
              auth.userData['userId'] ??
              '';
          if (role == 'student') {
            return const StudentView();
          }
          if (role == 'faculty' || role == 'teacher_assistant') {
            return TeacherView(
              facultyName: userName,
              facultyEmail: email,
              facultyId: facultyId,
              role: role,
            );
          }
        }
        // If we show AuthWrapper but storage has a session (e.g. right after login
        // before state propagated), re-sync once so user goes to home.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          auth.applyStoredSessionIfLoggedIn();
        });
        return const AuthWrapper();
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.animatedGradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryBlue.withOpacity(0.2),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: CircularProgressIndicator(
                  color: AppColors.primaryBlue,
                  strokeWidth: 3,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Loading...',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.tertiaryBlack,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
