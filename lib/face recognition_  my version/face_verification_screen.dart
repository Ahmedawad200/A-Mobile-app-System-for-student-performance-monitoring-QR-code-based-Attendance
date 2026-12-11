import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'face_recognition_service.dart';
import 'FaceEmbeddingService.dart';
import 'polygon_frame_painter.dart';
import 'Offline_face_attendance_screen.dart';
import 'addFace.dart';
import '../services/secure_storage_service.dart';
import '../services/storage_keys.dart';

enum LivenessChallenge { smile, blink, turnLeft, turnRight }

class FaceVerificationScreen extends StatefulWidget {
  final String studentName;
  final VoidCallback onVerified;

  const FaceVerificationScreen({
    super.key,
    required this.studentName,
    required this.onVerified,
  });

  @override
  State<FaceVerificationScreen> createState() => _FaceVerificationScreenState();
}

class _FaceVerificationScreenState extends State<FaceVerificationScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _cameraController;

  bool _isVerifying = false;
  bool _challengePassed = false;
  bool _isStreamActive = false;
  bool _isServerError = false;

  String _statusMessage = 'Preparing liveness check...';
  String _challengeText = '';
  LivenessChallenge? _currentChallenge;

  Rect? _trackedFaceRect;
  Size _previewWidgetSize = Size.zero;

  final _faceService = FaceRecognitionService();
  final _embeddingService = FaceEmbeddingService();
  late FaceDetector _faceDetector;
  bool _isDetecting = false;
  List<double>? _savedEmbedding;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  static const Map<LivenessChallenge, Map<String, String>> _challengeInfo = {
    LivenessChallenge.smile: {
      'text': 'SMILE',
      'instruction': 'Please smile at the camera'
    },
    LivenessChallenge.blink: {
      'text': 'BLINK',
      'instruction': 'Please blink both eyes'
    },
    LivenessChallenge.turnLeft: {
      'text': 'TURN LEFT',
      'instruction': 'Turn your head slightly left'
    },
    LivenessChallenge.turnRight: {
      'text': 'TURN RIGHT',
      'instruction': 'Turn your head slightly right'
    },
  };

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        enableLandmarks: false,
        enableContours: false,
        enableTracking: false,
        minFaceSize: 0.15,
        performanceMode: FaceDetectorMode.fast,
      ),
    );

    _prepareOfflineEmbedding();
    _initCamera();
  }

  Future<void> _prepareOfflineEmbedding() async {
    await _embeddingService.initialize();

    // 🔍 DEBUG — شوف إيه الـ keys اللي بتتجرب
    final storedStudentId = await SecureStorageService.getString(StorageKeys.studentId);
    final storedUserId = await SecureStorageService.getString(StorageKeys.userId);
    final storedEmail = await SecureStorageService.getString(StorageKeys.userEmail);
    final storedUserName = await SecureStorageService.getString(StorageKeys.userName);

    debugPrint('=== EMBEDDING DEBUG ===');
    debugPrint('widget.studentName: "${widget.studentName}"');
    debugPrint('storedStudentId: "$storedStudentId"');
    debugPrint('storedUserId: "$storedUserId"');
    debugPrint('storedEmail: "$storedEmail"');
    debugPrint('storedUserName: "$storedUserName"');

    _savedEmbedding = await _loadEmbeddingByAnyKnownKey(widget.studentName);
    debugPrint('_savedEmbedding found: ${_savedEmbedding != null}');
    debugPrint('======================');
  }

  String _normalizeId(String raw) {
    final digitsOnly = raw.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.isEmpty) return raw.trim();
    final normalized = digitsOnly.replaceFirst(RegExp(r'^0+'), '');
    return normalized.isEmpty ? '0' : normalized;
  }

  Future<List<double>?> _loadEmbeddingByAnyKnownKey(String primaryKey) async {
    final candidateKeys = <String>{};
    final trimmedPrimary = primaryKey.trim();
    if (trimmedPrimary.isNotEmpty) {
      candidateKeys.add(trimmedPrimary);
      candidateKeys.add(_normalizeId(trimmedPrimary));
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
      if (value.isEmpty) continue;
      candidateKeys.add(value);
      candidateKeys.add(_normalizeId(value));
    }

    for (final key in candidateKeys) {
      final emb = await _embeddingService.loadEmbedding(key);
      if (emb != null) {
        if (trimmedPrimary.isNotEmpty && key != trimmedPrimary) {
          await _embeddingService.saveEmbedding(trimmedPrimary, emb);
        }
        return emb;
      }
    }
    return null;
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
        _assignRandomChallenge();
        _startLivenessDetection();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = _friendlyCameraInitMessage(e));
      }
    }
  }

  String _friendlyCameraInitMessage(Object error) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('permission') || raw.contains('denied')) {
      return 'Camera permission is required for face verification.\nPlease allow camera access in app settings and try again.';
    }
    if (raw.contains('camera') && raw.contains('in use')) {
      return 'Camera is being used by another app.\nClose other camera apps and try again.';
    }
    if (raw.contains('no cameras')) {
      return 'No camera was found on this device.\nFace verification cannot continue.';
    }
    return 'Unable to start the camera.\nPlease restart the app and try again.';
  }

  void _assignRandomChallenge() {
    final challenges = LivenessChallenge.values;
    _currentChallenge = challenges[Random().nextInt(challenges.length)];
    final info = _challengeInfo[_currentChallenge]!;
    if (mounted) {
      setState(() {
        _challengeText = info['text']!;
        _statusMessage = info['instruction']!;
        _challengePassed = false;
        _isServerError = false;
      });
    }
  }

  Future<void> _stopStreamSafely() async {
    if (_isStreamActive && _cameraController != null) {
      try {
        await _cameraController!.stopImageStream();
      } catch (_) {}
      _isStreamActive = false;
    }
  }

  void _startLivenessDetection() {
    if (_cameraController == null || !_cameraController!.value.isInitialized)
      return;
    if (_isStreamActive) return;
    _isStreamActive = true;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_isDetecting || _isVerifying) return;
      _isDetecting = true;

      try {
        final inputImage = _convertCameraImage(image);
        if (inputImage == null) return;

        final faces = await _faceDetector.processImage(inputImage);

        if (!mounted) return;

        if (faces.isNotEmpty) {
          final face = faces.first;
          final previewSize = _cameraController!.value.previewSize!;
          final bb = face.boundingBox;
          final targetSize = _previewWidgetSize == Size.zero
              ? MediaQuery.of(context).size
              : _previewWidgetSize;
          final scaledRect = _mapFaceRectToPreview(
            bb,
            previewSize,
            targetSize,
            isFrontCamera: _cameraController!.description.lensDirection ==
                CameraLensDirection.front,
          );
          setState(() => _trackedFaceRect = scaledRect);

          bool gesturePassed = false;
          switch (_currentChallenge) {
            case LivenessChallenge.smile:
              gesturePassed = (face.smilingProbability ?? 0.0) > 0.75;
              break;
            case LivenessChallenge.blink:
              final l = face.leftEyeOpenProbability ?? 1.0;
              final r = face.rightEyeOpenProbability ?? 1.0;
              gesturePassed = l < 0.3 && r < 0.3;
              break;
            case LivenessChallenge.turnLeft:
            // With mirrored preview: user turns left visually = positive eulerY
              gesturePassed = (face.headEulerAngleY ?? 0.0) > 15;
              break;
            case LivenessChallenge.turnRight:
              gesturePassed = (face.headEulerAngleY ?? 0.0) < -15;
              break;
            default:
              break;
          }

          if (gesturePassed && mounted && !_isVerifying) {
            _isVerifying = true;
            await _stopStreamSafely();
            if (_cameraController == null ||
                !_cameraController!.value.isInitialized) {
              if (mounted) {
                setState(() {
                  _isVerifying = false;
                  _challengePassed = false;
                  _statusMessage =
                  'Camera was interrupted. Please try verification again.';
                });
              }
              return;
            }

            final capturedImage = await _cameraController!.takePicture();
            final imageFile = File(capturedImage.path);

            if (mounted) {
              setState(() {
                _challengePassed = true;
                _isServerError = false;
                _statusMessage = 'Verifying identity...';
              });
            }

            final localLiveEmbedding =
            await _embeddingService.extractEmbeddingFromFile(imageFile);
            if (localLiveEmbedding != null && _savedEmbedding != null) {
              final localMatch = _embeddingService.isMatch(
                localLiveEmbedding,
                _savedEmbedding!,
              );
              if (localMatch) {
                if (!mounted) return;
                setState(() {
                  _isServerError = false;
                  _statusMessage = 'Identity verified (offline)!';
                });
                await Future.delayed(const Duration(milliseconds: 450));
                widget.onVerified();
                return;
              }

              if (mounted) {
                setState(() {
                  _isVerifying = false;
                  _challengePassed = false;
                  _isServerError = false;
                  _trackedFaceRect = null;
                  _statusMessage =
                  'Face does not match this account. Please try again.';
                });
              }
              await Future.delayed(const Duration(seconds: 3));
              if (mounted) {
                _assignRandomChallenge();
                _startLivenessDetection();
              }
              return;
            }

            final result = await _faceService.recognize(
              studentName: widget.studentName,
              imageFile: imageFile,
            );

            if (!mounted) return;

            if (result.isFreeTierDisabled) {
              await _switchToOfflineMode();
              return;
            }

            if (result.isMatch) {
              setState(() {
                _isServerError = false;
                _statusMessage = 'Identity verified!';
              });
              await Future.delayed(const Duration(milliseconds: 600));
              widget.onVerified();
            } else {
              final errorText = (result.error ?? '').toLowerCase();
              final isFreeTierRecognizeDisabled = errorText.contains(
                  'face_recognition_temporarily_disabled_on_free_tier') ||
                  errorText
                      .contains('temporarily disabled on the free server tier');
              if (result.isServerError && isFreeTierRecognizeDisabled) {
                if (mounted) {
                  setState(() {
                    _isVerifying = false;
                    _challengePassed = false;
                    _isServerError = true;
                    _trackedFaceRect = null;
                    _statusMessage = result.error ??
                        'Face recognition is temporarily unavailable on the current server tier.';
                  });
                }
                await Future.delayed(const Duration(milliseconds: 800));
                if (mounted) {
                  _switchToOfflineMode();
                }
                return;
              }

              final waitDuration = result.isServerError
                  ? const Duration(seconds: 4)
                  : result.isWrongPerson
                  ? const Duration(seconds: 5)
                  : const Duration(seconds: 3);

              if (mounted) {
                setState(() {
                  _isVerifying = false;
                  _challengePassed = false;
                  _isServerError = result.isServerError;
                  _trackedFaceRect = null;
                  _statusMessage = result.error ??
                      'Face verification failed.\nPlease try again with good lighting.';
                });
              }

              await Future.delayed(waitDuration);

              if (mounted) {
                if (!result.isServerError) _assignRandomChallenge();
                _startLivenessDetection();
              }
            }
          }
        } else {
          setState(() => _trackedFaceRect = null);
        }
      } catch (e) {
        if (mounted) {
          await _stopStreamSafely();
          setState(() {
            _isVerifying = false;
            _challengePassed = false;
            _isServerError = false;
            _trackedFaceRect = null;
            _statusMessage =
            'Unexpected error during face verification.\nPlease hold still and try again.';
          });
          await Future.delayed(const Duration(seconds: 2));
          if (mounted) {
            _assignRandomChallenge();
            _startLivenessDetection();
          }
        }
      } finally {
        _isDetecting = false;
      }
    });
  }

  Rect _mapFaceRectToPreview(
      Rect faceRect,
      Size cameraPreviewSize,
      Size widgetSize, {
        required bool isFrontCamera,
      }) {
    final imageW = cameraPreviewSize.height;
    final imageH = cameraPreviewSize.width;
    final scaleX = widgetSize.width / imageW;
    final scaleY = widgetSize.height / imageH;

    var left = faceRect.left * scaleX;
    final top = faceRect.top * scaleY;
    final width = faceRect.width * scaleX;
    final height = faceRect.height * scaleY;

    // ✅ Mirror the rect to match the Transform-flipped CameraPreview
    if (isFrontCamera) {
      left = widgetSize.width - left - width;
    }

    return Rect.fromLTWH(left, top, width, height);
  }

  Future<void> _switchToOfflineMode() async {
    await _stopStreamSafely();
    if (_savedEmbedding == null) {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _challengePassed = false;
        _trackedFaceRect = null;
        _isServerError = true;
        _statusMessage =
        'Offline face verification is unavailable because this device has no saved face data.';
      });
      await _showMissingEmbeddingDialog();
      return;
    }
    if (!mounted) return;
    final resolvedStudentId =
    (await SecureStorageService.getString(StorageKeys.studentId))?.trim();
    final fallbackId = widget.studentName.trim();
    final offlineKey =
    (resolvedStudentId != null && resolvedStudentId.isNotEmpty)
        ? resolvedStudentId
        : fallbackId;
    if (!mounted) return;
    await _releaseCameraForNavigation();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => OfflineFaceAttendanceScreen(
          studentId: offlineKey,
          onAttendanceRecorded: () {
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
    );
  }

  Future<void> _releaseCameraForNavigation() async {
    await _stopStreamSafely();
    try {
      await _cameraController?.dispose();
    } catch (_) {}
    _cameraController = null;
    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 350));
  }

  Future<void> _showMissingEmbeddingDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Face registration required'),
          content: const Text(
            'No face template is saved on this device. '
                'Please register your face first, then try offline attendance again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                if (!mounted) return;
                final registerId =
                (await SecureStorageService.getString(StorageKeys.studentId))
                    ?.trim()
                    .isNotEmpty ==
                    true
                    ? (await SecureStorageService.getString(
                    StorageKeys.studentId))!
                    .trim()
                    : widget.studentName.trim();
                if (!mounted) return;
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AddFaceScreen(studentName: registerId),
                  ),
                );
                if (!mounted) return;
                await _prepareOfflineEmbedding();
              },
              child: const Text('Register now'),
            ),
          ],
        );
      },
    );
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

  @override
  void dispose() {
    _pulseController.dispose();
    _faceDetector.close();
    _embeddingService.dispose();
    _stopStreamSafely();
    _cameraController?.dispose();
    super.dispose();
  }

  Color get _meshColor {
    if (_challengePassed) return Colors.green;
    if (_isVerifying) return Colors.blue;
    if (_isServerError) return Colors.orange;
    if (_trackedFaceRect != null) return Colors.cyanAccent;
    return Colors.white54;
  }

  Color get _statusColor {
    if (_challengePassed && !_isServerError) return Colors.green;
    if (_isServerError) return Colors.orange;
    if (_statusMessage.contains('mismatch')) return Colors.red;
    return Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final isReady = _cameraController?.value.isInitialized ?? false;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Identity Verification',
            style: TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: isReady
                ? LayoutBuilder(
              builder: (context, constraints) {
                _previewWidgetSize =
                    Size(constraints.maxWidth, constraints.maxHeight);
                return Stack(alignment: Alignment.center, children: [
                  // ✅ Mirror the preview like a selfie camera
                  Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..scale(-1.0, 1.0, 1.0),
                    child: CameraPreview(_cameraController!),
                  ),
                  Positioned.fill(
                    child: ScaleTransition(
                      scale:
                      (_challengePassed || _trackedFaceRect == null)
                          ? const AlwaysStoppedAnimation(1.0)
                          : _pulseAnimation,
                      child: CustomPaint(
                        painter: PolygonFramePainter(
                          color: _meshColor,
                          faceRect: _trackedFaceRect,
                        ),
                      ),
                    ),
                  ),
                  if (_trackedFaceRect == null &&
                      !_isVerifying &&
                      !_challengePassed)
                    Positioned(
                      bottom: 20,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text(
                            'No face detected — move into frame',
                            style: TextStyle(
                                color: Colors.white60, fontSize: 12)),
                      ),
                    ),
                  if (_currentChallenge != null &&
                      !_challengePassed &&
                      !_isVerifying)
                    Positioned(
                      top: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Text(_challengeText,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1)),
                      ),
                    ),
                  if (_challengePassed)
                    Positioned(
                      top: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Text('Liveness Confirmed!',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                      ),
                    ),
                  if (_isServerError && !_challengePassed)
                    Positioned(
                      top: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Text('Connection Issue',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                      ),
                    ),
                ]);
              },
            )
                : const Center(
                child: CircularProgressIndicator(color: Colors.white)),
          ),
          Container(
            padding: const EdgeInsets.all(24),
            color: Colors.black,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    _statusMessage,
                    key: ValueKey(_statusMessage),
                    style: TextStyle(
                        color: _statusColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w500),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
                if (_isVerifying)
                  LinearProgressIndicator(
                    backgroundColor: Colors.grey,
                    color: _isServerError ? Colors.orange : Colors.blue,
                  ),
                if (!_challengePassed && !_isVerifying && !_isServerError) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Detection is automatic — just perform the action above',
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.5), fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (_isServerError) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Server is unreachable. You can switch to offline mode.',
                    style: TextStyle(
                        color: Colors.orange.withOpacity(0.8), fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _switchToOfflineMode,
                      icon: const Icon(Icons.wifi_off,
                          color: Colors.orange, size: 18),
                      label: const Text(
                        'Switch to Offline Mode',
                        style: TextStyle(
                          color: Colors.orange,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side:
                        const BorderSide(color: Colors.orange, width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

//AJ1