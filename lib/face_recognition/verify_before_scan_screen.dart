// import 'dart:io';
// 
// import 'package:camera/camera.dart';
// import 'package:flutter/material.dart';
// import 'package:google_fonts/google_fonts.dart';
// 
// import '../shared/utils/app_colors.dart';
// import 'face_recognition_service.dart';
// import '../Student/presentaion/screens/QR_scan_page.dart';
// 
// class VerifyBeforeScanScreen extends StatefulWidget {
//   final String studentId;
//   const VerifyBeforeScanScreen({super.key, required this.studentId});
//   @override
//   State<VerifyBeforeScanScreen> createState() => _VerifyBeforeScanScreenState();
// }
// class _VerifyBeforeScanScreenState extends State<VerifyBeforeScanScreen>
//     with SingleTickerProviderStateMixin {
//   final _faceService = FaceRecognitionService();
//   CameraController? _cameraController;
//   bool _initializingCamera = false;
//   bool _verifying = false;
//   bool _verificationSuccess = false;
//   String? _errorMessage;
//   bool _apiAvailable = true;
//   late AnimationController _pulseController;
//   late Animation<double> _pulseAnimation;
//   @override
//   void initState() {
//     super.initState();
//     _pulseController = AnimationController(
//       duration: const Duration(milliseconds: 1800),
//       vsync: this,
//     )..repeat(reverse: true);
//     _pulseAnimation = Tween<double>(begin: 0.96, end: 1.04).animate(
//       CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
//     );
//     _checkApiAndStartCamera();
//   }
//   @override
//   void dispose() {
//     _pulseController.dispose();
//     _cameraController?.dispose();
//     super.dispose();
//   }
//   Future<void> _checkApiAndStartCamera() async {
//     setState(() {
//       _errorMessage = null;
//       _apiAvailable = true;
//     });
//     final health = await _faceService.checkHealth();
//     if (!mounted) return;
//     if (!health.success) {
//       setState(() {
//         _apiAvailable = false;
//         _errorMessage = health.errorMessage ??
//             'Face recognition service is unavailable. Please try again later.';
//       });
//       return;
//     }
//     await _startFrontCamera();
//   }
//   Future<void> _startFrontCamera() async {
//     if (_initializingCamera) return;
//     _initializingCamera = true;
//     setState(() => _errorMessage = null);
//     try {
//       final cameras = await availableCameras();
//       if (cameras.isEmpty) {
//         throw Exception('No cameras available');
//       }
//       final front = cameras.firstWhere(
//         (c) => c.lensDirection == CameraLensDirection.front,
//         orElse: () => cameras.first,
//       );
//       final controller = CameraController(
//         front,
//         ResolutionPreset.medium,
//         enableAudio: false,
//         imageFormatGroup: ImageFormatGroup.jpeg,
//       );
//       await controller.initialize();
//       if (!mounted) {
//         controller.dispose();
//         return;
//       }
//       _cameraController = controller;
//       setState(() {});
//     } catch (e) {
//       if (!mounted) return;
//       setState(() {
//         _errorMessage = 'Camera could not be started. '
//             'Please grant camera permission and try again.';
//       });
//     } finally {
//       _initializingCamera = false;
//     }
//   }
//   String _mapVerificationError(String? raw) {
//     final lower = (raw ?? '').toLowerCase();
//     if (lower.contains('not registered') ||
//         lower.contains('template') ||
//         lower.contains('person not found')) {
//       return 'Face template not found. Please register your face from your profile before scanning.';
//     }
//     if (lower.contains('no face') ||
//         lower.contains('invalid image') ||
//         lower.contains('face not detected')) {
//       return 'We couldn\'t clearly detect your face. Make sure your whole face is inside the frame and try again.';
//     }
//     if (lower.contains('service') ||
//         lower.contains('unavailable') ||
//         lower.contains('timeout')) {
//       return 'Face verification service is temporarily unavailable. Please try again in a moment.';
//     }
//     if (lower.contains('network') ||
//         lower.contains('socket') ||
//         lower.contains('connection')) {
//       return 'No stable network connection. Connect to the internet and try again.';
//     }
//     return 'We couldn\'t verify your identity. Please try again in good lighting.';
//   }
//   Future<void> _captureAndVerify() async {
//     if (_verifying ||
//         _cameraController == null ||
//         !_cameraController!.value.isInitialized ||
//         !_apiAvailable) return;
//     setState(() {
//       _verifying = true;
//       _errorMessage = null;
//     });
//     try {
//       final xFile = await _cameraController!.takePicture();
//       final file = File(xFile.path);
//       if (!await file.exists()) {
//         throw Exception('Failed to capture image');
//       }
//       if (!mounted) return;
//       final result = await _faceService.verifyFace(
//         imageFile: file,
//         personId: widget.studentId,
//       );
//       if (!mounted) return;
//       if (result.success) {
//         setState(() {
//           _verificationSuccess = true;
//           _verifying = false;
//         });
//         _showSuccessAndNavigate();
//       } else {
//         final friendly = _mapVerificationError(result.errorMessage);
//         setState(() {
//           _errorMessage = friendly;
//           _verifying = false;
//         });
//       }
//     } catch (e) {
//       if (!mounted) return;
//       setState(() {
//         _errorMessage = _mapVerificationError(e.toString());
//         _verifying = false;
//       });
//     }
//   }
//   void _showSuccessAndNavigate() {
//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (ctx) => _SuccessDialog(),
//     );
//     Future.delayed(const Duration(milliseconds: 1800), () {
//       if (!mounted) return;
//       Navigator.pop(context);
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(
//           builder: (_) => ScanQRScreen(studentId: widget.studentId),
//         ),
//       );
//     });
//   }
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final isDark = theme.brightness == Brightness.dark;
//     final cameraReady = _cameraController?.value.isInitialized == true;
//     return Scaffold(
//       backgroundColor: isDark ? const Color(0xFF0A0E17) : const Color(0xFF0D1321),
//       extendBodyBehindAppBar: true,
//       appBar: AppBar(
//         backgroundColor: Colors.transparent,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.close_rounded, color: Colors.white.withOpacity(0.9)),
//           onPressed: () => Navigator.pop(context),
//         ),
//         title: Text(
//           'Verify Identity',
//           style: GoogleFonts.inter(
//             color: Colors.white,
//             fontWeight: FontWeight.w700,
//             fontSize: 18,
//           ),
//         ),
//         centerTitle: true,
//       ),
//       body: Stack(
//         children: [
//           if (cameraReady)
//             Positioned.fill(
//               child: CameraPreview(_cameraController!),
//             )
//           else if (!_initializingCamera && _errorMessage != null)
//             _buildErrorState(isDark)
//           else
//             _buildLoadingState(isDark),
//           Positioned.fill(
//             child: Container(
//               decoration: BoxDecoration(
//                 gradient: LinearGradient(
//                   begin: Alignment.topCenter,
//                   end: Alignment.bottomCenter,
//                   colors: [
//                     Colors.black.withOpacity(0.7),
//                     Colors.transparent,
//                     Colors.black.withOpacity(0.85),
//                   ],
//                   stops: const [0.0, 0.35, 1.0],
//                 ),
//               ),
//             ),
//           ),
//           if (cameraReady && !_verificationSuccess)
//             Center(
//               child: AnimatedBuilder(
//                 animation: _pulseAnimation,
//                 builder: (context, child) {
//                   return Transform.scale(
//                     scale: _pulseAnimation.value,
//                     child: Container(
//                       width: 260,
//                       height: 340,
//                       decoration: BoxDecoration(
//                         borderRadius: BorderRadius.circular(180),
//                         border: Border.all(
//                           color: _verifying
//                               ? AppColors.accentCyan.withOpacity(0.6)
//                               : AppColors.accentGreen.withOpacity(0.8),
//                           width: 3,
//                         ),
//                       ),
//                     ),
//                   );
//                 },
//               ),
//             ),
//           Positioned(
//             top: MediaQuery.of(context).padding.top + 70,
//             left: 20,
//             right: 20,
//             child: _buildStatusCard(isDark),
//           ),
//           if (_errorMessage != null && cameraReady)
//             Positioned(
//               left: 20,
//               right: 20,
//               top: MediaQuery.of(context).padding.top + 180,
//               child: _buildErrorBanner(isDark),
//             ),
//           Positioned(
//             bottom: MediaQuery.of(context).padding.bottom + 40,
//             left: 24,
//             right: 24,
//             child: _buildBottomSection(isDark),
//           ),
//         ],
//       ),
//     );
//   }
//   Widget _buildLoadingState(bool isDark) {
//     return Center(
//       child: Column(
//         mainAxisAlignment: MainAxisAlignment.center,
//         children: [
//           SizedBox(
//             width: 48,
//             height: 48,
//             child: CircularProgressIndicator(
//               color: AppColors.accentCyan,
//               strokeWidth: 3,
//             ),
//           ),
//           const SizedBox(height: 20),
//           Text(
//             'Starting camera…',
//             style: GoogleFonts.inter(
//               color: Colors.white.withOpacity(0.9),
//               fontSize: 16,
//               fontWeight: FontWeight.w500,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//   Widget _buildErrorState(bool isDark) {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.all(32),
//         child: Column(
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             Container(
//               padding: const EdgeInsets.all(24),
//               decoration: BoxDecoration(
//                 color: AppColors.accentRed.withOpacity(0.15),
//                 shape: BoxShape.circle,
//               ),
//               child: Icon(
//                 Icons.error_outline_rounded,
//                 size: 64,
//                 color: AppColors.accentRed,
//               ),
//             ),
//             const SizedBox(height: 24),
//             Text(
//               'Unable to Start',
//               style: GoogleFonts.inter(
//                 color: Colors.white,
//                 fontSize: 22,
//                 fontWeight: FontWeight.w700,
//               ),
//             ),
//             const SizedBox(height: 12),
//             Text(
//               _errorMessage ?? 'An error occurred.',
//               textAlign: TextAlign.center,
//               style: GoogleFonts.inter(
//                 color: Colors.white.withOpacity(0.8),
//                 fontSize: 15,
//                 height: 1.5,
//               ),
//             ),
//             const SizedBox(height: 32),
//             Row(
//               mainAxisAlignment: MainAxisAlignment.center,
//               children: [
//                 TextButton(
//                   onPressed: () => Navigator.pop(context),
//                   child: Text(
//                     'Go Back',
//                     style: GoogleFonts.inter(
//                       color: Colors.white.withOpacity(0.8),
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),
//                 ),
//                 const SizedBox(width: 16),
//                 ElevatedButton(
//                   onPressed: _checkApiAndStartCamera,
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: AppColors.primaryBlue,
//                     foregroundColor: Colors.white,
//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(14),
//                     ),
//                     padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
//                   ),
//                   child: Text(
//                     'Try Again',
//                     style: GoogleFonts.inter(fontWeight: FontWeight.w600),
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ),
//       ),
//     );
//   }
//   Widget _buildStatusCard(bool isDark) {
//     return Container(
//       padding: const EdgeInsets.all(20),
//       decoration: BoxDecoration(
//         color: Colors.white.withOpacity(0.08),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(
//           color: Colors.white.withOpacity(0.12),
//           width: 1,
//         ),
//       ),
//       child: Column(
//         children: [
//           Row(
//             children: [
//               Container(
//                 padding: const EdgeInsets.all(12),
//                 decoration: BoxDecoration(
//                   gradient: AppColors.primaryGradient,
//                   borderRadius: BorderRadius.circular(14),
//                 ),
//                 child: const Icon(
//                   Icons.face_retouching_natural_rounded,
//                   color: Colors.white,
//                   size: 24,
//                 ),
//               ),
//               const SizedBox(width: 14),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       'Step 1 of 2',
//                       style: GoogleFonts.inter(
//                         fontSize: 12,
//                         fontWeight: FontWeight.w600,
//                         color: Colors.white.withOpacity(0.6),
//                       ),
//                     ),
//                     const SizedBox(height: 2),
//                     Text(
//                       'Face Verification',
//                       style: GoogleFonts.inter(
//                         fontSize: 17,
//                         fontWeight: FontWeight.w700,
//                         color: Colors.white,
//                       ),
//                     ),
//                     const SizedBox(height: 2),
//                     Text(
//                       'Linked ID: ${widget.studentId}',
//                       style: GoogleFonts.inter(
//                         fontSize: 11,
//                         color: Colors.white.withOpacity(0.55),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),
//           const SizedBox(height: 14),
//           ClipRRect(
//             borderRadius: BorderRadius.circular(4),
//             child: LinearProgressIndicator(
//               value: _verificationSuccess ? 1.0 : 0.5,
//               backgroundColor: Colors.white.withOpacity(0.15),
//               valueColor: AlwaysStoppedAnimation<Color>(
//                 _verificationSuccess ? AppColors.accentGreen : AppColors.primaryBlue,
//               ),
//               minHeight: 4,
//             ),
//           ),
//           const SizedBox(height: 10),
//           Row(
//             children: [
//               Container(
//                 width: 8,
//                 height: 8,
//                 decoration: BoxDecoration(
//                   shape: BoxShape.circle,
//                   color: _apiAvailable
//                       ? AppColors.accentGreen
//                       : AppColors.accentRed,
//                 ),
//               ),
//               const SizedBox(width: 8),
//               Text(
//                 _apiAvailable
//                     ? 'Secure channel online'
//                     : 'Service offline – tap “Try Again”',
//                 style: GoogleFonts.inter(
//                   fontSize: 11,
//                   color: Colors.white.withOpacity(0.7),
//                 ),
//               ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }
//   Widget _buildErrorBanner(bool isDark) {
//     return Container(
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: AppColors.accentRed.withOpacity(0.2),
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: AppColors.accentRed.withOpacity(0.4)),
//       ),
//       child: Row(
//         children: [
//           Icon(Icons.warning_amber_rounded, color: AppColors.accentRed, size: 24),
//           const SizedBox(width: 12),
//           Expanded(
//             child: Text(
//               _errorMessage!,
//               style: GoogleFonts.inter(
//                 color: Colors.white,
//                 fontSize: 13,
//                 fontWeight: FontWeight.w500,
//                 height: 1.4,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//   Widget _buildBottomSection(bool isDark) {
//     return Column(
//       mainAxisSize: MainAxisSize.min,
//       children: [
//         Container(
//           padding: const EdgeInsets.all(24),
//           decoration: BoxDecoration(
//             color: Colors.white.withOpacity(0.06),
//             borderRadius: BorderRadius.circular(20),
//             border: Border.all(color: Colors.white.withOpacity(0.1)),
//           ),
//           child: Column(
//             children: [
//               Icon(
//                 Icons.verified_user_outlined,
//                 color: AppColors.accentCyan.withOpacity(0.9),
//                 size: 40,
//               ),
//               const SizedBox(height: 14),
//               Text(
//                 'Position your face in the frame',
//                 style: GoogleFonts.inter(
//                   fontSize: 17,
//                   fontWeight: FontWeight.w700,
//                   color: Colors.white,
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//               const SizedBox(height: 8),
//               Text(
//                 _apiAvailable
//                     ? 'Ensure good lighting and look directly at the camera. '
//                         'Tap the button below to verify your identity.'
//                     : 'Face verification service is currently offline. '
//                         'Use “Try Again” above to reconnect before verifying.',
//                 style: GoogleFonts.inter(
//                   fontSize: 13,
//                   color: Colors.white.withOpacity(0.7),
//                   height: 1.5,
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//             ],
//           ),
//         ),
//         const SizedBox(height: 20),
//         SizedBox(
//           width: double.infinity,
//           height: 56,
//           child: ElevatedButton(
//             onPressed: _verifying || !_apiAvailable ? null : _captureAndVerify,
//             style: ElevatedButton.styleFrom(
//               backgroundColor: AppColors.accentGreen,
//               disabledBackgroundColor: AppColors.accentGreen.withOpacity(0.5),
//               foregroundColor: Colors.white,
//               elevation: 0,
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(16),
//               ),
//             ),
//             child: _verifying
//                 ? SizedBox(
//                     width: 24,
//                     height: 24,
//                     child: CircularProgressIndicator(
//                       color: Colors.white,
//                       strokeWidth: 2,
//                     ),
//                   )
//                 : Row(
//                     mainAxisAlignment: MainAxisAlignment.center,
//                     children: [
//                       Icon(Icons.face_rounded, color: Colors.white, size: 22),
//                       const SizedBox(width: 10),
//                       Text(
//                         'Verify My Face',
//                         style: GoogleFonts.inter(
//                           fontSize: 16,
//                           fontWeight: FontWeight.w700,
//                         ),
//                       ),
//                     ],
//                   ),
//           ),
//         ),
//       ],
//     );
//   }
// }
// class _SuccessDialog extends StatelessWidget {
//   @override
//   Widget build(BuildContext context) {
//     return Center(
//       child: Container(
//         margin: const EdgeInsets.all(32),
//         padding: const EdgeInsets.all(32),
//         decoration: BoxDecoration(
//           color: const Color(0xFF151D2E),
//           borderRadius: BorderRadius.circular(24),
//           border: Border.all(color: AppColors.accentGreen.withOpacity(0.4)),
//           boxShadow: [
//             BoxShadow(
//               color: AppColors.accentGreen.withOpacity(0.2),
//               blurRadius: 24,
//               spreadRadius: 2,
//             ),
//           ],
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             TweenAnimationBuilder<double>(
//               tween: Tween(begin: 0.8, end: 1.0),
//               duration: const Duration(milliseconds: 450),
//               curve: Curves.easeOutBack,
//               builder: (context, value, child) {
//                 return Transform.scale(scale: value, child: child);
//               },
//               child: Container(
//                 padding: const EdgeInsets.all(24),
//                 decoration: BoxDecoration(
//                   color: AppColors.accentGreen.withOpacity(0.2),
//                   shape: BoxShape.circle,
//                 ),
//                 child: Icon(
//                   Icons.verified_user_rounded,
//                   color: AppColors.accentGreen,
//                   size: 56,
//                 ),
//               ),
//             ),
//             const SizedBox(height: 24),
//             Text(
//               'Identity Verified',
//               style: GoogleFonts.inter(
//                 fontSize: 22,
//                 fontWeight: FontWeight.w800,
//                 color: Colors.white,
//               ),
//             ),
//             const SizedBox(height: 8),
//             Text(
//               'You can now scan the QR code',
//               style: GoogleFonts.inter(
//                 fontSize: 15,
//                 color: Colors.white.withOpacity(0.7),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }
// 