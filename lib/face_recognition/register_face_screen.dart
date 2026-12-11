// import 'dart:io';
//
// import 'package:camera/camera.dart';
// import 'package:flutter/material.dart';
// import 'package:google_fonts/google_fonts.dart';
// import 'package:shared_preferences/shared_preferences.dart';
//
// import '../shared/utils/app_colors.dart';
// import 'face_recognition_service.dart';
//
// /// Multi-angle pose steps used to build a stronger face template.
// enum _PoseStep { front, left, right }
//
// extension _PoseStepLabels on _PoseStep {
//   String get title {
//     switch (this) {
//       case _PoseStep.front:
//         return 'Look straight ahead';
//       case _PoseStep.left:
//         return 'Turn slightly to the left';
//       case _PoseStep.right:
//         return 'Turn slightly to the right';
//     }
//   }
//
//   String get chipLabel {
//     switch (this) {
//       case _PoseStep.front:
//         return 'Front';
//       case _PoseStep.left:
//         return 'Left';
//       case _PoseStep.right:
//         return 'Right';
//     }
//   }
// }
//
// class RegisterFaceScreen extends StatefulWidget {
//   final String studentId;
//   final String? studentName;
//
//   const RegisterFaceScreen({
//     super.key,
//     required this.studentId,
//     this.studentName,
//   });
//
//   @override
//   State<RegisterFaceScreen> createState() => _RegisterFaceScreenState();
// }
//
// class _RegisterFaceScreenState extends State<RegisterFaceScreen>
//     with SingleTickerProviderStateMixin {
//   final _faceService = FaceRecognitionService();
//
//   CameraController? _cameraController;
//   bool _initializing = false;
//   bool _registering = false;
//   bool _success = false;
//   String? _errorMessage;
//
//   // Multi-angle captures for a more robust template
//   _PoseStep _currentStep = _PoseStep.front;
//   final Map<_PoseStep, File?> _captures = {
//     _PoseStep.front: null,
//     _PoseStep.left: null,
//     _PoseStep.right: null,
//   };
//
//   late AnimationController _pulseController;
//   late Animation<double> _pulseAnimation;
//
//   @override
//   void initState() {
//     super.initState();
//     _pulseController = AnimationController(
//       duration: const Duration(milliseconds: 1600),
//       vsync: this,
//     )..repeat(reverse: true);
//
//     _pulseAnimation = Tween<double>(begin: 0.97, end: 1.03).animate(
//       CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
//     );
//
//     _startCamera();
//   }
//
//   @override
//   void dispose() {
//     _pulseController.dispose();
//     _cameraController?.dispose();
//     super.dispose();
//   }
//
//   Future<void> _startCamera() async {
//     if (_initializing) return;
//     _initializing = true;
//     setState(() => _errorMessage = null);
//
//     try {
//       final cameras = await availableCameras();
//       if (cameras.isEmpty) throw Exception('No cameras available');
//
//       final front = cameras.firstWhere(
//         (c) => c.lensDirection == CameraLensDirection.front,
//         orElse: () => cameras.first,
//       );
//
//       final controller = CameraController(
//         front,
//         ResolutionPreset.medium,
//         enableAudio: false,
//         imageFormatGroup: ImageFormatGroup.jpeg,
//       );
//
//       await controller.initialize();
//
//       if (!mounted) {
//         controller.dispose();
//         return;
//       }
//
//       _cameraController = controller;
//       setState(() {});
//     } catch (e) {
//       if (!mounted) return;
//       setState(() {
//         _errorMessage = 'Camera could not be started. '
//             'Please grant camera permission and try again.';
//       });
//     } finally {
//       _initializing = false;
//     }
//   }
//
//   bool get _allStepsCaptured =>
//       _captures.values.every((file) => file != null);
//
//   Future<void> _captureCurrentStep() async {
//     if (_cameraController == null ||
//         !_cameraController!.value.isInitialized ||
//         _registering) return;
//
//     try {
//       final xFile = await _cameraController!.takePicture();
//       final file = File(xFile.path);
//       if (!await file.exists()) {
//         throw Exception('Failed to capture image');
//       }
//
//       setState(() {
//         _captures[_currentStep] = file;
//       });
//
//       // Move to next angle if available
//       if (_currentStep == _PoseStep.front) {
//         setState(() => _currentStep = _PoseStep.left);
//       } else if (_currentStep == _PoseStep.left) {
//         setState(() => _currentStep = _PoseStep.right);
//       }
//     } catch (e) {
//       if (!mounted) return;
//       setState(() {
//         _errorMessage =
//             'We could not capture this angle. Please hold still and try again.';
//       });
//     }
//   }
//
//   Future<void> _registerTemplate() async {
//     if (_registering ||
//         _cameraController == null ||
//         !_cameraController!.value.isInitialized) return;
//
//     if (!_allStepsCaptured) {
//       setState(() {
//         _errorMessage =
//             'Please complete all three angles before creating your face template.';
//       });
//       return;
//     }
//
//     setState(() {
//       _registering = true;
//       _errorMessage = null;
//     });
//
//     try {
//       // Register each captured angle against the same personId
//       final poses = <String, File>{
//         'front': _captures[_PoseStep.front]!,
//         'left': _captures[_PoseStep.left]!,
//         'right': _captures[_PoseStep.right]!,
//       };
//
//       for (final entry in poses.entries) {
//         final result = await _faceService.addPerson(
//           imageFile: entry.value,
//           personId: widget.studentId,
//           name: widget.studentName,
//           pose: entry.key,
//         );
//
//         if (!result.success) {
//           if (!mounted) return;
//           setState(() {
//             _registering = false;
//             _errorMessage = result.errorMessage ??
//                 'Template creation failed on the ${entry.key} angle. Please try again.';
//           });
//           return;
//         }
//       }
//
//       // Persist template registration flag for this student
//       final prefs = await SharedPreferences.getInstance();
//       await prefs.setBool(
//         'face_template_registered_${widget.studentId}',
//         true,
//       );
//
//       if (!mounted) return;
//       setState(() {
//         _success = true;
//         _registering = false;
//       });
//     } catch (e) {
//       if (!mounted) return;
//       setState(() {
//         _errorMessage = 'An unexpected error occurred. Please try again.';
//         _registering = false;
//       });
//     }
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final cameraReady = _cameraController?.value.isInitialized == true;
//
//     return Scaffold(
//       backgroundColor: const Color(0xFF0D1321),
//       extendBodyBehindAppBar: true,
//       appBar: AppBar(
//         backgroundColor: Colors.transparent,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.arrow_back_rounded, color: Colors.white.withOpacity(0.9)),
//           onPressed: () => Navigator.pop(context),
//         ),
//         title: Text(
//           'Register Face',
//           style: GoogleFonts.inter(
//             color: Colors.white,
//             fontWeight: FontWeight.w700,
//             fontSize: 18,
//           ),
//         ),
//         centerTitle: true,
//       ),
//       body: _success ? _buildSuccessView() : _buildMainView(cameraReady),
//     );
//   }
//
//   Widget _buildMainView(bool cameraReady) {
//     return Stack(
//       children: [
//         if (cameraReady)
//           Positioned.fill(child: CameraPreview(_cameraController!))
//         else if (!_initializing && _errorMessage != null)
//           _buildErrorView()
//         else
//           _buildLoadingView(),
//
//         Positioned.fill(
//           child: Container(
//             decoration: BoxDecoration(
//               gradient: LinearGradient(
//                 begin: Alignment.topCenter,
//                 end: Alignment.bottomCenter,
//                 colors: [
//                   Colors.black.withOpacity(0.6),
//                   Colors.transparent,
//                   Colors.black.withOpacity(0.8),
//                 ],
//                 stops: const [0.0, 0.4, 1.0],
//               ),
//             ),
//           ),
//         ),
//
//         if (cameraReady)
//           Center(
//             child: AnimatedBuilder(
//               animation: _pulseAnimation,
//               builder: (context, child) {
//                 return Transform.scale(
//                   scale: _pulseAnimation.value,
//                   child: Container(
//                     width: 260,
//                     height: 340,
//                     decoration: BoxDecoration(
//                       borderRadius: BorderRadius.circular(180),
//                       border: Border.all(
//                         color: AppColors.primaryBlue.withOpacity(0.7),
//                         width: 3,
//                       ),
//                     ),
//                   ),
//                 );
//               },
//             ),
//           ),
//
//         Positioned(
//           top: MediaQuery.of(context).padding.top + 70,
//           left: 20,
//           right: 20,
//           child: _buildInfoCard(),
//         ),
//
//         if (_errorMessage != null && cameraReady)
//           Positioned(
//             left: 20,
//             right: 20,
//             top: MediaQuery.of(context).padding.top + 200,
//             child: _buildErrorBanner(),
//           ),
//
//         Positioned(
//           bottom: MediaQuery.of(context).padding.bottom + 40,
//           left: 24,
//           right: 24,
//           child: _buildBottomSection(),
//         ),
//       ],
//     );
//   }
//
//   Widget _buildLoadingView() {
//     return Center(
//       child: Column(
//         mainAxisAlignment: MainAxisAlignment.center,
//         children: [
//           CircularProgressIndicator(color: AppColors.accentCyan, strokeWidth: 3),
//           const SizedBox(height: 20),
//           Text(
//             'Starting camera…',
//             style: GoogleFonts.inter(
//               color: Colors.white.withOpacity(0.9),
//               fontSize: 16,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildErrorView() {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.all(32),
//         child: Column(
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             Icon(Icons.error_outline_rounded, size: 64, color: AppColors.accentRed),
//             const SizedBox(height: 24),
//             Text(
//               _errorMessage ?? 'An error occurred.',
//               textAlign: TextAlign.center,
//               style: GoogleFonts.inter(color: Colors.white.withOpacity(0.9), fontSize: 15),
//             ),
//             const SizedBox(height: 24),
//             ElevatedButton(
//               onPressed: _startCamera,
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: AppColors.primaryBlue,
//                 foregroundColor: Colors.white,
//                 shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
//               ),
//               child: const Text('Try Again'),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
//
//   Widget _buildInfoCard() {
//     return Container(
//       padding: const EdgeInsets.all(20),
//       decoration: BoxDecoration(
//         color: Colors.white.withOpacity(0.08),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(color: Colors.white.withOpacity(0.12)),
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
//                 child: const Icon(Icons.face_rounded, color: Colors.white, size: 24),
//               ),
//               const SizedBox(width: 14),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       'Create Face Template',
//                       style: GoogleFonts.inter(
//                         fontSize: 17,
//                         fontWeight: FontWeight.w700,
//                         color: Colors.white,
//                       ),
//                     ),
//                     const SizedBox(height: 4),
//                     Text(
//                       _currentStep.title,
//                       style: GoogleFonts.inter(
//                         fontSize: 12,
//                         color: Colors.white.withOpacity(0.6),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildErrorBanner() {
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
//                 height: 1.4,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildBottomSection() {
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
//               Row(
//                 mainAxisAlignment: MainAxisAlignment.center,
//                 children: _PoseStep.values.map((step) {
//                   final captured = _captures[step] != null;
//                   final isCurrent = step == _currentStep;
//                   return Container(
//                     margin: const EdgeInsets.symmetric(horizontal: 4),
//                     padding:
//                         const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//                     decoration: BoxDecoration(
//                       borderRadius: BorderRadius.circular(20),
//                       border: Border.all(
//                         color: captured
//                             ? AppColors.accentGreen
//                             : isCurrent
//                                 ? AppColors.accentCyan
//                                 : Colors.white.withOpacity(0.25),
//                       ),
//                       color: captured
//                           ? AppColors.accentGreen.withOpacity(0.18)
//                           : isCurrent
//                               ? AppColors.accentCyan.withOpacity(0.18)
//                               : Colors.white.withOpacity(0.03),
//                     ),
//                     child: Row(
//                       children: [
//                         Icon(
//                           captured
//                               ? Icons.check_circle_rounded
//                               : Icons.radio_button_unchecked,
//                           size: 14,
//                           color: captured
//                               ? AppColors.accentGreen
//                               : isCurrent
//                                   ? AppColors.accentCyan
//                                   : Colors.white.withOpacity(0.6),
//                         ),
//                         const SizedBox(width: 6),
//                         Text(
//                           step.chipLabel,
//                           style: GoogleFonts.inter(
//                             fontSize: 11,
//                             fontWeight:
//                                 captured || isCurrent ? FontWeight.w600 : FontWeight.w500,
//                             color: Colors.white.withOpacity(0.9),
//                           ),
//                         ),
//                       ],
//                     ),
//                   );
//                 }).toList(),
//               ),
//               const SizedBox(height: 16),
//               Text(
//                 _allStepsCaptured
//                     ? 'All angles captured. Create your encrypted face template.'
//                     : 'Position your face in the frame',
//                 style: GoogleFonts.inter(
//                   fontSize: 17,
//                   fontWeight: FontWeight.w700,
//                   color: Colors.white,
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//               const SizedBox(height: 8),
//               Text(
//                 _allStepsCaptured
//                     ? 'We will securely store a multi-angle face template to verify it is really you before every attendance scan.'
//                     : 'Ensure good lighting, keep your face inside the frame and follow the on-screen angle instructions.',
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
//             onPressed: _registering
//                 ? null
//                 : () {
//                     if (_allStepsCaptured) {
//                       _registerTemplate();
//                     } else {
//                       _captureCurrentStep();
//                     }
//                   },
//             style: ElevatedButton.styleFrom(
//               backgroundColor: AppColors.primaryBlue,
//               disabledBackgroundColor: AppColors.primaryBlue.withOpacity(0.5),
//               foregroundColor: Colors.white,
//               elevation: 0,
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(16),
//               ),
//             ),
//             child: _registering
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
//                       Icon(
//                         _allStepsCaptured
//                             ? Icons.shield_moon_rounded
//                             : Icons.add_a_photo_rounded,
//                         color: Colors.white,
//                         size: 22,
//                       ),
//                       const SizedBox(width: 10),
//                       Text(
//                         _allStepsCaptured ? 'Create Face Template' : 'Capture Angle',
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
//
//   Widget _buildSuccessView() {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.all(32),
//         child: Column(
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             Container(
//               padding: const EdgeInsets.all(28),
//               decoration: BoxDecoration(
//                 color: AppColors.accentGreen.withOpacity(0.2),
//                 shape: BoxShape.circle,
//               ),
//               child: Icon(
//                 Icons.check_circle_rounded,
//                 color: AppColors.accentGreen,
//                 size: 72,
//               ),
//             ),
//             const SizedBox(height: 28),
//             Text(
//               'Face Registered Successfully',
//               style: GoogleFonts.inter(
//                 fontSize: 22,
//                 fontWeight: FontWeight.w800,
//                 color: Colors.white,
//               ),
//               textAlign: TextAlign.center,
//             ),
//             const SizedBox(height: 12),
//             Text(
//               'You can now verify your identity before scanning QR codes for attendance.',
//               style: GoogleFonts.inter(
//                 fontSize: 15,
//                 color: Colors.white.withOpacity(0.8),
//                 height: 1.5,
//               ),
//               textAlign: TextAlign.center,
//             ),
//             const SizedBox(height: 36),
//             SizedBox(
//               width: double.infinity,
//               height: 54,
//               child: ElevatedButton(
//                 onPressed: () => Navigator.pop(context, true),
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: AppColors.accentGreen,
//                   foregroundColor: Colors.white,
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(16),
//                   ),
//                 ),
//                 child: Text(
//                   'Done',
//                   style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }
//
// import 'package:flutter/material.dart';
// import '../face recognition_  my version/addFace.dart';
//
// /// Screen to register face for a student. Wraps [AddFaceScreen] so callers can use
// /// [studentId] and [studentName]; [AddFaceScreen] uses [studentName] for the template.
// class RegisterFaceScreen extends StatelessWidget {
//   final String studentId;
//   final String? studentName;
//
//   const RegisterFaceScreen({
//     super.key,
//     required this.studentId,
//     this.studentName,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return AddFaceScreen(studentName: studentName ?? '');
//   }
// }
