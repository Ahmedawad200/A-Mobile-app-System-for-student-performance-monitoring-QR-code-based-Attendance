import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qra/Teacher/viewmodels/live_attendance/live_attendance_cubit.dart';
import 'package:qra/Teacher/viewmodels/live_attendance/live_attendance_state.dart';
import 'package:qra/Teacher/services/pdf_generation_service.dart';
import 'package:qra/Teacher/views/widgets/qr_with_logo.dart';
import '../../../generate code offline/offline_live_attendance_cubit.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/teacher_style_snackbar.dart';
import '../../Qr token service.dart';
import '../../services/repositories/live_attendance_repository.dart';
import '../widgets/custom_app_bar.dart';

class _DS {
  static const pageBg = Color(0xFFE8EEF8);

  // QR card gradient — pure blue to purple (matching image)
  static const qrGradStart = Color(0xFF5B8DEF);
  static const qrGradEnd   = Color(0xFF7B6FE8);

  // LIVE badge
  static const liveDot   = Color(0xFF34D399);

  // OFFLINE badge
  static const offlineColor = Color(0xFFFACC15);

  // Cards
  static const cardBg     = Colors.white;
  static const cardBgDark = Color(0xFF1E2A45);
  static const cardBorder = Color(0xFFE2E8F0);
  static const cardBorderDk= Color(0xFF2A3450);

  // Timer colours
  static const timerGreen = Color(0xFF3A6FE8);
  static const timerAmber = Color(0xFF5B8DEF);
  static const timerRed   = Color(0xFF5B8DEF);

  // Text
  static const labelDark = Color(0xFF64748B);

  // Action buttons
  static const btnRedA   = Color(0xFF5B8DEF);
  static const btnRedB   = Color(0xFF5B8DEF);
  static const btnBlueA  = Color(0xFF5B8DEF);
  static const btnBlueB  = Color(0xFF7B6FE8);
}

class LiveAttendanceScreen extends StatefulWidget {
  final String sessionId;
  final String courseTitle;
  final int durationMinutes;
  final bool isOffline;
  final String instructorName;
  final String role;

  const LiveAttendanceScreen({
    super.key,
    required this.sessionId,
    required this.courseTitle,
    required this.durationMinutes,
    required this.instructorName,
    required this.role,
    this.isOffline = false,
  });

  @override
  State<LiveAttendanceScreen> createState() => _LiveAttendanceScreenState();
}

