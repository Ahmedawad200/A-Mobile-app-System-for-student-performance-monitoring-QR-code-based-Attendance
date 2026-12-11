import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../Teacher/Qr token service.dart';
import '../blocs/attendace_bloc/attendance_cubit.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/widgets/loading_animation.dart';
import '../../../shared/widgets/hover_scale_widget.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../../services/notification_service.dart';

class ScanQRScreen extends StatefulWidget {
  final String studentId;
  const ScanQRScreen({super.key, required this.studentId});

  @override
  State<ScanQRScreen> createState() => _ScanQRScreenState();
}

class _ScanQRScreenState extends State<ScanQRScreen>
    with SingleTickerProviderStateMixin {
  bool _scanned = false;

  late AnimationController _animationController;

  MobileScannerController? _scannerController;
  bool _scannerReady = false;

  double _currentZoomScale = 0.3;
  double _baseZoomScale = 0.3;
  static const Size _preferredCameraResolution = Size(1920, 1080);

  MobileScannerController _buildScannerController({Size? cameraResolution}) {
    return MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      torchEnabled: false,
      formats: const [BarcodeFormat.qrCode],
      cameraResolution: cameraResolution,
    );
  }

  @override
  void initState() {
    super.initState();
    debugPrint('📷 [ScanQR] ── initState ──');
    debugPrint('📷 [ScanQR] studentId = ${widget.studentId}');

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrint('📷 [ScanQR] postFrameCallback — scheduling camera init after delay');
      _initScannerAfterDelay();
    });
  }

  Future<void> _initScannerAfterDelay() async {
    debugPrint('📷 [ScanQR] waiting 1500 ms before creating scanner...');
    await Future.delayed(const Duration(milliseconds: 1500));

    if (!mounted) {
      debugPrint('📷 [ScanQR] ⚠️  not mounted after delay — aborting');
      return;
    }

    // Ensure camera permission is granted before initializing the scanner.
    final camStatus = await Permission.camera.status;
    if (!camStatus.isGranted) {
      final result = await Permission.camera.request();
      if (!mounted) return;

      if (!result.isGranted) {
        debugPrint('❌ [ScanQR] camera permission not granted: $result');
        _showErrorSnackBar(
          result.isPermanentlyDenied
              ? 'Camera permission is permanently denied. Please enable it in Settings.'
              : 'Camera permission is required to scan QR codes.',
        );
        if (result.isPermanentlyDenied) {
          await openAppSettings();
        }
        return;
      }
    }

    debugPrint('📷 [ScanQR] creating MobileScannerController now');
    try {
      final controller = _buildScannerController(
        cameraResolution: _preferredCameraResolution,
      );
      debugPrint('✅ [ScanQR] MobileScannerController created');

      setState(() {
        _scannerController = controller;
      });

      try {
        _scannerController?.start();
      } catch (e) {
        debugPrint(
            '⚠️  [ScanQR] start() with preferred resolution failed: $e');
        _scannerController?.dispose();

        final fallbackController = _buildScannerController();
        if (!mounted) {
          fallbackController.dispose();
          return;
        }
        setState(() {
          _scannerController = fallbackController;
        });
        _scannerController?.start();
        debugPrint('✅ [ScanQR] fallback controller started');
      }

      debugPrint('📷 [ScanQR] waiting 800 ms for camera open...');
      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;

      debugPrint('✅ [ScanQR] scanner ready — showing live feed');

      try {
        await _scannerController?.setZoomScale(_currentZoomScale);
        debugPrint('✅ [ScanQR] zoom applied: $_currentZoomScale');
      } catch (e) {
        debugPrint('⚠️  [ScanQR] setZoomScale failed (non-fatal): $e');
      }

      setState(() => _scannerReady = true);
    } catch (e) {
      debugPrint('❌ [ScanQR] MobileScannerController creation FAILED: $e');
    }
  }

  @override
  void dispose() {
    debugPrint('🔚 [ScanQR] dispose called');
    _animationController.dispose();
    _scannerController?.dispose();
    debugPrint('🔚 [ScanQR] dispose complete');
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_scanned) return;
    setState(() => _scanned = true);

    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) {
      debugPrint('❌ [ScanQR] barcodes list is empty');
      _showErrorSnackBar('Invalid QR code. Please try again.');
      setState(() => _scanned = false);
      return;
    }

    final rawCandidates = barcodes
        .map((b) => (b.rawValue ?? '').trim())
        .where((v) => v.isNotEmpty)
        .toList();
    if (rawCandidates.isEmpty) {
      debugPrint('❌ [ScanQR] rawValue is empty');
      _showErrorSnackBar('Invalid QR code. Please try again.');
      setState(() => _scanned = false);
      return;
    }

    // Prefer tokens that contain slot separator and pass token validation.
    String? rawCode;
    String? instanceId;
    for (final candidate in rawCandidates) {
      if (!candidate.contains('|')) {
        continue;
      }
      final extracted = QrTokenService.extractSessionId(candidate);
      if (extracted != null) {
        rawCode = candidate;
        instanceId = extracted;
        break;
      }
    }

    // Fallback: try the longest candidate (often the most complete decode).
    rawCode ??= (rawCandidates..sort((a, b) => b.length.compareTo(a.length)))
        .first;
    instanceId ??= QrTokenService.extractSessionId(rawCode);

    debugPrint('✅ [ScanQR] raw scanned code: $rawCode');

    // ── Decode the rotating token to extract the real instance ID ────────────
    // Final fallback: if client-side slot validation fails (clock skew / lag),
    // still extract the sessionId and let backend perform the authoritative check.
    final fallbackInstanceId = _extractSessionIdWithoutSlotValidation(rawCode);
    final resolvedInstanceId = instanceId ?? fallbackInstanceId;
    if (resolvedInstanceId == null) {
      debugPrint('❌ [ScanQR] token malformed and no fallback sessionId: $rawCode');
      _showErrorSnackBar(
        'This QR code is invalid. Please ask your teacher for a new one.',
      );
      setState(() => _scanned = false);
      return;
    }

    if (instanceId == null && fallbackInstanceId != null) {
      debugPrint(
          '⚠️ [ScanQR] slot validation failed locally; using server-side validation with instanceId=$fallbackInstanceId');
    }

    debugPrint('✅ [ScanQR] decoded instanceId: $resolvedInstanceId');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LoadingAnimation(
                    size: 50, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Text('Processing...',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 16)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      debugPrint('📡 [ScanQR] calling AttendanceCubit.markAttendance with instanceId: $instanceId');
      // ── Pass the decoded instanceId, NOT the raw token ───────────────────
      await context
          .read<AttendanceCubit>()
          .markAttendance(widget.studentId, resolvedInstanceId);

      if (mounted && Navigator.canPop(context)) Navigator.of(context).pop();
      if (!mounted) return;

      final currentState = context.read<AttendanceCubit>().state;
      debugPrint('📡 [ScanQR] AttendanceCubit state → ${currentState.runtimeType}');

      if (currentState is AttendanceMarkedSuccess) {
        debugPrint('✅ [ScanQR] attendance marked successfully');
        _showSuccessSnackBar('Attendance marked successfully!');
        await AppNotificationService.instance.showSimple(
          id: 100,
          title: 'Attendance recorded',
          body: 'Your attendance for this session has been marked.',
        );
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) Navigator.pop(context);
      } else if (currentState is AttendanceSavedOffline) {
        debugPrint('📴 [ScanQR] attendance saved offline');
        _showWarningSnackBar(
            'No internet. Attendance saved and will sync when online.');
        setState(() => _scanned = false);
      } else if (currentState is AttendanceError) {
        debugPrint('❌ [ScanQR] AttendanceError: ${currentState.message}');
        _showErrorSnackBar(
            _mapAttendanceErrorToUserMessage(currentState.message));
        setState(() => _scanned = false);
      }
    } catch (e) {
      debugPrint('❌ [ScanQR] exception in markAttendance: $e');
      if (mounted && Navigator.canPop(context)) Navigator.of(context).pop();
      final errorMsg = e.toString().replaceFirst('Exception: ', '');
      if (errorMsg.contains('offline') ||
          errorMsg.contains('No internet') ||
          errorMsg.contains('saved offline')) {
        _showWarningSnackBar(
            'No internet. Attendance saved and will sync when online.');
      } else {
        _showErrorSnackBar(_mapAttendanceErrorToUserMessage(errorMsg));
      }
      setState(() => _scanned = false);
    }
  }

  String? _extractSessionIdWithoutSlotValidation(String rawCode) {
    final token = rawCode.trim();
    if (token.isEmpty) return null;
    final separatorIndex = token.lastIndexOf('|');
    if (separatorIndex <= 0) {
      return token;
    }
    final sessionId = token.substring(0, separatorIndex).trim();
    return sessionId.isEmpty ? null : sessionId;
  }

  void _showSuccessSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.check_circle_rounded, color: Colors.white),
        const SizedBox(width: 12),
        Expanded(
            child: Text(message,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: Colors.white))),
      ]),
      backgroundColor: AppColors.accentGreen,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    ));
  }

  void _showWarningSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.cloud_off_rounded, color: Colors.white),
        const SizedBox(width: 12),
        Expanded(
            child: Text(message,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: Colors.white))),
      ]),
      backgroundColor: Colors.orange.shade700,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 4),
    ));
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline_rounded, color: Colors.white),
        const SizedBox(width: 12),
        Expanded(
            child: Text(message,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: Colors.white))),
      ]),
      backgroundColor: AppColors.accentRed,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 4),
    ));
  }

  String _mapAttendanceErrorToUserMessage(String errorMsg) {
    final lower = errorMsg.toLowerCase();
    if (lower.contains('not enrolled')) {
      return 'You are not registered in this group/section for this session.';
    }
    if (lower.contains('already marked')) {
      return 'Attendance for this session has already been marked.';
    }
    if (lower.contains('invalid qr') || lower.contains('expired')) {
      return 'This QR code is invalid or has expired. Please ask your teacher for a new one.';
    }
    if (lower.contains('permission') || lower.contains('unauthorized')) {
      return 'You do not have permission to mark attendance for this session.';
    }
    return 'Something went wrong while marking attendance. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('📷 [ScanQR] build — _scannerReady=$_scannerReady'
        ' controllerCreated=${_scannerController != null}');

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
          tooltip: 'Back',
        ),
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.qr_code_scanner_rounded,
                color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Text('Attendance',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ]),
        centerTitle: true,
        actions: const [ThemeToggleButton(), SizedBox(width: 8)],
      ),
      body: AnimatedGradientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 20),

                // ── Header ───────────────────────────────────────────────
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => Transform.translate(
                    offset: Offset(0, 20 * (1 - value)),
                    child: Opacity(
                      opacity: value,
                      child: Column(children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                  color: AppColors.primaryBlue.withOpacity(0.3),
                                  blurRadius: 20,
                                  spreadRadius: 4)
                            ],
                          ),
                          child: const Icon(Icons.qr_code_2_rounded,
                              color: Colors.white, size: 48),
                        ),
                        const SizedBox(height: 16),
                        Text('Scan QR Code',
                            style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onSurface)),
                        const SizedBox(height: 8),
                        Text(
                          'Point your camera at the QR code provided by your teacher to mark your attendance.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurface.withOpacity(0.7)),
                        ),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 30),

                // ── Scanner viewport ──────────────────────────────────────
                Expanded(
                  child: Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: const Duration(milliseconds: 800),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, child) => Transform.scale(
                            scale: 0.8 + (0.2 * value),
                            child: Opacity(
                              opacity: value,
                              child: Container(
                                width: 320,
                                height: 320,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      AppColors.primaryBlue.withOpacity(0.1),
                                      AppColors.secondaryBlue.withOpacity(0.08),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: isDark
                                        ? AppColors.borderDarkBlue
                                        : AppColors.primaryBlue.withOpacity(0.25),
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primaryBlue.withOpacity(
                                          isDark ? 0.12 : 0.18),
                                      blurRadius: 20,
                                      spreadRadius: 4,
                                    ),
                                  ],
                                ),
                                padding: const EdgeInsets.all(10),
                                child: GestureDetector(
                                  onScaleStart: (_) =>
                                  _baseZoomScale = _currentZoomScale,
                                  onScaleUpdate: (details) {
                                    final newScale = (_baseZoomScale +
                                        (details.scale - 1.0) * 0.7)
                                        .clamp(0.0, 1.0);
                                    _scannerController?.setZoomScale(newScale);
                                    setState(() => _currentZoomScale = newScale);
                                  },
                                  onScaleEnd: (_) =>
                                  _baseZoomScale = _currentZoomScale,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Stack(children: [
                                      if (_scannerController != null)
                                        MobileScanner(
                                          controller: _scannerController!,
                                          onDetect: _onDetect,
                                          errorBuilder: (context, error, child) {
                                            debugPrint('❌ [ScanQR] errorBuilder fired!');
                                            debugPrint('   errorCode    = ${error.errorCode}');
                                            debugPrint('   errorDetails = ${error.errorDetails}');
                                            return Container(
                                              color: Colors.black,
                                              child: Center(
                                                child: Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const Icon(Icons.error_outline,
                                                        color: Colors.redAccent,
                                                        size: 40),
                                                    const SizedBox(height: 8),
                                                    Text(
                                                      'Camera error\n${error.errorCode}\n${error.errorDetails ?? ''}',
                                                      style: const TextStyle(
                                                          color: Colors.white70,
                                                          fontSize: 11),
                                                      textAlign: TextAlign.center,
                                                    ),
                                                    const SizedBox(height: 12),
                                                    ElevatedButton(
                                                      onPressed: () async {
                                                        debugPrint('📷 [ScanQR] retrying start()...');
                                                        try {
                                                          await _scannerController?.start();
                                                          debugPrint('✅ [ScanQR] restarted');
                                                        } catch (e) {
                                                          debugPrint('❌ [ScanQR] restart failed: $e');
                                                        }
                                                      },
                                                      child: const Text('Retry'),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),

                                      if (!_scannerReady)
                                        Container(
                                          color: Colors.black,
                                          child: const Center(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                CircularProgressIndicator(
                                                    color: Color(0xFFF37721),
                                                    strokeWidth: 3),
                                                SizedBox(height: 12),
                                                Text('Starting camera…',
                                                    style: TextStyle(
                                                        color: Colors.white54,
                                                        fontSize: 13)),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Scan line — only after scanner is ready
                        if (_scannerReady)
                          AnimatedBuilder(
                            animation: _animationController,
                            builder: (context, child) => Positioned(
                              top: 50 + (240 * _animationController.value),
                              child: Container(
                                width: 280,
                                height: 3,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      const Color(0xFFF37721).withOpacity(0),
                                      const Color(0xFFF37721),
                                      const Color(0xFFF37721).withOpacity(0),
                                    ],
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                        color: const Color(0xFFF37721)
                                            .withOpacity(0.5),
                                        blurRadius: 8,
                                        spreadRadius: 2)
                                  ],
                                ),
                              ),
                            ),
                          ),

                        _buildCorner(top: 50, left: 50, isTopLeft: true),
                        _buildCorner(top: 50, right: 50, isTopRight: true),
                        _buildCorner(bottom: 50, left: 50, isBottomLeft: true),
                        _buildCorner(bottom: 50, right: 50, isBottomRight: true),

                        // Zoom badge
                        Positioned(
                          top: 30,
                          right: 30,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: const Color(0xFFF37721).withOpacity(0.6),
                                  width: 1.5),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.zoom_in,
                                    color: Color(0xFFF37721), size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  'Zoom ${(1 + (_currentZoomScale * 5)).toStringAsFixed(1)}x',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white.withOpacity(0.95)),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Flash button — only when scanner exists
                        if (_scannerController != null)
                          Positioned(
                            bottom: 70,
                            left: 40,
                            child: Container(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.bgSurfaceElevated.withOpacity(0.8)
                                    : Colors.white.withOpacity(0.9),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2))
                                ],
                              ),
                              child: IconButton(
                                onPressed: () =>
                                    _scannerController?.toggleTorch(),
                                icon: ValueListenableBuilder(
                                  valueListenable:
                                  _scannerController!.torchState,
                                  builder: (context, state, child) => Icon(
                                    state == TorchState.on
                                        ? Icons.flash_on
                                        : Icons.flash_off,
                                    color: state == TorchState.on
                                        ? const Color(0xFFF37721)
                                        : (isDark
                                        ? AppColors.textMutedDark
                                        : Colors.grey),
                                  ),
                                ),
                                tooltip: 'Toggle Flash',
                              ),
                            ),
                          ),

                        // Zoom slider
                        Positioned(
                          bottom: 22,
                          left: 26,
                          right: 26,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.55),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: const Color(0xFFF37721).withOpacity(0.6),
                                  width: 1),
                            ),
                            child: Row(children: [
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    activeTrackColor: const Color(0xFFF37721),
                                    inactiveTrackColor:
                                    Colors.white.withOpacity(0.25),
                                    thumbColor: const Color(0xFFF37721),
                                    overlayColor: const Color(0xFFF37721)
                                        .withOpacity(0.15),
                                  ),
                                  child: Slider(
                                    min: 0.0,
                                    max: 1.0,
                                    value: _currentZoomScale.clamp(0.0, 1.0),
                                    onChanged: (v) {
                                      _scannerController?.setZoomScale(v);
                                      setState(() => _currentZoomScale = v);
                                    },
                                  ),
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 25),

                // ── Scan button ───────────────────────────────────────────
                HoverScaleWidget(
                  onTap: () => setState(() => _scanned = false),
                  child: Container(
                    width: double.infinity,
                    height: 60,
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                            color: AppColors.primaryBlue.withOpacity(0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                            spreadRadius: 2)
                      ],
                    ),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: const Icon(Icons.qr_code_scanner_rounded,
                          color: Colors.white, size: 24),
                      label: Text('Scan QR Code',
                          style: theme.textTheme.titleMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700)),
                      onPressed: () => setState(() => _scanned = false),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCorner({
    double? top,
    double? bottom,
    double? left,
    double? right,
    bool isTopLeft = false,
    bool isTopRight = false,
    bool isBottomLeft = false,
    bool isBottomRight = false,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          border: Border(
            top: (isTopLeft || isTopRight)
                ? const BorderSide(color: Color(0xFFF37721), width: 4)
                : BorderSide.none,
            bottom: (isBottomLeft || isBottomRight)
                ? const BorderSide(color: Color(0xFFF37721), width: 4)
                : BorderSide.none,
            left: (isTopLeft || isBottomLeft)
                ? const BorderSide(color: Color(0xFFF37721), width: 4)
                : BorderSide.none,
            right: (isTopRight || isBottomRight)
                ? const BorderSide(color: Color(0xFFF37721), width: 4)
                : BorderSide.none,
          ),
        ),
      ),
    );
  }
}