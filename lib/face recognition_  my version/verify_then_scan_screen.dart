import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';

import 'face_verification_screen.dart';
import '../../Student/presentaion/screens/QR_scan_page.dart';
import '../../offlline scan QR/ConnectivityService.dart';
import '../../services/secure_storage_service.dart';
import '../../shared/utils/app_colors.dart';

/// Verify face with liveness check, then navigate to QR scan.
/// Works online and offline (offline uses local face embedding match).
class VerifyBeforeScanScreen extends StatefulWidget {
  final String studentId;

  const VerifyBeforeScanScreen({super.key, required this.studentId});

  @override
  State<VerifyBeforeScanScreen> createState() => _VerifyBeforeScanScreenState();
}

class _VerifyBeforeScanScreenState extends State<VerifyBeforeScanScreen> {
  bool _checkedConnectivity = false;
  bool _canShowFaceVerification = false;
  static const String _lastFaceVerifyTsKey = 'last_face_verify_ts';

  @override
  void initState() {
    super.initState();
    _checkConnectivityAndNavigate();
  }

  Future<void> _checkConnectivityAndNavigate() async {
    if (!mounted) return;
    bool isOnline = false;
    try {
      final connectivity = context.read<ConnectivityService_>();
      isOnline = await connectivity.isConnected();
    } catch (e) {
      isOnline = false;
    }

    if (!mounted) return;
    setState(() => _checkedConnectivity = true);

    if (!mounted) return;
    setState(() => _canShowFaceVerification = true);
    if (!isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Offline mode: face verification will use local on-device matching.',
          ),
          backgroundColor: AppColors.warning,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  /// Called when face verification passes.
  /// Adds a short delay to ensure FaceVerificationScreen fully releases
  /// the camera before MobileScanner tries to acquire it.
  Future<void> _onVerified() async {
    if (!mounted) return;
    // ✅ KEY FIX: FaceVerificationScreen holds the front camera via CameraController.
    // MobileScanner needs the back camera, but on some devices the camera subsystem
    // won't release until the previous controller fully disposes.
    // pushReplacement triggers dispose() on FaceVerificationScreen, but the hardware
    // release is async — this delay gives it time to complete.
    await Future.delayed(const Duration(milliseconds: 600));
    await SecureStorageService.setString(
      _lastFaceVerifyTsKey,
      DateTime.now().millisecondsSinceEpoch.toString(),
    );

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ScanQRScreen(studentId: widget.studentId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_checkedConnectivity) {
      return Scaffold(
        backgroundColor: AppColors.bgDark,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: CircularProgressIndicator(
                  color: AppColors.primaryBlue,
                  strokeWidth: 3,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Checking connection...',
                style: GoogleFonts.inter(
                  color: AppColors.textMutedDark,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (!_canShowFaceVerification) {
      return Scaffold(
        backgroundColor: AppColors.bgDark,
        body: Center(
          child: SizedBox(
            width: 44,
            height: 44,
            child: CircularProgressIndicator(
              color: AppColors.primaryBlue,
              strokeWidth: 3,
            ),
          ),
        ),
      );
    }

    return FaceVerificationScreen(
      studentName: widget.studentId,
      onVerified: _onVerified,
    );
  }
}