class _LiveAttendanceScreenState extends State<LiveAttendanceScreen>
    with TickerProviderStateMixin {
  int _secondsRemaining = 0;
  late Timer _sessionTimer;
  bool _isEndingSession = false;
  bool _isSessionEnded = false;

  String _currentQrData = '';
  int _qrSecondsUntilRotation = QrTokenService.slotDurationSeconds;
  late Timer _qrRotationTimer;

  final TransformationController _transformationController =
  TransformationController();

  late AnimationController _pulseController;
  late AnimationController _fadeInController;
  late AnimationController _slideController;
  late AnimationController _shimmerController;
  late Animation<double> _pulseAnimation;
  late Animation<double> _fadeInAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _shimmerAnimation;

  Timer? _syncCheckTimer;
  bool _isDisposed = false;
  LiveAttendanceCubit? _liveAttendanceCubit;
  OfflineLiveAttendanceCubit? _offlineLiveAttendanceCubit;

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      debugPrint('🔍 Session ID: ${widget.sessionId}');
      debugPrint('🔍 Offline: ${widget.isOffline}');
    }

    _secondsRemaining = widget.durationMinutes * 60;
    _currentQrData = QrTokenService.currentToken(widget.sessionId);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.97, end: 1.03).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _fadeInController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _fadeInAnimation = CurvedAnimation(
      parent: _fadeInController,
      curve: Curves.easeOut,
    );

    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();

    _shimmerAnimation = Tween<double>(begin: -1.0, end: 2.0).animate(
      CurvedAnimation(parent: _shimmerController, curve: Curves.easeInOut),
    );

    _startSessionTimer();
    _startQrRotationTimer();

    _offlineLiveAttendanceCubit = widget.isOffline
        ? context.read<OfflineLiveAttendanceCubit>()
        : null;
    _liveAttendanceCubit =
        widget.isOffline ? null : context.read<LiveAttendanceCubit>();

    if (widget.isOffline) {
      _offlineLiveAttendanceCubit!.startOfflinePolling(
        widget.sessionId,
        intervalSeconds: 2,
      );
      _startSyncCheckTimer();
    } else {
      _liveAttendanceCubit!.startPolling(
        widget.sessionId,
        intervalSeconds: 3,
      );
    }
  }

  void _startSyncCheckTimer() {
    _syncCheckTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      if (!mounted) return;
      try {
        await AttendanceSyncService().syncAllPendingSessions();
        if (mounted && !_isDisposed) {
          _offlineLiveAttendanceCubit
              ?.fetchOfflineAttendance(widget.sessionId);
        }
      } catch (_) {}
    });
  }

  void _startSessionTimer() {
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isDisposed) return;
      setState(() {
        if (_secondsRemaining > 0) {
          _secondsRemaining--;
        } else {
          _sessionTimer.cancel();
          endSession();
        }
      });
    });
  }

  void _startQrRotationTimer() {
    _updateQrCountdown();
    _qrRotationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _isDisposed) return;
      _updateQrCountdown();
    });
  }

  void _updateQrCountdown() {
    if (!mounted || _isDisposed) return;
    final newToken = QrTokenService.currentToken(widget.sessionId);
    final msLeft = QrTokenService.msUntilNextRotation();
    final secsLeft =
    (msLeft / 1000).ceil().clamp(1, QrTokenService.slotDurationSeconds);
    setState(() {
      _qrSecondsUntilRotation = secsLeft;
      if (newToken != _currentQrData) {
        _currentQrData = newToken;
        if (kDebugMode) debugPrint('[QR] Token rotated → $_currentQrData');
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _syncCheckTimer?.cancel();
    if (widget.isOffline) {
      _offlineLiveAttendanceCubit?.stopPolling();
    } else {
      _liveAttendanceCubit?.stopPolling();
    }
    if (_sessionTimer.isActive) _sessionTimer.cancel();
    _qrRotationTimer.cancel();
    _transformationController.dispose();
    _pulseController.dispose();
    _fadeInController.dispose();
    _slideController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  void _refreshAttendance() {
    if (widget.isOffline) {
      context
          .read<OfflineLiveAttendanceCubit>()
          .fetchOfflineAttendance(widget.sessionId);
    } else {
      context.read<LiveAttendanceCubit>().fetchAttend(widget.sessionId);
    }
  }

  String formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatTime(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  Color _timerColor() {
    if (_secondsRemaining > 300) return _DS.timerGreen;
    if (_secondsRemaining > 60) return _DS.timerAmber;
    return _DS.timerRed;
  }

  Future<void> endSession() async {
    if (_isEndingSession || _isSessionEnded) return;
    setState(() => _isEndingSession = true);
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    setState(() {
      _isEndingSession = false;
      _isSessionEnded = true;
    });
    if (_sessionTimer.isActive) _sessionTimer.cancel();
    _qrRotationTimer.cancel();
    _syncCheckTimer?.cancel();
    _pulseController.stop();
    _shimmerController.stop();
    if (widget.isOffline) {
      context.read<OfflineLiveAttendanceCubit>().stopPolling();
      unawaited(AttendanceSyncService().syncAllPendingSessions());
    } else {
      context.read<LiveAttendanceCubit>().stopPolling();
    }
    showTeacherStyleSnackBar(
      context,
      widget.isOffline
          ? ErrorMessages.offlineSessionEndedMessage
          : ErrorMessages.sessionEndedMessage,
      subtitle: widget.isOffline ? ErrorMessages.cacheStoredOnDevice : null,
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final orientation = MediaQuery.of(context).orientation;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isTablet = size.width >= 600;
    final isDesktop = size.width >= 1024;
    final isLandscape = orientation == Orientation.landscape;

    final qrSize = isDesktop
        ? 260.0
        : (isTablet
        ? (size.width * 0.38).clamp(240.0, 300.0)
        : (size.width * 0.62).clamp(200.0, 270.0));
    final horizontalPadding = isDesktop ? 40.0 : (isTablet ? 24.0 : 16.0);
    final attendanceListHeight =
    isDesktop ? 420.0 : (isTablet ? 360.0 : 300.0);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D1221) : _DS.pageBg,
      appBar: _buildAppBar(isDark),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeInAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: isLandscape && !isTablet
                ? _buildLandscapeLayout(context, isDark, qrSize,
                horizontalPadding, attendanceListHeight)
                : _buildPortraitLayout(context, isDark, qrSize,
                horizontalPadding, attendanceListHeight, isTablet, isDesktop),
          ),
        ),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(bool isDark) {
    return CustomAppBar(
      title: widget.courseTitle,
      actions: [
        if (widget.isOffline)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFF97316).withOpacity(0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.wifi_off_rounded, size: 14, color: Colors.white),
                  SizedBox(width: 5),
                  Text(
                    'Offline',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (widget.isOffline && !_isSessionEnded)
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _DS.qrGradStart.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.person_add_rounded,
                  size: 18, color: _DS.qrGradStart),
            ),
            onPressed: () => _showOfflineAddStudentDialog(context),
            tooltip: 'Add student',
          ),
        IconButton(
          icon: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _DS.qrGradStart.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.refresh_rounded,
                size: 18, color: _DS.qrGradStart),
          ),
          onPressed: _refreshAttendance,
          tooltip: 'Refresh',
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  // ── Layouts ───────────────────────────────────────────────────────────────

  Widget _buildLandscapeLayout(
      BuildContext context,
      bool isDark,
      double qrSize,
      double horizontalPadding,
      double attendanceListHeight,
      ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.all(horizontalPadding),
            child: Column(
              children: [
                if (!_isSessionEnded) ...[
                  _buildQrCard(context, isDark, qrSize),
                  const SizedBox(height: 14),
                  _buildTimerCard(context, isDark),
                ] else
                  _buildSessionEndedBanner(context, isDark),
              ],
            ),
          ),
        ),
        Container(width: 1, color: Colors.grey.withOpacity(0.12)),
        Expanded(
          flex: 5,
          child: Padding(
            padding: EdgeInsets.all(horizontalPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildAttendanceHeaderCard(context, isDark),
                const SizedBox(height: 12),
                Expanded(child: _buildAttendanceList(context, double.infinity)),
                const SizedBox(height: 14),
                _buildActionButton(context, isDark),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPortraitLayout(
      BuildContext context,
      bool isDark,
      double qrSize,
      double horizontalPadding,
      double attendanceListHeight,
      bool isTablet,
      bool isDesktop,
      ) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding, vertical: isTablet ? 20 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints:
          BoxConstraints(maxWidth: isDesktop ? 820 : double.infinity),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_isSessionEnded) ...[
                _buildTopInfoRow(context, isDark, isTablet),
                SizedBox(height: isTablet ? 20 : 16),
                _buildQrCard(context, isDark, qrSize),
                SizedBox(height: isTablet ? 16 : 14),
                _buildTimerCard(context, isDark),
              ] else
                _buildSessionEndedBanner(context, isDark),
              const SizedBox(height: 20),
              _buildAttendanceHeaderCard(context, isDark),
              const SizedBox(height: 12),
              _buildAttendanceList(context, attendanceListHeight),
              const SizedBox(height: 16),
              _buildActionButton(context, isDark),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  // ── Top Info Row ──────────────────────────────────────────────────────────

  Widget _buildTopInfoRow(BuildContext context, bool isDark, bool isTablet) {
    return Row(
      children: [
        Expanded(
          child: _buildInfoChip(
            isDark: isDark,
            icon: Icons.qr_code_2_rounded,
            label: 'QR Attendance',
            color: _DS.qrGradStart,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildInfoChip(
            isDark: isDark,
            icon: widget.isOffline
                ? Icons.wifi_off_rounded
                : Icons.cast_connected_rounded,
            label: widget.isOffline ? 'Offline Mode' : 'Online Session',
            color: widget.isOffline ? _DS.offlineColor : _DS.liveDot,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildInfoChip(
            isDark: isDark,
            icon: Icons.person_rounded,
            label: widget.role,
            color: _DS.qrGradEnd,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoChip({
    required bool isDark,
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? color.withOpacity(0.14) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.18), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // ── QR Card ───────────────────────────────────────────────────────────────
  // Matches the screenshot exactly:
  // • Blue-to-purple gradient background (no orange)
  // • Large white neumorphic/inset box holding the QR
  // • "Refreshes in Xs" frosted pill with circular progress
  // • "Pinch to zoom • Tap to expand" white text
  // • "Reset Zoom" frosted pill
  // • "● LIVE" frosted pill with green dot

  Widget _buildQrCard(BuildContext context, bool isDark, double qrSize) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF5B8DEF),
            Color(0xFF4A72E3),
            Color(0xFF7B6FE8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0.0, 0.5, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4A72E3).withOpacity(0.45),
            blurRadius: 40,
            offset: const Offset(0, 16),
            spreadRadius: -6,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          children: [
            // ── Subtle decorative circles ──────────────────────────────
            Positioned(
              top: -60,
              right: -60,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.07),
                ),
              ),
            ),
            Positioned(
              bottom: -80,
              left: -50,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.05),
                ),
              ),
            ),

            // ── Shimmer overlay ────────────────────────────────────────
            AnimatedBuilder(
              animation: _shimmerAnimation,
              builder: (context, child) {
                return Positioned.fill(
                  child: ShaderMask(
                    shaderCallback: (bounds) {
                      return LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.transparent,
                          Colors.white.withOpacity(0.05),
                          Colors.transparent,
                        ],
                        stops: [
                          (_shimmerAnimation.value - 0.3).clamp(0.0, 1.0),
                          _shimmerAnimation.value.clamp(0.0, 1.0),
                          (_shimmerAnimation.value + 0.3).clamp(0.0, 1.0),
                        ],
                      ).createShader(bounds);
                    },
                    child: Container(color: Colors.white),
                  ),
                );
              },
            ),

            // ── Main content ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              child: Column(
                children: [
                  // ── Large white QR container (neumorphic inset) ──────
                  GestureDetector(
                    onTap: _showFullscreenQr,
                    child: ScaleTransition(
                      scale: _isSessionEnded
                          ? const AlwaysStoppedAnimation(1.0)
                          : _pulseAnimation,
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            // Outer shadow for depth
                            BoxShadow(
                              color: Colors.black.withOpacity(0.18),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                              spreadRadius: -2,
                            ),
                            // Inner highlight (top-left)
                            BoxShadow(
                              color: Colors.white.withOpacity(0.6),
                              blurRadius: 0,
                              offset: const Offset(-2, -2),
                              spreadRadius: 0,
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: InteractiveViewer(
                            transformationController:
                            _transformationController,
                            minScale: 0.5,
                            maxScale: 4.0,
                            boundaryMargin: const EdgeInsets.all(24),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 450),
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: ScaleTransition(
                                      scale:
                                      Tween<double>(begin: 0.92, end: 1.0)
                                          .animate(CurvedAnimation(
                                        parent: animation,
                                        curve: Curves.easeOutBack,
                                      )),
                                      child: child,
                                    ),
                                  ),
                              child: QrWithLogo(
                                key: ValueKey(_currentQrData),
                                data: _currentQrData,
                                size: qrSize,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ── Refreshes in Xs pill ─────────────────────────────
                  _buildRefreshPill(),

                  const SizedBox(height: 14),

                  // ── Hint text ────────────────────────────────────────
                  Text(
                    'Pinch to zoom  •  Tap to expand',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.75),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.2,
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ── Reset Zoom pill ──────────────────────────────────
                  _buildFrostedPillButton(
                    icon: Icons.zoom_out_map_rounded,
                    label: 'Reset Zoom',
                    onTap: () => setState(() =>
                    _transformationController.value = Matrix4.identity()),
                  ),

                  const SizedBox(height: 12),

                  // ── LIVE / OFFLINE badge ─────────────────────────────
                  _buildLiveBadge(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── "Refreshes in Xs" full-width frosted pill ─────────────────────────────

  Widget _buildRefreshPill() {
    final total = QrTokenService.slotDurationSeconds.toDouble();
    final progress = _qrSecondsUntilRotation / total;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(
          color: Colors.white.withOpacity(0.30),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 2.5,
              backgroundColor: Colors.white.withOpacity(0.25),
              valueColor:
              const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Refreshes in ${_qrSecondsUntilRotation}s',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  // ── Generic frosted pill button ───────────────────────────────────────────

  Widget _buildFrostedPillButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding:
        const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.18),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(
            color: Colors.white.withOpacity(0.30),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 17),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── LIVE / OFFLINE badge ──────────────────────────────────────────────────

  Widget _buildLiveBadge() {
    final isOffline = widget.isOffline;
    final color = isOffline ? _DS.offlineColor : _DS.liveDot;
    final label = isOffline ? 'OFFLINE' : 'LIVE';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding:
      const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(
          color: Colors.white.withOpacity(0.35),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) => Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withOpacity(
                        _pulseController.value * 0.9),
                    blurRadius: 10 * _pulseController.value,
                    spreadRadius: 3 * _pulseController.value,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ── Timer Card ────────────────────────────────────────────────────────────

  Widget _buildTimerCard(BuildContext context, bool isDark) {
    final timerColor = _timerColor();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? _DS.cardBgDark : _DS.cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? _DS.cardBorderDk : timerColor.withOpacity(0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: timerColor.withOpacity(0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 62,
                height: 62,
                child: CircularProgressIndicator(
                  value: widget.durationMinutes > 0
                      ? _secondsRemaining / (widget.durationMinutes * 60)
                      : 0,
                  strokeWidth: 5,
                  backgroundColor: timerColor.withOpacity(0.12),
                  valueColor: AlwaysStoppedAnimation<Color>(timerColor),
                  strokeCap: StrokeCap.round,
                ),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: timerColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child:
                Icon(Icons.timer_rounded, color: timerColor, size: 21),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Time Remaining',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : _DS.labelDark,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 300),
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: timerColor,
                    letterSpacing: 2.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  child: Text(formatTime(_secondsRemaining)),
                ),
                const SizedBox(height: 6),
                _buildTimerProgressBar(timerColor),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _buildAdjustButton(),
        ],
      ),
    );
  }

  Widget _buildTimerProgressBar(Color color) {
    final progress = widget.durationMinutes > 0
        ? _secondsRemaining / (widget.durationMinutes * 60)
        : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: progress,
        backgroundColor: color.withOpacity(0.12),
        valueColor: AlwaysStoppedAnimation<Color>(color),
        minHeight: 4,
      ),
    );
  }

  Widget _buildAdjustButton({bool fullWidth = false}) {
    return GestureDetector(
      onTap: _showTimerPicker,
      child: Container(
        padding: EdgeInsets.symmetric(
            horizontal: fullWidth ? 0 : 12, vertical: 9),
        width: fullWidth ? double.infinity : null,
        alignment: fullWidth ? Alignment.center : null,
        decoration: BoxDecoration(
          color: _DS.qrGradStart.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: _DS.qrGradStart.withOpacity(0.2), width: 1),
        ),
        child: Row(
          mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.tune_rounded, color: _DS.qrGradStart, size: 16),
            const SizedBox(width: 6),
            Text(
              fullWidth ? 'Adjust Time' : 'Adjust',
              style: TextStyle(
                color: _DS.qrGradStart,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Session Ended Banner ──────────────────────────────────────────────────

  Widget _buildSessionEndedBanner(BuildContext context, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: _DS.timerRed.withOpacity(0.12),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Container(
          padding:
          const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: isDark ? _DS.cardBgDark : _DS.cardBg,
            border: Border.all(
              color: _DS.timerRed.withOpacity(0.22),
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            children: [
              Container(
                width: 70,
                height: 70,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _DS.timerRed.withOpacity(0.1),
                  border: Border.all(
                    color: _DS.timerRed.withOpacity(0.3),
                    width: 2,
                  ),
                ),
                child: const Icon(Icons.event_busy_rounded,
                    size: 34, color: _DS.timerRed),
              ),
              const SizedBox(height: 16),
              const Text(
                'Session Ended',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _DS.timerRed,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.isOffline
                    ? "Data saved locally.\nWill sync when you're back online."
                    : 'Generate a report to view\nand export attendance records.',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark
                      ? Colors.white.withOpacity(0.45)
                      : const Color(0xFF64748B),
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Attendance Header Card ────────────────────────────────────────────────

  Widget _buildAttendanceHeaderCard(BuildContext context, bool isDark) {
    final isSmallScreen = MediaQuery.of(context).size.width < 400;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? _DS.cardBgDark : _DS.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? _DS.cardBorderDk : _DS.cardBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  _DS.qrGradStart.withOpacity(0.15),
                  _DS.qrGradEnd.withOpacity(0.08),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.how_to_reg_rounded,
                color: _DS.qrGradStart, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Attendance List',
                  style: TextStyle(
                    fontSize: isSmallScreen ? 14 : 15,
                    fontWeight: FontWeight.w700,
                    color:
                    isDark ? Colors.white : const Color(0xFF1E293B),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.isOffline
                      ? 'Saved locally'
                      : 'Updates every 3 seconds',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : _DS.labelDark,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _isSessionEnded
                  ? Colors.grey.withOpacity(0.08)
                  : _DS.liveDot.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isSessionEnded
                    ? Colors.grey.withOpacity(0.18)
                    : _DS.liveDot.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_isSessionEnded) ...[
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, child) => Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _DS.liveDot,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _DS.liveDot.withOpacity(
                                _pulseController.value * 0.8),
                            blurRadius: 5 * _pulseController.value,
                            spreadRadius: 1 * _pulseController.value,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ] else ...[
                  Icon(Icons.lock_rounded,
                      size: 11,
                      color: isDark
                          ? Colors.white.withOpacity(0.3)
                          : Colors.grey[400]),
                  const SizedBox(width: 5),
                ],
                Text(
                  _isSessionEnded ? 'Closed' : 'Live',
                  style: TextStyle(
                    color: _isSessionEnded
                        ? (isDark
                        ? Colors.white.withOpacity(0.35)
                        : Colors.grey[500])
                        : _DS.liveDot,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Attendance List ───────────────────────────────────────────────────────

  Widget _buildAttendanceList(BuildContext context, double height) {
    return SizedBox(
      height: height,
      child: widget.isOffline
          ? BlocBuilder<OfflineLiveAttendanceCubit, LiveAttendanceState>(
          builder: (context, state) =>
              _buildAttendanceContent(state, context))
          : BlocBuilder<LiveAttendanceCubit, LiveAttendanceState>(
          builder: (context, state) =>
              _buildAttendanceContent(state, context)),
    );
  }

  Widget _buildAttendanceContent(
      LiveAttendanceState state, BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (state is LiveAttendanceLoading) {
      return _buildEmptyState(
        icon: Icons.hourglass_top_rounded,
        title: 'Loading...',
        subtitle: 'Fetching attendance data',
        showLoader: true,
        isDark: isDark,
      );
    }

    if (state is LiveAttendanceError) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1A0A0A)
              : const Color(0xFFFFF5F5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: _DS.timerRed.withOpacity(0.2), width: 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _DS.timerRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.wifi_off_rounded,
                  size: 36, color: _DS.timerRed),
            ),
            const SizedBox(height: 14),
            const Text(
              'Connection Error',
              style: TextStyle(
                color: _DS.timerRed,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              state.message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Colors.grey[500], fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _refreshAttendance,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _DS.qrGradStart,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      );
    }

    if (state is LiveAttendanceLoaded) {
      if (state.attendanceList.isEmpty) {
        return _buildEmptyState(
          icon: Icons.people_outline_rounded,
          title: 'No students yet',
          subtitle: 'Waiting for students to scan the QR code...',
          isDark: isDark,
        );
      }
      return ListView.builder(
        physics: const BouncingScrollPhysics(),
        itemCount: state.attendanceList.length,
        itemBuilder: (context, index) {
          final a = state.attendanceList[index];
          final isSmall = MediaQuery.of(context).size.width < 400;
          return _buildAttendanceItem(
              a, index, isSmall, isDark, context);
        },
      );
    }

    return _buildEmptyState(
      icon: Icons.hourglass_empty_rounded,
      title:
      widget.isOffline ? 'Loading session...' : 'Initializing...',
      subtitle: 'Please wait',
      showLoader: true,
      isDark: isDark,
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    bool showLoader = false,
    required bool isDark,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withOpacity(0.05)
                    : _DS.qrGradStart.withOpacity(0.06),
                shape: BoxShape.circle,
              ),
              child: showLoader
                  ? Padding(
                padding: const EdgeInsets.all(20),
                child: CircularProgressIndicator(
                  color: _DS.qrGradStart,
                  strokeWidth: 3,
                ),
              )
                  : Icon(icon, size: 36, color: Colors.grey[400]),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: Colors.grey[400]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceItem(
      dynamic a,
      int index,
      bool isSmall,
      bool isDark,
      BuildContext context,
      ) {
    final initial =
    (a.studentName?.isNotEmpty == true ? a.studentName![0] : '#')
        .toUpperCase();
    final colors = [
      _DS.qrGradStart,
      _DS.qrGradEnd,
      _DS.liveDot,
      _DS.timerAmber,
      _DS.timerRed,
    ];
    final avatarColor = colors[index % colors.length];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? _DS.cardBgDark : _DS.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? _DS.cardBorderDk : _DS.cardBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {},
          child: Padding(
            padding: EdgeInsets.all(isSmall ? 12 : 14),
            child: Row(
              children: [
                Container(
                  width: isSmall ? 28 : 34,
                  height: isSmall ? 28 : 34,
                  decoration: BoxDecoration(
                    color: avatarColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: avatarColor,
                        fontWeight: FontWeight.w800,
                        fontSize: isSmall ? 11 : 12,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: isSmall ? 10 : 12),
                Container(
                  width: isSmall ? 38 : 44,
                  height: isSmall ? 38 : 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [avatarColor, avatarColor.withOpacity(0.7)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: avatarColor.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: isSmall ? 14 : 16,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: isSmall ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.studentName ??
                            'Student ${a.studentCode ?? a.studentId}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: isSmall ? 13 : 14,
                          color: isDark
                              ? Colors.white.withOpacity(0.9)
                              : const Color(0xFF1E293B),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.badge_rounded,
                              size: 10, color: Colors.grey[500]),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              '${a.studentCode ?? a.studentId}',
                              style: TextStyle(
                                fontSize: isSmall ? 10 : 11,
                                color: Colors.grey[500],
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            width: 3,
                            height: 3,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 6),
                            decoration: BoxDecoration(
                              color: Colors.grey[400],
                              shape: BoxShape.circle,
                            ),
                          ),
                          Icon(Icons.schedule_rounded,
                              size: 10, color: Colors.grey[500]),
                          const SizedBox(width: 3),
                          Text(
                            _formatTime(a.scanTime),
                            style: TextStyle(
                              fontSize: isSmall ? 10 : 11,
                              color: Colors.grey[500],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(width: isSmall ? 8 : 10),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isSmall ? 8 : 10,
                    vertical: isSmall ? 5 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: _DS.liveDot.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _DS.liveDot.withOpacity(0.25),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_rounded,
                          color: _DS.liveDot,
                          size: isSmall ? 12 : 14),
                      const SizedBox(width: 3),
                      Text(
                        'Present',
                        style: TextStyle(
                          color: _DS.liveDot,
                          fontSize: isSmall ? 9 : 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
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

  // ── Action Button ─────────────────────────────────────────────────────────

  Widget _buildActionButton(BuildContext context, bool isDark) {
    final isSmall = MediaQuery.of(context).size.width < 400;
    final isEnded = _isSessionEnded;
    final isEnding = _isEndingSession;

    final List<Color> gradientColors = isEnded
        ? [_DS.btnBlueA, _DS.btnBlueB]
        : isEnding
        ? [Colors.grey.shade400, Colors.grey.shade500]
        : [_DS.btnRedA, _DS.btnRedB];

    final Color shadowColor = isEnded ? _DS.qrGradStart : _DS.timerRed;

    return Container(
      width: double.infinity,
      height: isSmall ? 54 : 60,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: shadowColor.withOpacity(0.35),
            blurRadius: 18,
            offset: const Offset(0, 7),
            spreadRadius: -4,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap:
          isEnded ? _generateReport : (isEnding ? null : endSession),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isEnding)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5),
                )
              else
                Icon(
                  isEnded
                      ? Icons.download_rounded
                      : Icons.stop_circle_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              const SizedBox(width: 10),
              Text(
                isEnding
                    ? 'Ending Session...'
                    : (isEnded ? 'Generate Report' : 'End Session'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isSmall ? 14 : 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Fullscreen QR ─────────────────────────────────────────────────────────

  void _showFullscreenQr() {
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.92),
      builder: (context) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final dialogQrData =
            QrTokenService.currentToken(widget.sessionId);
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: EdgeInsets.zero,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(color: Colors.transparent),
                  ),
                  Center(
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 5.0,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        child: Container(
                          key: ValueKey(dialogQrData),
                          padding: const EdgeInsets.all(28),
                          margin: const EdgeInsets.symmetric(
                              horizontal: 32),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.25),
                                blurRadius: 48,
                                offset: const Offset(0, 20),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                      colors: [
                                        _DS.qrGradStart,
                                        _DS.qrGradEnd,
                                      ]),
                                  borderRadius:
                                  BorderRadius.circular(20),
                                ),
                                child: Text(
                                  widget.courseTitle,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                              QrWithLogo(
                                data: dialogQrData,
                                size: (MediaQuery.of(context)
                                    .size
                                    .shortestSide *
                                    0.68)
                                    .clamp(260.0, 380.0)
                                    .toDouble(),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Session: ${widget.sessionId.length >= 8 ? widget.sessionId.substring(0, 8) : widget.sessionId}...',
                                style: TextStyle(
                                  color: Colors.grey[500],
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 16,
                    right: 20,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.close_rounded,
                            color: Colors.black87, size: 24),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom:
                    MediaQuery.of(context).padding.bottom + 32,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.2),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.pinch_rounded,
                                size: 14,
                                color: Colors.white.withOpacity(0.8)),
                            const SizedBox(width: 8),
                            Text(
                              'Pinch to zoom · Tap outside to close',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.85),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── Offline Add Student Dialog ────────────────────────────────────────────

  void _showOfflineAddStudentDialog(BuildContext context) {
    final studentIdController = TextEditingController();
    final nameController = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28)),
        backgroundColor: isDark ? _DS.cardBgDark : Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [
                        _DS.qrGradStart,
                        _DS.qrGradEnd,
                      ]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.person_add_rounded,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Add Student',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildStyledTextField(
                controller: studentIdController,
                label: 'Student ID *',
                hint: 'e.g. 12345 or student@email',
                icon: Icons.badge_rounded,
                inputAction: TextInputAction.next,
              ),
              const SizedBox(height: 14),
              _buildStyledTextField(
                controller: nameController,
                label: 'Name (optional)',
                hint: 'Full name',
                icon: Icons.person_outline_rounded,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        side: BorderSide(
                            color: Colors.grey.withOpacity(0.3)),
                      ),
                      child: const Text('Cancel',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [
                          _DS.qrGradStart,
                          _DS.qrGradEnd,
                        ]),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: _DS.qrGradStart.withOpacity(0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final id =
                          studentIdController.text.trim();
                          if (id.isEmpty) {
                            showTeacherStyleSnackBar(context,
                                'Please enter a student ID.',
                                isError: true);
                            return;
                          }
                          Navigator.pop(ctx);
                          final ok = await context
                              .read<OfflineLiveAttendanceCubit>()
                              .recordStudentAttendance(
                            sessionId: widget.sessionId,
                            studentId: id,
                            studentName:
                            nameController.text.trim().isEmpty
                                ? null
                                : nameController.text.trim(),
                            studentCode: id,
                          );
                          if (!mounted) return;
                          showTeacherStyleSnackBar(
                            this.context,
                            ok
                                ? 'Student added successfully.'
                                : 'Could not add student.',
                            isError: !ok,
                          );
                        },
                        icon: const Icon(Icons.add_rounded,
                            size: 18, color: Colors.white),
                        label: const Text('Add',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                              vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStyledTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputAction inputAction = TextInputAction.done,
  }) {
    return TextField(
      controller: controller,
      textInputAction: inputAction,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: _DS.qrGradStart, size: 20),
        filled: true,
        fillColor: _DS.qrGradStart.withOpacity(0.04),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide:
          BorderSide(color: Colors.grey.withOpacity(0.2), width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide:
          BorderSide(color: Colors.grey.withOpacity(0.2), width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide:
          const BorderSide(color: _DS.qrGradStart, width: 2),
        ),
        labelStyle: TextStyle(
            color: _DS.qrGradStart.withOpacity(0.8),
            fontWeight: FontWeight.w600),
      ),
    );
  }

  // ── Generate Report ───────────────────────────────────────────────────────

  Future<void> _generateReport() async {
    final state = widget.isOffline
        ? context.read<OfflineLiveAttendanceCubit>().state
        : context.read<LiveAttendanceCubit>().state;

    if (state is! LiveAttendanceLoaded) {
      showTeacherStyleSnackBar(context, 'No attendance data available',
          isError: true);
      return;
    }
    if (state.attendanceList.isEmpty) {
      showTeacherStyleSnackBar(
        context,
        'No students have scanned yet. Cannot generate empty report.',
        isError: true,
      );
      return;
    }

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.black.withOpacity(0.4),
        builder: (ctx) => PopScope(
          canPop: false,
          child: Dialog(
            elevation: 0,
            backgroundColor: Colors.transparent,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 28),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? _DS.cardBgDark
                      : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 40,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          _DS.qrGradStart.withOpacity(0.15),
                          _DS.qrGradEnd.withOpacity(0.1),
                        ]),
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: CircularProgressIndicator(
                          color: _DS.qrGradStart,
                          strokeWidth: 3,
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Generating Report',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Theme.of(context).brightness ==
                            Brightness.dark
                            ? Colors.white
                            : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Please wait a moment...',
                      style: TextStyle(
                          color: Colors.grey[500], fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final attendanceList = state.attendanceList.map((a) {
        DateTime scanDateTime;
        try {
          scanDateTime = a.scanTime;
        } catch (e) {
          scanDateTime = DateTime.now();
        }
        final studentName = a.studentName?.trim().isNotEmpty == true
            ? a.studentName!
            : 'Student ${a.studentCode ?? a.studentId}';
        final studentCode = a.studentCode?.trim().isNotEmpty == true
            ? a.studentCode!
            : a.studentId;
        return {
          'name': studentName,
          'code': studentCode,
          'time': scanDateTime,
          'status': a.status.isNotEmpty ? a.status : 'Present',
        };
      }).toList();

      final pdfData =
      await PdfGenerationService.generateAttendanceReport(
        courseTitle: widget.courseTitle,
        courseCode: widget.courseTitle.split(' ').first,
        sessionId: widget.sessionId,
        instructorName: widget.instructorName,
        date: DateTime.now(),
        totalScans: state.attendanceList.length,
        attendanceList: attendanceList,
      );

      if (!mounted) return;
      Navigator.pop(context);
      if (!mounted) return;
      _showReportDialog(context, attendanceList, pdfData);
    } catch (e) {
      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
      if (!mounted) return;
      showTeacherStyleSnackBar(
        context,
        ErrorMessages.toUserMessage(e.toString()),
        isError: true,
        duration: const Duration(seconds: 5),
      );
    }
  }

  // ── Report Dialog ─────────────────────────────────────────────────────────

  void _showReportDialog(
      BuildContext context,
      List<Map<String, dynamic>> attendanceList,
      dynamic pdfData,
      ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28)),
        backgroundColor: isDark ? _DS.cardBgDark : Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [
                    _DS.qrGradStart,
                    _DS.qrGradEnd,
                  ]),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: _DS.qrGradStart.withOpacity(0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(Icons.check_rounded,
                    color: Colors.white, size: 28),
              ),
              const SizedBox(height: 16),
              Text(
                'Report Ready!',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.isOffline
                    ? 'Report generated. Will sync when online.'
                    : 'Attendance report generated successfully.',
                style:
                TextStyle(fontSize: 13, color: Colors.grey[500]),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildReportActionButton(
                    icon: Icons.print_rounded,
                    label: 'Print PDF',
                    color: const Color(0xFFD88A2D),
                    onTap: () {
                      Navigator.pop(ctx);
                      PdfGenerationService.printReport(pdfData);
                    },
                  ),
                  const SizedBox(height: 10),
                  _buildReportActionButton(
                    icon: Icons.table_chart_rounded,
                    label: 'Export Excel',
                    color: const Color(0xFF16A34A),
                    onTap: () async {
                      Navigator.pop(ctx);
                      try {
                        await PdfGenerationService.shareExcel(
                          courseTitle: widget.courseTitle,
                          courseCode:
                          widget.courseTitle.split(' ').first,
                          sessionId: widget.sessionId,
                          instructorName: widget.instructorName,
                          date: DateTime.now(),
                          attendanceList: attendanceList,
                        );
                        if (ctx.mounted) {
                          showTeacherStyleSnackBar(
                              ctx, 'Excel shared successfully!');
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          showTeacherStyleSnackBar(
                            ctx,
                            ErrorMessages.toUserMessage(e.toString()),
                            isError: true,
                          );
                        }
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [
                        _DS.qrGradStart,
                        _DS.qrGradEnd,
                      ]),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: _DS.qrGradStart.withOpacity(0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        PdfGenerationService.sharePdf(
                          pdfData,
                          'attendance_${widget.courseTitle}_'
                              '${DateTime.now().millisecondsSinceEpoch}.pdf',
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf_rounded,
                          size: 18, color: Colors.white),
                      label: const Text('Share PDF',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(
                            vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(
                      'Close',
                      style: TextStyle(
                          color: Colors.grey[500],
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18, color: Colors.white),
      label: Text(label,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w700)),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14)),
        elevation: 0,
      ),
    );
  }

  // ── Timer Picker ──────────────────────────────────────────────────────────

  void _showTimerPicker() {
    final controller = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28)),
        backgroundColor: isDark ? _DS.cardBgDark : Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [
                        _DS.qrGradStart,
                        _DS.qrGradEnd,
                      ]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.timer_rounded,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Adjust Session Time',
                    style: TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildStyledTextField(
                controller: controller,
                label: 'Duration (minutes)',
                hint: 'e.g. 45',
                icon: Icons.access_time_rounded,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        side: BorderSide(
                            color: Colors.grey.withOpacity(0.3)),
                      ),
                      child: const Text('Cancel',
                          style: TextStyle(
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [
                          _DS.qrGradStart,
                          _DS.qrGradEnd,
                        ]),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: _DS.qrGradStart.withOpacity(0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: () {
                          final mins =
                              int.tryParse(controller.text) ?? 0;
                          if (mins > 0) {
                            setState(() {
                              _secondsRemaining = mins * 60;
                              if (_sessionTimer.isActive) {
                                _sessionTimer.cancel();
                              }
                              _startSessionTimer();
                            });
                            showTeacherStyleSnackBar(
                              context,
                              'Session time set to $mins minutes',
                              isSuccess: true,
                              duration: const Duration(seconds: 2),
                            );
                          }
                          Navigator.pop(context);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                              vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                              BorderRadius.circular(14)),
                        ),
                        child: const Text(
                          'Set Time',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}