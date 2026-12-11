import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:path_provider/path_provider.dart';

import 'FaceEmbeddingService.dart';
import 'polygon_frame_painter.dart';
import 'addFace.dart';
import '../Student/presentaion/screens/QR_scan_page.dart';
import '../services/secure_storage_service.dart';
import '../services/storage_keys.dart';

// ── Attendance record stored locally ─────────────────────────────────────────

class PendingAttendanceRecord {
  final String studentId;
  final String sessionId;
  final String lectureId;
  final DateTime capturedAt;
  final bool faceVerified;
  bool synced;

  PendingAttendanceRecord({
    required this.studentId,
    required this.sessionId,
    required this.lectureId,
    required this.capturedAt,
    required this.faceVerified,
    this.synced = false,
  });

  Map<String, dynamic> toMap() => {
    'studentId': studentId,
    'sessionId': sessionId,
    'lectureId': lectureId,
    'capturedAt': capturedAt.toIso8601String(),
    'faceVerified': faceVerified ? 1 : 0,
    'synced': synced ? 1 : 0,
  };
}

// ── SQLite helper ─────────────────────────────────────────────────────────────

class OfflineAttendanceDb {
  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final dbKey =
        await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyGeneralLocal);
    _db = await openDatabase(
      '${dir.path}/offline_attendance.db',
      password: dbKey,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE pending_attendance (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            studentId TEXT NOT NULL,
            sessionId TEXT NOT NULL,
            lectureId TEXT NOT NULL,
            capturedAt TEXT NOT NULL,
            faceVerified INTEGER NOT NULL DEFAULT 0,
            synced INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE UNIQUE INDEX idx_student_session
          ON pending_attendance(studentId, sessionId)
        ''');
      },
    );
    return _db!;
  }

  static Future<bool> save(PendingAttendanceRecord record) async {
    try {
      final db = await database;
      await db.insert(
        'pending_attendance',
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> alreadyRecorded(
      String studentId, String sessionId) async {
    final db = await database;
    final result = await db.query(
      'pending_attendance',
      where: 'studentId = ? AND sessionId = ?',
      whereArgs: [studentId, sessionId],
      limit: 1,
    );
    return result.isNotEmpty;
  }
}

// ── Screen steps ──────────────────────────────────────────────────────────────

enum _Step { faceVerify, error }

// ── Main screen ───────────────────────────────────────────────────────────────

class OfflineFaceAttendanceScreen extends StatefulWidget {
  final String studentId;
  final VoidCallback onAttendanceRecorded;

  const OfflineFaceAttendanceScreen({
    super.key,
    required this.studentId,
    required this.onAttendanceRecorded,
  });

  @override
  State<OfflineFaceAttendanceScreen> createState() =>
      _OfflineFaceAttendanceScreenState();
}

class _OfflineFaceAttendanceScreenState
    extends State<OfflineFaceAttendanceScreen>
    with SingleTickerProviderStateMixin {

  // ── State ──────────────────────────────────────────────────────────────────
  _Step _step = _Step.faceVerify;
  String _statusMessage = 'Preparing liveness check...';
  String _challengeText = '';
  String _errorMessage = '';

  // ── Camera ─────────────────────────────────────────────────────────────────
  CameraController? _cameraController;
  bool _isStreamActive = false;
  bool _isDetecting = false;
  bool _isVerifying = false;
  Rect? _trackedFaceRect;

  // ── ML Kit ─────────────────────────────────────────────────────────────────
  late FaceDetector _faceDetector;

  // ── Embedding ──────────────────────────────────────────────────────────────
  final _embeddingService = FaceEmbeddingService();
  List<double>? _savedEmbedding;

  // ── Liveness ──────────────────────────────────────────────────────────────
  static const _challenges = ['SMILE', 'BLINK', 'TURN LEFT', 'TURN RIGHT'];
  String? _currentChallenge;
  bool _challengePassed = false;

  // ── Animation ──────────────────────────────────────────────────────────────
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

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
        minFaceSize: 0.15,
        performanceMode: FaceDetectorMode.fast,
      ),
    );

    _init();
  }

  Future<void> _init() async {
    debugPrint('[OfflineScreen] _init() started for studentId="${widget.studentId}"');

    final initOk = await _embeddingService.initialize();
    debugPrint('[OfflineScreen] embeddingService.initialize() = $initOk');

    _savedEmbedding = await _loadEmbeddingByAnyKnownKey(widget.studentId);
    debugPrint('[OfflineScreen] savedEmbedding: ${_savedEmbedding == null ? "NULL ❌ — not registered" : "loaded ✅ (size=${_savedEmbedding!.length})"}');

    if (_savedEmbedding == null) {
      if (mounted) {
        setState(() {
          _step = _Step.error;
          _errorMessage =
          'No face data found on this device.\nPlease register your face on this device first.';
        });
      }
      return;
    }

    _assignChallenge();
    await _initCamera();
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

    for (final key in [storedStudentId, storedUserId, storedEmail, storedUserName]) {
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

  void _assignChallenge() {
    _currentChallenge = _challenges[Random().nextInt(_challenges.length)];
    debugPrint('[OfflineScreen] _assignChallenge() → $_currentChallenge');
    if (mounted) {
      setState(() {
        _challengeText = _currentChallenge!;
        _statusMessage = _instructionFor(_currentChallenge!);
        _challengePassed = false;
      });
    }
  }

  String _instructionFor(String challenge) {
    switch (challenge) {
      case 'SMILE':     return 'Please smile at the camera';
      case 'BLINK':     return 'Please blink both eyes';
      case 'TURN LEFT': return 'Turn your head slightly left';
      case 'TURN RIGHT':return 'Turn your head slightly right';
      default:          return 'Follow the instruction above';
    }
  }

  Future<void> _initCamera() async {
    debugPrint('[OfflineScreen] _initCamera() starting...');
    try {
      final cameras = await availableCameras();
      debugPrint('[OfflineScreen] Available cameras: ${cameras.length}');
      final front = cameras.firstWhere(
            (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      debugPrint('[OfflineScreen] Using camera: ${front.name} (${front.lensDirection})');

      _cameraController = CameraController(
        front,
        ResolutionPreset.medium,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await _cameraController!.initialize();
      debugPrint('[OfflineScreen] Camera initialized ✅');

      if (mounted) {
        setState(() {});
        _startLiveness();
      }
    } catch (e) {
      debugPrint('[OfflineScreen] ❌ _initCamera error: $e');
      if (mounted) {
        setState(() {
          _step = _Step.error;
          _errorMessage = 'Camera error. Please restart the app.';
        });
      }
    }
  }

  // ── Liveness detection loop ───────────────────────────────────────────────

  void _startLiveness() {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized) return;
    if (_isStreamActive) return;
    _isStreamActive = true;
    debugPrint('[OfflineScreen] _startLiveness() — stream started, challenge=$_currentChallenge');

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
          _updateFaceRect(face);

          bool gesturePassed = false;
          switch (_currentChallenge) {
            case 'SMILE':
              gesturePassed = (face.smilingProbability ?? 0.0) > 0.75;
              break;
            case 'BLINK':
              final l = face.leftEyeOpenProbability ?? 1.0;
              final r = face.rightEyeOpenProbability ?? 1.0;
              gesturePassed = l < 0.3 && r < 0.3;
              break;
            case 'TURN LEFT':
              gesturePassed = (face.headEulerAngleY ?? 0.0) < -15;
              break;
            case 'TURN RIGHT':
              gesturePassed = (face.headEulerAngleY ?? 0.0) > 15;
              break;
          }

          if (gesturePassed && !_isVerifying && mounted) {
            debugPrint('[OfflineScreen] 🎯 Liveness gesture detected: $_currentChallenge');
            _isVerifying = true;
            await _onLivenessPassed();
          }
        } else {
          setState(() => _trackedFaceRect = null);
        }
      } catch (_) {
      } finally {
        _isDetecting = false;
      }
    });
  }

  void _updateFaceRect(Face face) {
    if (_cameraController == null) return;
    final previewSize = _cameraController!.value.previewSize!;
    final screenSize = MediaQuery.of(context).size;

    final double imgW = previewSize.height;
    final double imgH = previewSize.width;
    final double scaleX = screenSize.width / imgW;
    final double scaleY = (screenSize.height * 0.65) / imgH;

    final bb = face.boundingBox;

    setState(() {
      _trackedFaceRect = Rect.fromLTWH(
        bb.left * scaleX,
        bb.top * scaleY,
        bb.width * scaleX,
        bb.height * scaleY,
      );
    });
  }

  // ── After liveness passes — verify identity then go to ScanQRScreen ───────

  Future<void> _onLivenessPassed() async {
    debugPrint('[OfflineScreen] _onLivenessPassed() — challenge was: $_currentChallenge');

    if (mounted) {
      setState(() {
        _challengePassed = true;
        _statusMessage = 'Verifying identity...';
      });
    }

    await _stopStream();

    try {
      final picture = await _cameraController!.takePicture();
      debugPrint('[OfflineScreen] takePicture() done — path: ${picture.path}');

      final imageFile = File(picture.path);

      final liveEmbedding =
      await _embeddingService.extractEmbeddingFromFile(imageFile);
      debugPrint('[OfflineScreen] liveEmbedding: ${liveEmbedding == null ? "NULL ❌" : "extracted ✅ (size=${liveEmbedding.length})"}');

      if (liveEmbedding == null) {
        _onVerificationFailed(
            'Could not extract face features.\nPlease try again.');
        return;
      }

      final isMatch =
      _embeddingService.isMatch(liveEmbedding, _savedEmbedding!);
      debugPrint('[OfflineScreen] isMatch result: $isMatch');

      if (isMatch) {
        if (mounted) {
          setState(() => _statusMessage = 'Identity verified!');
        }

        await Future.delayed(const Duration(milliseconds: 800));
        if (!mounted) return;

        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ScanQRScreen(studentId: widget.studentId),
          ),
        );
      } else {
        _onVerificationFailed(
            'Face does not match registered student.\nThis attempt has been rejected.');
      }
    } catch (e) {
      debugPrint('[OfflineScreen] ❌ _onLivenessPassed error: $e');
      _onVerificationFailed('Something went wrong.\nPlease try again.');
    }
  }

  void _onVerificationFailed(String message) {
    debugPrint('[OfflineScreen] _onVerificationFailed() — reason: $message');
    if (!mounted) return;
    setState(() {
      _isVerifying = false;
      _challengePassed = false;
      _trackedFaceRect = null;
      _statusMessage = message;
    });

    Future.delayed(const Duration(seconds: 3), () {
      if (mounted && _step == _Step.faceVerify) {
        _assignChallenge();
        _startLiveness();
      }
    });
  }

  // ── Stream / camera helpers ───────────────────────────────────────────────

  Future<void> _stopStream() async {
    if (_isStreamActive && _cameraController != null) {
      try {
        await _cameraController!.stopImageStream();
        debugPrint('[OfflineScreen] Image stream stopped ✅');
      } catch (e) {
        debugPrint('[OfflineScreen] _stopStream error (ignored): $e');
      }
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

  @override
  void dispose() {
    debugPrint('[OfflineScreen] dispose() called');
    _pulseController.dispose();
    _faceDetector.close();
    _embeddingService.dispose();
    _stopStream();
    _cameraController?.dispose();
    super.dispose();
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Offline Attendance',
            style: TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    switch (_step) {
      case _Step.faceVerify:
        return _buildFaceVerifyStep();
      case _Step.error:
        return _buildErrorStep();
    }
  }

  // ── Face verification step ────────────────────────────────────────────────

  Widget _buildFaceVerifyStep() {
    final isReady = _cameraController?.value.isInitialized ?? false;

    return Column(
      children: [
        Expanded(
          child: isReady
              ? Stack(alignment: Alignment.center, children: [
            CameraPreview(_cameraController!),
            Positioned.fill(
              child: ScaleTransition(
                scale: (_challengePassed || _trackedFaceRect == null)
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
            if (_trackedFaceRect == null && !_isVerifying)
              Positioned(
                bottom: 20,
                child: _pill(
                    'No face detected — move into frame', Colors.black54),
              ),
            if (_currentChallenge != null &&
                !_challengePassed &&
                !_isVerifying)
              Positioned(
                top: 16,
                child: _pill(
                    _challengeText, Colors.blue.withOpacity(0.85)),
              ),
            if (_challengePassed)
              Positioned(
                top: 16,
                child: _pill(
                    'Liveness Confirmed!', Colors.green.withOpacity(0.85)),
              ),
          ])
              : const Center(
              child: CircularProgressIndicator(color: Colors.white)),
        ),
        _buildBottomPanel(),
      ],
    );
  }

  // ── Error step ────────────────────────────────────────────────────────────

  Widget _buildErrorStep() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.redAccent, size: 80),
            const SizedBox(height: 24),
            Text(
              _errorMessage,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: _openRegisterFaceFlow,
              icon: const Icon(Icons.face_retouching_natural, color: Colors.white),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              label: const Text(
                'Register Face Now',
                style: TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Go Back',
                  style: TextStyle(color: Colors.white, fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRegisterFaceFlow() async {
    final storedStudentId =
        (await SecureStorageService.getString(StorageKeys.studentId))?.trim();
    final registerKey =
        (storedStudentId != null && storedStudentId.isNotEmpty)
            ? storedStudentId
            : widget.studentId;

    if (!mounted) return;
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddFaceScreen(studentName: registerKey),
      ),
    );

    if (!mounted) return;
    if (registered == true) {
      setState(() {
        _step = _Step.faceVerify;
        _statusMessage = 'Preparing liveness check...';
      });
      await _init();
    }
  }

  // ── Bottom status panel ───────────────────────────────────────────────────

  Widget _buildBottomPanel() {
    return Container(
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
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),
          if (_isVerifying)
            const LinearProgressIndicator(
                backgroundColor: Colors.grey, color: Colors.blue),
          if (!_challengePassed && !_isVerifying) ...[
            const SizedBox(height: 8),
            Text(
              'Detection is automatic — just perform the action above',
              style: TextStyle(
                  color: Colors.white.withOpacity(0.5), fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.orange.withOpacity(0.4)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off, color: Colors.orange, size: 14),
                SizedBox(width: 6),
                Text('Offline Mode — attendance will sync later',
                    style: TextStyle(color: Colors.orange, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Widget _pill(String text, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration:
      BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold)),
    );
  }

  Color get _meshColor {
    if (_challengePassed) return Colors.green;
    if (_isVerifying) return Colors.blue;
    if (_trackedFaceRect != null) return Colors.cyanAccent;
    return Colors.white54;
  }

  Color get _statusColor {
    if (_challengePassed) return Colors.green;
    if (_statusMessage.contains('mismatch') ||
        _statusMessage.contains('rejected')) return Colors.redAccent;
    return Colors.white;
  }
}


// 2:02  3/14/2026
