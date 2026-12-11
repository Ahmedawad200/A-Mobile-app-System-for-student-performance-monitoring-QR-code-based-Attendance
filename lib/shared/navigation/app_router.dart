import 'package:flutter/material.dart';

import '../../auth/screens/forgot_password_screen.dart';
import '../../auth/screens/login_screen.dart';
import '../../auth/screens/onboarding_screen.dart';
import '../../auth/screens/welcome_screen.dart';
import '../utils/page_transitions.dart';

class AppRouter {
  const AppRouter._();

  /// Named route paths. Use with [Navigator.pushNamed] or deep links.
  static const String routeHome = '/';
  static const String routeWelcome = '/welcome';
  static const String routeLogin = '/login';
  static const String routeForgotPassword = '/forgot-password';
  static const String routeOnboarding = '/onboarding';

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    return SlidePageRoute(
      page: _getPageForRoute(settings.name ?? routeHome, settings.arguments),
      direction: SlideDirection.right,
    );
  }

  static Widget _getPageForRoute(String route, [Object? arguments]) {
    switch (route) {
      case routeWelcome:
      case routeHome:
        return const WelcomeScreen();
      case routeLogin:
        final args = arguments is Map<String, String> ? arguments : null;
        return LoginScreen(
          role: args?['role'] ?? 'student',
          roleName: args?['roleName'] ?? 'Student',
        );
      case routeForgotPassword:
        final args = arguments is Map<String, String> ? arguments : null;
        return ForgotPasswordScreen(
          role: args?['role'] ?? 'student',
          roleName: args?['roleName'] ?? 'Student',
        );
      case routeOnboarding:
        return const OnboardingScreen();
      default:
        return const WelcomeScreen();
    }
  }
}
