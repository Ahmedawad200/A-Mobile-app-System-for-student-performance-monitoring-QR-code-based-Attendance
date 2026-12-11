import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../face recognition_  my version/FaceEmbeddingService.dart';
import '../../face recognition_  my version/polygon_frame_painter.dart';
import '../../shared/utils/app_colors.dart';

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

class FacultyAddFaceScreen extends StatefulWidget {
  final String facultyId;
  final String userType;
  final String displayName;

  const FacultyAddFaceScreen({
    super.key,
    required this.facultyId,
    required this.userType,
    required this.displayName,
  });

  @override
  State<FacultyAddFaceScreen> createState() => _FacultyAddFaceScreenState();
}

class _FacultyAddFaceScreenState extends State<FacultyAddFaceScreen>
    with SingleTickerProviderStateMixin {

  CameraController? _cameraController;
  bool _isStreamActive = false;
  bool _isDetecting = false;
  Rect? _trackedFaceRect;

  bool _isProcessing = false;
  bool _isSuccess = false;
  String _statusMessage = '';

  late FaceDetector _faceDetector;
  final _embeddingService = FaceEmbeddingService();

  static const List<_CaptureStep> _steps = [
    _CaptureStep(
      label: 'Front',
      instruction: 'Look straight at the camera',
      hint: 'Keep your face centered in the frame',
    ),
    _CaptureStep(
      label: 'Left',
      instruction: 'Turn your head slightly to the LEFT',
      hint: 'About 15–20 degrees is enough',
    ),
    _CaptureStep(
      label: 'Right',
      instruction: 'Turn your head slightly to the RIGHT',
      hint: 'About 15–20 degrees is enough',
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
  int? _upPoseSign;

  // ── Pose history for rolling average ─────────────────────────────────────────
  final List<double> _recentYaws = [];
  final List<double> _recentPitches = [];
  static const int _historySize = 5;

  late AnimationController _checkController;
  late Animation<double> _checkAnimation;

  bool _isTablet(BuildContext context) =>
      MediaQuery.of(context).size.shortestSide >= 600;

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
    _initCamera();
    _embeddingService.initialize();
  }

  void _updateStatusMessage() {
    if (_currentStep < _steps.length) {
      _statusMessage =
      'Step ${_currentStep + 1} of ${_steps.length}: ${_steps[_currentStep].instruction}';
    }
  }

  Future<void> _initCamera() async {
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
      if (mounted) {
        setState(() {});
        _startFaceTracking();
      }
    } catch (e) {
      debugPrint('[FacultyFace] ❌ Camera init error: $e');
      if (mounted) {
        setState(() => _statusMessage =
        'Camera could not be started.\nPlease restart the app and try again.');
      }
    }
  }

  void _startFaceTracking() {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized) return;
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

          // ── Mirror the X coordinate to match the flipped preview ──────────
          final mirroredLeft =
              screenSize.width - (bb.left * scaleX) - (bb.width * scaleX);

          setState(() {
            _trackedFaceRect = Rect.fromLTWH(
              mirroredLeft,
              bb.top * scaleY,
              bb.width * scaleX,
              bb.height * scaleY,
            );
          });
          _handleAutoCapture(face);
        } else {
          _stablePoseFrames = 0;
          _recentYaws.clear();
          _recentPitches.clear();
          setState(() => _trackedFaceRect = null);
        }
      } catch (e) {
        debugPrint('[FacultyFace] Stream error: $e');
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
    } catch (e) {
      debugPrint('[FacultyFace] _convertCameraImage error: $e');
      return null;
    }
  }

  // ── Flip captured image horizontally before embedding extraction ─────────────
  Future<File> _flipImageHorizontally(File file) async {
    try {
      final bytes = await file.readAsBytes();
      final original = img.decodeImage(bytes);
      if (original == null) return file;
      final flipped = img.flipHorizontal(original);
      final flippedBytes = img.encodeJpg(flipped);
      await file.writeAsBytes(flippedBytes);
      return file;
    } catch (e) {
      debugPrint('[FacultyFace] _flipImageHorizontally error: $e');
      return file;
    }
  }

  Future<void> _captureCurrentStep() async {
    if (_isProcessing || _stepCaptured || _autoCaptureInProgress) return;
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Capturing...';
    });

    try {
      _autoCaptureInProgress = true;
      await _stopStreamSafely();
      final image = await _cameraController!.takePicture();
      _capturedImages.add(File(image.path));

      debugPrint('[FacultyFace] ✅ Captured step $_currentStep (${_steps[_currentStep].label})');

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
          _recentYaws.clear();
          _recentPitches.clear();
          _updateStatusMessage();
        });
        _startFaceTracking();
      } else {
        setState(() {
          _stepCaptured = false;
          _isProcessing = true;
          _statusMessage = 'Saving face data...';
        });
        await _finishRegistration();
      }
    } catch (e) {
      debugPrint('[FacultyFace] ❌ _captureCurrentStep error: $e');
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _stepCaptured = false;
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
    final rawYaw = face.headEulerAngleY;
    final rawPitch = face.headEulerAngleX;

    if (rawYaw == null || rawPitch == null) {
      debugPrint('[POSE] ⚠️ yaw or pitch is null — skipping frame');
      return;
    }

    // ── Rolling average to smooth jitter ──────────────────────────────────────
    _recentYaws.add(rawYaw);
    _recentPitches.add(rawPitch);
    if (_recentYaws.length > _historySize) _recentYaws.removeAt(0);
    if (_recentPitches.length > _historySize) _recentPitches.removeAt(0);

    final avgYaw = _recentYaws.reduce((a, b) => a + b) / _recentYaws.length;
    final avgPitch = _recentPitches.reduce((a, b) => a + b) / _recentPitches.length;

    // ── Comprehensive debug print ─────────────────────────────────────────────
    final stepName = _currentStep < _steps.length ? _steps[_currentStep].label : '?';
    debugPrint(
        '[POSE] step=$_currentStep ($stepName) | '
            'raw yaw=${rawYaw.toStringAsFixed(1)} pitch=${rawPitch.toStringAsFixed(1)} | '
            'avg yaw=${avgYaw.toStringAsFixed(1)} pitch=${avgPitch.toStringAsFixed(1)} | '
            'stableFrames=$_stablePoseFrames'
    );

    if (!mounted ||
        _isProcessing ||
        _isSuccess ||
        _stepCaptured ||
        _autoCaptureInProgress) {
      return;
    }

    final diff = DateTime.now().difference(_lastAutoCaptureAt).inMilliseconds;
    if (diff < 900) return;

    final aligned = _isCurrentStepPoseAligned(avgYaw, avgPitch);

    debugPrint(
        '[POSE] aligned=$aligned | '
            'step=$_currentStep ($stepName) | '
            'avgYaw=${avgYaw.toStringAsFixed(1)} avgPitch=${avgPitch.toStringAsFixed(1)}'
    );

    if (!aligned) {
      _stablePoseFrames = 0;
      return;
    }

    _stablePoseFrames++;
    debugPrint('[POSE] ✅ Stable frame $_stablePoseFrames/4 for step $stepName');

    if (_stablePoseFrames < 4) return;
    _stablePoseFrames = 0;
    debugPrint('[POSE] 🚀 Triggering auto-capture for step $stepName');
    unawaited(_captureCurrentStep());
  }

  // ── Uses averaged yaw/pitch, NOT the raw Face object ─────────────────────────
  bool _isCurrentStepPoseAligned(double yaw, double pitch) {
    // ── IMPORTANT: Because the preview is mirrored, left/right yaw signs
    //    are flipped compared to the raw ML Kit values. We negate yaw here
    //    so that when the user turns LEFT on screen, yaw is negative as expected.
    final mirroredYaw = -yaw;

    switch (_currentStep) {
      case 0: // Front — near zero on both axes
        final ok = mirroredYaw.abs() <= 10 && pitch.abs() <= 12;
        debugPrint('[ALIGN] Front check: yaw.abs()=${mirroredYaw.abs().toStringAsFixed(1)} <=10? pitch.abs()=${pitch.abs().toStringAsFixed(1)} <=12? → $ok');
        return ok;

      case 1: // Left — user turns left on mirrored preview → mirroredYaw negative
        final ok = mirroredYaw <= -12 && pitch.abs() <= 20;
        debugPrint('[ALIGN] Left check: yaw=${mirroredYaw.toStringAsFixed(1)} <=-12? pitch.abs()=${pitch.abs().toStringAsFixed(1)} <=20? → $ok');
        return ok;

      case 2: // Right — user turns right on mirrored preview → mirroredYaw positive
        final ok = mirroredYaw >= 12 && pitch.abs() <= 20;
        debugPrint('[ALIGN] Right check: yaw=${mirroredYaw.toStringAsFixed(1)} >=12? pitch.abs()=${pitch.abs().toStringAsFixed(1)} <=20? → $ok');
        return ok;

      case 3: // Up
        if (pitch.abs() < 8 || mirroredYaw.abs() > 20) {
          debugPrint('[ALIGN] Up check FAIL: pitch.abs()=${pitch.abs().toStringAsFixed(1)} <8 OR yaw.abs()=${mirroredYaw.abs().toStringAsFixed(1)} >20');
          return false;
        }
        _upPoseSign ??= pitch >= 0 ? 1 : -1;
        final upSign = pitch >= 0 ? 1 : -1;
        final ok = upSign == _upPoseSign;
        debugPrint('[ALIGN] Up check: pitch=${pitch.toStringAsFixed(1)} sign=$upSign expected=$_upPoseSign → $ok');
        return ok;

      case 4: // Down — opposite sign of Up
        if (pitch.abs() < 8 || mirroredYaw.abs() > 20) {
          debugPrint('[ALIGN] Down check FAIL: pitch.abs()=${pitch.abs().toStringAsFixed(1)} <8 OR yaw.abs()=${mirroredYaw.abs().toStringAsFixed(1)} >20');
          return false;
        }
        if (_upPoseSign == null) return true;
        final downSign = pitch >= 0 ? 1 : -1;
        final ok2 = downSign == -_upPoseSign!;
        debugPrint('[ALIGN] Down check: pitch=${pitch.toStringAsFixed(1)} sign=$downSign expected=${-_upPoseSign!} → $ok2');
        return ok2;

      default:
        return false;
    }
  }

  Future<void> _finishRegistration() async {
    final saved = await _saveEmbeddingLocally();
    if (!saved) return;
    await _markFaceRegisteredInDb();

    if (mounted) {
      setState(() {
        _isSuccess = true;
        _isProcessing = false;
        _statusMessage =
        'Face saved successfully!\nYou can now use offline face verification.';
      });
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) Navigator.pop(context, true);
    }
  }

  Future<bool> _saveEmbeddingLocally() async {
    try {
      final embeddings = <List<double>>[];

      for (int i = 0; i < _capturedImages.length; i++) {
        debugPrint(
            '[FacultyFace] Extracting embedding ${i + 1}/${_capturedImages.length} '
                '(${_steps[i].label})');

        // ── Flip image to correct the mirror before extracting embedding ──────
        final correctedFile = await _flipImageHorizontally(_capturedImages[i]);

        final embedding =
        await _embeddingService.extractEmbeddingFromFile(correctedFile);

        if (embedding != null) {
          embeddings.add(embedding);
          debugPrint(
              '[FacultyFace] ✅ Embedding ${i + 1} extracted (size=${embedding.length})');
        } else {
          debugPrint('[FacultyFace] ⚠️ Embedding ${i + 1} null — skipping');
        }
      }

      if (embeddings.isEmpty) {
        debugPrint('[FacultyFace] ❌ No valid embeddings extracted.');
        if (mounted) {
          setState(() {
            _isProcessing = false;
            _statusMessage =
            'Could not detect a face in the photos.\nPlease try again in better lighting.';
          });
          _resetFlow();
        }
        return false;
      }

      final finalEmbedding = embeddings.length == 1
          ? embeddings.first
          : _embeddingService.averageEmbeddings(embeddings);

      await _embeddingService.saveEmbedding(widget.facultyId, finalEmbedding);

      debugPrint('[FacultyFace] 💾 Embedding saved for "${widget.facultyId}" '
          '(${embeddings.length}/${_capturedImages.length} valid images used)');

      return true;
    } catch (e) {
      debugPrint('[FacultyFace] ❌ _saveEmbeddingLocally error: $e');
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = 'Something went wrong.\nPlease try again.';
        });
        _resetFlow();
      }
      return false;
    }
  }

  Future<void> _markFaceRegisteredInDb() async {
    try {
      final supabase = Supabase.instance.client;
      final tableName = widget.userType == 'ta' ? 'ta' : 'faculty';
      final idColumn  = widget.userType == 'ta' ? 'tasnn' : 'facultysnn';

      await supabase
          .from(tableName)
          .update({'face_registered': true})
          .eq(idColumn, widget.facultyId);

      debugPrint(
          '[FacultyFace] ✅ face_registered=true written to $tableName '
              'for ${widget.facultyId}');
    } catch (e) {
      debugPrint(
          '[FacultyFace] ⚠️ Could not update Supabase face_registered: $e');
    }
  }

  void _resetFlow() {
    _capturedImages.clear();
    _checkController.reset();
    _recentYaws.clear();
    _recentPitches.clear();
    setState(() {
      _currentStep = 0;
      _stepCaptured = false;
      _isProcessing = false;
      _isSuccess = false;
      _trackedFaceRect = null;
      _stablePoseFrames = 0;
      _autoCaptureInProgress = false;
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
    if (_statusMessage.contains('went wrong') ||
        _statusMessage.contains('Could not')) return Colors.redAccent;
    return Colors.white;
  }

  Color get _meshColor {
    if (_isSuccess) return Colors.green;
    if (_stepCaptured) return Colors.green;
    if (_isProcessing) return Colors.orange;
    if (_trackedFaceRect != null) return Colors.cyanAccent;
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
                    ? AppColors.primaryBlue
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
                    fontWeight: isCurrent
                        ? FontWeight.bold
                        : FontWeight.normal,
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
          width: i == 0 || i == _steps.length - 1
              ? labelW / 2 + 18
              : labelW,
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
        (_statusMessage.contains('went wrong') ||
            _statusMessage.contains('Could not') ||
            _statusMessage.contains('try again'));

    if (isLandscape) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: _buildAppBar(tablet),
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
      appBar: _buildAppBar(tablet),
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

  PreferredSizeWidget _buildAppBar(bool tablet) {
    return AppBar(
      backgroundColor: Colors.transparent,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Register Your Face',
              style: TextStyle(
                  color: Colors.white, fontSize: tablet ? 20 : 17)),
          Text(widget.displayName,
              style: TextStyle(
                  color: Colors.white60, fontSize: tablet ? 13 : 11)),
        ],
      ),
      leading: IconButton(
        icon: Icon(Icons.arrow_back,
            color: Colors.white, size: tablet ? 28 : 24),
        onPressed: () => Navigator.pop(context),
      ),
    );
  }

  Widget _buildCameraStack(BuildContext context, _CaptureStep? step) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // ── Mirrored preview so user sees themselves naturally ─────────────────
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
              padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
              padding: const EdgeInsets.symmetric(
                  horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withOpacity(0.85),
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
                padding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 10),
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
                color: AppColors.primaryBlue,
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
                      ? 'Saving...'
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
                  backgroundColor:
                  _isSuccess ? Colors.green : AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                  _isSuccess ? Colors.green : Colors.grey,
                  shape: RoundedRectangleBorder(
                      borderRadius:
                      BorderRadius.circular(tablet ? 16 : 14)),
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
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius:
                      BorderRadius.circular(tablet ? 16 : 14)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}