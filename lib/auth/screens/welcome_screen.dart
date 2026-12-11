import 'package:flutter/material.dart';
import 'login_screen.dart';
import '../../shared/utils/page_transitions.dart';
import '../../shared/widgets/theme_toggle_button.dart';
import '../../shared/widgets/modern_logo_widget.dart';
import '../../shared/utils/app_colors.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  // Controllers
  late AnimationController _heroController;
  late AnimationController _sheetController;
  late AnimationController _staggerController;
  late AnimationController _pulseController;

  // Hero animations
  late Animation<double> _logoFade;
  late Animation<double> _logoScale;
  late Animation<double> _textFade;
  late Animation<Offset> _textSlide;

  // Sheet animations
  late Animation<double> _sheetFade;
  late Animation<Offset> _sheetSlide;

  // Pill / feature badge animations
  late Animation<double> _pillsFade;

  // Pulse ring on logo
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();

    _heroController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    _sheetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _staggerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    // Hero
    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );
    _logoScale = Tween<double>(begin: 0.75, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
      ),
    );
    _textFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.35, 0.9, curve: Curves.easeOut),
      ),
    );
    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.35, 0.9, curve: Curves.easeOutCubic),
      ),
    );
    _pillsFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
      ),
    );

    // Sheet
    _sheetFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _sheetController, curve: Curves.easeOut),
    );
    _sheetSlide = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _sheetController, curve: Curves.easeOutCubic),
    );

    // Pulse
    _pulse = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Sequence
    _heroController.forward();
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _sheetController.forward();
    });
    Future.delayed(const Duration(milliseconds: 550), () {
      if (mounted) _staggerController.forward();
    });
  }

  @override
  void dispose() {
    _heroController.dispose();
    _sheetController.dispose();
    _staggerController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  // ─── Navigation ────────────────────────────────────────────────────────────

  void _navigateToLogin(String role, String roleName) {
    Navigator.push(
      context,
      AdvancedSlidePageRoute(
        page: LoginScreen(role: role, roleName: roleName),
        direction: SlideDirection.right,
      ),
    );
  }

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;

    // Hero section takes ~55% of screen, sheet the rest
    final heroHeight = size.height * 0.52;

    return Scaffold(
      backgroundColor: AppColors.primaryBlue,
      body: Stack(
        children: [
          // ── Dark navy hero background ──────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight + 40,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF0A2463),
                    AppColors.primaryBlue,
                    const Color(0xFF1565C0),
                  ],
                ),
              ),
            ),
          ),

          // ── Decorative circles in background ──────────────────────────────
          Positioned(
            top: -60,
            right: -60,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) => Transform.scale(
                scale: _pulse.value,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.06),
                      width: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -20,
            right: -20,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(0.08),
                  width: 1,
                ),
              ),
            ),
          ),
          Positioned(
            bottom: size.height * 0.42,
            left: -40,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(0.05),
                  width: 1,
                ),
              ),
            ),
          ),

          // ── Theme toggle ───────────────────────────────────────────────────
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, right: 16),
                child: const ThemeToggleButton(),
              ),
            ),
          ),

          // ── Hero content ───────────────────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 24 : 40,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 16),

                    // Logo with concentric rings
                    FadeTransition(
                      opacity: _logoFade,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Outer ring
                            AnimatedBuilder(
                              animation: _pulse,
                              builder: (_, __) => Transform.scale(
                                scale: _pulse.value,
                                child: Container(
                                  width: isMobile ? 110 : 130,
                                  height: isMobile ? 110 : 130,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.1),
                                      width: 1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Middle ring
                            Container(
                              width: isMobile ? 88 : 104,
                              height: isMobile ? 88 : 104,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.15),
                                  width: 1,
                                ),
                              ),
                            ),
                            // Logo circle
                            Container(
                              width: isMobile ? 70 : 84,
                              height: isMobile ? 70 : 84,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.2),
                                    blurRadius: 24,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: ModernLogoWidget(
                                  height: isMobile ? 50 : 60,
                                  showBackground: false,
                                  scaleAnimation: _logoScale,
                                ),
                              ),
                            ),
                            // QR badge — top right of logo
                            Positioned(
                              top: 0,
                              right: isMobile ? 8 : 12,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0.0, end: 1.0),
                                duration: const Duration(milliseconds: 1200),
                                curve: Curves.elasticOut,
                                builder: (context, v, _) {
                                  return Transform.scale(
                                    scale: v.clamp(0.0, 1.2),
                                    child: Opacity(
                                      opacity: v.clamp(0.0, 1.0),
                                      child: Container(
                                        padding: EdgeInsets.all(
                                            isMobile ? 7 : 9),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withOpacity(0.18),
                                          borderRadius:
                                          BorderRadius.circular(10),
                                          border: Border.all(
                                            color: Colors.white
                                                .withOpacity(0.3),
                                            width: 1,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.qr_code_2_rounded,
                                          size: isMobile ? 18 : 22,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: isMobile ? 20 : 28),

                    // University label + App name
                    FadeTransition(
                      opacity: _textFade,
                      child: SlideTransition(
                        position: _textSlide,
                        child: Column(
                          children: [
                            Text(
                              'MODERN UNIVERSITY FOR TECHNOLOGY & INFORMATION',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.5),
                                fontSize: isMobile ? 9 : 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: isMobile ? 6 : 8),
                            ShaderMask(
                              shaderCallback: (bounds) =>
                                  const LinearGradient(
                                    colors: [Colors.white, Color(0xFFB3D4FF)],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  ).createShader(
                                    Rect.fromLTWH(
                                        0, 0, bounds.width, bounds.height),
                                  ),
                              child: Text(
                                'ClassTrack',
                                style: TextStyle(
                                  fontSize: isMobile ? 32 : 40,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -1,
                                  height: 1.0,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            SizedBox(height: isMobile ? 6 : 10),
                            Text(
                              'Smart QR attendance & performance system',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.5),
                                fontSize: isMobile ? 11 : 13,
                                height: 1.4,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: isMobile ? 20 : 28),

                    // Feature pills
                    FadeTransition(
                      opacity: _pillsFade,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _featurePill(
                              Icons.qr_code_rounded, 'QR Scan', isMobile),
                          const SizedBox(width: 8),
                          _featurePill(Icons.event_available_rounded,
                              'Attendance', isMobile),
                          const SizedBox(width: 8),
                          _featurePill(
                              Icons.grade_rounded, 'Grades', isMobile),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Bottom sheet ───────────────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: FadeTransition(
              opacity: _sheetFade,
              child: SlideTransition(
                position: _sheetSlide,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: isMobile ? double.infinity : 500,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? colorScheme.surface
                        : Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.18),
                        blurRadius: 40,
                        offset: const Offset(0, -8),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isMobile ? 20 : 32,
                        20,
                        isMobile ? 20 : 32,
                        isMobile ? 20 : 28,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Handle bar
                          Container(
                            width: 36,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 18),
                            decoration: BoxDecoration(
                              color: colorScheme.onSurface.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),

                          // Section label
                          Text(
                            'SIGN IN AS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface.withOpacity(0.4),
                              letterSpacing: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Student — full width primary card
                          _buildStudentCard(
                              context, colorScheme, theme, isMobile),
                          const SizedBox(height: 10),

                          // Faculty + TA — side by side
                          Row(
                            children: [
                              Expanded(
                                child: _buildSecondaryRoleCard(
                                  context: context,
                                  colorScheme: colorScheme,
                                  theme: theme,
                                  label: 'Faculty',
                                  subtitle: 'Courses & reports',
                                  icon: Icons.person_rounded,
                                  role: 'faculty',
                                  delay: 100,
                                  isMobile: isMobile,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _buildSecondaryRoleCard(
                                  context: context,
                                  colorScheme: colorScheme,
                                  theme: theme,
                                  label: 'Assistant',
                                  subtitle: 'Support & assist',
                                  icon: Icons.groups_rounded,
                                  role: 'teacher_assistant',
                                  delay: 200,
                                  isMobile: isMobile,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // Footer
                          Text(
                            '© 2026 ClassTrack · Smart Education Solutions',
                            style: TextStyle(
                              fontSize: isMobile ? 10 : 11,
                              color: colorScheme.onSurface.withOpacity(0.35),
                              letterSpacing: 0.3,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Widgets ────────────────────────────────────────────────────────────────

  Widget _featurePill(IconData icon, String label, bool isMobile) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 14,
        vertical: isMobile ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withOpacity(0.15),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: isMobile ? 12 : 14, color: Colors.white70),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: isMobile ? 10 : 11,
              color: Colors.white70,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentCard(
      BuildContext context,
      ColorScheme colorScheme,
      ThemeData theme,
      bool isMobile,
      ) {
    return _StaggeredCard(
      controller: _staggerController,
      delay: 0.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _navigateToLogin('student', 'Student'),
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryBlue.withOpacity(0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 16 : 20,
                vertical: isMobile ? 14 : 16,
              ),
              child: Row(
                children: [
                  Container(
                    width: isMobile ? 40 : 46,
                    height: isMobile ? 40 : 46,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.school_rounded,
                      color: Colors.white,
                      size: isMobile ? 20 : 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Student',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isMobile ? 15 : 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Attendance · Grades · Schedule',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.65),
                            fontSize: isMobile ? 11 : 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryRoleCard({
    required BuildContext context,
    required ColorScheme colorScheme,
    required ThemeData theme,
    required String label,
    required String subtitle,
    required IconData icon,
    required String role,
    required int delay,
    required bool isMobile,
  }) {
    final isDark = theme.brightness == Brightness.dark;

    return _StaggeredCard(
      controller: _staggerController,
      delay: delay / 900.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _navigateToLogin(
              role, label == 'Assistant' ? 'Teacher Assistant' : label),
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            decoration: BoxDecoration(
              color: isDark
                  ? colorScheme.surfaceContainerHighest
                  : const Color(0xFFF4F7FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primaryBlue.withOpacity(0.15),
                width: 1,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: isMobile ? 16 : 18,
                horizontal: 12,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: isMobile ? 40 : 46,
                    height: isMobile ? 40 : 46,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      color: AppColors.primaryBlue,
                      size: isMobile ? 20 : 24,
                    ),
                  ),
                  SizedBox(height: isMobile ? 10 : 12),
                  Text(
                    label,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: isMobile ? 13 : 14,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: colorScheme.onSurface.withOpacity(0.45),
                      fontSize: isMobile ? 10 : 11,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Staggered reveal widget ─────────────────────────────────────────────────

class _StaggeredCard extends StatelessWidget {
  final AnimationController controller;
  final double delay; // 0.0 – 1.0 fraction of controller duration
  final Widget child;

  const _StaggeredCard({
    required this.controller,
    required this.delay,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final start = delay.clamp(0.0, 0.9);
    final end = (delay + 0.5).clamp(0.0, 1.0);

    final fade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: controller,
        curve: Interval(start, end, curve: Curves.easeOut),
      ),
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.18),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: controller,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      ),
    );

    return FadeTransition(
      opacity: fade,
      child: SlideTransition(position: slide, child: child),
    );
  }
}