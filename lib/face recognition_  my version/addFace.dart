import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

import 'FaceEmbeddingService.dart';
import 'face_recognition_service.dart';
import 'polygon_frame_painter.dart';
import '../services/secure_storage_service.dart';
import '../services/storage_keys.dart';
import '../Keys constants.dart';
import '../ustils/supabase_manager.dart';

class _CaptureStep {
  final String label;
  final String instruction;
  final String hint;

  const _CaptureStep({
    required this.label,
    required this.instruction,
    required this.hint,
  });
}

class AddFaceScreen extends StatefulWidget {
  final String studentName;

  const AddFaceScreen({
    super.key,
    required this.studentName,
  });

  @override
  State<AddFaceScreen> createState() => _AddFaceScreenState();
}

class _AddFaceScreenState extends State<AddFaceScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  bool _isProcessing = false;
  bool _isSuccess = false;
  bool _isServerError = false;
  String _statusMessage = '';
  bool _isEnrollmentLocked = false;
  String _registrationLockReason = '';

  final _faceService = FaceRecognitionService();
  final _embeddingService = FaceEmbeddingService();

  late FaceDetector _faceDetector;
  bool _isDetecting = false;
  bool _isStreamActive = false;
  Rect? _trackedFaceRect;

  static const List<_CaptureStep> _steps = [
    _CaptureStep(
      label: 'Front',
      instruction: 'Look straight at the camera',
      hint: 'Keep your face centered in the frame',
    ),
    _CaptureStep(
      label: 'Left',
      instruction: 'Turn your head slightly to the LEFT',
      hint: 'About 15-20 degrees is enough',
    ),
    _CaptureStep(
      label: 'Right',
      instruction: 'Turn your head slightly to the RIGHT',
      hint: 'About 15-20 degrees is enough',
    ),
    _CaptureStep(
      label: 'Up',
      instruction: 'Tilt your head slightly UPWARD',
      hint: 'Just a small tilt, keep face in frame',
    ),
    _CaptureStep(
      label: 'Down',
      instruction: 'Tilt your head slightly DOWNWARD',
      hint: 'Just a small tilt, keep face in frame',
    ),
  ];

  int _currentStep = 0;
  final List<File> _capturedImages = [];
  bool _stepCaptured = false;
  bool _autoCaptureInProgress = false;
  int _stablePoseFrames = 0;
  DateTime _lastAutoCaptureAt = DateTime.fromMillisecondsSinceEpoch(0);
  int? _leftPoseSign;
  int? _upPoseSign;

  late AnimationController _checkController;
  late Animation<double> _checkAnimation;

  bool _isTablet(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return size.shortestSide >= 600;
  }

  double _cameraHeightFraction(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    if (_isTablet(context)) return isLandscape ? 0.70 : 0.62;
    return isLandscape ? 0.55 : 0.65;
  }

  EdgeInsets _bottomPadding(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final isTablet = _isTablet(context);
    return EdgeInsets.fromLTRB(
      isTablet ? 40 : 24,
      isTablet ? 24 : 16,
      isTablet ? 40 : 24,
      (isTablet ? 28 : 20) + bottom,
    );
  }

  double _statusFontSize(BuildContext context) => _isTablet(context) ? 17 : 15;
  double _hintFontSize(BuildContext context) => _isTablet(context) ? 14 : 12;
  double _labelFontSize(BuildContext context) => _isTablet(context) ? 13 : 11;
  double _buttonHeight(BuildContext context) => _isTablet(context) ? 64 : 56;
  double _buttonFontSize(BuildContext context) => _isTablet(context) ? 18 : 16;
  double _circleSize(bool isCurrent) => isCurrent ? 36 : 28;

  double _connectorWidth(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final padding = _isTablet(context) ? 80.0 : 48.0;
    final circles = _steps.length * 36.0;
    final available = screenW - padding - circles;
    final connectors = (_steps.length - 1).toDouble();
    return (available / connectors).clamp(16.0, 40.0);
  }

  @override
  void initState() {
    super.initState();

    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: false,
        enableLandmarks: false,
        enableContours: false,
        enableTracking: false,
        minFaceSize: 0.15,
        performanceMode: FaceDetectorMode.fast,
      ),
    );

    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _checkAnimation = CurvedAnimation(
      parent: _checkController,
      curve: Curves.elasticOut,
    );

    _updateStatusMessage();
    _checkServerEnrollmentLock();
    _initCamera();
    _embeddingService.initialize();
  }

  Future<void> _checkServerEnrollmentLock() async {
    try {
      final row = await SupabaseManager.client
          .from('student')
          .select('face_registered_semester')
          .eq('studentid', widget.studentName)
          .maybeSingle();
      final registeredSemester =
          row?['face_registered_semester']?.toString().trim() ?? '';
      if (!mounted) return;
      if (registeredSemester.isNotEmpty) {
        setState(() {
          _isEnrollmentLocked = true;
          _isProcessing = false;
          _registrationLockReason =
          'Face is already registered for this account on another device.\n'
              'For security, re-registration is blocked.\n'
              'Please contact your instructor to reset face registration.';
          _statusMessage = _registrationLockReason;
        });
      }
    } catch (e) {
      debugPrint('[AddFace] Enrollment lock check skipped: $e');
    }
  }

  void _updateStatusMessage() {
    if (_currentStep < _steps.length) {
      _statusMessage =
      'Step ${_currentStep + 1} of ${_steps.length}: ${_steps[_currentStep].instruction}';
    }
  }

  Future<void> _initCamera() async {
    if (_isEnrollmentLocked) return;
    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
            (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      _cameraController = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await _cameraController!.initialize();
      if (_isEnrollmentLocked) {
        await _cameraController?.dispose();
        _cameraController = null;
        return;
      }
      if (mounted) {
        setState(() {});
        _startFaceTracking();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage =
        'Camera could not be started.\nPlease restart the app and try again.');
      }
    }
  }

  void _startFaceTracking() {
    if (_isEnrollmentLocked) return;
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }
    if (_isStreamActive) return;
    _isStreamActive = true;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_isDetecting) return;
      _isDetecting = true;
      try {
        final inputImage = _convertCameraImage(image);
        if (inputImage == null) return;

        final faces = await _faceDetector.processImage(inputImage);

        if (!mounted) return;

        if (faces.isNotEmpty) {
          final face = faces.first;
          final previewSize = _cameraController!.value.previewSize!;

          final double imgW = previewSize.height;
          final double imgH = previewSize.width;

          final screenSize = MediaQuery.of(context).size;
          final double scaleX = screenSize.width / imgW;
          final double scaleY =
              (screenSize.height * _cameraHeightFraction(context)) / imgH;

          final bb = face.boundingBox;

          // ✅ Mirror the rect to match the Transform-flipped CameraPreview
          final scaledLeft =
              screenSize.width - (bb.left * scaleX) - (bb.width * scaleX);
          final scaledRect = Rect.fromLTWH(
            scaledLeft,
            bb.top * scaleY,
            bb.width * scaleX,
            bb.height * scaleY,
          );

          setState(() => _trackedFaceRect = scaledRect);
          _handleAutoCapture(face);
        } else {
          _stablePoseFrames = 0;
          setState(() => _trackedFaceRect = null);
        }
      } catch (_) {
      } finally {
        _isDetecting = false;
      }
    });
  }

  Future<void> _stopStreamSafely() async {
    if (_isStreamActive && _cameraController != null) {
      try {
        await _cameraController!.stopImageStream();
      } catch (_) {}
      _isStreamActive = false;
    }
  }

  InputImage? _convertCameraImage(CameraImage image) {
    try {
      final camera = _cameraController!.description;
      final rotation =
          InputImageRotationValue.fromRawValue(camera.sensorOrientation) ??
              InputImageRotation.rotation0deg;

      final int width = image.width;
      final int height = image.height;

      if (Platform.isIOS) {
        final format = InputImageFormatValue.fromRawValue(image.format.raw);
        if (format == null) return null;
        final plane = image.planes.first;
        return InputImage.fromBytes(
          bytes: plane.bytes,
          metadata: InputImageMetadata(
            size: Size(width.toDouble(), height.toDouble()),
            rotation: rotation,
            format: format,
            bytesPerRow: plane.bytesPerRow,
          ),
        );
      }

      final yBytes = image.planes[0].bytes;
      final uBytes = image.planes[1].bytes;
      final vBytes = image.planes[2].bytes;
      final yRowStride = image.planes[0].bytesPerRow;
      final uvRowStride = image.planes[1].bytesPerRow;
      final uvPixelStride = image.planes[1].bytesPerPixel ?? 1;

      final nv21 = Uint8List(width * height + (width * height ~/ 2));
      int idx = 0;
      for (int row = 0; row < height; row++) {
        nv21.setRange(idx, idx + width, yBytes, row * yRowStride);
        idx += width;
      }
      for (int row = 0; row < height ~/ 2; row++) {
        for (int col = 0; col < width ~/ 2; col++) {
          final uvIndex = row * uvRowStride + col * uvPixelStride;
          nv21[idx++] = vBytes[uvIndex];
          nv21[idx++] = uBytes[uvIndex];
        }
      }
      return InputImage.fromBytes(
        bytes: nv21,
        metadata: InputImageMetadata(
          size: Size(width.toDouble(), height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: width,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _captureCurrentStep() async {
    if (_isEnrollmentLocked) return;
    if (_isProcessing || _stepCaptured || _autoCaptureInProgress) return;
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    setState(() {
      _isProcessing = true;
      _isServerError = false;
      _statusMessage = 'Capturing...';
    });

    try {
      _autoCaptureInProgress = true;
      await _stopStreamSafely();
      final image = await _cameraController!.takePicture();
      final capturedFile = File(image.path);
      _capturedImages.add(capturedFile);

      setState(() {
        _stepCaptured = true;
        _isProcessing = false;
      });
      _checkController.forward(from: 0);

      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;

      if (_currentStep < _steps.length - 1) {
        setState(() {
          _currentStep++;
          _stepCaptured = false;
          _stablePoseFrames = 0;
          _updateStatusMessage();
        });
        _startFaceTracking();
      } else {
        setState(() {
          _stepCaptured = false;
          _isProcessing = true;
          _statusMessage = 'Registering your face...';
        });
        await _registerAllImages();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _stepCaptured = false;
          _isServerError = false;
          _statusMessage = 'Something went wrong.\nPlease try again.';
        });
        _startFaceTracking();
      }
    } finally {
      _autoCaptureInProgress = false;
      _lastAutoCaptureAt = DateTime.now();
    }
  }

  void _handleAutoCapture(Face face) {
    if (!mounted ||
        _isProcessing ||
        _isSuccess ||
        _stepCaptured ||
        _autoCaptureInProgress) return;
    if (DateTime.now().difference(_lastAutoCaptureAt).inMilliseconds < 900)
      return;

    final aligned = _isCurrentStepPoseAligned(face);
    if (!aligned) {
      _stablePoseFrames = 0;
      return;
    }

    _stablePoseFrames++;
    if (_stablePoseFrames < 4) return;
    _stablePoseFrames = 0;
    unawaited(_captureCurrentStep());
  }

  bool _isCurrentStepPoseAligned(Face face) {
    final yaw = face.headEulerAngleY;
    final pitch = face.headEulerAngleX;
    if (yaw == null || pitch == null) return false;

    switch (_currentStep) {
      case 0: // Front
        return yaw.abs() <= 10 && pitch.abs() <= 12;

      case 1: // Left — with mirrored preview, turning left visually = positive eulerY
        if (yaw.abs() < 12 || pitch.abs() > 20) return false;
        _leftPoseSign ??= yaw >= 0 ? 1 : -1;
        return (yaw >= 0 ? 1 : -1) == _leftPoseSign;

      case 2: // Right — opposite of left
        if (yaw.abs() < 12 || pitch.abs() > 20) return false;
        if (_leftPoseSign == null) return true;
        return (yaw >= 0 ? 1 : -1) == -_leftPoseSign!;

      case 3: // Up
        if (pitch.abs() < 8 || yaw.abs() > 20) return false;
        _upPoseSign ??= pitch >= 0 ? 1 : -1;
        return (pitch >= 0 ? 1 : -1) == _upPoseSign;

      case 4: // Down — opposite of up
        if (pitch.abs() < 8 || yaw.abs() > 20) return false;
        if (_upPoseSign == null) return true;
        return (pitch >= 0 ? 1 : -1) == -_upPoseSign!;

      default:
        return false;
    }
  }

  Future<void> _registerAllImages() async {
    if (_isEnrollmentLocked) return;
    try {
      setState(() => _statusMessage = 'Saving face data for offline use...');
      await _saveEmbeddingLocally();
      debugPrint(
          '[AddFace] 💾 Local face template saved for "${widget.studentName}"');

      if (faceApiFreeMode) {
        await _markFaceRegisteredOnServer();
        if (!mounted) return;
        setState(() {
          _isSuccess = true;
          _isProcessing = false;
          _isServerError = false;
          _statusMessage =
          'Face registered locally!\nOffline verification is ready.';
        });
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) Navigator.pop(context, true);
        return;
      }

      final uploadImage = await _prepareUploadImageForServer();
      final result = await _faceService.addPerson(
        studentName: widget.studentName,
        imageFiles: [uploadImage],
      );
      if (!mounted) return;

      if (result.isSuccess) {
        await _markFaceRegisteredOnServer();
        debugPrint('[AddFace] 🌐 Server registration succeeded.');
        setState(() {
          _isSuccess = true;
          _isProcessing = false;
          _isServerError = false;
          _statusMessage =
          'Face registered successfully!\nOnline + offline verification is ready.';
        });
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) Navigator.pop(context, true);
      } else if (_isFreeTierServerDisableError(result.error)) {
        await _markFaceRegisteredOnServer();
        setState(() {
          _isSuccess = true;
          _isProcessing = false;
          _isServerError = false;
          _statusMessage =
          'Online recognition is disabled on free tier.\nOffline verification is ready.';
        });
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() {
          _isProcessing = false;
          _isServerError = result.isServerError;
          _statusMessage =
              result.error ?? 'Registration failed. Please try again.';
        });
        _startFaceTracking();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _isServerError = false;
          _statusMessage = 'Something went wrong.\nPlease try again.';
        });
        _startFaceTracking();
      }
    }
  }

  Future<void> _markFaceRegisteredOnServer() async {
    try {
      await SupabaseManager.client
          .from('student')
          .update({'face_registered_semester': getCurrentAcademicSemester()})
          .eq('studentid', widget.studentName);
    } catch (e) {
      debugPrint('[AddFace] Could not persist face_registered_semester: $e');
    }
  }

  bool _isFreeTierServerDisableError(String? error) {
    final text = (error ?? '').toLowerCase();
    return text
        .contains('face_recognition_temporarily_disabled_on_free_tier') ||
        text.contains('free server tier');
  }

  Future<File> _prepareUploadImageForServer() async {
    final source = _capturedImages.first;
    try {
      final bytes = await source.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return source;
      final compressed = img.encodeJpg(decoded, quality: 60);
      final compressedFile = File('${source.path}_q60.jpg');
      await compressedFile.writeAsBytes(compressed, flush: true);
      debugPrint(
        '[AddFace] Upload payload reduced to one JPEG image (quality 60).',
      );
      return compressedFile;
    } catch (e) {
      debugPrint('[AddFace] Compression failed, using original image: $e');
      return source;
    }
  }

  Future<void> _saveEmbeddingLocally() async {
    try {
      if (_capturedImages.isEmpty) {
        debugPrint('[AddFace] ⚠️ No images to extract embeddings from.');
        return;
      }

      debugPrint(
          '[AddFace] 🔍 Extracting embeddings from ${_capturedImages.length} image(s)...');

      final embeddings = <List<double>>[];

      for (int i = 0; i < _capturedImages.length; i++) {
        final file = _capturedImages[i];
        final stepLabel =
        i < _steps.length ? _steps[i].label : 'Photo ${i + 1}';
        debugPrint(
            '[AddFace] 📸 Processing image ${i + 1}/${_capturedImages.length} ($stepLabel): ${file.path}');

        final embedding =
        await _embeddingService.extractEmbeddingFromFile(file);

        if (embedding != null) {
          embeddings.add(embedding);
          debugPrint(
              '[AddFace] ✅ Embedding ${i + 1} extracted (length: ${embedding.length})');
        } else {
          debugPrint(
              '[AddFace] ⚠️ Embedding ${i + 1} ($stepLabel) returned null — skipping.');
        }
      }

      if (embeddings.isEmpty) {
        debugPrint(
            '[AddFace] ❌ No valid embeddings extracted — offline verification unavailable.');
        return;
      }

      final finalEmbedding = embeddings.length == 1
          ? embeddings.first
          : _embeddingService.averageEmbeddings(embeddings);

      debugPrint(
          '[AddFace] 🧮 Averaged ${embeddings.length}/${_capturedImages.length} embedding(s) — saving for "${widget.studentName}"');

      await _saveEmbeddingForKnownIds(finalEmbedding);

      debugPrint(
          '[AddFace] 💾 Final averaged embedding saved — offline verification is ready! (used ${embeddings.length}/${_capturedImages.length} images)');
    } catch (e) {
      debugPrint('[AddFace] ❌ _saveEmbeddingLocally failed: $e');
    }
  }

  Future<void> _saveEmbeddingForKnownIds(List<double> embedding) async {
    final candidateKeys = <String>{};
    final primary = widget.studentName.trim();
    if (primary.isNotEmpty) {
      candidateKeys.add(primary);
      candidateKeys.add(_normalizeId(primary));
    }

    final storedStudentId =
    await SecureStorageService.getString(StorageKeys.studentId);
    final storedUserId =
    await SecureStorageService.getString(StorageKeys.userId);
    final storedEmail =
    await SecureStorageService.getString(StorageKeys.userEmail);
    final storedUserName =
    await SecureStorageService.getString(StorageKeys.userName);

    for (final key in [
      storedStudentId,
      storedUserId,
      storedEmail,
      storedUserName
    ]) {
      final value = key?.trim() ?? '';
      if (value.isNotEmpty) {
        candidateKeys.add(value);
        candidateKeys.add(_normalizeId(value));
      }
    }

    for (final key in candidateKeys) {
      await _embeddingService.saveEmbedding(key, embedding);
    }
  }

  String _normalizeId(String raw) {
    final digitsOnly = raw.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.isEmpty) return raw.trim();
    final normalized = digitsOnly.replaceFirst(RegExp(r'^0+'), '');
    return normalized.isEmpty ? '0' : normalized;
  }

  void _resetFlow() {
    if (_isEnrollmentLocked) return;
    _capturedImages.clear();
    _checkController.reset();
    setState(() {
      _currentStep = 0;
      _stepCaptured = false;
      _isProcessing = false;
      _isSuccess = false;
      _isServerError = false;
      _trackedFaceRect = null;
      _stablePoseFrames = 0;
      _autoCaptureInProgress = false;
      _leftPoseSign = null;
      _upPoseSign = null;
      _updateStatusMessage();
    });
    _startFaceTracking();
  }

  @override
  void dispose() {
    _checkController.dispose();
    _faceDetector.close();
    _embeddingService.dispose();
    _stopStreamSafely();
    _cameraController?.dispose();
    super.dispose();
  }

  Color get _statusColor {
    if (_isSuccess) return Colors.green;
    if (_isServerError) return Colors.orange;
    if (_statusMessage.startsWith('Something went wrong') ||
        _statusMessage.contains('No face detected') ||
        _statusMessage.contains('error')) return Colors.redAccent;
    return Colors.white;
  }

  Color get _meshColor {
    if (_isSuccess) return Colors.green;
    if (_stepCaptured) return Colors.green;
    if (_isProcessing) return Colors.orange;
    if (_isServerError) return Colors.orange;
    if (_trackedFaceRect != null) return Colors.cyanAccent;
    if (_statusMessage.startsWith('Something went wrong') ||
        _statusMessage.contains('No face detected')) return Colors.redAccent;
    return Colors.white54;
  }

  Widget _buildStepIndicator(BuildContext context) {
    final connW = _connectorWidth(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_steps.length, (i) {
        final isDone = i < _currentStep || _isSuccess;
        final isCurrent = i == _currentStep && !_isSuccess;
        final circleSize = _circleSize(isCurrent);
        return Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: circleSize,
              height: circleSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDone
                    ? Colors.green
                    : isCurrent
                    ? Colors.blue
                    : Colors.white24,
                border: isCurrent
                    ? Border.all(color: Colors.white, width: 2)
                    : null,
              ),
              child: Center(
                child: isDone
                    ? Icon(Icons.check,
                    color: Colors.white,
                    size: _isTablet(context) ? 18 : 16)
                    : Text(
                  '${i + 1}',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight:
                    isCurrent ? FontWeight.bold : FontWeight.normal,
                    fontSize: isCurrent ? 15 : 13,
                  ),
                ),
              ),
            ),
            if (i < _steps.length - 1)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: connW,
                height: 2,
                color: i < _currentStep ? Colors.green : Colors.white24,
              ),
          ],
        );
      }),
    );
  }

  Widget _buildStepLabels(BuildContext context) {
    final connW = _connectorWidth(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_steps.length, (i) {
        final active = i == _currentStep && !_isSuccess;
        final labelW = 36.0 + connW;
        return SizedBox(
          width: i == 0 || i == _steps.length - 1 ? labelW / 2 + 18 : labelW,
          child: Text(
            _steps[i].label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: active ? Colors.white : Colors.white38,
              fontSize: _labelFontSize(context),
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isReady = _cameraController?.value.isInitialized ?? false;
    final step = _currentStep < _steps.length ? _steps[_currentStep] : null;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final tablet = _isTablet(context);

    final hasError = !_isProcessing &&
        !_isSuccess &&
        (_statusMessage.contains('wrong') ||
            _statusMessage.contains('No face') ||
            _statusMessage.contains('offline') ||
            _statusMessage.contains('internet') ||
            _statusMessage.contains('timed out') ||
            _statusMessage.contains('error') ||
            _statusMessage.contains('Server'));

    if (isLandscape) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(
            'Register Your Face',
            style: TextStyle(color: Colors.white, fontSize: tablet ? 20 : 16),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: Row(
          children: [
            Expanded(
              flex: 3,
              child: isReady
                  ? _buildCameraStack(context, step)
                  : const Center(
                  child: CircularProgressIndicator(color: Colors.white)),
            ),
            SizedBox(
              width: tablet ? 340 : 260,
              child: _buildBottomPanel(context, step, hasError),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          'Register Your Face',
          style: TextStyle(color: Colors.white, fontSize: tablet ? 22 : 18),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back,
              color: Colors.white, size: tablet ? 28 : 24),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: isReady
                ? _buildCameraStack(context, step)
                : const Center(
                child: CircularProgressIndicator(color: Colors.white)),
          ),
          _buildBottomPanel(context, step, hasError),
        ],
      ),
    );
  }

  Widget _buildCameraStack(BuildContext context, _CaptureStep? step) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // ✅ Mirror the preview like a selfie camera
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()..scale(-1.0, 1.0, 1.0),
          child: CameraPreview(_cameraController!),
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: PolygonFramePainter(
              color: _meshColor,
              faceRect: _trackedFaceRect,
            ),
          ),
        ),
        if (_trackedFaceRect == null && !_isProcessing && !_isSuccess)
          Positioned(
            bottom: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'No face detected — move into frame',
                style: TextStyle(
                    color: Colors.white60,
                    fontSize: _isTablet(context) ? 14 : 12),
              ),
            ),
          ),
        if (step != null && !_stepCaptured && !_isProcessing && !_isSuccess)
          Positioned(
            top: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.85),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Text(
                step.instruction,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: _isTablet(context) ? 16 : 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        if (_stepCaptured)
          Positioned(
            top: 16,
            child: ScaleTransition(
              scale: _checkAnimation,
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle,
                        color: Colors.white,
                        size: _isTablet(context) ? 24 : 20),
                    const SizedBox(width: 8),
                    Text(
                      _currentStep < _steps.length - 1
                          ? 'Got it! Next pose...'
                          : 'All photos captured!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: _isTablet(context) ? 16 : 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_isServerError && !_isSuccess)
          Positioned(
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.9),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Connection Issue',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: _isTablet(context) ? 15 : 13,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ),
        if (_isSuccess)
          Positioned.fill(
            child: Container(
              color: Colors.green.withOpacity(0.15),
              child: Center(
                child: Icon(Icons.check_circle,
                    color: Colors.green,
                    size: _isTablet(context) ? 130 : 100),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBottomPanel(
      BuildContext context, _CaptureStep? step, bool hasError) {
    final tablet = _isTablet(context);

    if (_isEnrollmentLocked) {
      return Container(
        padding: _bottomPadding(context),
        color: Colors.black,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _registrationLockReason.isNotEmpty
                  ? _registrationLockReason
                  : 'Face registration is locked for this account.',
              style: TextStyle(
                color: Colors.orange.shade200,
                fontSize: _statusFontSize(context),
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: tablet ? 18 : 14),
            SizedBox(
              width: double.infinity,
              height: _buttonHeight(context),
              child: ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.arrow_back, size: tablet ? 24 : 20),
                label: Text(
                  'Back',
                  style: TextStyle(
                    fontSize: _buttonFontSize(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tablet ? 16 : 14),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: _bottomPadding(context),
      color: Colors.black,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_isSuccess && !hasError) ...[
            _buildStepIndicator(context),
            const SizedBox(height: 6),
            _buildStepLabels(context),
            SizedBox(height: tablet ? 20 : 16),
          ],
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              _statusMessage,
              key: ValueKey(_statusMessage),
              style: TextStyle(
                color: _statusColor,
                fontSize: _statusFontSize(context),
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          if (step != null &&
              !_stepCaptured &&
              !_isProcessing &&
              !_isSuccess &&
              !hasError)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                step.hint,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.45),
                  fontSize: _hintFontSize(context),
                ),
                textAlign: TextAlign.center,
              ),
            ),
          SizedBox(height: tablet ? 24 : 20),
          if (_isProcessing)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: LinearProgressIndicator(
                backgroundColor: Colors.grey.shade800,
                color: Colors.orange,
                minHeight: tablet ? 4 : 3,
              ),
            ),
          if (!hasError)
            SizedBox(
              width: double.infinity,
              height: _buttonHeight(context),
              child: ElevatedButton.icon(
                onPressed: (_isProcessing || _isSuccess || _stepCaptured)
                    ? null
                    : _captureCurrentStep,
                icon: _isProcessing
                    ? SizedBox(
                  width: tablet ? 22 : 20,
                  height: tablet ? 22 : 20,
                  child: const CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
                    : Icon(
                  _isSuccess
                      ? Icons.check_circle
                      : Icons.camera_alt_rounded,
                  size: tablet ? 26 : 22,
                ),
                label: Text(
                  _isProcessing
                      ? (_currentStep >= _steps.length
                      ? 'Registering...'
                      : 'Capturing...')
                      : _isSuccess
                      ? 'Done!'
                      : 'Capture Photo ${_currentStep + 1} of ${_steps.length}',
                  style: TextStyle(
                    fontSize: _buttonFontSize(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isSuccess ? Colors.green : Colors.blue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                  _isSuccess ? Colors.green : Colors.grey,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tablet ? 16 : 14)),
                ),
              ),
            ),
          if (hasError)
            SizedBox(
              width: double.infinity,
              height: _buttonHeight(context),
              child: ElevatedButton.icon(
                onPressed: _resetFlow,
                icon: Icon(Icons.refresh, size: tablet ? 26 : 22),
                label: Text(
                  'Try Again',
                  style: TextStyle(
                    fontSize: _buttonFontSize(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tablet ? 16 : 14)),
                ),
              ),
            ),
          if (_isServerError)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'If the problem persists, contact your instructor.',
                style: TextStyle(
                  color: Colors.orange.withOpacity(0.8),
                  fontSize: _hintFontSize(context),
                ),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}